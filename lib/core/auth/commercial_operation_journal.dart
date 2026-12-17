import 'dart:convert';
import 'dart:async';
import 'package:shared_preferences/shared_preferences.dart';

class CommercialJournalFailure implements Exception {
  const CommercialJournalFailure(this.code);
  final String code;
  @override
  String toString() => code;
}

enum CommercialOperationStatus {
  prepared,
  responseUncertain,
  serverConfirmed,
  reconciled,
  fenced,
}

class CommercialOperationRecord {
  const CommercialOperationRecord({
    required this.commandId,
    required this.operationType,
    required this.targetAddonId,
    required this.targetRevision,
    required this.operationHash,
    required this.actorEmployeeId,
    required this.sessionId,
    required this.status,
    required this.createdAt,
    required this.updatedAt,
    this.authorizationId,
  });

  final String commandId,
      operationType,
      targetAddonId,
      operationHash,
      sessionId;
  final int targetRevision, actorEmployeeId;
  final String? authorizationId;
  final CommercialOperationStatus status;
  final DateTime createdAt, updatedAt;

  String get actorBinding => '$actorEmployeeId:$sessionId';
  String get logicalKey => '$operationType:$targetAddonId';

  Map<String, dynamic> toJson() => {
        'schemaVersion': 1,
        'commandId': commandId,
        'operationType': operationType,
        'targetAddonId': targetAddonId,
        'targetRevision': targetRevision,
        'operationHash': operationHash,
        'actorEmployeeId': actorEmployeeId,
        'sessionId': sessionId,
        'status': status.name,
        'createdAt': createdAt.toUtc().toIso8601String(),
        'updatedAt': updatedAt.toUtc().toIso8601String(),
        if (authorizationId != null) 'authorizationId': authorizationId,
      };

  factory CommercialOperationRecord.fromJson(Map<String, dynamic> json) {
    try {
      if (json['schemaVersion'] != 1 ||
          json['commandId'] is! String ||
          json['operationType'] is! String ||
          json['targetAddonId'] is! String ||
          json['targetRevision'] is! int ||
          json['operationHash'] is! String ||
          json['actorEmployeeId'] is! int ||
          json['sessionId'] is! String ||
          json['status'] is! String ||
          json['createdAt'] is! String ||
          json['updatedAt'] is! String) {
        throw const FormatException();
      }
      return CommercialOperationRecord(
        commandId: json['commandId'] as String,
        operationType: json['operationType'] as String,
        targetAddonId: json['targetAddonId'] as String,
        targetRevision: json['targetRevision'] as int,
        operationHash: json['operationHash'] as String,
        actorEmployeeId: json['actorEmployeeId'] as int,
        sessionId: json['sessionId'] as String,
        authorizationId: json['authorizationId']?.toString(),
        status:
            CommercialOperationStatus.values.byName(json['status'] as String),
        createdAt: DateTime.parse(json['createdAt'] as String),
        updatedAt: DateTime.parse(json['updatedAt'] as String),
      );
    } catch (_) {
      throw const CommercialJournalFailure('JOURNAL_RECORD_INVALID');
    }
  }

  CommercialOperationRecord update({
    required CommercialOperationStatus status,
    required DateTime updatedAt,
    String? authorizationId,
  }) =>
      CommercialOperationRecord(
        commandId: commandId,
        operationType: operationType,
        targetAddonId: targetAddonId,
        targetRevision: targetRevision,
        operationHash: operationHash,
        actorEmployeeId: actorEmployeeId,
        sessionId: sessionId,
        authorizationId: authorizationId ?? this.authorizationId,
        status: status,
        createdAt: createdAt,
        updatedAt: updatedAt,
      );
}

abstract class CommercialJournalStore {
  Future<String?> read();
  Future<void> write(String value);
  Future<T> synchronized<T>(Future<T> Function() action);
}

