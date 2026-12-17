import 'dart:convert';
import 'package:flexit_admin/core/auth/webauthn_assertion_provider_stub.dart';
import 'package:flexit_admin/core/auth/webauthn_request.dart';
import 'package:flutter_test/flutter_test.dart';

String b64(List<int> bytes) => base64Url.encode(bytes).replaceAll('=', '');

void main() {
  test('server assertion options preserve challenge, RP and allow-list', () {
    final request = WebAuthnAssertionRequest.fromServer({
      'challenge': b64([1, 2, 3, 4]),
      'rpId': 'forkey.in',
      'timeout': 300000,
      'userVerification': 'required',
      'allowCredentials': [
        {
          'type': 'public-key',
          'id': b64([5, 6, 7]),
          'transports': ['internal', 'usb'],
        }
      ],
    }, 'forkey.in');

    expect(request.challenge, [1, 2, 3, 4]);
    expect(request.relyingPartyId, 'forkey.in');
    expect(request.timeoutMilliseconds, 300000);
    expect(request.allowedCredentials.single.id, [5, 6, 7]);
    expect(request.allowedCredentials.single.transports, ['internal', 'usb']);
  });

  test('RP mismatch and weakened user verification fail closed', () {
    Map<String, dynamic> options(String rp, String verification) => {
          'challenge': b64([1]),
          'rpId': rp,
          'timeout': 300000,
          'userVerification': verification,
          'allowCredentials': [
            {
              'type': 'public-key',
              'id': b64([2])
            }
          ],
        };
    expect(
      () => WebAuthnAssertionRequest.fromServer(
          options('other.example', 'required'), 'forkey.in'),
      throwsA(isA<WebAuthnRequestFailure>()),
    );
    expect(
      () => WebAuthnAssertionRequest.fromServer(
          options('forkey.in', 'preferred'), 'forkey.in'),
      throwsA(isA<WebAuthnRequestFailure>()),
    );
  });

  test('unsupported native provider is explicitly fail closed', () async {
    const provider = UnsupportedWebAuthnAssertionProvider();
    expect(provider.isSupported, isFalse);
    expect(provider.unavailableReason, 'WEBAUTHN_UNSUPPORTED_PLATFORM');
    await expectLater(
      provider.getAssertion(const {}),
      throwsA(predicate((e) =>
          e is WebAuthnClientFailure &&
          e.code == 'WEBAUTHN_UNSUPPORTED_PLATFORM')),
    );
  });
}
