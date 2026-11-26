// Pure-Dart tests: run with `dart test test/matching_engine_test.dart` (or
// `flutter test test/matching_engine_test.dart`). They have no Flutter or
// Firebase dependency; the file imports package:test, not package:flutter_test.
//
// Covers the browse-and-suggest engine: fit assessment, visibility (pool
// scope, exclusion, verification gate) and ranking of interested Sarthis.
import "package:test/test.dart";

import "package:ashray/core/availability_window.dart";
import "package:ashray/core/coverage_zones.dart";
import "package:ashray/matching/matching_engine.dart";
import "package:ashray/models/enums.dart";
import "package:ashray/models/provider_model.dart";

SarthiProvider _provider({
  String id = "p1",
  List<CoverageZone> zones = const [CoverageZone.duNorthCampus],
  List<SupportType> types = const [SupportType.scribe],
  double reliability = 4.5,
  // Defaults to a Monday 08:00-18:00 window. Pass `windows: []` to model a
  // Sarthi who has never entered availability.
  List<AvailabilityWindow>? windows,
  VerificationTier tier = VerificationTier.unverified,
  List<SkillTier> verifiedTiers = const [],
  DateTime? createdAt,
}) {
  return SarthiProvider(
    id: id,
    userId: "user_$id",
    coverageZones: zones,
    availabilityWindows: windows ??
        const [
          AvailabilityWindow(
            weekday: DateTime.monday,
            startMinute: 8 * 60,
            endMinute: 18 * 60,
          ),
        ],
    reliabilityScore: reliability,
    verificationTier: tier,
    supportTypes: types,
    createdAt: createdAt ?? DateTime.fromMillisecondsSinceEpoch(0),
    verifiedSkillTiers: verifiedTiers,
  );
}

InterestedCandidate _candidate({
  required String id,
  FitLevel level = FitLevel.strong,
  bool verifiedForTier = false,
  VerificationTier tier = VerificationTier.unverified,
  double reliability = 4.5,
}) {
  return InterestedCandidate(
    providerId: id,
    fit: FitAssessment(
      level: level,
      offersType: level != FitLevel.unlikely,
      coversZone: level == FitLevel.strong,
      availability: AvailabilityFit.covered,
    ),
    verifiedForRequestedTier: verifiedForTier,
    verificationTier: tier,
    reliabilityScore: reliability,
  );
}