class SharedPreferencesCommercialJournalStore
    implements CommercialJournalStore {
  SharedPreferencesCommercialJournalStore({SharedPreferencesAsync? preferences})
      : preferences = preferences ?? SharedPreferencesAsync();
  final SharedPreferencesAsync preferences;
  static const key = 'forkey.commercial.operation-journal.v1';
  Future<void> _tail = Future.value();
  @override
  Future<String?> read() async {
    try {
      return await preferences.getString(key);
    } catch (_) {
      throw const CommercialJournalFailure('JOURNAL_STORAGE_UNAVAILABLE');
    }
  }

  @override
  Future<void> write(String value) async {
    try {
      await preferences.setString(key, value);
      if (await preferences.getString(key) != value) {
        throw const CommercialJournalFailure('JOURNAL_WRITE_UNCONFIRMED');
      }
    } on CommercialJournalFailure {
      rethrow;
    } catch (_) {
      throw const CommercialJournalFailure('JOURNAL_STORAGE_UNAVAILABLE');
    }
  }

  @override
  Future<T> synchronized<T>(Future<T> Function() action) {
    final result = Completer<T>();
    _tail = _tail.then((_) async {
      try {
        result.complete(await action());
      } catch (error, stackTrace) {
        result.completeError(error, stackTrace);
      }
    });
    return result.future;
  }
}

class CommercialOperationJournal {
  CommercialOperationJournal(this.store, {DateTime Function()? clock})
      : clock = clock ?? DateTime.now;
  final CommercialJournalStore store;
  final DateTime Function() clock;

  Future<List<CommercialOperationRecord>> _readAll() async {
    final raw = await store.read();
    if (raw == null || raw.isEmpty) return [];
    try {
      final values = jsonDecode(raw);
      if (values is! List) throw const FormatException();
      return values
          .map((e) => CommercialOperationRecord.fromJson(
              Map<String, dynamic>.from(e as Map)))
          .toList();
    } catch (e) {
      if (e is CommercialJournalFailure) rethrow;
      throw const CommercialJournalFailure('JOURNAL_RECORD_INVALID');
    }
  }

  Future<void> _writeAll(List<CommercialOperationRecord> records) =>
      store.write(jsonEncode(records.map((e) => e.toJson()).toList()));

  Future<CommercialOperationRecord?> find({
    required String operationType,
    required String targetAddonId,
    required int actorEmployeeId,
    required String sessionId,
  }) =>
      store.synchronized(() async {
        final matches = (await _readAll()).where((record) =>
            record.operationType == operationType &&
            record.targetAddonId == targetAddonId &&
            record.actorEmployeeId == actorEmployeeId &&
            record.sessionId == sessionId);
        return matches.isEmpty ? null : matches.last;
      });

  Future<CommercialOperationRecord> prepare(
          CommercialOperationRecord candidate) =>
      store.synchronized(() async {
        final records = await _readAll();
        final index = records.indexWhere((record) =>
            record.logicalKey == candidate.logicalKey &&
            record.actorBinding == candidate.actorBinding &&
            record.status != CommercialOperationStatus.reconciled);
        if (index >= 0) {
          final current = records[index];
          if (current.status == CommercialOperationStatus.fenced) {
            throw const CommercialJournalFailure('JOURNAL_OPERATION_FENCED');
          }
          if (current.targetRevision != candidate.targetRevision ||
              current.operationHash != candidate.operationHash ||
              current.commandId != candidate.commandId) {
            throw const CommercialJournalFailure('JOURNAL_PAYLOAD_MISMATCH');
          }
          return current;
        }
        if (records.any((record) => record.commandId == candidate.commandId)) {
          throw const CommercialJournalFailure('JOURNAL_RECORD_INVALID');
        }
        records.add(candidate);
        await _writeAll(records);
        return candidate;
      });

