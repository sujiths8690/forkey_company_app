import 'package:flexit_admin/core/models/commercial_subscription_models.dart';
import 'package:flexit_admin/screens/commercial/commercial_management_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('add-on detail renders authoritative policy and readiness',
      (tester) async {
    final view = CommercialAddonView.fromJson({
      'target': {
        'id': 'addon-1',
        'code': 'ORDER_PACK_1000',
        'version': 3,
        'state': 'DRAFT',
        'draftRevision': 7,
        'quantity': '1000',
        'pricePaise': '19900',
        'currency': 'INR',
        'eligiblePlanCodes': ['growth', 'pro'],
        'validityPolicy': {
          'kind': 'INDEPENDENT_30_DAY_V1',
          'stacking': 'INDEPENDENT_PACKS_CONFIGURED_MAX',
          'maxActivePacks': 10,
          'rollover': false,
          'automaticRenewal': false,
        },
        'termsVersion': 'TERMS_V1',
        'termsHash': 'terms-hash',
        'contentHash': null,
        'taxPolicyId': 'tax-policy-1',
      },
      'publicationReadiness': {
        'ready': true,
        'code': null,
        'preview': {'operationHash': 'operation-hash'},
      },
    });

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: AddonCommercialDetailCard(
            view: view,
            authorization: const {
              'status': 'COOLING',
              'coolingUntil': '2026-12-14T12:00:00.000Z',
              'expiresAt': '2026-12-14T12:20:00.000Z',
            },
            audit: const [
              {
                'action': 'SOLO_AUTHORIZED_FIRST',
                'createdAt': '2026-12-14T11:50:00.000Z',
                'operationHash': 'operation-hash',
              },
            ],
          ),
        ),
      ),
    ));

    expect(find.textContaining('ORDER_PACK_1000'), findsOneWidget);
    expect(
        find.text('Maximum simultaneously active packs: 10'), findsOneWidget);
    expect(find.text('Automatic renewal: No'), findsOneWidget);
    expect(find.text('Carry-forward: No'), findsOneWidget);
    expect(find.textContaining('Publication prerequisites satisfied'),
        findsOneWidget);
    expect(find.text('Authorization: COOLING'), findsOneWidget);
    expect(find.textContaining('SOLO_AUTHORIZED_FIRST'), findsOneWidget);
  });

  testWidgets('statutory readiness denial is explicit', (tester) async {
    final view = CommercialAddonView.fromJson({
      'target': {
        'id': 'addon-1',
        'code': 'ORDER_PACK_1000',
        'version': 3,
        'state': 'DRAFT',
      },
      'publicationReadiness': {
        'ready': false,
        'code': 'ADDON_TAX_POLICY_REQUIRED',
        'preview': null,
      },
    });
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: AddonCommercialDetailCard(view: view)),
    ));
    expect(
      find.text('Publication unavailable: ADDON_TAX_POLICY_REQUIRED'),
      findsOneWidget,
    );
  });
}
