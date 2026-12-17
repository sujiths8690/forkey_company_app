class CommercialAddonView {
  const CommercialAddonView(
      {required this.target,
      required this.ready,
      this.readinessCode,
      this.preview});
  final Map<String, dynamic> target;
  final bool ready;
  final String? readinessCode;
  final Map<String, dynamic>? preview;

  factory CommercialAddonView.fromJson(Map<String, dynamic> json) {
    final readiness = json['publicationReadiness'] is Map
        ? Map<String, dynamic>.from(json['publicationReadiness'] as Map)
        : <String, dynamic>{};
    return CommercialAddonView(
      target: Map<String, dynamic>.from(json['target'] as Map? ?? const {}),
      ready: readiness['ready'] == true,
      readinessCode: readiness['code']?.toString(),
      preview: readiness['preview'] is Map
          ? Map<String, dynamic>.from(readiness['preview'] as Map)
          : null,
    );
  }
}

class QuotaAllocationView {
  const QuotaAllocationView(
      {required this.id,
      required this.sourceType,
      required this.capacity,
      required this.recordedConsumed,
      required this.remaining,
      required this.startsAt,
      required this.endsAt,
      required this.spendable,
      required this.availability});
  final String id, sourceType, capacity, availability;
  final String? recordedConsumed, remaining, startsAt, endsAt;
  final bool spendable;

  static const supportedAvailability = {
    'SPENDABLE',
    'SUSPENDED_PLAN_INELIGIBLE',
    'SUBSCRIPTION_INACTIVE',
    'EXPIRED',
    'EXHAUSTED',
    'REVOKED',
    'NOT_YET_ACTIVE',
    'EVIDENCE_UNAVAILABLE',
  };

  factory QuotaAllocationView.fromJson(Map<String, dynamic> json) {
    final reportedAvailability = json['availability']?.toString();
    final availability = supportedAvailability.contains(reportedAvailability)
        ? reportedAvailability!
        : 'EVIDENCE_UNAVAILABLE';
    return QuotaAllocationView(
      id: json['id']?.toString() ?? 'UNKNOWN',
      sourceType: json['sourceType']?.toString() ?? 'UNKNOWN',
      capacity: json['capacity']?.toString() ?? 'UNKNOWN',
      recordedConsumed: json['recordedConsumed']?.toString(),
      remaining: json['remaining']?.toString(),
      startsAt: json['startsAt']?.toString(),
      endsAt: json['endsAt']?.toString(),
      spendable: availability == 'SPENDABLE' && json['spendable'] == true,
      availability: availability,
    );
  }
}

abstract class WebAuthnAssertionProvider {
  bool get isSupported;
  String? get unavailableReason;
  Future<Map<String, dynamic>> getAssertion(
      Map<String, dynamic> publicKeyOptions);
}
