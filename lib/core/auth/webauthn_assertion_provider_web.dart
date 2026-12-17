import 'dart:js_interop';
import 'dart:typed_data';
import 'package:web/web.dart' as web;
import '../models/commercial_subscription_models.dart';
import 'webauthn_assertion_provider_stub.dart';
import 'webauthn_request.dart';

WebAuthnAssertionProvider createProvider({
  required String relyingPartyId,
  required Uri expectedOrigin,
}) =>
    BrowserWebAuthnAssertionProvider(
      relyingPartyId: relyingPartyId,
      expectedOrigin: expectedOrigin,
    );

class BrowserWebAuthnAssertionProvider implements WebAuthnAssertionProvider {
  BrowserWebAuthnAssertionProvider({
    required this.relyingPartyId,
    required this.expectedOrigin,
  });

  final String relyingPartyId;
  final Uri expectedOrigin;

  bool get _originMatches =>
      Uri.tryParse(web.window.location.origin)?.origin ==
          expectedOrigin.origin &&
      expectedOrigin.host == relyingPartyId;

  @override
  bool get isSupported => web.window.isSecureContext && _originMatches;

  @override
  String? get unavailableReason => isSupported
      ? null
      : _originMatches
          ? 'WEBAUTHN_SECURE_CONTEXT_REQUIRED'
          : 'WEBAUTHN_ORIGIN_MISMATCH';

  JSArrayBuffer _buffer(Uint8List bytes) => bytes.buffer.toJS;

  String _encode(JSArrayBuffer value) =>
      encodeWebAuthnBytes(value.toDart.asUint8List());

  @override
  Future<Map<String, dynamic>> getAssertion(
      Map<String, dynamic> publicKeyOptions) async {
    if (!isSupported) {
      throw WebAuthnClientFailure(unavailableReason!);
    }
    final request =
        WebAuthnAssertionRequest.fromServer(publicKeyOptions, relyingPartyId);
    final descriptors = request.allowedCredentials
        .map((item) => web.PublicKeyCredentialDescriptor(
              type: 'public-key',
              id: _buffer(item.id),
              transports: item.transports.map((v) => v.toJS).toList().toJS,
            ))
        .toList()
        .toJS;
    try {
      final credential = await web.window.navigator.credentials
          .get(web.CredentialRequestOptions(
              publicKey: web.PublicKeyCredentialRequestOptions(
            challenge: _buffer(request.challenge),
            timeout: request.timeoutMilliseconds,
            rpId: request.relyingPartyId,
            allowCredentials: descriptors,
            userVerification: 'required',
          )))
          .toDart;
      if (credential == null ||
          credential.type != 'public-key' ||
          !credential.isA<web.PublicKeyCredential>()) {
        throw const WebAuthnClientFailure('WEBAUTHN_CREDENTIAL_UNAVAILABLE');
      }
      final publicKey = credential as web.PublicKeyCredential;
      final authenticatorResponse = publicKey.response;
      if (!authenticatorResponse.isA<web.AuthenticatorAssertionResponse>()) {
        throw const WebAuthnClientFailure('WEBAUTHN_CREDENTIAL_UNAVAILABLE');
      }
      final response =
          authenticatorResponse as web.AuthenticatorAssertionResponse;
      final userHandle = response.userHandle;
      return {
        'id': publicKey.id,
        'rawId': _encode(publicKey.rawId),
        'type': 'public-key',
        'response': {
          'clientDataJSON': _encode(response.clientDataJSON),
          'authenticatorData': _encode(response.authenticatorData),
          'signature': _encode(response.signature),
          'userHandle': userHandle == null ? null : _encode(userHandle),
        },
        'clientExtensionResults': <String, dynamic>{},
        if (publicKey.authenticatorAttachment != null)
          'authenticatorAttachment': publicKey.authenticatorAttachment,
      };
    } catch (error) {
      if (error is WebAuthnClientFailure || error is WebAuthnRequestFailure) {
        rethrow;
      }
      // Promise rejections become ordinary Dart objects on both JavaScript and
      // Wasm. Avoid runtime `is JSObject` checks, which are not portable across
      // the two runtimes. DOMException's standard string contains its name.
      final description = error.toString();
      if (description.contains('NotAllowedError') ||
          description.contains('AbortError')) {
        throw const WebAuthnClientFailure('WEBAUTHN_CANCELLED');
      }
      throw const WebAuthnClientFailure('WEBAUTHN_CREDENTIAL_UNAVAILABLE');
    }
  }
}
