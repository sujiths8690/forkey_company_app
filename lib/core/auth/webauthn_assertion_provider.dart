import '../models/commercial_subscription_models.dart';
import 'webauthn_assertion_provider_stub.dart'
    if (dart.library.js_interop) 'webauthn_assertion_provider_web.dart' as impl;

WebAuthnAssertionProvider createWebAuthnAssertionProvider({
  required String relyingPartyId,
  required Uri expectedOrigin,
}) =>
    impl.createProvider(
      relyingPartyId: relyingPartyId,
      expectedOrigin: expectedOrigin,
    );
