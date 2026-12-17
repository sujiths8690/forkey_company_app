import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/auth/commercial_management_service.dart';
import '../../core/auth/commercial_journal_store_factory.dart';
import '../../core/auth/commercial_operation_journal.dart';
import '../../core/auth/company_governance_session.dart';
import '../../core/auth/webauthn_assertion_provider.dart';
import '../../core/auth/webauthn_assertion_provider_stub.dart';
import '../../core/auth/webauthn_request.dart';
import '../../core/config/app_config.dart';
import '../../core/models/commercial_subscription_models.dart';
import '../../core/theme/app_theme.dart';
import '../../core/models/models.dart';
import '../../providers/admin_auth/admin_auth_provider.dart';

class SubscriptionLifecycleInspectionCard extends StatelessWidget {
  const SubscriptionLifecycleInspectionCard({super.key, required this.value});
  final Map<String, dynamic> value;

  @override
  Widget build(BuildContext context) {
    final subscriptions =
        (value['subscriptions'] as List? ?? const []).cast<dynamic>();
    final queues =
        (value['queuedChanges'] as List? ?? const []).cast<dynamic>();
    final renewals = (value['renewals'] as List? ?? const []).cast<dynamic>();
    final operations =
        (value['operations'] as List? ?? const []).cast<dynamic>();
    Widget rows(String heading, List<dynamic> entries, String empty) =>
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(heading, style: const TextStyle(fontWeight: FontWeight.w600)),
          if (entries.isEmpty)
            Text(empty)
          else
            ...entries.map((row) => Padding(
                padding: const EdgeInsets.only(top: 6),
                child: SelectableText((row as Map)
                    .entries
                    .map((e) => '${e.key}: ${e.value}')
                    .join(' • '))))
        ]);
    return Card(
        child: Padding(
            padding: const EdgeInsets.all(16),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Queued changes, renewals and financial review',
                  style: TextStyle(fontWeight: FontWeight.w600)),
              const SizedBox(height: 8),
              rows('Subscription lifecycle', subscriptions,
                  'No visible subscription history.'),
              const SizedBox(height: 12),
              rows(
                  'AFTER_EXPIRY changes', queues, 'No visible queued changes.'),
              const SizedBox(height: 12),
              rows('Manual renewal history', renewals,
                  'No visible manual renewals.'),
              const SizedBox(height: 12),
              rows('Operation/recovery state', operations,
                  'No visible operation records.'),
              const SizedBox(height: 12),
              const Text(
                  'REFUND_REVIEW is a review fence, not a refund decision. Receipt and reconciliation detail requires governed Financial Support access.')
            ])));
  }
}

class SubscriptionQuotaInspectionCard extends StatelessWidget {
  const SubscriptionQuotaInspectionCard({super.key, required this.value});
  final Map<String, dynamic> value;

  @override
  Widget build(BuildContext context) {
    final cycle = value['cycle'] is Map
        ? Map<String, dynamic>.from(value['cycle'] as Map)
        : null;
    final allocations = (value['allocations'] as List? ?? const [])
        .whereType<Map>()
        .map((row) =>
            QuotaAllocationView.fromJson(Map<String, dynamic>.from(row)))
        .toList();
    final base = allocations.where((row) => row.sourceType == 'BASE');
    final packs = allocations.where((row) => row.sourceType == 'ADDON');
    Widget allocation(QuotaAllocationView row) => Card(
        key: Key('quota-allocation-${row.id}'),
        child: Padding(
            padding: const EdgeInsets.all(12),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${row.sourceType} · ${row.availability}',
                  style: const TextStyle(fontWeight: FontWeight.w600)),
              Text('Original capacity: ${row.capacity}'),
              Text(
                  'Recorded consumption: ${row.recordedConsumed ?? 'Unavailable'}'),
              Text('Remaining: ${row.remaining ?? 'Unavailable'}'),
              Text(
                  'Spendable now: ${row.spendable ? row.remaining ?? 'Unavailable' : 'No'}'),
              Text('Activated: ${row.startsAt ?? 'Unavailable'}'),
              Text('Expires: ${row.endsAt ?? 'Unavailable'}'),
            ])));
    return Card(
        key: const Key('subscription-quota-inspection'),
        child: Padding(
            padding: const EdgeInsets.all(16),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Quota and independent order packs',
                  style: TextStyle(fontWeight: FontWeight.w600)),
              Text('Server status: ${value['status'] ?? 'UNAVAILABLE'}'),
              if (cycle == null)
                const Text(
                    'No active billing cycle. Pack history remains visible below.')
              else ...[
                Text(
                    'BASE cycle allowance: ${cycle['baseAllowance'] ?? 'Unavailable'}'),
                Text(
                    'Recorded BASE consumption: ${value['recordedConsumption'] ?? 'Unavailable'}'),
              ],
              const SizedBox(height: 8),
              const Text('BASE allocations'),
              if (base.isEmpty)
                const Text('No BASE allocation evidence.')
              else
                ...base.map(allocation),
              const SizedBox(height: 8),
              const Text('Independent pack allocations'),
              if (packs.isEmpty)
                const Text('No independent pack records.')
              else
                ...packs.map(allocation),
              const SizedBox(height: 8),
              const Text(
                  'Suspended, expired, revoked, inactive and unavailable capacity is never included as spendable quota.'),
            ])));
  }
}

class AddonCommercialDetailCard extends StatelessWidget {
  const AddonCommercialDetailCard(
      {super.key,
      required this.view,
      this.authorization,
      this.audit = const []});
  final CommercialAddonView view;
  final Map<String, dynamic>? authorization;
  final List<dynamic> audit;

  @override
  Widget build(BuildContext context) {
    final t = view.target, p = view.preview;
    final policy = t['validityPolicy'] is Map
        ? Map<String, dynamic>.from(t['validityPolicy'] as Map)
        : p?['validityPolicy'] is Map
            ? Map<String, dynamic>.from(p!['validityPolicy'] as Map)
            : <String, dynamic>{};
    final taxBinding = p?['taxBinding'] is Map
        ? Map<String, dynamic>.from(p!['taxBinding'] as Map)
        : <String, dynamic>{};
    return Card(
        key: const Key('addon-commercial-detail'),
        child: Padding(
            padding: const EdgeInsets.all(16),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${t['code'] ?? 'Unknown add-on'} · v${t['version'] ?? '?'}',
                  style: Theme.of(context).textTheme.titleMedium),
              Text(
                  'State: ${t['state'] ?? 'UNKNOWN'} · revision ${t['draftRevision'] ?? 'Unavailable'}'),
              Text(
                  'Quantity: ${t['quantity'] ?? p?['quantity'] ?? 'Unavailable'}'),
              Text(
                  'Price: ${t['pricePaise'] ?? p?['pricePaise'] ?? 'Unavailable'} ${t['currency'] ?? p?['currency'] ?? ''}'),
              Text(
                  'Eligible plans: ${t['eligiblePlanCodes'] ?? p?['eligiblePlanCodes'] ?? 'Unavailable'}'),
              Text('Validity policy: ${policy['kind'] ?? 'Unavailable'}'),
              Text(
                  'Maximum simultaneously active packs: ${policy['maxActivePacks'] ?? 'Unavailable'}'),
              Text('Stacking: ${policy['stacking'] ?? 'Unavailable'}'),
              Text(
                  'Automatic renewal: ${policy['automaticRenewal'] == false ? 'No' : policy['automaticRenewal'] ?? 'Unavailable'}'),
              Text(
                  'Carry-forward: ${policy['rollover'] == false ? 'No' : policy['rollover'] ?? 'Unavailable'}'),
              const Text(
                  'Expiry and activation are server authoritative; this client does not extend a pack.'),
              Text(
                  'Terms: ${t['termsVersion'] ?? p?['termsVersion'] ?? 'Unavailable'} · ${t['termsHash'] ?? p?['termsHash'] ?? 'hash unavailable'}'),
              Text('Content hash: ${t['contentHash'] ?? 'Not published'}'),
              Text(
                  'Tax policy: ${t['taxPolicyId'] ?? p?['taxPolicyId'] ?? 'Unavailable'}'),
              Text(
                  'Tax-policy hash: ${taxBinding['taxPolicyHash'] ?? 'Unavailable'}'),
              Text(
                  'Supplier-profile hash: ${taxBinding['supplierProfileHash'] ?? 'Unavailable'}'),
              Text(
                  'GST-profile hash: ${taxBinding['gstProfileHash'] ?? 'Unavailable'}'),
              Text(view.ready
                  ? 'Publication prerequisites satisfied by the server.'
                  : 'Publication unavailable: ${view.readinessCode ?? 'READINESS_UNKNOWN'}'),
              if (authorization != null) ...[
                const Divider(),
                Text(
                    'Authorization: ${authorization!['status'] ?? authorization!['state'] ?? 'UNKNOWN'}'),
                Text(
                    'Cooling until: ${authorization!['coolingUntil'] ?? 'Unavailable'}'),
                Text(
                    'Expires: ${authorization!['expiresAt'] ?? 'Unavailable'}'),
              ],
              if (audit.isNotEmpty) ...[
                const Divider(),
                const Text('Immutable publication audit',
                    style: TextStyle(fontWeight: FontWeight.w600)),
                ...audit.map((event) {
                  final row = Map<String, dynamic>.from(event as Map);
                  return Text(
                      '${row['action'] ?? 'EVENT'} · ${row['createdAt'] ?? 'time unavailable'} · ${row['operationHash'] ?? 'hash unavailable'}');
                })
              ]
            ])));
  }
}

