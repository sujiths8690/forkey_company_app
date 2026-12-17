import 'package:flexit_admin/core/models/commercial_subscription_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('nullable quota evidence remains unavailable rather than becoming zero',
      () {
    final allocation = QuotaAllocationView.fromJson({
      'id': 'pack-1',
      'sourceType': 'ADDON',
      'capacity': '1000',
      'recordedConsumed': null,
      'remaining': null,
      'spendable': true,
      'availability': 'EVIDENCE_UNAVAILABLE',
    });

    expect(allocation.recordedConsumed, isNull);
    expect(allocation.remaining, isNull);
    expect(allocation.availability, 'EVIDENCE_UNAVAILABLE');
    expect(allocation.spendable, isFalse);
  });

  test('all supported availability states are preserved exactly', () {
    for (final availability in QuotaAllocationView.supportedAvailability) {
      final allocation = QuotaAllocationView.fromJson({
        'id': availability,
        'sourceType': 'ADDON',
        'capacity': '1000',
        'recordedConsumed': '25',
        'remaining': '975',
        'spendable': true,
        'availability': availability,
      });
      expect(allocation.availability, availability);
      expect(allocation.spendable, availability == 'SPENDABLE');
    }
  });

  test('unknown availability fails closed as unavailable evidence', () {
    final allocation = QuotaAllocationView.fromJson({
      'id': 'pack-unknown',
      'sourceType': 'ADDON',
      'capacity': '1000',
      'remaining': '1000',
      'spendable': true,
      'availability': 'FUTURE_SERVER_STATE',
    });
    expect(allocation.availability, 'EVIDENCE_UNAVAILABLE');
    expect(allocation.spendable, isFalse);
  });

  test('publication readiness is taken only from the authoritative response',
      () {
    final ready = CommercialAddonView.fromJson({
      'target': {'id': 'addon-1', 'state': 'DRAFT'},
      'publicationReadiness': {
        'ready': true,
        'code': null,
        'preview': {'operationHash': 'hash-1'},
      },
    });
    final denied = CommercialAddonView.fromJson({
      'target': {'id': 'addon-2', 'state': 'DRAFT'},
      'publicationReadiness': {
        'ready': false,
        'code': 'ADDON_TAX_POLICY_REQUIRED',
      },
    });

    expect(ready.ready, isTrue);
    expect(ready.preview?['operationHash'], 'hash-1');
    expect(denied.ready, isFalse);
    expect(denied.readinessCode, 'ADDON_TAX_POLICY_REQUIRED');
  });
}
