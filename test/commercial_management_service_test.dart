import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:flexit_admin/core/auth/commercial_management_service.dart';

void main() {
  test('commercial client uses governed Order routes and bearer token',
      () async {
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

  test('permission denial is surfaced without treating it as success',
      () async {
    final service = CommercialManagementService(
      baseUrl: 'https://order.example',
      token: 'company-token',
      client: MockClient((_) async => http.Response(
            jsonEncode({
              'success': false,
              'error': {'code': 'COMPANY_PERMISSION_REQUIRED'}
            }),
            403,
          )),
    );
    await expectLater(
        service.promotions(), throwsA(isA<CommercialManagementFailure>()));
    service.close();
  });

  test('solo add-on publication uses exact Order and AdminAuth contracts',
      () async {
    final calls = <http.Request>[];
    final service = CommercialManagementService(
      baseUrl: 'https://order.example',
      companyBaseUrl: 'https://admin-auth.example/api/company',
      token: 'company-token',
      client: MockClient((request) async {
        calls.add(request);
        final path = request.url.path;
        dynamic data = <String, dynamic>{};
        if (path.endsWith('/commercial/addons')) data = <dynamic>[];
        if (path.endsWith('/solo-preview')) {
          data = {
            'operationHash': 'operation-hash',
            'requiredConfirmation': 'PUBLISH PACK',
          };
        }
        if (path.endsWith('/solo-authorizations')) {
          data = {'authorizationId': 'authorization-1'};
        }
        if (path.contains('/solo-authorizations/authorization-1')) {
          data = {
            'authorizationId': 'authorization-1',
            'status': 'READY_FOR_FINAL_AUTHORIZATION',
          };
        }
        if (path.endsWith('/publication-status')) {
          data = {'target': {}, 'authorization': null, 'audit': []};
        }
        if (path.endsWith('/step-up/options')) {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          data = {
            'challengeId': 'challenge-${body['purpose']}',
            'purpose': body['purpose'],
            'operationHash': body['operationHash'],
            'options': {'challenge': 'synthetic'},
          };
        }
        if (path.endsWith('/step-up/complete')) {
          data = {'proof': 'purpose-bound-proof'};
        }
        if (path.endsWith('/publish-solo')) data = {'state': 'PUBLISHED'};
        return http.Response(
          jsonEncode({'success': true, 'data': data}),
          200,
        );
      }),
    );

    await service.addons();
    await service.createAddonDraft({
      'code': 'ORDER_PACK_1000',
      'quantity': 1000,
    });
    await service.editAddonDraft('addon-1', {
      'expectedRevision': 7,
      'pricePaise': 19900,
    });
    await service.addon('addon-1');
    await service.addonSoloPreview('addon-1');
    await service.addonSoloAuthorize(
      'addon-1',
      commandId: 'first-command',
      operationHash: 'operation-hash',
      confirmation: 'PUBLISH PACK',
      stepUpProof: 'first-proof',
    );
    await service.addonSoloAuthorization('addon-1', 'authorization-1');
    await service.stepUpOptions(
      purpose: 'SOLO_ADDON_AUTHORIZE_FIRST',
      operationHash: 'operation-hash',
    );
    await service.completeStepUp(
      challengeId: 'challenge-1',
      response: {'id': 'credential-1'},
    );
    await service.stepUpOptions(
      purpose: 'SOLO_ADDON_AUTHORIZE_FINAL',
      operationHash: 'operation-hash',
    );
    await service.publishAddonSolo(
      'addon-1',
      authorizationId: 'authorization-1',
      commandId: 'final-command',
      operationHash: 'operation-hash',
      confirmation: 'PUBLISH PACK',
      stepUpProof: 'final-proof',
    );
    await service.addonPublicationStatus('addon-1');

    expect(
        calls.map((request) => request.url.host),
        containsAll([
          'order.example',
          'admin-auth.example',
        ]));
    expect(
      calls.map((request) => request.url.path),
      containsAll([
        '/api/company/subscriptions/commercial/addons',
        '/api/company/subscriptions/commercial/addons/drafts',
        '/api/company/subscriptions/commercial/addons/addon-1/draft',
        '/api/company/subscriptions/commercial/addons/addon-1',
        '/api/company/subscriptions/commercial/addons/addon-1/solo-preview',
        '/api/company/subscriptions/commercial/addons/addon-1/solo-authorizations',
        '/api/company/subscriptions/commercial/addons/addon-1/solo-authorizations/authorization-1',
        '/api/company/session/step-up/options',
        '/api/company/session/step-up/complete',
        '/api/company/subscriptions/commercial/addons/addon-1/publish-solo',
        '/api/company/subscriptions/commercial/addons/addon-1/publication-status',
      ]),
    );
    final authorize = calls.singleWhere(
      (request) => request.url.path.endsWith('/solo-authorizations'),
    );
    expect(jsonDecode(authorize.body), {
      'commandId': 'first-command',
      'operationHash': 'operation-hash',
      'confirmation': 'PUBLISH PACK',
      'stepUpProof': 'first-proof',
    });
    final publish = calls.singleWhere(
      (request) => request.url.path.endsWith('/publish-solo'),
    );
    expect(jsonDecode(publish.body), {
      'authorizationId': 'authorization-1',
      'commandId': 'final-command',
      'operationHash': 'operation-hash',
      'confirmation': 'PUBLISH PACK',
      'stepUpProof': 'final-proof',
    });
    final options = calls
        .where((request) => request.url.path.endsWith('/step-up/options'))
        .map((request) => jsonDecode(request.body) as Map<String, dynamic>)
        .toList();
    expect(options, [
      {
        'purpose': 'SOLO_ADDON_AUTHORIZE_FIRST',
        'operationHash': 'operation-hash',
      },
      {
        'purpose': 'SOLO_ADDON_AUTHORIZE_FINAL',
        'operationHash': 'operation-hash',
      },
    ]);
    final complete = calls.singleWhere(
      (request) => request.url.path.endsWith('/step-up/complete'),
    );
    expect(jsonDecode(complete.body), {
      'challengeId': 'challenge-1',
      'response': {'id': 'credential-1'},
    });
    expect(
      calls.every(
        (request) => request.headers['authorization'] == 'Bearer company-token',
      ),
      isTrue,
    );
    final createDraft = calls.singleWhere(
      (request) => request.url.path.endsWith('/addons/drafts'),
    );
    expect(createDraft.method, 'POST');
    expect(jsonDecode(createDraft.body), {
      'code': 'ORDER_PACK_1000',
      'quantity': 1000,
    });
    final editDraft = calls.singleWhere(
      (request) => request.url.path.endsWith('/addon-1/draft'),
    );
    expect(editDraft.method, 'PATCH');
    expect(jsonDecode(editDraft.body), {
      'expectedRevision': 7,
      'pricePaise': 19900,
    });
    service.close();
  });

  test('backend readiness and solo authorization errors remain fail closed',
      () async {
    for (final code in [
      'SOLO_COOLING_PERIOD_ACTIVE',
      'SOLO_AUTHORIZATION_EXPIRED',
      'SOLO_AUTHORIZATION_ACTOR_CHANGED',
      'STALE_SOLO_AUTHORIZATION',
      'IDEMPOTENCY_PAYLOAD_MISMATCH',
      'ADDON_TAX_POLICY_REQUIRED',
    ]) {
      final service = CommercialManagementService(
        baseUrl: 'https://order.example',
        token: 'company-token',
        client: MockClient((_) async => http.Response(
              jsonEncode({
                'success': false,
                'error': {'code': code},
              }),
              409,
            )),
      );
      await expectLater(
        service.addonSoloPreview('addon-1'),
        throwsA(
          isA<CommercialManagementFailure>().having(
            (failure) => failure.code,
            'code',
            code,
          ),
        ),
      );
      service.close();
    }
  });

  test(
      'subscription inspection uses governed Order reads and returns only server evidence',
      () async {
    final calls = <http.Request>[];
    final service = CommercialManagementService(
      baseUrl: 'https://order.example',
      token: 'company-token',
      client: MockClient((request) async {
        calls.add(request);
        final path = request.url.path;
        if (path.endsWith('/audit') || path.endsWith('/approvals')) {
          return http.Response(
              jsonEncode({
                'success': true,
                'data': {
                  'items': [
                    {'action': 'SERVER_EVENT'}
                  ]
                }
              }),
              200);
        }
        return http.Response(
            jsonEncode({
              'success': true,
              'data': {'status': 'SERVER_AUTHORITATIVE'}
            }),
            200);
      }),
    );
    expect((await service.business(42))['status'], 'SERVER_AUTHORITATIVE');
    expect((await service.lifecycle(42))['status'], 'SERVER_AUTHORITATIVE');
    expect((await service.entitlements(42))['status'], 'SERVER_AUTHORITATIVE');
    expect((await service.usage(42))['status'], 'SERVER_AUTHORITATIVE');
    expect(await service.audit(42), hasLength(1));
    expect(await service.businessApprovals(42), hasLength(1));
    expect(
        calls.map((r) => r.url.path),
        containsAll([
          '/api/company/subscriptions/businesses/42',
          '/api/company/subscriptions/businesses/42/lifecycle',
          '/api/company/subscriptions/businesses/42/entitlements',
          '/api/company/subscriptions/businesses/42/usage',
          '/api/company/subscriptions/businesses/42/audit',
          '/api/company/subscriptions/businesses/42/approvals',
        ]));
    expect(
        calls
            .every((r) => r.headers['authorization'] == 'Bearer company-token'),
        isTrue);
    service.close();
  });
}