void main() {
  // A Monday, 10:00 AM, inside the default provider's window.
  final mondayMorning = DateTime(2026, 9, 7, 10, 0);
  // A Tuesday, outside the default window.
  final tuesdayMorning = DateTime(2026, 9, 8, 10, 0);

  group("MatchingEngine.assessFit", () {
    test("offers the type, covers the zone, available: strong fit", () {
      final fit = MatchingEngine.assessFit(
        provider: _provider(),
        supportType: SupportType.scribe,
        coverageZone: CoverageZone.duNorthCampus,
        requestedMoment: mondayMorning,
      );
      expect(fit.level, FitLevel.strong);
      expect(fit.isGoodFit, isTrue);
      expect(fit.availability, AvailabilityFit.covered);
      expect(fit.canExpressInterest, isTrue);
    });

    test("doesn't offer the type: unlikely, and interest is not allowed", () {
      final fit = MatchingEngine.assessFit(
        provider: _provider(types: [SupportType.notetaker]),
        supportType: SupportType.scribe,
        coverageZone: CoverageZone.duNorthCampus,
        requestedMoment: mondayMorning,
      );
      expect(fit.level, FitLevel.unlikely);
      expect(fit.offersType, isFalse);
      expect(fit.isGoodFit, isFalse);
      expect(fit.canExpressInterest, isFalse);
    });

    test("offers the type but not the zone: possible, interest allowed", () {
      final fit = MatchingEngine.assessFit(
        provider: _provider(zones: [CoverageZone.dwarka]),
        supportType: SupportType.scribe,
        coverageZone: CoverageZone.duNorthCampus,
        requestedMoment: mondayMorning,
      );
      expect(fit.level, FitLevel.possible);
      expect(fit.coversZone, isFalse);
      expect(fit.canExpressInterest, isTrue);
    });

    test("entered availability that misses the time: possible", () {
      final fit = MatchingEngine.assessFit(
        provider: _provider(),
        supportType: SupportType.scribe,
        coverageZone: CoverageZone.duNorthCampus,
        requestedMoment: tuesdayMorning,
      );
      expect(fit.level, FitLevel.possible);
      expect(fit.availability, AvailabilityFit.outside);
    });

    test("availability never entered counts as unknown, not unavailable: "
        "a new Sarthi can still be a strong fit", () {
      final fit = MatchingEngine.assessFit(
        provider: _provider(windows: const []),
        supportType: SupportType.scribe,
        coverageZone: CoverageZone.duNorthCampus,
        requestedMoment: tuesdayMorning,
      );
      expect(fit.availability, AvailabilityFit.unset);
      expect(fit.level, FitLevel.strong);
    });

    test("a Sarthi offering several types is judged on the requested one", () {
      final provider = _provider(
        types: [SupportType.notetaker, SupportType.companion],
      );
      expect(
        MatchingEngine.assessFit(
          provider: provider,
          supportType: SupportType.companion,
          coverageZone: CoverageZone.duNorthCampus,
          requestedMoment: mondayMorning,
        ).level,
        FitLevel.strong,
      );
      expect(
        MatchingEngine.assessFit(
          provider: provider,
          supportType: SupportType.interpreter,
          coverageZone: CoverageZone.duNorthCampus,
          requestedMoment: mondayMorning,
        ).level,
        FitLevel.unlikely,
      );
    });
  });

  group("MatchingEngine.canSee", () {
    test("open request: visible to any Sarthi, affiliated or not", () {
      for (final institution in <String?>[null, "inst_a", "inst_b"]) {
        expect(
          MatchingEngine.canSee(
            provider: _provider(),
            providerInstitutionId: institution,
            poolScope: PoolScope.open,
            requestInstitutionId: "inst_a",
          ),
          isTrue,
        );
      }
    });

    test("institution-only request: only that institution's own Sarthis", () {
      bool visibleTo(String? institution) => MatchingEngine.canSee(
            provider: _provider(),
            providerInstitutionId: institution,
            poolScope: PoolScope.institutionOnly,
            requestInstitutionId: "inst_a",
          );

      expect(visibleTo("inst_a"), isTrue);
      expect(visibleTo("inst_b"), isFalse);
      expect(visibleTo(null), isFalse);
    });

    test("a Sarthi picked and later pulled out never sees it again", () {
      expect(
        MatchingEngine.canSee(
          provider: _provider(id: "gone"),
          providerInstitutionId: null,
          poolScope: PoolScope.open,
          requestInstitutionId: null,
          excludedProviderIds: ["gone"],
        ),
        isFalse,
      );
      expect(
        MatchingEngine.canSee(
          provider: _provider(id: "stays"),
          providerInstitutionId: null,
          poolScope: PoolScope.open,
          requestInstitutionId: null,
          excludedProviderIds: ["gone"],
        ),
        isTrue,
      );
    });
  });

  group("MatchingEngine verification gate", () {
    final cutover = DateTime(2026, 9, 1);

    test("gate off (null, the default): an unverified Sarthi is visible", () {
      expect(
        MatchingEngine.canSee(
          provider: _provider(createdAt: DateTime(2026, 9, 5)),
          providerInstitutionId: null,
          poolScope: PoolScope.open,
          requestInstitutionId: null,
        ),
        isTrue,
      );
    });

    test("gate on: unverified Sarthi created AFTER the cutover is blocked", () {
      expect(
        MatchingEngine.canSee(
          provider: _provider(createdAt: DateTime(2026, 9, 5)),
          providerInstitutionId: null,
          poolScope: PoolScope.open,
          requestInstitutionId: null,
          verificationGateActivatedAt: cutover,
        ),
        isFalse,
      );
    });

    test("gate on: unverified Sarthi created BEFORE the cutover is "
        "grandfathered in", () {
      expect(
        MatchingEngine.canSee(
          provider: _provider(createdAt: DateTime(2026, 8, 1)),
          providerInstitutionId: null,
          poolScope: PoolScope.open,
          requestInstitutionId: null,
          verificationGateActivatedAt: cutover,
        ),
        isTrue,
      );
    });

    test("gate on: a verified Sarthi passes regardless of createdAt", () {
      expect(
        MatchingEngine.canSee(
          provider: _provider(
            createdAt: DateTime(2026, 9, 5),
            tier: VerificationTier.verifiedByAshray,
          ),
          providerInstitutionId: null,
          poolScope: PoolScope.open,
          requestInstitutionId: null,
          verificationGateActivatedAt: cutover,
        ),
        isTrue,
      );
    });
  });

  group("MatchingEngine.rankInterested", () {
    test("stronger fit outranks everything else", () {
      final ranked = MatchingEngine.rankInterested([
        _candidate(
          id: "verified_but_possible",
          level: FitLevel.possible,
          verifiedForTier: true,
          tier: VerificationTier.verifiedByAshray,
          reliability: 5.0,
        ),
        _candidate(id: "plain_strong", level: FitLevel.strong, reliability: 3.0),
      ]);
      expect(ranked.map((c) => c.providerId),
          ["plain_strong", "verified_but_possible"]);
    });

    test("same fit: verified for the requested tier comes first", () {
      final ranked = MatchingEngine.rankInterested([
        _candidate(id: "other_tier", tier: VerificationTier.verifiedByAshray),
        _candidate(
          id: "right_tier",
          verifiedForTier: true,
          tier: VerificationTier.verifiedByAshray,
        ),
      ]);
      expect(ranked.first.providerId, "right_tier");
    });

    test("same fit and tier status: any verification beats none", () {
      final ranked = MatchingEngine.rankInterested([
        _candidate(id: "unverified", reliability: 5.0),
        _candidate(
          id: "verified",
          tier: VerificationTier.verifiedByInstitution,
          reliability: 4.0,
        ),
      ]);
      expect(ranked.first.providerId, "verified");
    });

    test("otherwise higher reliability first, then id for a stable order", () {
      final ranked = MatchingEngine.rankInterested([
        _candidate(id: "b", reliability: 4.0),
        _candidate(id: "c", reliability: 4.8),
        _candidate(id: "a", reliability: 4.0),
      ]);
      expect(ranked.map((c) => c.providerId), ["c", "a", "b"]);
    });

    test("does not mutate its input and handles an empty list", () {
      final input = [
        _candidate(id: "b", reliability: 3.0),
        _candidate(id: "a", reliability: 4.0),
      ];
      MatchingEngine.rankInterested(input);
      expect(input.first.providerId, "b");
      expect(MatchingEngine.rankInterested(const []), isEmpty);
    });
  });

  group("SupportType / SkillTier mapping", () {
    test("every support type maps to the tier the signup screen shows", () {
      expect(SupportType.scribe.requiredTier, SkillTier.transcription);
      expect(SupportType.notetaker.requiredTier, SkillTier.transcription);
      expect(SupportType.interpreter.requiredTier, SkillTier.interpretation);
      expect(SupportType.readingAssistant.requiredTier, SkillTier.facilitation);
      expect(SupportType.companion.requiredTier, SkillTier.facilitation);
      expect(SupportType.equipment.requiredTier, isNull);
    });

    test("wire values round-trip, including the two new types", () {
      for (final type in SupportType.values) {
        expect(SupportTypeFirestore.fromWire(type.wireValue), type);
      }
      expect(SupportType.readingAssistant.wireValue, "reading_assistant");
      expect(SupportType.companion.wireValue, "companion");
    });

    test("a provider's offered tiers are derived from what they support", () {
      final provider = _provider(
        types: [
          SupportType.scribe,
          SupportType.notetaker,
          SupportType.companion,
          SupportType.equipment,
        ],
      );
      expect(provider.skillTiers,
          {SkillTier.transcription, SkillTier.facilitation});
    });

    test("equipment never reads as unverified; others need their tier", () {
      final provider = _provider(
        types: [SupportType.interpreter, SupportType.equipment],
        verifiedTiers: [SkillTier.transcription],
      );
      expect(provider.isVerifiedFor(SupportType.equipment), isTrue);
      expect(provider.isVerifiedFor(SupportType.interpreter), isFalse);
      expect(provider.isVerifiedFor(SupportType.scribe), isTrue);
    });
  });

  group("RequestStatus wire compatibility", () {
    test("pre-Increment-4 statuses load as open instead of throwing", () {
      expect(RequestStatusFirestore.fromWire("pending_match"), RequestStatus.open);
      expect(RequestStatusFirestore.fromWire("pending_confirmation"),
          RequestStatus.open);
      expect(RequestStatusFirestore.fromWire("reassigning"), RequestStatus.open);
    });

    test("current statuses round-trip", () {
      for (final status in RequestStatus.values) {
        expect(RequestStatusFirestore.fromWire(status.wireValue), status);
      }
    });
  });
}
