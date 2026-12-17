import 'dart:convert';

import 'package:flexit_admin/core/auth/webauthn_assertion_provider_web.dart';
import 'package:flexit_admin/core/auth/webauthn_request.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:web/web.dart' as web;

String _b64(List<int> bytes) => base64Url.encode(bytes).replaceAll('=', '');

void main() {
  test('browser provider rejects weakened options before credential access',
      () async {
    final origin = Uri.parse(web.window.location.origin);
    final provider = BrowserWebAuthnAssertionProvider(
      relyingPartyId: origin.host,
      expectedOrigin: origin,
    );

    expect(provider.isSupported, web.window.isSecureContext);
    if (!provider.isSupported) return;

    await expectLater(
      provider.getAssertion({
        'challenge': _b64([1, 2, 3]),
        'rpId': origin.host,
        'timeout': 300000,
        'userVerification': 'preferred',
        'allowCredentials': [
          {
            'type': 'public-key',
            'id': _b64([4, 5, 6]),
          }
        ],
      }),
      throwsA(isA<WebAuthnRequestFailure>()),
    );
  });

  test('browser provider fails closed on relying-party origin mismatch', () {
    final origin = Uri.parse(web.window.location.origin);
    final provider = BrowserWebAuthnAssertionProvider(
      relyingPartyId: 'forkey.in',
      expectedOrigin: Uri.parse('https://forkey.in'),
    );

    expect(origin.origin, isNot('https://forkey.in'));
    expect(provider.isSupported, isFalse);
    expect(provider.unavailableReason, 'WEBAUTHN_ORIGIN_MISMATCH');
  });
}
