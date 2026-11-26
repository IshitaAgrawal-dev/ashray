/// Parsers for the JSON responses of the browse-and-suggest callables
/// (getOpenRequests, getInterestedSarthis). Like admin_dashboard_models.dart
/// they are plain parsers rather than Firestore models: the board and the
/// interested list are computed server-side and fetched on demand.
library;

import "../core/coverage_zones.dart";
import "enums.dart";

class FitInfo {
  final FitLevel level;
  final bool offersType;
  final bool coversZone;
  final AvailabilityFit availability;

  const FitInfo({
    required this.level,
    required this.offersType,
    required this.coversZone,
    required this.availability,
  });

  bool get isGoodFit => level == FitLevel.strong;

  factory FitInfo.fromJson(Map<String, dynamic> json) => FitInfo(
        level: FitLevelFirestore.fromWire(json["level"] as String),
        offersType: json["offersType"] as bool,
        coversZone: json["coversZone"] as bool,
        availability:
            AvailabilityFitFirestore.fromWire(json["availability"] as String),
      );
}

/// One card on the Sarthi board. It deliberately has no requester id or
/// name, so an individual requester stays anonymous until they pick.
class OpenRequestEntry {
  final String requestId;
  final RequestOrigin origin;
  final SupportType supportType;
  final DateTime datetime;
  final CoverageZone coverageZone;
  final String? institutionName;
  final String? note;
  final int slotsNeeded;
  final int slotsFilled;
  final int interestCount;

  /// This Sarthi has already raised their hand.
  final bool interested;
  final FitInfo fit;

  /// False when the fit is "unlikely" or the Sarthi is paused.
  final bool canExpressInterest;

  const OpenRequestEntry({
    required this.requestId,
    required this.origin,
    required this.supportType,
    required this.datetime,
    required this.coverageZone,
    required this.institutionName,
    required this.note,
    required this.slotsNeeded,
    required this.slotsFilled,
    required this.interestCount,
    required this.interested,
    required this.fit,
    required this.canExpressInterest,
  });

  int get slotsRemaining => slotsNeeded - slotsFilled;

  factory OpenRequestEntry.fromJson(Map<String, dynamic> json) =>
      OpenRequestEntry(
        requestId: json["requestId"] as String,
        origin: RequestOriginFirestore.fromWire(json["origin"] as String?),
        supportType: SupportTypeFirestore.fromWire(json["supportType"] as String),
        datetime: DateTime.parse(json["datetime"] as String),
        coverageZone: CoverageZoneDisplay.fromWire(json["coverageZone"] as String),
        institutionName: json["institutionName"] as String?,
        note: json["note"] as String?,
        slotsNeeded: (json["slotsNeeded"] as num).toInt(),
        slotsFilled: (json["slotsFilled"] as num).toInt(),
        interestCount: (json["interestCount"] as num).toInt(),
        interested: json["interested"] as bool,
        fit: FitInfo.fromJson(Map<String, dynamic>.from(json["fit"] as Map)),
        canExpressInterest: json["canExpressInterest"] as bool,
      );
}

class OpenRequestsResult {
  final List<OpenRequestEntry> requests;
  final bool paused;

  const OpenRequestsResult({required this.requests, required this.paused});

  factory OpenRequestsResult.fromJson(Map<String, dynamic> json) =>
      OpenRequestsResult(
        requests: (json["requests"] as List)
            .map((e) => OpenRequestEntry.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
        paused: json["paused"] as bool? ?? false,
      );
}

/// One Sarthi in the list shown to whoever is picking.
class InterestedSarthi {
  final String providerId;
  final String displayName;
  final String bio;
  final List<SupportType> supportTypes;
  final List<SkillTier> skillTiers;
  final List<SkillTier> verifiedSkillTiers;
  final bool verifiedForRequestedTier;
  final VerificationTier verificationTier;
  final String? verifiedInstitutionName;
  final double reliabilityScore;
  final FitInfo fit;

  const InterestedSarthi({
    required this.providerId,
    required this.displayName,
    required this.bio,
    required this.supportTypes,
    required this.skillTiers,
    required this.verifiedSkillTiers,
    required this.verifiedForRequestedTier,
    required this.verificationTier,
    required this.verifiedInstitutionName,
    required this.reliabilityScore,
    required this.fit,
  });

  factory InterestedSarthi.fromJson(Map<String, dynamic> json) => InterestedSarthi(
        providerId: json["providerId"] as String,
        displayName: json["displayName"] as String,
        bio: json["bio"] as String? ?? "",
        supportTypes: (json["supportTypes"] as List)
            .map((t) => SupportTypeFirestore.fromWire(t as String))
            .toList(),
        skillTiers: (json["skillTiers"] as List)
            .map((t) => SkillTierFirestore.fromWire(t as String))
            .toList(),
        verifiedSkillTiers: (json["verifiedSkillTiers"] as List)
            .map((t) => SkillTierFirestore.fromWire(t as String))
            .toList(),
        verifiedForRequestedTier: json["verifiedForRequestedTier"] as bool,
        verificationTier:
            VerificationTierFirestore.fromWire(json["verificationTier"] as String),
        verifiedInstitutionName: json["verifiedInstitutionName"] as String?,
        reliabilityScore: (json["reliabilityScore"] as num).toDouble(),
        fit: FitInfo.fromJson(Map<String, dynamic>.from(json["fit"] as Map)),
      );
}

class InterestedResult {
  final List<InterestedSarthi> interested;
  final int slotsNeeded;
  final int slotsFilled;

  const InterestedResult({
    required this.interested,
    required this.slotsNeeded,
    required this.slotsFilled,
  });

  int get slotsRemaining => slotsNeeded - slotsFilled;

  factory InterestedResult.fromJson(Map<String, dynamic> json) => InterestedResult(
        interested: (json["interested"] as List)
            .map((e) => InterestedSarthi.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
        slotsNeeded: (json["slotsNeeded"] as num).toInt(),
        slotsFilled: (json["slotsFilled"] as num).toInt(),
      );
}
