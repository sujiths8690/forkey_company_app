import 'dart:convert';
import 'dart:async';
import 'package:flexit_admin/core/auth/commercial_operation_journal.dart';
import 'package:flutter_test/flutter_test.dart';

class MemoryStore implements CommercialJournalStore {
  String? value;
  Future<void> _tail = Future.value();
  @override
  Future<String?> read() async => value;
  @override
  Future<void> write(String value) async => this.value = value;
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

class FailingStore extends MemoryStore {
  FailingStore({this.failRead = false, this.failWrite = false});
  final bool failRead, failWrite;
  @override
  Future<String?> read() async {
    if (failRead) {
      throw const CommercialJournalFailure('JOURNAL_STORAGE_UNAVAILABLE');
    }
    return super.read();
  }

  @override
  Future<void> write(String value) async {
    if (failWrite) {
      throw const CommercialJournalFailure('JOURNAL_STORAGE_UNAVAILABLE');
    }
    await super.write(value);
  }
}

CommercialOperationRecord record({
  String command = '11111111-1111-4111-8111-111111111111',
  String type = 'SOLO_ADDON_AUTHORIZE_FIRST',
  String addon = 'addon-1',
  int revision = 7,
  String hash =
      'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
  int employee = 9,
  String session = 'session-a',
}) =>
    CommercialOperationRecord(
      commandId: command,
      operationType: type,
      targetAddonId: addon,
      targetRevision: revision,
      operationHash: hash,
      actorEmployeeId: employee,
      sessionId: session,
      status: CommercialOperationStatus.prepared,
      createdAt: DateTime.utc(2026, 12, 14),
      updatedAt: DateTime.utc(2026, 12, 14),
    );

void main() {
  test('stable command survives restart and uncertain response', () async {
    final store = MemoryStore();
    final first = CommercialOperationJournal(store);
    final prepared = await first.prepare(record());
    await first.transition(
        prepared, CommercialOperationStatus.responseUncertain);

    final restarted = CommercialOperationJournal(store);
    final recovered = await restarted.find(
      operationType: prepared.operationType,
      targetAddonId: prepared.targetAddonId,
      actorEmployeeId: prepared.actorEmployeeId,
      sessionId: prepared.sessionId,
    );
    expect(recovered?.commandId, prepared.commandId);
    expect(recovered?.status, CommercialOperationStatus.responseUncertain);
    final same = await restarted.prepare(record());
    expect(same.commandId, prepared.commandId);
  });

  test('altered revision, hash or command cannot reuse journal identity',
      () async {
    final store = MemoryStore();
    final journal = CommercialOperationJournal(store);
    await journal.prepare(record());
    for (final altered in [
      record(revision: 8),
      record(
          hash:
              'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb'),
      record(command: '22222222-2222-4222-8222-222222222222'),
    ]) {
      await expectLater(
        journal.prepare(altered),
        throwsA(predicate((e) =>
            e is CommercialJournalFailure &&
            e.code == 'JOURNAL_PAYLOAD_MISMATCH')),
      );
    }
  });

  test('concurrent preparation has exactly one command identity', () async {
    final store = MemoryStore();
    final firstJournal = CommercialOperationJournal(store);
    final secondJournal = CommercialOperationJournal(store);
    final results = await Future.wait([
      firstJournal.prepare(record()),
      secondJournal
          .prepare(record(command: '22222222-2222-4222-8222-222222222222'))
          .then<Object>((value) => value)
          .catchError((Object error) => error),
    ]);
    expect(results.whereType<CommercialOperationRecord>(), hasLength(1));
    expect(
      results.whereType<CommercialJournalFailure>().single.code,
      'JOURNAL_PAYLOAD_MISMATCH',
    );
  });

  test('read, write and corrupt-record failures stop command preparation',
      () async {
    for (final store in [
      FailingStore(failRead: true),
      FailingStore(failWrite: true),
      MemoryStore()..value = '[{"schemaVersion":1',
    ]) {
      await expectLater(
        CommercialOperationJournal(store).prepare(record()),
        throwsA(isA<CommercialJournalFailure>()),
      );
    }
  });

  test('session replacement fences old operation without cross-session reuse',
      () async {
    final store = MemoryStore();
    final journal = CommercialOperationJournal(store);
    await journal.prepare(record());
    await journal.fenceAllExcept(9, 'session-b');
    final old = await journal.find(
      operationType: 'SOLO_ADDON_AUTHORIZE_FIRST',
      targetAddonId: 'addon-1',
      actorEmployeeId: 9,
      sessionId: 'session-a',
    );
    final replacement = await journal.find(
      operationType: 'SOLO_ADDON_AUTHORIZE_FIRST',
      targetAddonId: 'addon-1',
      actorEmployeeId: 9,
      sessionId: 'session-b',
    );
    expect(old?.status, CommercialOperationStatus.fenced);
    expect(replacement, isNull);
    await expectLater(
      journal.prepare(record()),
      throwsA(predicate((error) =>
          error is CommercialJournalFailure &&
          error.code == 'JOURNAL_OPERATION_FENCED')),
    );
  });

  test('one command identity cannot be attached to another operation',
      () async {
    final store = MemoryStore();
    final journal = CommercialOperationJournal(store);
    await journal.prepare(record());
    await expectLater(
      journal.prepare(record(addon: 'addon-2')),
      throwsA(predicate((error) =>
          error is CommercialJournalFailure &&
          error.code == 'JOURNAL_RECORD_INVALID')),
    );
  });

  test('target identity is isolated and never borrowed by another add-on',
      () async {
    final store = MemoryStore();
    final journal = CommercialOperationJournal(store);
    final first = await journal.prepare(record());
    final second = await journal.prepare(record(
      command: '33333333-3333-4333-8333-333333333333',
      addon: 'addon-2',
    ));
    expect(second.commandId, isNot(first.commandId));
    expect(
      (await journal.find(
              operationType: first.operationType,
              targetAddonId: 'addon-2',
              actorEmployeeId: 9,
              sessionId: 'session-a'))
          ?.commandId,
      second.commandId,
    );
  });

  test('server reconciliation retains authorization but stores no proof',
      () async {
    final store = MemoryStore();
    final journal = CommercialOperationJournal(store);
    final prepared = await journal.prepare(record());
    await journal.transition(
      prepared,
      CommercialOperationStatus.reconciled,
      authorizationId: 'authorization-1',
    );
    final persisted = jsonDecode(store.value!) as List;
    expect(persisted.single['authorizationId'], 'authorization-1');
    final encoded = store.value!;
    expect(encoded, isNot(contains('stepUpProof')));
    expect(encoded, isNot(contains('signature')));
    expect(encoded, isNot(contains('password')));
    expect(encoded, isNot(contains('credential')));
  });

  test('lost successful authorization is recovered only from exact status', () {
    const reconciler = CommercialOperationReconciler();
    final operation = record();
    expect(
      reconciler.authorizationIdIfSucceeded(operation, {
        'authorization': {
          'authorizationId': 'authorization-1',
          'operationHash': operation.operationHash,
          'targetRevision': operation.targetRevision,
        }
      }),
      'authorization-1',
    );
    expect(
      reconciler.authorizationIdIfSucceeded(operation, {
        'authorization': {
          'authorizationId': 'authorization-1',
          'operationHash':
              'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb',
          'targetRevision': operation.targetRevision,
        }
      }),
      isNull,
    );
  });

  test('lost successful publication requires exact immutable audit', () {
    const reconciler = CommercialOperationReconciler();
    final operation = record(type: 'SOLO_ADDON_AUTHORIZE_FINAL');
    final status = {
      'target': {'state': 'PUBLISHED'},
      'audit': [
        {
          'action': 'SOLO_PUBLISHED',
          'operationHash': operation.operationHash,
        }
      ],
    };
    expect(reconciler.publicationSucceeded(operation, status), isTrue);
    expect(
      reconciler.publicationSucceeded(operation, {
        ...status,
        'audit': [
          {
            'action': 'SOLO_AUTHORIZED',
            'operationHash': operation.operationHash,
          }
        ]
      }),
      isFalse,
    );
  });

  test('stale transition cannot downgrade authoritative journal state',
      () async {
    final store = MemoryStore();
    final journal = CommercialOperationJournal(store);
    final prepared = await journal.prepare(record());
    final reconciled = await journal.transition(
        prepared, CommercialOperationStatus.reconciled,
        authorizationId: 'authorization-1');
    final stale = await journal.transition(
        prepared, CommercialOperationStatus.responseUncertain);
    expect(stale.status, CommercialOperationStatus.reconciled);
    expect(stale.authorizationId, reconciled.authorizationId);
  });
}