  Future<CommercialOperationRecord> transition(
          CommercialOperationRecord record, CommercialOperationStatus status,
          {String? authorizationId}) =>
      store.synchronized(() async {
        final records = await _readAll();
        final index =
            records.indexWhere((v) => v.commandId == record.commandId);
        if (index < 0 || !_sameIdentity(records[index], record)) {
          throw const CommercialJournalFailure('JOURNAL_RECORD_INVALID');
        }
        final current = records[index];
        if (_statusRank(status) < _statusRank(current.status) ||
            current.status == CommercialOperationStatus.fenced) {
          return current;
        }
        final updated = current.update(
          status: status,
          updatedAt: clock().toUtc(),
          authorizationId: authorizationId,
        );
        records[index] = updated;
        await _writeAll(records);
        return updated;
      });

  bool _sameIdentity(
          CommercialOperationRecord left, CommercialOperationRecord right) =>
      left.actorBinding == right.actorBinding &&
      left.operationType == right.operationType &&
      left.targetAddonId == right.targetAddonId &&
      left.targetRevision == right.targetRevision &&
      left.operationHash == right.operationHash;

  int _statusRank(CommercialOperationStatus status) => switch (status) {
        CommercialOperationStatus.prepared => 0,
        CommercialOperationStatus.responseUncertain => 1,
        CommercialOperationStatus.serverConfirmed => 2,
        CommercialOperationStatus.reconciled => 3,
        CommercialOperationStatus.fenced => 4,
      };

  Future<void> fenceOtherSessions(int employeeId, String activeSessionId) =>
      store.synchronized(() async {
        final records = await _readAll();
        var changed = false;
        for (var i = 0; i < records.length; i++) {
          final row = records[i];
          if (row.actorEmployeeId == employeeId &&
              row.sessionId != activeSessionId &&
              row.status != CommercialOperationStatus.reconciled &&
              row.status != CommercialOperationStatus.fenced) {
            records[i] = row.update(
                status: CommercialOperationStatus.fenced,
                updatedAt: clock().toUtc());
            changed = true;
          }
        }
        if (changed) await _writeAll(records);
      });

  Future<void> fenceAllExcept(int employeeId, String activeSessionId) =>
      store.synchronized(() async {
        final records = await _readAll();
        var changed = false;
        for (var i = 0; i < records.length; i++) {
          final row = records[i];
          final active = row.actorEmployeeId == employeeId &&
              row.sessionId == activeSessionId;
          if (!active &&
              row.status != CommercialOperationStatus.reconciled &&
              row.status != CommercialOperationStatus.fenced) {
            records[i] = row.update(
                status: CommercialOperationStatus.fenced,
                updatedAt: clock().toUtc());
            changed = true;
          }
        }
        if (changed) await _writeAll(records);
      });

  Future<void> fenceSession(int employeeId, String sessionId) =>
      store.synchronized(() async {
        final records = await _readAll();
        var changed = false;
        for (var i = 0; i < records.length; i++) {
          final row = records[i];
          if (row.actorEmployeeId == employeeId &&
              row.sessionId == sessionId &&
              row.status != CommercialOperationStatus.reconciled &&
              row.status != CommercialOperationStatus.fenced) {
            records[i] = row.update(
                status: CommercialOperationStatus.fenced,
                updatedAt: clock().toUtc());
            changed = true;
          }
        }
        if (changed) await _writeAll(records);
      });
}

class CommercialOperationReconciler {
  const CommercialOperationReconciler();

  String? authorizationIdIfSucceeded(
      CommercialOperationRecord record, Map<String, dynamic> status) {
    final authorization = status['authorization'];
    if (authorization is! Map ||
        authorization['operationHash'] != record.operationHash ||
        authorization['targetRevision'] != record.targetRevision) {
      return null;
    }
    final id = authorization['authorizationId'] ?? authorization['id'];
    return id is String && id.isNotEmpty ? id : null;
  }

  bool publicationSucceeded(
      CommercialOperationRecord record, Map<String, dynamic> status) {
    final target = status['target'];
    final audit = status['audit'];
    if (target is! Map || target['state'] != 'PUBLISHED' || audit is! List) {
      return false;
    }
    return audit.whereType<Map>().any((event) =>
        event['action'] == 'SOLO_PUBLISHED' &&
        event['operationHash'] == record.operationHash);
  }
}
