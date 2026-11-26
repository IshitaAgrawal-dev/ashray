/// Plain parsers for the admin dashboard Cloud Functions' JSON responses.
/// These are not Firestore document models. Admin screens read their data
/// through callables rather than live listeners, so each parser just reads a
/// Map<String, dynamic> once per call.
library;

class UnmetRequestSummary {
  final String requestId;
  final String requesterName;
  final String supportType;
  final String coverageZone;
  final DateTime datetime;

  /// Volunteer spots still unfilled when the date passed (1 for an individual
  /// request).
  final int slotsRemaining;

  const UnmetRequestSummary({
    required this.requestId,
    required this.requesterName,
    required this.supportType,
    required this.coverageZone,
    required this.datetime,
    this.slotsRemaining = 1,
  });

  factory UnmetRequestSummary.fromJson(Map<String, dynamic> json) => UnmetRequestSummary(
        requestId: json["requestId"] as String,
        requesterName: json["requesterName"] as String,
        supportType: json["supportType"] as String,
        coverageZone: json["coverageZone"] as String,
        datetime: DateTime.parse(json["datetime"] as String),
        slotsRemaining: (json["slotsRemaining"] as num?)?.toInt() ?? 1,
      );
}

class DashboardSummary {
  final int totalRequests;
  final int fulfilledCount;

  /// Requests still on the Sarthi board, waiting to be filled.
  final int openCount;

  /// Requests whose date passed while still unfilled.
  final int unmetCount;

  /// Volunteer spots across the counted requests, and how many are filled.
  final int slotsNeeded;
  final int slotsFilled;

  /// Null when totalRequests is 0, since no requests yet is not 0% fulfilled.
  final double? fulfillmentRate;
  final List<UnmetRequestSummary> unmetRequests;

  const DashboardSummary({
    required this.totalRequests,
    required this.fulfilledCount,
    required this.openCount,
    required this.unmetCount,
    required this.slotsNeeded,
    required this.slotsFilled,
    required this.fulfillmentRate,
    required this.unmetRequests,
  });

  factory DashboardSummary.fromJson(Map<String, dynamic> json) => DashboardSummary(
        totalRequests: json["totalRequests"] as int,
        fulfilledCount: json["fulfilledCount"] as int,
        openCount: (json["openCount"] as num?)?.toInt() ?? 0,
        unmetCount: json["unmetCount"] as int,
        slotsNeeded: (json["slotsNeeded"] as num?)?.toInt() ?? 0,
        slotsFilled: (json["slotsFilled"] as num?)?.toInt() ?? 0,
        fulfillmentRate: (json["fulfillmentRate"] as num?)?.toDouble(),
        unmetRequests: (json["unmetRequests"] as List)
            .map((e) => UnmetRequestSummary.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
      );
}

class RosterEntry {
  final String providerId;
  final String displayName;
  final String bio;
  final List<String> supportTypes;

  /// Tiers the Sarthi offers (wire values, derived from supportTypes).
  final List<String> skillTiers;

  /// Tiers an admin has already verified.
  final List<String> verifiedSkillTiers;

  /// Offered tiers nobody has verified yet.
  final List<String> pendingTiers;
  final List<String> coverageZones;
  final double reliabilityScore;
  final String verificationTier;

  const RosterEntry({
    required this.providerId,
    required this.displayName,
    required this.bio,
    required this.supportTypes,
    required this.skillTiers,
    required this.verifiedSkillTiers,
    required this.pendingTiers,
    required this.coverageZones,
    required this.reliabilityScore,
    required this.verificationTier,
  });

  /// Needs an admin's attention: never verified at all, or offering a tier
  /// nobody has verified yet.
  bool get isPending =>
      verificationTier == "unverified" || pendingTiers.isNotEmpty;

  factory RosterEntry.fromJson(Map<String, dynamic> json) => RosterEntry(
        providerId: json["providerId"] as String,
        displayName: json["displayName"] as String,
        bio: json["bio"] as String? ?? "",
        supportTypes: List<String>.from(json["supportTypes"] as List? ?? const []),
        skillTiers: List<String>.from(json["skillTiers"] as List? ?? const []),
        verifiedSkillTiers:
            List<String>.from(json["verifiedSkillTiers"] as List? ?? const []),
        pendingTiers: List<String>.from(json["pendingTiers"] as List? ?? const []),
        coverageZones: List<String>.from(json["coverageZones"] as List? ?? const []),
        reliabilityScore: (json["reliabilityScore"] as num?)?.toDouble() ?? 0,
        verificationTier: json["verificationTier"] as String? ?? "unverified",
      );
}

class EscalationSummary {
  final String escalationId;
  final String requestId;
  final String requesterName;
  final String previousProviderName;
  final String cancelledByRole;
  final String reason;
  final DateTime createdAt;

  const EscalationSummary({
    required this.escalationId,
    required this.requestId,
    required this.requesterName,
    required this.previousProviderName,
    required this.cancelledByRole,
    required this.reason,
    required this.createdAt,
  });

  factory EscalationSummary.fromJson(Map<String, dynamic> json) => EscalationSummary(
        escalationId: json["escalationId"] as String,
        requestId: json["requestId"] as String,
        requesterName: json["requesterName"] as String,
        previousProviderName: json["previousProviderName"] as String,
        cancelledByRole: json["cancelledByRole"] as String,
        reason: json["reason"] as String,
        createdAt: DateTime.parse(json["createdAt"] as String),
      );
}

class ReportedThreadSummary {
  final String requestId;
  final String requesterName;
  final String providerName;
  final String reportedByName;
  final String? reportReason;
  final DateTime? reportedAt;

  const ReportedThreadSummary({
    required this.requestId,
    required this.requesterName,
    required this.providerName,
    required this.reportedByName,
    required this.reportReason,
    required this.reportedAt,
  });

  factory ReportedThreadSummary.fromJson(Map<String, dynamic> json) => ReportedThreadSummary(
        requestId: json["requestId"] as String,
        requesterName: json["requesterName"] as String,
        providerName: json["providerName"] as String,
        reportedByName: json["reportedByName"] as String,
        reportReason: json["reportReason"] as String?,
        reportedAt: json["reportedAt"] == null
            ? null
            : DateTime.parse(json["reportedAt"] as String),
      );
}

class PendingInstitutionAdmin {
  final String uid;
  final String displayName;
  final String pendingInstitutionName;

  const PendingInstitutionAdmin({
    required this.uid,
    required this.displayName,
    required this.pendingInstitutionName,
  });

  factory PendingInstitutionAdmin.fromJson(Map<String, dynamic> json) => PendingInstitutionAdmin(
        uid: json["uid"] as String,
        displayName: json["displayName"] as String,
        pendingInstitutionName: json["pendingInstitutionName"] as String,
      );
}
