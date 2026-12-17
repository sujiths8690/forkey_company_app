import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/commercial_subscription_models.dart';

class CompanyGovernanceFailure implements Exception {
  const CompanyGovernanceFailure(this.code);
  final String code;
  @override
  String toString() => code;
}

class CompanySessionIdentity {
  const CompanySessionIdentity({
    required this.employeeId,
    required this.sessionId,
    required this.expiresAt,
  });
  final int employeeId;
  final String sessionId;
  final DateTime expiresAt;

  String get journalBinding => '$employeeId:$sessionId';

  factory CompanySessionIdentity.fromToken(String token) {
    try {
      final parts = token.split('.');
      if (parts.length != 3) throw const FormatException();
      final payload = jsonDecode(
          utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))));
      if (payload is! Map ||
          payload['adminId'] is! int ||
          payload['sid'] is! String ||
          payload['tokenType'] != 'company-subscription' ||
          payload['exp'] is! int) {
        throw const FormatException();
      }
      return CompanySessionIdentity(
        employeeId: payload['adminId'] as int,
        sessionId: payload['sid'] as String,
        expiresAt: DateTime.fromMillisecondsSinceEpoch(
            (payload['exp'] as int) * 1000,
            isUtc: true),
      );
    } catch (_) {
      throw const CompanyGovernanceFailure('COMPANY_SESSION_INVALID');
    }
  }
}

class CompanyGovernanceSession {
  CompanyGovernanceSession({
    required this.baseUrl,
    required this.webAuthn,
    http.Client? client,
    DateTime Function()? clock,
  })  : client = client ?? http.Client(),
        clock = clock ?? DateTime.now;

  final String baseUrl;
  final WebAuthnAssertionProvider webAuthn;
  final http.Client client;
  final DateTime Function() clock;
  String? _token;
  CompanySessionIdentity? _identity;

  String? get token => isActive ? _token : null;
  CompanySessionIdentity? get identity => isActive ? _identity : null;
  bool get isActive {
    if (_token == null || _identity == null) return false;
    if (!_identity!.expiresAt.isAfter(clock().toUtc())) {
      clear();
      return false;
    }
    return true;
  }

  Future<Map<String, dynamic>> _post(String path, Map<String, dynamic> body,
      {bool authenticated = false}) async {
    final response = await client.post(Uri.parse('$baseUrl$path'),
        headers: {
          'Content-Type': 'application/json',
          if (authenticated && token != null) 'Authorization': 'Bearer $token',
        },
        body: jsonEncode(body));
    Map<String, dynamic> json;
    try {
      json = Map<String, dynamic>.from(jsonDecode(response.body) as Map);
    } catch (_) {
      throw const CompanyGovernanceFailure('COMPANY_AUTH_UNAVAILABLE');
    }
    if (response.statusCode < 200 ||
        response.statusCode >= 300 ||
        json['success'] != true ||
        json['data'] is! Map) {
      final error = json['error'];
      throw CompanyGovernanceFailure(error is Map
          ? error['code']?.toString() ?? 'COMPANY_AUTH_UNAVAILABLE'
          : 'COMPANY_AUTH_UNAVAILABLE');
    }
    return Map<String, dynamic>.from(json['data'] as Map);
  }

  Future<CompanySessionIdentity> login(String email, String password) async {
    clear();
    final pending = await _post('/session/login', {
      'email': email.trim(),
      'password': password,
    });
    if (pending['mfaRequired'] != true ||
        pending['challengeId'] is! String ||
        (pending['challengeId'] as String).isEmpty ||
        pending['options'] is! Map) {
      throw const CompanyGovernanceFailure(
          'PASSWORD_WEBAUTHN_SESSION_REQUIRED');
    }
    final assertion = await webAuthn
        .getAssertion(Map<String, dynamic>.from(pending['options'] as Map));
    final completed = await _post('/session/mfa/complete', {
      'challengeId': pending['challengeId'],
      'response': assertion,
    });
    if (completed['tokenType'] != 'Bearer' ||
        completed['token'] is! String ||
        (completed['token'] as String).isEmpty) {
      throw const CompanyGovernanceFailure('COMPANY_SESSION_INVALID');
    }
    final token = completed['token'] as String;
    final identity = CompanySessionIdentity.fromToken(token);
    if (completed['employeeId'] != identity.employeeId) {
      throw const CompanyGovernanceFailure('COMPANY_SESSION_INVALID');
    }
    _token = token;
    _identity = identity;
    return identity;
  }

  Future<void> logout() async {
    final activeToken = token;
    try {
      if (activeToken != null) {
        await _post('/session/logout', const {}, authenticated: true);
      }
    } finally {
      clear();
    }
  }

  void clear() {
    _token = null;
    _identity = null;
  }

  void close() {
    clear();
    client.close();
  }
}
