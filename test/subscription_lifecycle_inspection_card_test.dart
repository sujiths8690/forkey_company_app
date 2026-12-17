import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flexit_admin/screens/commercial/commercial_management_screen.dart';

void main() {
  testWidgets(
      'renders authoritative queued change, renewal, lifecycle and review evidence',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(
        home: Scaffold(
            body: SingleChildScrollView(
                child: SubscriptionLifecycleInspectionCard(value: {
      'subscriptions': [
        {'id': 'sub-1', 'lifecycleStatus': 'GRACE'}
      ],
      'queuedChanges': [
        {
          'id': 'queue-1',
          'activationChoice': 'AFTER_EXPIRY',
          'state': 'REFUND_REVIEW'
        }
      ],
      'renewals': [
        {'id': 'cycle-1', 'kind': 'RENEWAL_MANUAL'}
      ],
      'operations': [
        {'operationId': 'operation-1', 'state': 'RECOVERY_REQUIRED'}
      ],
    })))));

    expect(find.text('Subscription lifecycle'), findsOneWidget);
    expect(find.textContaining('GRACE'), findsOneWidget);
    expect(find.textContaining('AFTER_EXPIRY'), findsAtLeastNWidgets(1));
    expect(find.textContaining('RENEWAL_MANUAL'), findsOneWidget);
    expect(
        find.textContaining('REFUND_REVIEW is a review fence'), findsOneWidget);
  });

  testWidgets('renders bounded empty lifecycle states without inventing values',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(
        home: Scaffold(body: SubscriptionLifecycleInspectionCard(value: {}))));
    expect(find.text('No visible subscription history.'), findsOneWidget);
    expect(find.text('No visible queued changes.'), findsOneWidget);
    expect(find.text('No visible manual renewals.'), findsOneWidget);
    expect(find.text('No visible operation records.'), findsOneWidget);
  });

  testWidgets(
      'quota inspection preserves nullable pack evidence without an active cycle',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: SubscriptionQuotaInspectionCard(value: {
            'status': 'NO_ACTIVE_CYCLE',
            'cycle': null,
            'recordedConsumption': null,
            'allocations': [
              {
                'id': 'pack-1',
                'sourceType': 'ADDON',
                'capacity': '1000',
                'recordedConsumed': null,
                'remaining': null,
                'startsAt': '2026-12-01T00:00:00.000Z',
                'endsAt': '2026-12-31T00:00:00.000Z',
                'spendable': false,
                'availability': 'SUBSCRIPTION_INACTIVE',
              },
            ],
          }),
        ),
      ),
    ));

    expect(find.text('Server status: NO_ACTIVE_CYCLE'), findsOneWidget);
    expect(find.textContaining('Pack history remains visible'), findsOneWidget);
    expect(find.text('Original capacity: 1000'), findsOneWidget);
    expect(find.text('Recorded consumption: Unavailable'), findsOneWidget);
    expect(find.text('Remaining: Unavailable'), findsOneWidget);
    expect(find.textContaining('SUBSCRIPTION_INACTIVE'), findsOneWidget);
  });
}
