import 'dart:convert';
import 'package:flexit_admin/core/auth/company_governance_session.dart';
import 'package:flexit_admin/core/models/commercial_subscription_models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

class FakeAssertionProvider implements WebAuthnAssertionProvider {
  final calls = <Map<String, dynamic>>[];
  @override
  bool get isSupported => true;
  @override
  String? get unavailableReason => null;
  @override
  Future<Map<String, dynamic>> getAssertion(
      Map<String, dynamic> publicKeyOptions) async {
    calls.add(publicKeyOptions);
    return {
      'id': 'credential',
      'type': 'public-key',
      'response': {'signature': 'synthetic-test-only'}
    };
  }
}

class CancellingAssertionProvider implements WebAuthnAssertionProvider {
  @override
  bool get isSupported => true;
  @override
  String? get unavailableReason => null;
  @override
  Future<Map<String, dynamic>> getAssertion(
          Map<String, dynamic> publicKeyOptions) async =>
      throw const CompanyGovernanceFailure('WEBAUTHN_CANCELLED');
}

String token(
    {required int employee, required String session, required int exp}) {
  String part(Object value) =>
      base64Url.encode(utf8.encode(jsonEncode(value))).replaceAll('=', '');
  return '${part({'alg': 'HS256'})}.${part({
        'adminId': employee,
        'sid': session,
        'tokenType': 'company-subscription',
        'exp': exp,
      })}.test-signature';
}

void main() {
  test('password then genuine assertion contract creates governed session',
      () async {
    final provider = FakeAssertionProvider();
    final calls = <http.Request>[];
    final jwt = token(employee: 9, session: 'session-a', exp: 2000000000);
    final session = CompanyGovernanceSession(
      baseUrl: 'https://forkey.in/api/company',
      webAuthn: provider,
      clock: () => DateTime.utc(2026),
      client: MockClient((request) async {
        calls.add(request);
        if (request.url.path.endsWith('/session/login')) {
          return http.Response(
              jsonEncode({
                'success': true,
                'data': {
                  'mfaRequired': true,
                  'challengeId': 'login-challenge',
                  'options': {'challenge': 'server-options'}
                }
              }),
              200);
        }
        return http.Response(
            jsonEncode({
              'success': true,
              'data': {
                'tokenType': 'Bearer',
                'token': jwt,
                'employeeId': 9,
              }
            }),
            200);
      }),
    );

    final identity = await session.login('founder@example.test', 'password');
    expect(identity.employeeId, 9);
    expect(identity.sessionId, 'session-a');
    expect(provider.calls.single, {'challenge': 'server-options'});
    expect(jsonDecode(calls[1].body), {
      'challengeId': 'login-challenge',
      'response': {
        'id': 'credential',
        'type': 'public-key',
        'response': {'signature': 'synthetic-test-only'}
      }
    });
    expect(session.token, jwt);
    await session.logout();
    expect(calls[2].url.path, '/api/company/session/logout');
    expect(calls[2].headers['authorization'], 'Bearer $jwt');
    expect(session.token, isNull);
  });

  test('legacy password-only login response is rejected', () async {
    final provider = FakeAssertionProvider();
    final legacy = CompanyGovernanceSession(
      baseUrl: 'https://forkey.in/api/company',
      webAuthn: provider,
      client: MockClient((_) async => http.Response(
          jsonEncode({
            'success': true,
            'data': {'tokenType': 'Bearer', 'token': 'legacy'}
          }),
          200)),
    );
    await expectLater(
      legacy.login('founder@example.test', 'password'),
      throwsA(predicate((e) =>
          e is CompanyGovernanceFailure &&
          e.code == 'PASSWORD_WEBAUTHN_SESSION_REQUIRED')),
    );
  });

  test('expired governed token is never exposed as active', () async {
    final provider = FakeAssertionProvider();
    var request = 0;
    final session = CompanyGovernanceSession(
      baseUrl: 'https://forkey.in/api/company',
      webAuthn: provider,
      clock: () => DateTime.utc(2026),
      client: MockClient((_) async {
        request++;
        return request == 1
            ? http.Response(
                jsonEncode({
                  'success': true,
                  'data': {
                    'mfaRequired': true,
                    'challengeId': 'challenge',
                    'options': {'challenge': 'options'}
                  }
                }),
                200)
            : http.Response(
                jsonEncode({
                  'success': true,
                  'data': {
                    'tokenType': 'Bearer',
                    'token':
                        token(employee: 9, session: 'expired-session', exp: 1),
                    'employeeId': 9,
                  }
                }),
                200);
      }),
    );
    await session.login('founder@example.test', 'password');
    expect(session.isActive, isFalse);
    expect(session.token, isNull);
    expect(session.identity, isNull);
  });

  test('authenticator cancellation never sends MFA completion', () async {
    var calls = 0;
    final session = CompanyGovernanceSession(
      baseUrl: 'https://forkey.in/api/company',
      webAuthn: CancellingAssertionProvider(),
      client: MockClient((_) async {
        calls++;
        return http.Response(
            jsonEncode({
              'success': true,
              'data': {
                'mfaRequired': true,
                'challengeId': 'challenge',
                'options': {'challenge': 'options'}
              }
            }),
            200);
      }),
    );
    await expectLater(
      session.login('founder@example.test', 'password'),
      throwsA(predicate((e) =>
          e is CompanyGovernanceFailure && e.code == 'WEBAUTHN_CANCELLED')),
    );
    expect(calls, 1);
  });
}
