import 'dart:convert';
import 'dart:typed_data';

class WebAuthnRequestFailure implements Exception {
  const WebAuthnRequestFailure(this.code);
  final String code;
}

class WebAuthnCredentialDescriptorData {
  const WebAuthnCredentialDescriptorData(
      {required this.id, required this.transports});
  final Uint8List id;
  final List<String> transports;
}

class WebAuthnAssertionRequest {
  const WebAuthnAssertionRequest({
    required this.challenge,
    required this.relyingPartyId,
    required this.timeoutMilliseconds,
    required this.allowedCredentials,
  });

  final Uint8List challenge;
  final String relyingPartyId;
  final int timeoutMilliseconds;
  final List<WebAuthnCredentialDescriptorData> allowedCredentials;

  static Uint8List _decode(String value) {
    try {
      return Uint8List.fromList(base64Url.decode(base64Url.normalize(value)));
    } catch (_) {
      throw const WebAuthnRequestFailure('WEBAUTHN_OPTIONS_INVALID');
    }
  }

  factory WebAuthnAssertionRequest.fromServer(
      Map<String, dynamic> value, String expectedRpId) {
    final challenge = value['challenge'];
    final rpId = value['rpId'];
    final verification = value['userVerification'];
    final allow = value['allowCredentials'];
    final timeout = value['timeout'];
    if (challenge is! String ||
        challenge.isEmpty ||
        rpId != expectedRpId ||
        verification != 'required' ||
        allow is! List ||
        allow.isEmpty ||
        timeout is! num ||
        timeout <= 0 ||
        timeout > 300000) {
      throw const WebAuthnRequestFailure('WEBAUTHN_OPTIONS_INVALID');
    }
    final credentials = allow.map((item) {
      if (item is! Map ||
          item['type'] != 'public-key' ||
          item['id'] is! String) {
        throw const WebAuthnRequestFailure('WEBAUTHN_OPTIONS_INVALID');
      }
      final transports = item['transports'];
      if (transports != null &&
          (transports is! List || transports.any((v) => v is! String))) {
        throw const WebAuthnRequestFailure('WEBAUTHN_OPTIONS_INVALID');
      }
      return WebAuthnCredentialDescriptorData(
        id: _decode(item['id'] as String),
        transports: transports == null ? const [] : transports.cast<String>(),
      );
    }).toList(growable: false);
    return WebAuthnAssertionRequest(
      challenge: _decode(challenge),
      relyingPartyId: rpId as String,
      timeoutMilliseconds: timeout.toInt(),
      allowedCredentials: credentials,
    );
  }
}

String encodeWebAuthnBytes(List<int> bytes) =>
    base64Url.encode(bytes).replaceAll('=', '');
