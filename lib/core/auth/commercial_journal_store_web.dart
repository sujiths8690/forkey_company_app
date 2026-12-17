import 'dart:js_interop';
import 'package:web/web.dart' as web;
import 'commercial_operation_journal.dart';

CommercialJournalStore createStore() => WebLockedCommercialJournalStore();

class WebLockedCommercialJournalStore implements CommercialJournalStore {
  static const storageKey = 'forkey.commercial.operation-journal.v1';
  static const lockName = 'forkey.commercial.operation-journal.lock.v1';

  @override
  Future<String?> read() async {
    try {
      return web.window.localStorage.getItem(storageKey);
    } catch (_) {
      throw const CommercialJournalFailure('JOURNAL_STORAGE_UNAVAILABLE');
    }
  }

  @override
  Future<void> write(String value) async {
    try {
      web.window.localStorage.setItem(storageKey, value);
      if (web.window.localStorage.getItem(storageKey) != value) {
        throw const CommercialJournalFailure('JOURNAL_WRITE_UNCONFIRMED');
      }
    } on CommercialJournalFailure {
      rethrow;
    } catch (_) {
      throw const CommercialJournalFailure('JOURNAL_STORAGE_UNAVAILABLE');
    }
  }

  @override
  Future<T> synchronized<T>(Future<T> Function() action) async {
    late T result;
    Object? actionError;
    StackTrace? actionStackTrace;
    var settled = false;
    Future<void> execute() async {
      try {
        result = await action();
      } catch (error, stackTrace) {
        actionError = error;
        actionStackTrace = stackTrace;
      } finally {
        settled = true;
      }
    }

    final callback = ((web.Lock _) => execute().toJS).toJS;
    try {
      await web.window.navigator.locks
          .request(
            lockName,
            web.LockOptions(mode: 'exclusive'),
            callback,
          )
          .toDart;
    } catch (_) {
      throw const CommercialJournalFailure('JOURNAL_LOCK_UNAVAILABLE');
    }
    if (!settled) {
      throw const CommercialJournalFailure('JOURNAL_LOCK_UNAVAILABLE');
    }
    if (actionError != null) {
      Error.throwWithStackTrace(actionError!, actionStackTrace!);
    }
    return result;
  }
}
