import '../models/commercial_subscription_models.dart';

WebAuthnAssertionProvider createProvider({
  required String relyingPartyId,
  required Uri expectedOrigin,
}) =>
    const UnsupportedWebAuthnAssertionProvider();

class UnsupportedWebAuthnAssertionProvider
    implements WebAuthnAssertionProvider {
  const UnsupportedWebAuthnAssertionProvider();

  @override
  bool get isSupported => false;

  @override
  String get unavailableReason => 'WEBAUTHN_UNSUPPORTED_PLATFORM';

  @override
  Future<Map<String, dynamic>> getAssertion(
          Map<String, dynamic> publicKeyOptions) async =>
      throw const WebAuthnClientFailure('WEBAUTHN_UNSUPPORTED_PLATFORM');
}

class WebAuthnClientFailure implements Exception {
  const WebAuthnClientFailure(this.code);
  final String code;
  @override
  String toString() => code;
}
