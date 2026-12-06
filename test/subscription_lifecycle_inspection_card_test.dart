import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flexit_admin/screens/commercial/commercial_management_screen.dart';

void main() {
  testWidgets(
      'renders authoritative queued change, renewal, lifecycle and review evidence',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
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
}
