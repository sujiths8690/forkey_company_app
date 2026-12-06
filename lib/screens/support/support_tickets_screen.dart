import 'financial_support_screen.dart';
import 'package:flutter/material.dart';
import '../../core/auth/financial_support_service.dart';

class SupportTicketsScreen extends StatefulWidget {
  final FinancialSupportService service;
  const SupportTicketsScreen({super.key, required this.service});
  @override
  State<SupportTicketsScreen> createState() => _SupportTicketsScreenState();
}

class _SupportTicketsScreenState extends State<SupportTicketsScreen> {
  final _business = TextEditingController(),
      _employee = TextEditingController(),
      _message = TextEditingController();
  int? _selected;
  bool _busy = false;
  String? _status, _cursor, _error;
  List<dynamic> _items = [], _events = [];
  Map<String, dynamic>? _view, _financial;
  Map<String, dynamic>? _pending;
  String? _pendingId;
  String _nextStatus = 'IN_PROGRESS';
  @override
  void dispose() {
    _business.dispose();
    _employee.dispose();
    _message.dispose();
    super.dispose();
  }

  void _clear() {
    _items = [];
    _events = [];
    _view = null;
    _financial = null;
    _cursor = null;
    _pending = null;
    _pendingId = null;
    _nextStatus = 'IN_PROGRESS';
    _message.clear();
    _employee.clear();
  }

  Future<void> _run(Future<void> Function() fn) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await fn();
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e is FinancialSupportFailure &&
                  ['COMPANY_PERMISSION_REQUIRED', 'SUPPORT_ASSIGNMENT_REQUIRED']
                      .contains(e.code)
              ? 'Current scoped ticket permission and eligible assignment are required. Ticket access does not grant financial authority.'
              : 'Support operation unavailable or uncertain. Preserve and retry the original command; refresh stale revisions.';
          if (!widget.service.signedIn ||
              e is FinancialSupportFailure &&
                  e.code == 'COMPANY_PERMISSION_REQUIRED') {
            _clear();
            _selected = null;
            _business.clear();
          }
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _load({bool more = false}) => _run(() async {
        final id = more ? _selected : int.tryParse(_business.text);
        if (id == null || id < 1) {
          throw const FinancialSupportFailure('INVALID_BUSINESS');
        }
        if (_selected != null && _selected != id) {
          _clear();
        }
        _selected = id;
        final p = await widget.service
            .tickets(id, status: _status, cursor: more ? _cursor : null);
        if (mounted) {
          setState(() {
            _items = [if (more) ..._items, ...p['items']];
            _cursor = p['nextCursor'];
            _view = null;
            _financial = null;
          });
        }
      });
  Future<void> _open(String id, {bool more = false}) => _run(() async {
        if (!more && _view?['ticket']?['id'] != id) {
          _pending = null;
          _pendingId = null;
          _message.clear();
        }
        final r = await widget.service.ticket(_selected!, id,
            after: more ? (_view?['nextAfter'] as int?) : null);
        if (mounted) {
          setState(() {
            _view = r;
            _events = [if (more) ..._events, ...r['events']];
            _financial = null;
            final status = r['ticket']['status'];
            _nextStatus = status == 'REFUND_REQUESTED'
                ? 'REFUND_UNDER_REVIEW'
                : status == 'REFUND_UNDER_REVIEW'
                    ? 'REFUND_APPROVED'
                    : status == 'REFUND_APPROVED'
                        ? 'REFUND_REJECTED'
                        : 'IN_PROGRESS';
          });
        }
      });
  String _money(dynamic paise, dynamic currency) {
    final n = int.tryParse('$paise');
    if (n == null || n < 0) return 'Unavailable';
    return '${currency ?? 'INR'} ${(n ~/ 100)}.${(n % 100).toString().padLeft(2, '0')}';
  }

