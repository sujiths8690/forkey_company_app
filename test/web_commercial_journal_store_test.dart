import 'package:flexit_admin/core/auth/commercial_journal_store_web.dart';
import 'package:flexit_admin/core/auth/commercial_operation_journal.dart';
import 'package:flutter_test/flutter_test.dart';

CommercialOperationRecord operation(String command) =>
    CommercialOperationRecord(
      commandId: command,
      operationType: 'SOLO_ADDON_AUTHORIZE_FIRST',
      targetAddonId: 'browser-concurrency-addon',
      targetRevision: 1,
      operationHash:
          'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
      actorEmployeeId: 1,
      sessionId: 'browser-session',
      status: CommercialOperationStatus.prepared,
      createdAt: DateTime.utc(2026, 12, 14),
      updatedAt: DateTime.utc(2026, 12, 14),
    );

void main() {
  test('Web Lock serializes competing tab-style journal instances', () async {
    final firstStore = WebLockedCommercialJournalStore();
    await firstStore.synchronized(() => firstStore.write('[]'));
    final first = CommercialOperationJournal(firstStore);
    final second =
        CommercialOperationJournal(WebLockedCommercialJournalStore());

    final results = await Future.wait<Object>([
      first.prepare(operation('11111111-1111-4111-8111-111111111111')),
      second
          .prepare(operation('22222222-2222-4222-8222-222222222222'))
          .then<Object>((value) => value)
          .catchError((Object error) => error),
    ]);

    expect(results.whereType<CommercialOperationRecord>(), hasLength(1));
    expect(
      results.whereType<CommercialJournalFailure>().single.code,
      'JOURNAL_PAYLOAD_MISMATCH',
    );
  });
}