class CommercialManagementScreen extends ConsumerStatefulWidget {
  const CommercialManagementScreen({
    super.key,
    this.webAuthn,
    this.governanceSession,
    this.operationJournal,
  });
  final WebAuthnAssertionProvider? webAuthn;
  final CompanyGovernanceSession? governanceSession;
  final CommercialOperationJournal? operationJournal;
  @override
  ConsumerState<CommercialManagementScreen> createState() =>
      _CommercialManagementScreenState();
}

class _CommercialManagementScreenState
    extends ConsumerState<CommercialManagementScreen>
    with SingleTickerProviderStateMixin {
  CommercialManagementService? _service;
  late final WebAuthnAssertionProvider _webAuthn;
  late final CompanyGovernanceSession _governance;
  late final CommercialOperationJournal _journal;
  static const _reconciler = CommercialOperationReconciler();
  final TextEditingController _companyEmail = TextEditingController(),
      _companyPassword = TextEditingController();
  String? _serviceToken;
  List<Map<String, dynamic>> _plans = [],
      _addons = [],
      _promotions = [],
      _approvals = [];
  List<Customer> _businesses = [];
  final Set<int> _selectedBusinesses = {};
  final TextEditingController _businessId = TextEditingController();
  Map<String, dynamic>? _subscription, _lifecycle, _entitlements, _usage;
  CommercialAddonView? _addonDetail;
  Map<String, dynamic>? _addonAuthorization;
  List<dynamic> _addonAudit = [];
  String? _selectedAddonId;
  CommercialOperationRecord? _firstOperation, _finalOperation;
  int _addonGeneration = 0;
  List<Map<String, dynamic>> _businessAudit = [], _businessApprovals = [];
  bool _loading = true, _busy = false;
  String? _error;
  int _inspectionGeneration = 0;
  late final TabController _tabs = TabController(length: 5, vsync: this);

  @override
  void initState() {
    super.initState();
    WebAuthnAssertionProvider provider;
    try {
      provider = widget.webAuthn ??
          createWebAuthnAssertionProvider(
            relyingPartyId: AppConfig.companyWebAuthnRpId,
            expectedOrigin: AppConfig.companyWebAuthnOrigin,
          );
    } catch (_) {
      provider = widget.webAuthn ??
          createWebAuthnAssertionProvider(
            relyingPartyId: 'invalid.local',
            expectedOrigin: Uri.parse('https://invalid.local'),
          );
    }
    _webAuthn = provider;
    _governance = widget.governanceSession ??
        CompanyGovernanceSession(
          baseUrl: AppConfig.companySessionBaseUrl,
          webAuthn: _webAuthn,
        );
    _journal = widget.operationJournal ??
        CommercialOperationJournal(createCommercialJournalStore());
    unawaited(_refresh());
  }

  @override
  void dispose() {
    _tabs.dispose();
    _businessId.dispose();
    _companyEmail.dispose();
    _companyPassword.dispose();
    _service?.close();
    if (widget.governanceSession == null) _governance.close();
    super.dispose();
  }

  String _commandId() {
    final random = Random.secure();
    final bytes = List<int>.generate(16, (_) => random.nextInt(256));
    bytes[6] = (bytes[6] & 15) | 64;
    bytes[8] = (bytes[8] & 63) | 128;
    final h = bytes.map((v) => v.toRadixString(16).padLeft(2, '0')).join();
    return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
  }

  Future<void> _loginGovernance() async {
    if (!_webAuthn.isSupported) {
      setState(() => _error =
          'Secure founder authentication is unavailable: ${_webAuthn.unavailableReason ?? 'WEBAUTHN_CLIENT_UNAVAILABLE'}');
      return;
    }
    if (_companyEmail.text.trim().isEmpty || _companyPassword.text.isEmpty) {
      setState(() => _error = 'Enter the governed company email and password.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final identity = await _governance.login(
          _companyEmail.text.trim(), _companyPassword.text);
      _companyPassword.clear();
      await _journal.fenceAllExcept(identity.employeeId, identity.sessionId);
      if (mounted) await _refresh();
    } catch (error) {
      _companyPassword.clear();
      if (mounted) setState(() => _error = _friendly(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _logoutGovernance() async {
    if (_busy) return;
    final identity = _governance.identity;
    setState(() => _busy = true);
    Object? failure;
    try {
      if (identity != null) {
        await _journal.fenceSession(identity.employeeId, identity.sessionId);
      }
    } catch (error) {
      failure = error;
    }
    try {
      await _governance.logout();
    } catch (error) {
      failure ??= error;
      _governance.clear();
    } finally {
      _service?.close();
      _service = null;
      _serviceToken = null;
      _clearAddonState();
      if (mounted) {
        setState(() {
          _busy = false;
          _loading = false;
          _error = failure == null ? null : _friendly(failure);
        });
      }
    }
  }

  Future<CommercialOperationRecord> _prepareOperation({
    required String operationType,
    required String addonId,
    required int targetRevision,
    required String operationHash,
    String? authorizationId,
  }) async {
    final identity = _governance.identity;
    if (identity == null) {
      throw const CommercialManagementFailure('COMPANY_UNAUTHORIZED');
    }
    final existing = await _journal.find(
      operationType: operationType,
      targetAddonId: addonId,
      actorEmployeeId: identity.employeeId,
      sessionId: identity.sessionId,
    );
    final now = DateTime.now().toUtc();
    final candidate = CommercialOperationRecord(
      commandId: existing?.commandId ?? _commandId(),
      operationType: operationType,
      targetAddonId: addonId,
      targetRevision: targetRevision,
      operationHash: operationHash,
      authorizationId: authorizationId ?? existing?.authorizationId,
      actorEmployeeId: identity.employeeId,
      sessionId: identity.sessionId,
      status: existing?.status ?? CommercialOperationStatus.prepared,
      createdAt: existing?.createdAt ?? now,
      updatedAt: now,
    );
    return _journal.prepare(candidate);
  }

  Future<void> _reconcileJournal(
      String addonId, Map<String, dynamic> status) async {
    if (addonId != _selectedAddonId) return;
    final generation = _addonGeneration, token = _serviceToken;
    final identity = _governance.identity;
    if (identity == null) return;
    CommercialOperationRecord? firstResult;
    CommercialOperationRecord? finalResult;
    final first = await _journal.find(
      operationType: 'SOLO_ADDON_AUTHORIZE_FIRST',
      targetAddonId: addonId,
      actorEmployeeId: identity.employeeId,
      sessionId: identity.sessionId,
    );
    final recoveredAuthorizationId = first == null
        ? null
        : _reconciler.authorizationIdIfSucceeded(first, status);
    if (first != null &&
        first.status != CommercialOperationStatus.reconciled &&
        recoveredAuthorizationId != null) {
      firstResult = await _journal.transition(
        first,
        CommercialOperationStatus.reconciled,
        authorizationId: recoveredAuthorizationId,
      );
    } else {
      firstResult = first;
    }
    final finalOperation = await _journal.find(
      operationType: 'SOLO_ADDON_AUTHORIZE_FINAL',
      targetAddonId: addonId,
      actorEmployeeId: identity.employeeId,
      sessionId: identity.sessionId,
    );
    final publicationObserved = finalOperation != null &&
        _reconciler.publicationSucceeded(finalOperation, status);
    if (finalOperation != null &&
        finalOperation.status != CommercialOperationStatus.reconciled &&
        publicationObserved) {
      finalResult = await _journal.transition(
          finalOperation, CommercialOperationStatus.reconciled);
    } else {
      finalResult = finalOperation;
    }
    if (!mounted ||
        addonId != _selectedAddonId ||
        generation != _addonGeneration ||
        token != _serviceToken ||
        _governance.identity?.journalBinding != identity.journalBinding) {
      return;
    }
    setState(() {
      _firstOperation = firstResult;
      _finalOperation = finalResult;
    });
  }

  Future<void> _refresh() async {
    final auth = ref.read(adminAuthServiceProvider);
    final legacyToken = auth.token;
    final refreshToken = _governance.token;
    if (legacyToken == null || refreshToken == null) {
      _inspectionGeneration++;
      _service?.close();
      _service = null;
      _serviceToken = null;
      _subscription = null;
      _lifecycle = null;
      _entitlements = null;
      _usage = null;
      _businessApprovals = [];
      _businessAudit = [];
      _clearAddonState();
      setState(() {
        _loading = false;
        _error = legacyToken == null
            ? 'Sign in to the platform-owner application first.'
            : null;
      });
      return;
    }
    try {
      final activeToken = refreshToken;
      if (_service == null || _serviceToken != refreshToken) {
        _clearAddonState();
        _service?.close();
        _service = CommercialManagementService(
            baseUrl: AppConfig.orderBaseUrl,
            companyBaseUrl: AppConfig.companySessionBaseUrl,
            token: refreshToken);
        _serviceToken = refreshToken;
      }
      final result = await Future.wait([
        _service!.plans(),
        _service!.addons(),
        _service!.promotions(),
        _service!.approvals()
      ]);
      final businesses = await auth.fetchUsers();
      if (!mounted || _governance.token != activeToken) {
        return;
      }
      setState(() {
        _plans = result[0];
        _addons = result[1];
        _promotions = result[2];
        _approvals = result[3];
        _businesses = businesses
            .where((b) => int.tryParse(b.businessId ?? '') != null)
            .toList();
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (mounted && _governance.token == refreshToken) {
        setState(() {
          _loading = false;
          _error = _friendly(e);
        });
      }
    }
  }

  String _friendly(Object error) {
    final code = error is CommercialManagementFailure
        ? error.code
        : error is CompanyGovernanceFailure
            ? error.code
            : error is WebAuthnClientFailure
                ? error.code
                : error is WebAuthnRequestFailure
                    ? error.code
                    : error is CommercialJournalFailure
                        ? error.code
                        : '';
    const messages = {
      'COMPANY_PERMISSION_REQUIRED':
          'Your employee session lacks the required commercial permission.',
      'STALE_DRAFT': 'The draft changed. Refresh before editing.',
      'STALE_COMMERCIAL_APPROVAL':
          'The approved terms changed. Request a new independent review.',
      'SELF_APPROVAL_FORBIDDEN':
          'The creator cannot approve their own commercial change.',
      'APPROVAL_REQUIRED':
          'This approval is missing, expired or already consumed.',
      'COMPANY_UNAUTHORIZED':
          'The governed company session expired. Sign in again.',
      'SOLO_FOUNDER_AUTHORITY_REQUIRED':
          'The current session is not eligible for solo-founder publication.',
      'SOLO_COOLING_PERIOD_ACTIVE':
          'The server cooling period is still active. Refresh the authorization status later.',
      'SOLO_AUTHORIZATION_EXPIRED':
          'The first authorization expired. Start again with a fresh preview.',
      'SOLO_AUTHORIZATION_ACTOR_CHANGED':
          'The founder or governed session changed. This authorization cannot be reused.',
      'STALE_SOLO_AUTHORIZATION':
          'The commercial draft changed. Refresh and begin a new authorization.',
      'IDEMPOTENCY_PAYLOAD_MISMATCH':
          'The saved command belongs to different commercial content. Refresh before retrying.',
      'WEBAUTHN_CLIENT_UNAVAILABLE':
          'This installation has no configured WebAuthn assertion bridge. Publication remains disabled.',
      'WEBAUTHN_UNSUPPORTED_PLATFORM':
          'This platform has no backend-compatible WebAuthn assertion flow. Publication remains disabled.',
      'WEBAUTHN_ORIGIN_MISMATCH':
          'This page is not running on the configured WebAuthn relying-party origin.',
      'WEBAUTHN_SECURE_CONTEXT_REQUIRED':
          'WebAuthn requires the configured secure HTTPS origin.',
      'WEBAUTHN_CANCELLED':
          'Authenticator interaction was cancelled. No publication command was submitted.',
      'WEBAUTHN_CREDENTIAL_UNAVAILABLE':
          'No allowed founder authenticator was available.',
      'WEBAUTHN_OPTIONS_INVALID':
          'The server assertion options failed strict client validation.',
      'PASSWORD_WEBAUTHN_SESSION_REQUIRED':
          'This operation requires a governed password-and-WebAuthn company session.',
      'JOURNAL_PAYLOAD_MISMATCH':
          'The unresolved saved command belongs to different content. Refresh and reconcile it before continuing.',
      'JOURNAL_STORAGE_UNAVAILABLE':
          'Secure operation storage is unavailable. Publication remains disabled.',
      'JOURNAL_WRITE_UNCONFIRMED':
          'The publication command could not be durably verified. No mutation was submitted.',
      'JOURNAL_LOCK_UNAVAILABLE':
          'Cross-tab operation locking is unavailable. Publication remains disabled.',
      'JOURNAL_RECORD_INVALID':
          'The saved publication command is invalid or incomplete. Publication remains disabled.',
      'JOURNAL_OPERATION_FENCED':
          'This publication command belongs to an ended governance session and cannot be submitted.',
      'STALE_COMMERCIAL_CONTEXT':
          'The selected commercial target or governed session changed. No mutation was submitted.',
      'ADDON_COMMERCIAL_POLICY_MISMATCH':
          'The add-on does not match the approved commercial policy.',
      'ADDON_TAX_POLICY_MISMATCH':
          'The effective supplier or tax binding is unavailable or changed.',
      'ADDON_TAX_POLICY_REQUIRED':
          'An independently reviewed effective tax policy is required.',
    };
    return messages[code] ??
        'Commercial management is unavailable. No change was applied.';
  }

  void _clearAddonState() {
    _addonGeneration++;
    _addonDetail = null;
    _addonAuthorization = null;
    _addonAudit = [];
    _selectedAddonId = null;
    _firstOperation = null;
    _finalOperation = null;
  }

  bool _isCurrentAddonContext(String addonId, int generation, String? token,
          String? journalBinding) =>
      mounted &&
      addonId == _selectedAddonId &&
      generation == _addonGeneration &&
      token != null &&
      token == _serviceToken &&
      journalBinding != null &&
      journalBinding == _governance.identity?.journalBinding;

  void _requireCurrentAddonContext(
      String addonId, int generation, String? token, String? journalBinding) {
    if (!_isCurrentAddonContext(addonId, generation, token, journalBinding)) {
      throw const CommercialManagementFailure('STALE_COMMERCIAL_CONTEXT');
    }
  }

  Future<void> _loadAddon(Map<String, dynamic> row) async {
    final id = row['id']?.toString();
    if (id == null) return;
    final generation = ++_addonGeneration;
    final token = _serviceToken;
    setState(() {
      _selectedAddonId = id;
      _addonDetail = null;
      _addonAuthorization = null;
      _addonAudit = [];
      _firstOperation = null;
      _finalOperation = null;
    });
    await _run(() async {
      final values = await Future.wait(
          [_service!.addon(id), _service!.addonPublicationStatus(id)]);
      if (!mounted ||
          generation != _addonGeneration ||
          token != _serviceToken) {
        return;
      }
      final status = values[1];
      setState(() {
        _addonDetail = CommercialAddonView.fromJson(values[0]);
        _addonAuthorization = status['authorization'] is Map
            ? Map<String, dynamic>.from(status['authorization'] as Map)
            : null;
        _addonAudit = status['audit'] is List
            ? List<dynamic>.from(status['audit'] as List)
            : [];
      });
      await _reconcileJournal(id, status);
    });
  }

  Future<String> _stepUp(String purpose, String operationHash) async {
    if (!_webAuthn.isSupported) {
      throw const CommercialManagementFailure('WEBAUTHN_CLIENT_UNAVAILABLE');
    }
    final challenge = await _service!
        .stepUpOptions(purpose: purpose, operationHash: operationHash);
    final options = challenge['options'];
    if (challenge['purpose'] != purpose ||
        challenge['operationHash'] != operationHash ||
        challenge['challengeId'] is! String ||
        (challenge['challengeId'] as String).isEmpty ||
        options is! Map) {
      throw const CommercialManagementFailure('COMPANY_AUTH_UNAVAILABLE');
    }
    final assertion =
        await _webAuthn.getAssertion(Map<String, dynamic>.from(options));
    final completed = await _service!.completeStepUp(
        challengeId: challenge['challengeId'].toString(), response: assertion);
    if (completed['purpose'] != purpose ||
        completed['operationHash'] != operationHash ||
        completed['proof'] is! String ||
        (completed['proof'] as String).isEmpty) {
      throw const CommercialManagementFailure('COMPANY_AUTH_UNAVAILABLE');
    }
    return completed['proof'].toString();
  }

  Future<bool> _confirmExact(String title, String confirmation) async =>
      await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
                  title: Text(title),
                  content: SelectableText(confirmation),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('Cancel')),
                    FilledButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('Confirm exact publication'))
                  ])) ??
      false;

  Future<void> _authorizeAddon() async {
    final id = _selectedAddonId, view = _addonDetail;
    if (id == null || view == null || !view.ready) return;
    final generation = _addonGeneration,
        token = _serviceToken,
        journalBinding = _governance.identity?.journalBinding;
    await _run(() async {
      final preview = await _service!.addonSoloPreview(id);
      _requireCurrentAddonContext(id, generation, token, journalBinding);
      final operationHash = preview['operationHash'],
          confirmation = preview['requiredConfirmation'];
      if (operationHash is! String ||
          !RegExp(r'^[a-f0-9]{64}$').hasMatch(operationHash) ||
          confirmation is! String ||
          confirmation.isEmpty ||
          !await _confirmExact('First founder authorization', confirmation)) {
        return;
      }
      _requireCurrentAddonContext(id, generation, token, journalBinding);
      final revision = preview['targetRevision'];
      if (revision is! int) {
        throw const CommercialManagementFailure('COMMERCIAL_UNAVAILABLE');
      }
      final operation = await _prepareOperation(
        operationType: 'SOLO_ADDON_AUTHORIZE_FIRST',
        addonId: id,
        targetRevision: revision,
        operationHash: operationHash,
      );
      _requireCurrentAddonContext(id, generation, token, journalBinding);
      _firstOperation = operation;
      String? proof;
      var submitted = false;
      Map<String, dynamic> created;
      try {
        proof = await _stepUp('SOLO_ADDON_AUTHORIZE_FIRST', operationHash);
        _requireCurrentAddonContext(id, generation, token, journalBinding);
        submitted = true;
        created = await _service!.addonSoloAuthorize(id,
            commandId: operation.commandId,
            operationHash: operationHash,
            confirmation: confirmation,
            stepUpProof: proof);
      } catch (_) {
        if (submitted) {
          final uncertain = await _journal.transition(
              operation, CommercialOperationStatus.responseUncertain);
          if (_isCurrentAddonContext(id, generation, token, journalBinding)) {
            _firstOperation = uncertain;
          }
        }
        rethrow;
      } finally {
        proof = null;
      }
      final authorizationId =
          created['id']?.toString() ?? created['authorizationId']?.toString();
      if (authorizationId == null ||
          authorizationId.isEmpty ||
          created['targetId'] != id ||
          created['targetRevision'] != revision ||
          created['operationHash'] != operationHash ||
          created['state'] != 'AUTHORIZED') {
        throw const CommercialManagementFailure('COMMERCIAL_UNAVAILABLE');
      }
      final confirmed = await _journal.transition(
        operation,
        CommercialOperationStatus.serverConfirmed,
        authorizationId: authorizationId,
      );
      if (!_isCurrentAddonContext(id, generation, token, journalBinding)) {
        return;
      }
      _firstOperation = confirmed;
      final authoritative =
          await _service!.addonSoloAuthorization(id, authorizationId);
      _requireCurrentAddonContext(id, generation, token, journalBinding);
      _addonAuthorization = authoritative;
      await _refreshAddonStatus(id);
    });
  }

  Future<void> _publishAddon() async {
    final id = _selectedAddonId, authorization = _addonAuthorization;
    if (id == null ||
        authorization == null ||
        authorization['status'] != 'READY_FOR_FINAL_AUTHORIZATION') {
      return;
    }
    final generation = _addonGeneration,
        token = _serviceToken,
        journalBinding = _governance.identity?.journalBinding;
    await _run(() async {
      final preview = await _service!.addonSoloPreview(id);
      _requireCurrentAddonContext(id, generation, token, journalBinding);
      final operationHash = preview['operationHash'],
          confirmation = preview['requiredConfirmation'];
      if (operationHash is! String ||
          !RegExp(r'^[a-f0-9]{64}$').hasMatch(operationHash) ||
          confirmation is! String ||
          confirmation.isEmpty ||
          operationHash != authorization['operationHash'] ||
          preview['targetRevision'] != authorization['targetRevision'] ||
          preview['payloadHash'] != authorization['payloadHash']) {
        throw const CommercialManagementFailure('STALE_SOLO_AUTHORIZATION');
      }
      if (!await _confirmExact('Final founder authorization', confirmation)) {
        return;
      }
      _requireCurrentAddonContext(id, generation, token, journalBinding);
      final revision = preview['targetRevision'];
      final authorizationId = authorization['authorizationId']?.toString();
      if (revision is! int || authorizationId == null) {
        throw const CommercialManagementFailure('COMMERCIAL_UNAVAILABLE');
      }
      final operation = await _prepareOperation(
        operationType: 'SOLO_ADDON_AUTHORIZE_FINAL',
        addonId: id,
        targetRevision: revision,
        operationHash: operationHash,
        authorizationId: authorizationId,
      );
      _requireCurrentAddonContext(id, generation, token, journalBinding);
      _finalOperation = operation;
      String? proof;
      var submitted = false;
      Map<String, dynamic> published;
      try {
        proof = await _stepUp('SOLO_ADDON_AUTHORIZE_FINAL', operationHash);
        _requireCurrentAddonContext(id, generation, token, journalBinding);
        submitted = true;
        published = await _service!.publishAddonSolo(id,
            authorizationId: authorizationId,
            commandId: operation.commandId,
            operationHash: operationHash,
            confirmation: confirmation,
            stepUpProof: proof);
      } catch (_) {
        if (submitted) {
          final uncertain = await _journal.transition(
              operation, CommercialOperationStatus.responseUncertain);
          if (_isCurrentAddonContext(id, generation, token, journalBinding)) {
            _finalOperation = uncertain;
          }
        }
        rethrow;
      } finally {
        proof = null;
      }
      if (published['id'] != id ||
          published['state'] != 'PUBLISHED' ||
          published['contentHash'] != authorization['payloadHash']) {
        throw const CommercialManagementFailure('COMMERCIAL_UNAVAILABLE');
      }
      final confirmed = await _journal.transition(
          operation, CommercialOperationStatus.serverConfirmed);
      if (!_isCurrentAddonContext(id, generation, token, journalBinding)) {
        return;
      }
      _finalOperation = confirmed;
      await _refreshAddonStatus(id);
    });
  }

  Future<void> _refreshAddonStatus(String id) async {
    final generation = _addonGeneration, token = _serviceToken;
    final values = await Future.wait(
        [_service!.addon(id), _service!.addonPublicationStatus(id)]);
    if (!mounted ||
        id != _selectedAddonId ||
        generation != _addonGeneration ||
        token != _serviceToken) {
      return;
    }
    final status = values[1];
    setState(() {
      _addonDetail = CommercialAddonView.fromJson(values[0]);
      _addonAuthorization = status['authorization'] is Map
          ? Map<String, dynamic>.from(status['authorization'] as Map)
          : null;
      _addonAudit = status['audit'] is List
          ? List<dynamic>.from(status['audit'] as List)
          : [];
    });
    await _reconcileJournal(id, status);
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } catch (e) {
      if (mounted) {
        final code = e is CommercialManagementFailure
            ? e.code
            : e is CompanyGovernanceFailure
                ? e.code
                : '';
        if (code == 'COMPANY_UNAUTHORIZED' ||
            code == 'COMPANY_PERMISSION_REQUIRED' ||
            code == 'SOLO_FOUNDER_AUTHORITY_REQUIRED' ||
            code == 'SOLO_AUTHORIZATION_ACTOR_CHANGED') {
          if (code == 'COMPANY_UNAUTHORIZED') _governance.clear();
          setState(_clearAddonState);
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(_friendly(e))),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _editAddonDraft([Map<String, dynamic>? existing]) async {
    final policy = existing?['validityPolicy'] is Map
        ? Map<String, dynamic>.from(existing!['validityPolicy'] as Map)
        : <String, dynamic>{};
    final code = TextEditingController(
        text: existing?['code']?.toString() ?? 'ORDER_PACK_1000');
    final quantity = TextEditingController(
        text: existing?['quantity']?.toString() ?? '1000');
    final price = TextEditingController(
        text: existing?['pricePaise']?.toString() ?? '19900');
    final maximum = TextEditingController(
        text: policy['maxActivePacks']?.toString() ?? '10');
    final termsVersion = TextEditingController(
        text: existing?['termsVersion']?.toString() ?? 'DRAFT');
    final termsHash =
        TextEditingController(text: existing?['termsHash']?.toString() ?? '');
    final taxPolicy =
        TextEditingController(text: existing?['taxPolicyId']?.toString() ?? '');
    var growth =
        (existing?['eligiblePlanCodes'] as List?)?.contains('growth') ?? true;
    var pro =
        (existing?['eligiblePlanCodes'] as List?)?.contains('pro') ?? true;
    final accepted = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(existing == null
              ? 'Create independent order-pack draft'
              : 'Edit independent order-pack draft'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(
                  controller: code,
                  decoration: const InputDecoration(labelText: 'Code')),
              TextField(
                  controller: quantity,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                      labelText: 'Qualifying-order quantity')),
              TextField(
                  controller: price,
                  keyboardType: TextInputType.number,
                  decoration:
                      const InputDecoration(labelText: 'Price (paise)')),
              TextField(
                  controller: maximum,
                  keyboardType: TextInputType.number,
                  decoration:
                      const InputDecoration(labelText: 'Maximum active packs')),
              TextField(
                  controller: termsVersion,
                  decoration:
                      const InputDecoration(labelText: 'Terms version')),
              TextField(
                  controller: termsHash,
                  decoration:
                      const InputDecoration(labelText: 'Terms SHA-256 hash')),
              if (existing != null)
                TextField(
                    controller: taxPolicy,
                    decoration: const InputDecoration(
                        labelText: 'Reviewed tax-policy ID')),
              CheckboxListTile(
                  value: growth,
                  onChanged: (value) =>
                      setDialogState(() => growth = value == true),
                  title: const Text('Growth eligible')),
              CheckboxListTile(
                  value: pro,
                  onChanged: (value) =>
                      setDialogState(() => pro = value == true),
                  title: const Text('Pro eligible')),
              const Text(
                  'The server enforces INR, 30-day activation validity, independent stacking, no rollover and no automatic renewal.'),
            ]),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancel')),
            FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Save governed draft')),
          ],
        ),
      ),
    );
    if (accepted != true) return;
    final parsedQuantity = int.tryParse(quantity.text.trim());
    final parsedPrice = int.tryParse(price.text.trim());
    final parsedMaximum = int.tryParse(maximum.text.trim());
    final hash = termsHash.text.trim().toLowerCase();
    if (parsedQuantity == null ||
        parsedQuantity < 1 ||
        parsedPrice == null ||
        parsedPrice < 0 ||
        parsedMaximum == null ||
        parsedMaximum < 1 ||
        (!growth && !pro) ||
        (hash.isNotEmpty && !RegExp(r'^[a-f0-9]{64}$').hasMatch(hash))) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text(
                'Enter a valid quantity, price, active-pack limit, eligibility and terms hash.')));
      }
      return;
    }
    final body = <String, dynamic>{
      'code': code.text.trim().toUpperCase(),
      'quantity': parsedQuantity,
      'pricePaise': parsedPrice,
      'currency': 'INR',
      'eligiblePlanCodes': [if (growth) 'growth', if (pro) 'pro'],
      'validityPolicy': {
        'kind': 'INDEPENDENT_30_DAY_V1',
        'stacking': 'INDEPENDENT_PACKS_CONFIGURED_MAX',
        'maxActivePacks': parsedMaximum,
        'rollover': false,
        'automaticRenewal': false,
      },
      'termsVersion': termsVersion.text.trim(),
      'termsHash': hash.isEmpty ? null : hash,
      if (existing != null) 'expectedRevision': existing['draftRevision'],
      if (existing != null && taxPolicy.text.trim().isNotEmpty)
        'taxPolicyId': taxPolicy.text.trim(),
      if (existing != null) 'targetScope': {'kind': 'GLOBAL'},
    };
    await _run(() async {
      if (existing == null) {
        await _service!.createAddonDraft(body);
      } else {
        await _service!.editAddonDraft(existing['id'].toString(), body);
      }
      await _refresh();
    });
  }

  Future<void> _createPromotion() async {
    final code = TextEditingController(),
        start = TextEditingController(),
        end = TextEditingController();
    final percent = TextEditingController(),
        fixed = TextEditingController(),
        global = TextEditingController(),
        per = TextEditingController(text: '1');
    var audience = 'GLOBAL';
    final accepted = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
              title: const Text('Create promotion draft'),
              content: SingleChildScrollView(
                  child: Column(children: [
                TextField(
                    controller: code,
                    decoration: const InputDecoration(labelText: 'Code')),
                TextField(
                    controller: percent,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                        labelText: 'Percentage discount (optional)')),
                TextField(
                    controller: fixed,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                        labelText: 'Fixed discount paise (optional)')),
                TextField(
                    controller: start,
                    decoration:
                        const InputDecoration(labelText: 'Starts (ISO UTC)')),
                TextField(
                    controller: end,
                    decoration:
                        const InputDecoration(labelText: 'Ends (ISO UTC)')),
                TextField(
                    controller: global,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                        labelText: 'Global cap (optional)')),
                TextField(
                    controller: per,
                    keyboardType: TextInputType.number,
                    decoration:
                        const InputDecoration(labelText: 'Per-business cap')),
                StatefulBuilder(
                    builder: (context, setDialogState) => Column(children: [
                          DropdownButtonFormField<String>(
                              initialValue: audience,
                              items: const [
                                DropdownMenuItem(
                                    value: 'GLOBAL',
                                    child: Text('Global audience')),
                                DropdownMenuItem(
                                    value: 'BUSINESS_ALLOWLIST',
                                    child: Text('Selected businesses'))
                              ],
                              onChanged: (value) => setDialogState(
                                  () => audience = value ?? 'GLOBAL')),
                          if (audience == 'BUSINESS_ALLOWLIST')
                            ..._businesses.map((business) {
                              final id = int.parse(business.businessId!);
                              return CheckboxListTile(
                                  value: _selectedBusinesses.contains(id),
                                  title: Text('${business.businessName} ($id)'),
                                  onChanged: (checked) => setDialogState(() {
                                        if (checked == true) {
                                          _selectedBusinesses.add(id);
                                        } else {
                                          _selectedBusinesses.remove(id);
                                        }
                                      }));
                            })
                        ])),
              ])),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('Cancel')),
                FilledButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    child: const Text('Save draft'))
              ],
            ));
    if (accepted != true) return;
    final p = double.tryParse(percent.text),
        f = int.tryParse(fixed.text),
        s = DateTime.tryParse(start.text),
        e = DateTime.tryParse(end.text),
        cap = int.tryParse(per.text);
    if (code.text.trim().length < 3 ||
        s == null ||
        e == null ||
        !e.isAfter(s) ||
        cap == null ||
        cap < 1 ||
        (p == null && f == null) ||
        (p != null && f != null)) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content:
                Text('Enter one valid discount and a valid UTC interval.')));
      }
      return;
    }
    final selected = _selectedBusinesses.toList()..sort();
    if (audience == 'BUSINESS_ALLOWLIST' && selected.isEmpty) return;
    await _run(() async {
      await _service!.createPromotionDraft(
          code: code.text.trim().toUpperCase(),
          audience: audience,
          terms: {
            'automaticPaidConversion': false,
            'stacking': 'ONE_PLAN_ONE_BEST_DISCOUNT_ADDITIVE_QUOTA',
            'audience': audience,
            'eligibility': {
              'kind': audience,
              if (selected.isNotEmpty) 'businessIds': selected
            },
            'operations': ['INITIAL'],
            'enrollmentStartsAt': s.toUtc().toIso8601String(),
            'enrollmentEndsAt': e.toUtc().toIso8601String(),
            'globalCap': int.tryParse(global.text),
            'perBusinessCap': cap,
            'percentageOff': p,
            'fixedPaiseOff': f
          });
      await _refresh();
    });
  }

  Future<void> _createPlan() async {
    final plan = TextEditingController(), price = TextEditingController();
    final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: const Text('Create plan-version draft'),
                content: Column(mainAxisSize: MainAxisSize.min, children: [
                  TextField(
                      controller: plan,
                      decoration: const InputDecoration(
                          labelText: 'Existing Plan UUID')),
                  TextField(
                      controller: price,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                          labelText: 'Price in INR paise'))
                ]),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('Cancel')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('Create'))
                ]));
    final paise = int.tryParse(price.text);
    if (ok != true || plan.text.trim().isEmpty || paise == null || paise < 0) {
      return;
    }
    await _run(() async {
      await _service!
          .createPlanDraft(planId: plan.text.trim(), pricePaise: paise);
      await _refresh();
    });
  }

  Future<void> _editPlan(Map<String, dynamic> plan) async {
    final price =
        TextEditingController(text: plan['pricePaise']?.toString() ?? '');
    final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: const Text('Edit draft terms'),
                content: TextField(
                    controller: price,
                    keyboardType: TextInputType.number,
                    decoration:
                        const InputDecoration(labelText: 'Price in INR paise')),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('Cancel')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('Save'))
                ]));
    final paise = int.tryParse(price.text);
    if (ok != true || paise == null || paise < 0) return;
    await _run(() async {
      await _service!.editDraft('PLAN_VERSION', plan['id'].toString(), {
        'expectedRevision': plan['draftRevision'] ?? 0,
        'pricePaise': paise,
        'targetScope': {'kind': 'GLOBAL'}
      });
      await _refresh();
    });
  }

  Future<void> _editPromotion(Map<String, dynamic> promotion) async {
    final start = TextEditingController(
            text: promotion['startsAt']?.toString() ?? ''),
        end =
            TextEditingController(text: promotion['endsAt']?.toString() ?? '');
    final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: const Text('Edit promotion validity'),
                content: Column(mainAxisSize: MainAxisSize.min, children: [
                  TextField(
                      controller: start,
                      decoration:
                          const InputDecoration(labelText: 'Starts (ISO UTC)')),
                  TextField(
                      controller: end,
                      decoration:
                          const InputDecoration(labelText: 'Ends (ISO UTC)'))
                ]),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('Cancel')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('Save'))
                ]));
    final s = DateTime.tryParse(start.text), e = DateTime.tryParse(end.text);
    if (ok != true || s == null || e == null || !e.isAfter(s)) return;
    await _run(() async {
      await _service!
          .editDraft('PROMOTION_CAMPAIGN', promotion['id'].toString(), {
        'expectedRevision': promotion['revision'] ?? 0,
        'termsSnapshot': {
          'automaticPaidConversion': false,
          'stacking': 'ONE_PLAN_ONE_BEST_DISCOUNT_ADDITIVE_QUOTA',
          'audience': promotion['audience'],
          'enrollmentStartsAt': s.toUtc().toIso8601String(),
          'enrollmentEndsAt': e.toUtc().toIso8601String(),
          'globalCap': promotion['globalCap'],
          'perBusinessCap': promotion['perBusinessCap']
        }
      });
      await _refresh();
    });
  }

  Future<void> _decision(Map<String, dynamic> approval, String decision) async {
    final me = ref.read(adminAuthServiceProvider).currentAdmin?.id;
    if (me != null && me == approval['requesterEmployeeId']?.toString()) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Self-approval is unavailable.')));
      return;
    }
    await _run(() async {
      await _service!.decide(approval['id'].toString(), decision, _commandId());
      await _refresh();
    });
  }

  Future<void> _requestPromotionApproval(Map<String, dynamic> promotion) async {
    final reason = TextEditingController();
    final accepted = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
              title: const Text('Submit for independent approval'),
              content: TextField(
                  controller: reason,
                  maxLines: 3,
                  decoration:
                      const InputDecoration(labelText: 'Business reason')),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('Cancel')),
                FilledButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    child: const Text('Submit'))
              ],
            ));
    if (accepted != true || reason.text.trim().isEmpty) return;
    await _run(() async {
      await _service!.requestApproval(
          'PROMOTION_CAMPAIGN', promotion['id'].toString(),
          commandId: _commandId(), reason: reason.text.trim());
      await _refresh();
    });
  }

  Future<void> _retirePromotion(Map<String, dynamic> promotion) async {
    await _run(() async {
      await _service!.retire('PROMOTION_CAMPAIGN', promotion['id'].toString());
      await _refresh();
    });
  }

  Future<void> _previewPromotion(Map<String, dynamic> promotion) async {
    final base = TextEditingController(text: '10000');
    final benefit = (promotion['benefits'] is List &&
            (promotion['benefits'] as List).isNotEmpty)
        ? Map<String, dynamic>.from(
            (promotion['benefits'] as List).first as Map)
        : <String, dynamic>{};
    final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: Text('Preview ${promotion['code']}'),
                content: TextField(
                    controller: base,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                        labelText: 'Base amount (paise)')),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('Cancel')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('Preview'))
                ]));
    final amount = int.tryParse(base.text);
    if (ok != true || amount == null || amount < 0) return;
    await _run(() async {
      final result = await _service!.preview(amount, benefit);
      if (!mounted) return;
      await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
                  title: const Text('Server-authoritative preview'),
                  content: Text(
                      'Base: ${result['basePaise']} paise\nDiscount: ${result['discountPaise']} paise\nFinal: ${result['finalPaise']} paise\n${promotion['termsSnapshot']?['operations'] ?? [
                            'INITIAL'
                          ]}'),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('Close'))
                  ]));
    });
  }

  Future<void> _publishApproval(Map<String, dynamic> approval) async {
    await _run(() async {
      await _service!.publish(approval['targetKind'].toString(),
          approval['targetId'].toString(), approval['id'].toString());
      await _refresh();
    });
  }

  Future<void> _inspectBusiness() async {
    final id = int.tryParse(_businessId.text.trim());
    if (id == null || id < 1) {
      setState(() => _error = 'Enter an authorized positive business ID.');
      return;
    }
    final generation = ++_inspectionGeneration;
    final token = _governance.token;
    final service = _service;
    if (token == null || service == null || _serviceToken != token) {
      setState(() =>
          _error = 'The governed company session is no longer available.');
      return;
    }
    setState(() {
      _subscription = null;
      _lifecycle = null;
      _entitlements = null;
      _usage = null;
      _businessApprovals = [];
      _businessAudit = [];
    });
    await _run(() async {
      final values = await Future.wait([
        service.business(id),
        service.lifecycle(id),
        service.entitlements(id),
        service.usage(id),
        service.businessApprovals(id),
        service.audit(id)
      ]);
      if (!mounted ||
          generation != _inspectionGeneration ||
          _governance.token != token ||
          _serviceToken != token) {
        return;
      }
      setState(() {
        _subscription = values[0] as Map<String, dynamic>;
        _lifecycle = values[1] as Map<String, dynamic>;
        _entitlements = values[2] as Map<String, dynamic>;
        _usage = values[3] as Map<String, dynamic>;
        _businessApprovals = values[4] as List<Map<String, dynamic>>;
        _businessAudit = values[5] as List<Map<String, dynamic>>;
        _error = null;
      });
    });
  }

  Widget _state(dynamic state) => Chip(
      label: Text(state?.toString() ?? 'UNKNOWN'),
      backgroundColor: state == 'PUBLISHED' || state == 'OPEN'
          ? AppColors.success.withValues(alpha: .15)
          : state == 'DRAFT'
              ? AppColors.warning.withValues(alpha: .15)
              : null);

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
            title: const Text('Commercial management'),
            actions: [
              if (_governance.isActive)
                IconButton(
                    tooltip: 'End governed commercial session',
                    onPressed: _busy ? null : _logoutGovernance,
                    icon: const Icon(Icons.logout)),
              IconButton(
                  onPressed: _busy ? null : _refresh,
                  icon: const Icon(Icons.refresh))
            ],
            bottom: TabBar(controller: _tabs, tabs: const [
              Tab(text: 'Plans'),
              Tab(text: 'Order packs'),
              Tab(text: 'Promotions'),
              Tab(text: 'Approvals'),
              Tab(text: 'Subscriptions')
            ])),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : !_governance.isActive
                ? _governanceLoginView()
                : _error != null
                    ? Center(
                        child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Text(_error!,
                                key: const Key('commercial-error'))))
                    : TabBarView(controller: _tabs, children: [
                        _plansView(),
                        _addonsView(),
                        _promotionsView(),
                        _approvalsView(),
                        _subscriptionsView()
                      ]),
      );

  Widget _governanceLoginView() => Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.all(24),
            children: [
              Text('Governed commercial session',
                  style: Theme.of(context).textTheme.headlineSmall),
              const SizedBox(height: 8),
              const Text(
                  'Commercial governance uses a separate short-lived password-and-WebAuthn company session. The legacy dashboard token is never exchanged or upgraded.'),
              if (!_webAuthn.isSupported)
                Text(
                    'Unavailable on this platform/origin: ${_webAuthn.unavailableReason ?? 'WEBAUTHN_CLIENT_UNAVAILABLE'}',
                    key: const Key('webauthn-unavailable')),
              if (_error != null)
                Text(_error!, key: const Key('commercial-error')),
              TextField(
                key: const Key('company-session-email'),
                controller: _companyEmail,
                keyboardType: TextInputType.emailAddress,
                decoration:
                    const InputDecoration(labelText: 'Governed company email'),
              ),
              TextField(
                key: const Key('company-session-password'),
                controller: _companyPassword,
                obscureText: true,
                enableSuggestions: false,
                autocorrect: false,
                decoration:
                    const InputDecoration(labelText: 'Company password'),
              ),
              const SizedBox(height: 12),
              FilledButton(
                key: const Key('company-session-login'),
                onPressed:
                    _busy || !_webAuthn.isSupported ? null : _loginGovernance,
                child: const Text('Continue with founder authenticator'),
              ),
              const Text(
                  'Passwords and WebAuthn assertions are never written to the commercial operation journal.'),
            ],
          ),
        ),
      );

  Widget _plansView() => ListView(padding: const EdgeInsets.all(16), children: [
        FilledButton.icon(
            onPressed: _busy ? null : _createPlan,
            icon: const Icon(Icons.add),
            label: const Text('New plan-version draft')),
        const Text(
            'Published terms are server authoritative. Draft edits require a fresh independent approval.'),
        if (_addons.isNotEmpty) ...[
          const SizedBox(height: 16),
          const Text('Independent add-on definitions',
              style: TextStyle(fontWeight: FontWeight.w600)),
          ..._addons.map((a) => Card(
              child: ListTile(
                  title: Text('${a['code']} • v${a['version']}'),
                  subtitle: Text(
                      '${a['quantity']} orders • ${a['pricePaise']} paise • ${a['validityPolicy'] ?? 'policy pending'}'),
                  trailing: _state(a['state'])))),
        ],
        ..._plans.map((p) => Card(
            child: ListTile(
                title: Text('Plan ${p['planId']} • v${p['version']}'),
                subtitle: Text(
                    '${p['pricePaise']} paise ${p['currency']} • ${p['contentHash'] ?? 'Draft terms'}'),
                trailing: Wrap(children: [
                  _state(p['state']),
                  if (p['state'] == 'DRAFT')
                    IconButton(
                        onPressed: _busy ? null : () => _editPlan(p),
                        icon: const Icon(Icons.edit))
                ])))),
      ]);

  Widget _addonsView() =>
      ListView(padding: const EdgeInsets.all(16), children: [
        FilledButton.icon(
            onPressed: _busy ? null : () => _editAddonDraft(),
            icon: const Icon(Icons.add),
            label: const Text('New order-pack draft')),
        const Text('Independent order-pack definitions',
            style: TextStyle(fontWeight: FontWeight.w600)),
        const Text(
            'All prices, eligibility, validity, limits, terms and tax bindings below are server authoritative.'),
        if (_addons.isEmpty)
          const Padding(
              padding: EdgeInsets.only(top: 16),
              child: Text('No add-on definitions are visible.')),
        ..._addons.map((addon) => Card(
                child: ListTile(
              key: Key('addon-${addon['id']}'),
              title: Text('${addon['code']} · v${addon['version']}'),
              subtitle: Text(
                  '${addon['quantity']} orders · ${addon['pricePaise']} ${addon['currency'] ?? 'INR'} · revision ${addon['draftRevision'] ?? 'Unavailable'}'),
              trailing: Wrap(children: [
                _state(addon['state']),
                if (addon['state'] == 'DRAFT')
                  IconButton(
                      tooltip: 'Edit governed draft',
                      onPressed: _busy ? null : () => _editAddonDraft(addon),
                      icon: const Icon(Icons.edit)),
              ]),
              onTap: _busy ? null : () => _loadAddon(addon),
            ))),
        if (_addonDetail != null) ...[
          AddonCommercialDetailCard(
              view: _addonDetail!,
              authorization: _addonAuthorization,
              audit: _addonAudit),
          Wrap(spacing: 12, runSpacing: 8, children: [
            OutlinedButton(
                onPressed: _busy || _selectedAddonId == null
                    ? null
                    : () => _refreshAddonStatus(_selectedAddonId!),
                child: const Text('Refresh authoritative status')),
            FilledButton(
                onPressed: _busy ||
                        !_webAuthn.isSupported ||
                        !_addonDetail!.ready ||
                        _addonAuthorization != null
                    ? null
                    : _authorizeAddon,
                child: const Text('Begin first WebAuthn authorization')),
            FilledButton(
                onPressed: _busy ||
                        !_webAuthn.isSupported ||
                        _addonAuthorization?['status'] !=
                            'READY_FOR_FINAL_AUTHORIZATION'
                    ? null
                    : _publishAddon,
                child: const Text('Perform fresh final WebAuthn and publish')),
          ]),
          if (!_webAuthn.isSupported)
            Text(
                'Publication is disabled: ${_webAuthn.unavailableReason ?? 'WEBAUTHN_CLIENT_UNAVAILABLE'}.'),
          if (_firstOperation?.status ==
              CommercialOperationStatus.responseUncertain)
            const Text(
                'First authorization response is uncertain. Refresh authoritative status before acquiring a fresh assertion.'),
          if (_finalOperation?.status ==
              CommercialOperationStatus.responseUncertain)
            const Text(
                'Publication response is uncertain. Refresh authoritative status before acquiring a fresh assertion.'),
          const Text(
              'The server controls readiness, cooling, expiry, actor/session binding and publication. A local timer never enables publication.'),
        ]
      ]);

  Widget _promotionsView() =>
      ListView(padding: const EdgeInsets.all(16), children: [
        FilledButton.icon(
            onPressed: _busy ? null : _createPromotion,
            icon: const Icon(Icons.add),
            label: const Text('New promotion draft')),
        ..._promotions.map((p) => Card(
            child: ListTile(
                title: Text('${p['code']} • v${p['version']}'),
                subtitle: Text(
                    '${p['audience']} • ${p['startsAt']} → ${p['endsAt']}\nGlobal ${p['globalCap'] ?? '∞'} • business ${p['perBusinessCap']}'),
                isThreeLine: true,
                trailing: Wrap(spacing: 4, children: [
                  _state(p['state']),
                  IconButton(
                      tooltip: 'Server preview',
                      onPressed: _busy ? null : () => _previewPromotion(p),
                      icon: const Icon(Icons.calculate)),
                  if (p['state'] == 'DRAFT') ...[
                    IconButton(
                        tooltip: 'Edit draft',
                        onPressed: _busy ? null : () => _editPromotion(p),
                        icon: const Icon(Icons.edit)),
                    IconButton(
                        tooltip: 'Request independent approval',
                        onPressed:
                            _busy ? null : () => _requestPromotionApproval(p),
                        icon: const Icon(Icons.send))
                  ],
                  if (p['state'] == 'OPEN')
                    IconButton(
                        tooltip: 'Revoke promotion',
                        onPressed: _busy ? null : () => _retirePromotion(p),
                        icon: const Icon(Icons.block))
                ])))),
      ]);

  Widget _approvalsView() =>
      ListView(padding: const EdgeInsets.all(16), children: [
        if (_approvals.isEmpty) const Text('No pending independent approvals.'),
        ..._approvals.map((a) => Card(
            child: ListTile(
                title: Text('${a['targetKind']} • ${a['targetId']}'),
                subtitle: Text(
                    '${a['state']} • requested by ${a['requesterEmployeeId']} • expires ${a['expiresAt']}'),
                isThreeLine: true,
                trailing: Wrap(spacing: 4, children: [
                  if (a['state'] == 'PENDING') ...[
                    OutlinedButton(
                        onPressed:
                            _busy ? null : () => _decision(a, 'REJECTED'),
                        child: const Text('Reject')),
                    FilledButton(
                        onPressed:
                            _busy ? null : () => _decision(a, 'APPROVED'),
                        child: const Text('Approve'))
                  ],
                  if (a['state'] == 'APPROVED')
                    FilledButton(
                        onPressed: _busy ? null : () => _publishApproval(a),
                        child: const Text('Publish'))
                ])))),
      ]);

  Widget _subscriptionsView() =>
      ListView(padding: const EdgeInsets.all(16), children: [
        const Text(
            'Server-authoritative lifecycle, allocation and provenance inspection. This view cannot publish, charge, reconcile or alter a subscription.'),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(
              child: TextField(
                  key: const Key('subscription-business-id'),
                  controller: _businessId,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                      labelText: 'Authorized business ID'))),
          const SizedBox(width: 12),
          FilledButton(
              onPressed: _busy ? null : _inspectBusiness,
              child: const Text('Inspect')),
        ]),
        if (_subscription == null)
          const Padding(
              padding: EdgeInsets.only(top: 24),
              child: Text(
                  'Enter a business ID to load lifecycle, quota, approval and audit evidence.'))
        else ...[
          _evidenceCard('Lifecycle', _subscription!),
          _lifecycleCard(_lifecycle!),
          _evidenceCard(
              'Entitlements and independent allocations', _entitlements!),
          SubscriptionQuotaInspectionCard(value: _usage!),
          _historyCard('Approval provenance', _businessApprovals),
          _historyCard('Auditable action history', _businessAudit),
          const Padding(
              padding: EdgeInsets.only(top: 12),
              child: Text(
                  'Financial receipts, provider outcomes, refund/dispute review and reconciliation remain in Subscription financial support, which uses its separate governed company session.')),
        ],
      ]);

  Widget _evidenceCard(String title, Map<String, dynamic> value) => Card(
      child: Padding(
          padding: const EdgeInsets.all(16),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            SelectableText(
                value.entries.map((e) => '${e.key}: ${e.value}').join('\n'))
          ])));
  Widget _lifecycleCard(Map<String, dynamic> value) =>
      SubscriptionLifecycleInspectionCard(value: value);

  Widget _historyCard(String title, List<Map<String, dynamic>> rows) => Card(
      child: Padding(
          padding: const EdgeInsets.all(16),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
            if (rows.isEmpty)
              const Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: Text('No visible records.'))
            else
              ...rows.map((row) => Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: SelectableText(row.entries
                      .map((e) => '${e.key}: ${e.value}')
                      .join(' • '))))
          ])));
}