  Future<bool> _confirmFinancialAction(String action,
      {Map<String, dynamic>? operation}) async {
    if (_financial == null) {
      if (mounted) {
        setState(() => _error =
            'Load the authoritative financial context before approving or submitting a refund.');
      }
      return false;
    }
    const amountText = '';
    if (action == 'APPROVE') {
      if (_financial!['refundEligibility'] !=
          'ELIGIBLE_UNACTIVATED_FULL_REFUND') {
        if (mounted) {
          setState(() => _error = _financial!['refundEligibility'] ==
                  'INELIGIBLE_ALREADY_ACTIVATED'
              ? 'This subscription has already been activated and is not eligible for a refund.'
              : 'Full refund eligibility is unavailable or requires exceptional reconciliation.');
        }
        return false;
      }
      final availableValue = _financial!['refundableBalancePaise'];
      final available = int.tryParse('$availableValue');
      if (available == null || available < 0) {
        setState(() => _error =
            'Authoritative refundable balance is unavailable; refund approval is disabled.');
        return false;
      }
      if (amountText.isNotEmpty && !RegExp(r'^\d+$').hasMatch(amountText)) {
        setState(
            () => _error = 'Refund amount must be a whole number of paise.');
        return false;
      }
      final requested =
          amountText.isEmpty ? available : int.tryParse(amountText);
      if (requested == null || requested <= 0 || requested > available) {
        setState(() => _error =
            'Refund amount must be positive and no greater than the authoritative refundable balance.');
        return false;
      }
    }
    final ticket = _view!['ticket'];
    final isApproval = action == 'APPROVE';
    if (!isApproval && (operation == null || operation['amountPaise'] == null)) {
      if (mounted) {
        setState(() => _error =
            'The approved refund operation is unavailable; consequential action is disabled.');
      }
      return false;
    }
    final amount = isApproval
        ? (amountText.isEmpty ? _financial!['refundableBalancePaise'] : amountText)
        : operation!['amountPaise'];
    final consequence = action == 'APPROVE'
        ? 'This records operator approval only; provider submission remains a separate step.'
        : action == 'RECOVER'
            ? 'This checks the existing provider operation and records its outcome; it does not create a replacement refund.'
            : 'This sends the approved refund operation to the provider and may enter an unknown outcome requiring recovery.';
    return await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: Text(action == 'APPROVE'
                ? 'Confirm refund approval'
                : action == 'RECOVER'
                    ? 'Confirm provider outcome recovery'
                    : 'Confirm provider refund submission'),
            content: Text(
                'Business: ${ticket['businessId'] ?? _selected}\nPurchase reference: ${operation?['operationId'] ?? _financial!['transactionId'] ?? ticket['intentId']}\nCaptured amount: ${_money(_financial!['capturedAmountPaise'] ?? _financial!['amountPaise'], _financial!['currency'])}\nRefundable balance: ${_money(_financial!['refundableBalancePaise'], _financial!['currency'])}\nExact operation amount: ${_money(amount, operation?['currency'] ?? _financial!['currency'])}\nReason: ${_message.text.trim()}\n\n$consequence'),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text('Cancel')),
              FilledButton(
                  onPressed: () => Navigator.pop(context, true),
                  child: Text(action == 'APPROVE'
                      ? 'Confirm approval'
                      : action == 'RECOVER'
                          ? 'Recover outcome'
                          : 'Submit refund')),
            ],
          ),
        ) ??
        false;
  }

  Future<void> _action(String action) async {
    final originalSession = widget.service.sessionGeneration;
    final originalBusiness = _selected;
    final originalTicket = _view?['ticket']?['id'];
    if (action == 'STATUS' &&
        _view?['ticket']?['category'] == 'REFUND_REQUEST' &&
        _nextStatus == 'REFUND_APPROVED') {
      if (!await _confirmFinancialAction('APPROVE')) return;
    }
    if (!mounted ||
        widget.service.sessionGeneration != originalSession ||
        originalBusiness != _selected ||
        originalTicket != _view?['ticket']?['id'] ||
        !widget.service.signedIn) {
      return;
    }
    await _run(() async {
      final ticket = _view!['ticket'];
      if (_pendingId != null && _pendingId != ticket['id']) {
        throw const FinancialSupportFailure('PENDING_ORIGINAL_COMMAND');
      }
      _pending ??= {
        'commandId': widget.service.commandId(),
        'action': action,
        'expectedRevision': ticket['revision'],
        if (action == 'ASSIGNED') 'employeeId': int.tryParse(_employee.text),
        if (action == 'STATUS') 'status': _nextStatus,
        if (action == 'STATUS' &&
            _view!['ticket']['category'] == 'REFUND_REQUEST')
          'reason': _message.text.trim(),
        if (action == 'STATUS' && _nextStatus == 'REFUND_APPROVED')
          'refundAmountPaise':
              _financial!['refundableBalancePaise'].toString(),
        if (action == 'REPLY' || action == 'NOTE') 'text': _message.text
      };
      _pendingId = ticket['id'];
      await widget.service.ticketAction(_selected!, _pendingId!, _pending!);
      _pending = null;
      _pendingId = null;
      final v = await widget.service.ticket(_selected!, ticket['id']);
      if (mounted) {
        setState(() {
          _view = v;
          _events = v['events'];
          _message.clear();
          _financial = null;
        });
      }
    });
  }

  Future<void> _refundOperation(String operation) async {
    final boundOperation = _view?['refundOperation'];
    final originalBusiness = _selected;
    final originalSession = widget.service.sessionGeneration;
    final originalTicket = _view?['ticket']?['id'];
    if (!await _confirmFinancialAction(
        operation == 'REFUND_RECOVER' ? 'RECOVER' : 'SUBMIT',
        operation: boundOperation is Map
            ? Map<String, dynamic>.from(boundOperation)
            : null)) {
      return;
    }
    if (!mounted ||
        widget.service.sessionGeneration != originalSession ||
        originalBusiness != _selected ||
        originalTicket != _view?['ticket']?['id'] ||
        !widget.service.signedIn) {
      return;
    }
    await _run(() async {
      final id = _view!['ticket']['id'] as String;
      await widget.service.refundOperation(_selected!, id, operation);
      final v = await widget.service.ticket(_selected!, id);
      if (mounted) {
        setState(() {
          _view = v;
          _events = v['events'];
        });
      }
    });
  }

  Future<void> _investigate({bool reconcile = false}) async {
    final business = _selected;
    final ticketId = _view!['ticket']['id'] as String;
    await Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => FinancialSupportScreen(
            service: widget.service,
            ticketBusinessId: business,
            ticketId: ticketId)));
    if (mounted && !widget.service.signedIn) {
      setState(() {
        _clear();
        _selected = null;
        _business.clear();
      });
    } else if (mounted && business == _selected && ticketId == _view?['ticket']?['id']) {
      try {
        final detail = await widget.service.ticketFinancial(business!, ticketId);
        if (mounted && business == _selected && ticketId == _view?['ticket']?['id']) {
          setState(() => _financial = detail);
        }
      } catch (_) {
        if (mounted) setState(() => _financial = null);
      }
    }
  }

  List<String> _refundStatusOptions(String current) => [
        current,
        if (current == 'REFUND_REQUESTED') ...[
          'REFUND_UNDER_REVIEW',
          'REFUND_REJECTED'
        ],
        if (current == 'REFUND_UNDER_REVIEW') ...[
          'REFUND_APPROVED',
          'REFUND_REJECTED',
          'REFUND_CONFLICTING'
        ],
        if (current == 'REFUND_APPROVED') 'REFUND_REJECTED',
        if (current == 'REFUND_PROVIDER_PENDING') ...[
          'REFUND_PROCESSING',
          'REFUND_FAILED',
          'REFUND_CONFLICTING'
        ],
        if (current == 'REFUND_PROCESSING') ...[
          'REFUND_CONFIRMED',
          'REFUND_FAILED',
          'REFUND_CONFLICTING'
        ],
      ];

  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(title: const Text('Subscription support inbox')),
      body: Center(
          child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1100),
              child: ListView(padding: const EdgeInsets.all(24), children: [
                const Text(
                    'Exact business authority is required. Internal notes are never customer replies. Resolving a ticket never marks a payment captured or activates a subscription.'),
                if (_busy) const LinearProgressIndicator(),
                if (_error != null)
                  Text(_error!, key: const Key('support-inbox-error')),
                Wrap(spacing: 12, runSpacing: 12, children: [
                  SizedBox(
                      width: 220,
                      child: TextField(
                          controller: _business,
                          decoration: const InputDecoration(
                              labelText: 'Authorized business ID'))),
                  FilledButton(
                      onPressed: _busy ? null : () => _load(),
                      child: const Text('Open business inbox'))
                ]),
                DropdownButtonFormField<String>(
                    initialValue: _status,
                    items: [
                      const DropdownMenuItem<String>(
                          value: null, child: Text('All statuses')),
                      ...const [
                        'OPEN',
                        'IN_PROGRESS',
                        'WAITING_FOR_CUSTOMER',
                        'RESOLVED',
                        'CLOSED',
                        'REFUND_REQUESTED',
                        'REFUND_UNDER_REVIEW',
                        'REFUND_APPROVED',
                        'REFUND_REJECTED',
                        'REFUND_PROVIDER_PENDING',
                        'REFUND_PROCESSING',
                        'REFUND_CONFIRMED',
                        'REFUND_FAILED',
                        'REFUND_CONFLICTING'
                      ].map((s) => DropdownMenuItem(value: s, child: Text(s)))
                    ],
                    onChanged:
                        _busy ? null : (v) => setState(() => _status = v)),
                Text('Selected business: ${_selected ?? 'none'}'),
                if (_view == null) ...[
                  if (!_busy &&
                      _selected != null &&
                      _items.isEmpty &&
                      _error == null)
                    const Text('No authorized tickets match this filter.'),
                  ..._items.map((t) => Card(
                      child: ListTile(
                          title: Text('${t['reference']} · ${t['subject']}'),
                          subtitle: Text(t['status']),
                          onTap: _busy ? null : () => _open(t['id'])))),
                  if (_cursor != null)
                    TextButton(
                        onPressed: _busy ? null : () => _load(more: true),
                        child: const Text('Load more tickets'))
                ] else ...[
                  Text(
                      '${_view!['ticket']['reference']} · ${_view!['ticket']['status']}',
                      style: Theme.of(context).textTheme.titleLarge),
                  Text(_view!['ticket']['subject']),
                  Text(_view!['ticket']['description']),
                  Text(
                      'Assigned employee: ${_view!['ticket']['assignedEmployeeId'] ?? 'unassigned'}'),
                  ..._events.map((e) => Card(
                      child: ListTile(
                          title: Text(
                              '${e['visible'] ? 'Customer-visible' : 'INTERNAL'} · ${e['kind']}'),
                          subtitle: Text(
                              '${e['text'] ?? e['detail']} · ${e['createdAt']}')))),
                  if (_view!['nextAfter'] != null)
                    TextButton(
                        onPressed: _busy
                            ? null
                            : () => _open(_view!['ticket']['id'], more: true),
                        child: const Text('Load next activity page')),
                  TextField(
                      controller: _employee,
                      decoration: const InputDecoration(
                          labelText: 'Eligible company employee ID')),
                  TextButton(
                      onPressed: _busy ? null : () => _action('ASSIGNED'),
                      child: const Text('Assign verified eligible employee')),
                  TextField(
                      controller: _message,
                      maxLength: 4000,
                      maxLines: 3,
                      decoration: const InputDecoration(
                          labelText:
                              'Reply, internal note, or mandatory refund reason (no credentials)')),
                  Wrap(spacing: 12, children: [
                    FilledButton(
                        onPressed: _busy ? null : () => _action('REPLY'),
                        child: const Text('Send customer-visible reply')),
                    OutlinedButton(
                        onPressed: _busy ? null : () => _action('NOTE'),
                        child: const Text('Append internal note'))
                  ]),
                  DropdownButtonFormField<String>(
                      initialValue: _view!['ticket']['category'] ==
                              'REFUND_REQUEST'
                          ? _refundStatusOptions(
                                  _view!['ticket']['status'] as String)
                              .contains(_nextStatus)
                              ? _nextStatus
                              : _view!['ticket']['status'] as String
                          : _nextStatus,
                      items: (_view!['ticket']['category'] == 'REFUND_REQUEST'
                              ? _refundStatusOptions(
                                  _view!['ticket']['status'] as String)
                              : <String>[
                                  'IN_PROGRESS',
                                  'WAITING_FOR_CUSTOMER',
                                  'RESOLVED',
                                  'CLOSED',
                                ])
                          .map((s) => DropdownMenuItem(
                              value: s,
                              enabled: s != _view!['ticket']['status'],
                              child: Text(s)))
                          .toList(),
                      onChanged: _busy
                          ? null
                          : (v) => setState(() => _nextStatus = v!)),
                  if (_view!['ticket']['category'] == 'REFUND_REQUEST' &&
                      _nextStatus == 'REFUND_APPROVED')
                    Text(
                        'Authoritative full refund amount: ${_money(_financial?['capturedAmountPaise'], _financial?['currency'])}'),
                  TextButton(
                      onPressed: _busy ? null : () => _action('STATUS'),
                      child: const Text('Apply controlled status transition')),
                  if (_view!['ticket']['category'] == 'REFUND_REQUEST') ...[
                    const Text(
                        'Approval and provider submission are separate. Unknown outcomes require recovery, not blind resubmission.'),
                    Wrap(spacing: 12, children: [
                      OutlinedButton(
                          onPressed: _busy ||
                                  _view!['ticket']['status'] !=
                                      'REFUND_APPROVED'
                              ? null
                              : () => _refundOperation('REFUND_SUBMIT'),
                          child: const Text('Submit approved refund')),
                      OutlinedButton(
                          onPressed: _busy ||
                                  ![
                                    'REFUND_PROCESSING',
                                    'REFUND_PROVIDER_PENDING',
                                    'REFUND_FAILED'
                                  ].contains(_view!['ticket']['status'])
                              ? null
                              : () => _refundOperation('REFUND_RECOVER'),
                          child: const Text('Recover provider outcome')),
                    ]),
                  ],
                  if (_pending != null)
                    TextButton(
                        onPressed:
                            _busy ? null : () => _action(_pending!['action']),
                        child: const Text(
                            'Retry original uncertain ticket command')),
                  if (_view!['ticket']['intentId'] != null)
                    OutlinedButton(
                        onPressed: _busy ? null : () => _investigate(),
                        child: const Text(
                            'Investigate original payment through Q13')),
                  if (_financial != null) ...[
                    Text('Q13 capture: ${_financial!['paymentStatus']}'),
                    Text('Q13 activation: ${_financial!['activationStatus']}'),
                    Text('Q13 state: ${_financial!['state']}'),
                    SelectableText(
                        'Financial audit: ${_financial!['attemptId']}'),
                    if (_financial!['canReconcile'] == true)
                      TextButton(
                          onPressed: _busy
                              ? null
                              : () async {
                                  final ok = await showDialog<bool>(
                                      context: context,
                                      builder: (c) => AlertDialog(
                                              title: const Text(
                                                  'Check original payment only?'),
                                              content: const Text(
                                                  'Q13 independently checks financial permission and preserves uncertain outcomes. No replacement order or manual grant is available.'),
                                              actions: [
                                                TextButton(
                                                    onPressed: () =>
                                                        Navigator.pop(c, false),
                                                    child:
                                                        const Text('Cancel')),
                                                FilledButton(
                                                    onPressed: () =>
                                                        Navigator.pop(c, true),
                                                    child: const Text(
                                                        'Confirm original reconciliation'))
                                              ]));
                                  if (ok == true && mounted) {
                                    await _investigate(reconcile: true);
                                  }
                                },
                          child: const Text(
                              'Reconcile original payment through Q13'))
                  ]
                ]
              ]))));
}
