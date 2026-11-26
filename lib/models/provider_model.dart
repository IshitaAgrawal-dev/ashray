import "../core/availability_window.dart";
import "../core/coverage_zones.dart";
import "enums.dart";

/// Firestore doc: /providers/{id}
class SarthiProvider {
  final String id;
  final String userId;
  final List<CoverageZone> coverageZones;
  final List<AvailabilityWindow> availabilityWindows;
  final double reliabilityScore;
  final VerificationTier verificationTier;

  /// Short free-text profile shown on the "Meet your Sarthi" screen. There is
  /// no photo upload, so the UI shows a placeholder avatar.
  final String bio;

  /// The kinds of support this provider offers. Eligibility filtering needs
  /// the provider to declare these. Stored as a list so one provider can offer,
  /// for example, both scribe and notetaker services from one account.
  final List<SupportType> supportTypes;

  /// When the provider signed up. The client writes it at signup, so it is not
  /// tamper-proof against a client claiming an older date. That is an accepted
  /// limitation for this project and is listed in the README. Only the
  /// verification gate reads it: a provider created before the gate's cutover
  /// stays matchable without being verified.
  final DateTime createdAt;

  /// Name of the institution that vouched for this provider, shown on the
  /// "Verified by [Institution]" badge. Set only by the verifySarthi Cloud
  /// Function. Null for independent verification by Ashray (the badge reads
  /// "Verified by Ashray") and for unverified providers.
  ///
  /// This is deliberately the name and not the institution id. An id on a
  /// publicly readable provider would let a client scan providers to work out
  /// which ones belong to an institution, which is the lookup the
  /// Cloud Function based design is meant to prevent.
  final String? verifiedInstitutionName;

  /// Skill tiers an admin has vouched for (see [SkillTier]). Written only by
  /// the verifySarthi and verifyIndependentSarthi Cloud Functions and frozen
  /// against client edits in firestore.rules. The tiers a Sarthi offers are
  /// derived from [supportTypes] (see [skillTiers]); this is the verified
  /// subset.
  final List<SkillTier> verifiedSkillTiers;

  /// A paused Sarthi can still browse the board but cannot express interest
  /// until they resume. The flag is persisted.
  final bool paused;

  const SarthiProvider({
    required this.id,
    required this.userId,
    required this.coverageZones,
    required this.availabilityWindows,
    required this.reliabilityScore,
    required this.verificationTier,
    required this.supportTypes,
    required this.createdAt,
    this.bio = "",
    this.verifiedInstitutionName,
    this.verifiedSkillTiers = const [],
    this.paused = false,
  });

  /// Tiers this Sarthi offers, derived from [supportTypes]. Equipment has no
  /// tier, so offering only equipment gives an empty set.
  Set<SkillTier> get skillTiers => supportTypes
      .map((t) => t.requiredTier)
      .whereType<SkillTier>()
      .toSet();

  /// Whether an admin has verified the tier needed for [type]. Always true for
  /// equipment, which has no tier, so it never reads as unverified for
  /// something nobody can verify.
  bool isVerifiedFor(SupportType type) {
    final tier = type.requiredTier;
    return tier == null || verifiedSkillTiers.contains(tier);
  }

  /// False until the Sarthi has entered any availability. The matching engine
  /// treats "never set" as unknown rather than unavailable.
  bool get hasAvailabilitySet => availabilityWindows.isNotEmpty;

  bool coversZone(CoverageZone zone) => coverageZones.contains(zone);

  bool offersSupportType(SupportType type) => supportTypes.contains(type);

  bool isAvailableAt(DateTime moment) =>
      availabilityWindows.any((w) => w.covers(moment));

  Map<String, dynamic> toMap() => {
        "userId": userId,
        "coverageZones": coverageZones.map((z) => z.wireValue).toList(),
        "availabilityWindows": availabilityWindows.map((w) => w.toMap()).toList(),
        "reliabilityScore": reliabilityScore,
        "verificationTier": verificationTier.wireValue,
        "supportTypes": supportTypes.map((t) => t.wireValue).toList(),
        "bio": bio,
        "createdAt": createdAt.toIso8601String(),
        "verifiedInstitutionName": verifiedInstitutionName,
        "verifiedSkillTiers": verifiedSkillTiers.map((t) => t.wireValue).toList(),
        "paused": paused,
      };

  factory SarthiProvider.fromMap(String id, Map<String, dynamic> map) =>
      SarthiProvider(
        id: id,
        userId: map["userId"] as String,
        coverageZones: (map["coverageZones"] as List)
            .map((z) => CoverageZoneDisplay.fromWire(z as String))
            .toList(),
        availabilityWindows: (map["availabilityWindows"] as List)
            .map(
              (w) => AvailabilityWindow.fromMap(
                Map<String, dynamic>.from(w as Map),
              ),
            )
            .toList(),
        reliabilityScore: (map["reliabilityScore"] as num).toDouble(),
        verificationTier: VerificationTierFirestore.fromWire(
          map["verificationTier"] as String,
        ),
        supportTypes: (map["supportTypes"] as List)
            .map((t) => SupportTypeFirestore.fromWire(t as String))
            .toList(),
        bio: map["bio"] as String? ?? "",
        // Providers created before this field existed have no createdAt in
        // Firestore. Falling back to the Unix epoch makes the verification gate
        // treat them as created before any real cutover, so they stay matchable.
        createdAt: map["createdAt"] == null
            ? DateTime.fromMillisecondsSinceEpoch(0)
            : DateTime.parse(map["createdAt"] as String),
        verifiedInstitutionName: map["verifiedInstitutionName"] as String?,
        verifiedSkillTiers: ((map["verifiedSkillTiers"] as List?) ?? const [])
            .map((t) => SkillTierFirestore.fromWire(t as String))
            .toList(),
        paused: map["paused"] as bool? ?? false,
      );
}
