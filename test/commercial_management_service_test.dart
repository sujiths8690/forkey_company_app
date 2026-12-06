import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:flexit_admin/core/auth/commercial_management_service.dart';

void main() {
  test('commercial client uses governed Order routes and bearer token', () async {
    late http.Request seen;
    final client = MockClient((request) async {
      seen = request;
      return http.Response(jsonEncode({'success': true, 'data': []}), 200);
    });
    final service = CommercialManagementService(
      baseUrl: 'https://order.example',
      token: 'company-token',
      client: client,
    );
    expect(await service.plans(), isEmpty);
    expect(seen.url.path, '/api/company/subscriptions/commercial/plans');
    expect(seen.headers['authorization'], 'Bearer company-token');
    service.close();
  });

  test('permission denial is surfaced without treating it as success', () async {
    final service = CommercialManagementService(
      baseUrl: 'https://order.example',
      token: 'company-token',
      client: MockClient((_) async => http.Response(
            jsonEncode({'success': false, 'error': {'code': 'COMPANY_PERMISSION_REQUIRED'}}),
            403,
          )),
    );
    await expectLater(service.promotions(), throwsA(isA<CommercialManagementFailure>()));
    service.close();
  });

  test('subscription inspection uses governed Order reads and returns only server evidence', () async {
    final calls = <http.Request>[];
    final service = CommercialManagementService(
      baseUrl: 'https://order.example', token: 'company-token',
      client: MockClient((request) async {
        calls.add(request);
        final path = request.url.path;
        if (path.endsWith('/audit') || path.endsWith('/approvals')) {
          return http.Response(jsonEncode({'success': true, 'data': {'items': [{'action': 'SERVER_EVENT'}]}}), 200);
        }
        return http.Response(jsonEncode({'success': true, 'data': {'status': 'SERVER_AUTHORITATIVE'}}), 200);
      }),
    );
    expect((await service.business(42))['status'], 'SERVER_AUTHORITATIVE');
    expect((await service.lifecycle(42))['status'], 'SERVER_AUTHORITATIVE');
    expect((await service.entitlements(42))['status'], 'SERVER_AUTHORITATIVE');
    expect((await service.usage(42))['status'], 'SERVER_AUTHORITATIVE');
    expect(await service.audit(42), hasLength(1));
    expect(await service.businessApprovals(42), hasLength(1));
    expect(calls.map((r) => r.url.path), containsAll([
      '/api/company/subscriptions/businesses/42',
      '/api/company/subscriptions/businesses/42/lifecycle',
      '/api/company/subscriptions/businesses/42/entitlements',
      '/api/company/subscriptions/businesses/42/usage',
      '/api/company/subscriptions/businesses/42/audit',
      '/api/company/subscriptions/businesses/42/approvals',
    ]));
    expect(calls.every((r) => r.headers['authorization'] == 'Bearer company-token'), isTrue);
    service.close();
  });
}
