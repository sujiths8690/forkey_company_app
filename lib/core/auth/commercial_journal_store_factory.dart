import 'commercial_operation_journal.dart';
import 'commercial_journal_store_native.dart'
    if (dart.library.js_interop) 'commercial_journal_store_web.dart' as impl;

CommercialJournalStore createCommercialJournalStore() => impl.createStore();
