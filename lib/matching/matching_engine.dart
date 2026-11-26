/// Pure-Dart matching engine. It depends only on dart:core and the model and
/// enum files under lib/models and lib/core, so it carries no Flutter imports.
///
/// The engine never picks a Sarthi; a person makes every choice. It answers
/// three questions:
///
///  1. [assessFit]: how well does a request suit a Sarthi? Drives the "good
///     fit" highlight and filter on the Sarthi board.
///  2. [canSee]: is a request visible to a Sarthi at all (pool scope, earlier
///     exclusions, verification gate)?
///  3. [rankInterested]: in what order does the requester see the Sarthis who
///     raised their hand?
///
/// This file is the tested reference implementation. The production path is
/// functions/src/matching.ts, a hand-written port, because the board and the
/// interested list are computed server-side and clients never get broad read
/// access to providers or open requests. When one changes, update the other
/// and re-check the cases in test/matching_engine_test.dart against it.
library;

import "../core/coverage_zones.dart";
import "../models/enums.dart";
import "../models/provider_model.dart";

/// The result of comparing one request to one Sarthi.
class FitAssessment {
  final FitLevel level;
  final bool offersType;
  final bool coversZone;
  final AvailabilityFit availability;

  const FitAssessment({
    required this.level,
    required this.offersType,
    required this.coversZone,
    required this.availability,
  });

  /// What the board highlights as "a good fit for you".
  bool get isGoodFit => level == FitLevel.strong;

  /// Whether expressing interest is allowed. A request that needs something
  /// the Sarthi does not offer is shown but cannot be acted on; they can update
  /// their profile if they do offer it.
  bool get canExpressInterest => level != FitLevel.unlikely;
}

/// One Sarthi who has expressed interest, with just what ranking needs.
class InterestedCandidate {
  final String providerId;
  final FitAssessment fit;
  final bool verifiedForRequestedTier;
  final VerificationTier verificationTier;
  final double reliabilityScore;

  const InterestedCandidate({
    required this.providerId,
    required this.fit,
    required this.verifiedForRequestedTier,
    required this.verificationTier,
    required this.reliabilityScore,
  });
}

class MatchingEngine {
  MatchingEngine._();

  /// Compares a request's support type, zone and time to a Sarthi.
  ///
  ///  * [FitLevel.unlikely]: the Sarthi does not offer this support type.
  ///  * [FitLevel.strong]: offers it, covers the zone, and is either available
  ///    at that time or has not entered any availability yet.
  ///  * [FitLevel.possible]: offers it, but the zone is not covered or their
  ///    entered availability does not include that time.
  static FitAssessment assessFit({
    required SarthiProvider provider,
    required SupportType supportType,
    required CoverageZone coverageZone,
    required DateTime requestedMoment,
  }) {
    final offersType = provider.offersSupportType(supportType);
    final coversZone = provider.coversZone(coverageZone);
    final availability = !provider.hasAvailabilitySet
        ? AvailabilityFit.unset
        : (provider.isAvailableAt(requestedMoment)
            ? AvailabilityFit.covered
            : AvailabilityFit.outside);

    final FitLevel level;
    if (!offersType) {
      level = FitLevel.unlikely;
    } else if (coversZone && availability != AvailabilityFit.outside) {
      level = FitLevel.strong;
    } else {
      level = FitLevel.possible;
    }

    return FitAssessment(
      level: level,
      offersType: offersType,
      coversZone: coversZone,
      availability: availability,
    );
  }

  /// Verification gate. When [verificationGateActivatedAt] is set, an unverified
  /// provider passes only if they were created before that instant, so turning
  /// the gate on never locks out anyone already using the app. Null means the
  /// gate is off and nobody is filtered.
  static bool passesVerificationGate({
    required SarthiProvider provider,
    DateTime? verificationGateActivatedAt,
  }) {
    if (verificationGateActivatedAt == null) return true;
    if (provider.verificationTier != VerificationTier.unverified) return true;
    return provider.createdAt.isBefore(verificationGateActivatedAt);
  }

  /// Whether a request appears on this Sarthi's board at all.
  ///
  ///  * It is not one they were previously picked for and withdrew from
  ///    ([excludedProviderIds]).
  ///  * The pool scope allows them: an `open` request is visible to everyone,
  ///    an `institutionOnly` one only to a Sarthi affiliated with
  ///    [requestInstitutionId].
  ///  * They pass the verification gate.
  ///
  /// [providerInstitutionId] is read from the Sarthi's private profile on the
  /// server and is never taken from the client.
  static bool canSee({
    required SarthiProvider provider,
    required String? providerInstitutionId,
    required PoolScope poolScope,
    required String? requestInstitutionId,
    List<String> excludedProviderIds = const [],
    DateTime? verificationGateActivatedAt,
  }) {
    if (excludedProviderIds.contains(provider.id)) return false;

    if (poolScope == PoolScope.institutionOnly) {
      if (providerInstitutionId == null) return false;
      if (providerInstitutionId != requestInstitutionId) return false;
    }

    return passesVerificationGate(
      provider: provider,
      verificationGateActivatedAt: verificationGateActivatedAt,
    );
  }

  /// Orders interested Sarthis for the person picking, best first: stronger fit,
  /// then verified for the tier this request needs, then any verification, then
  /// reliability, then id so two runs over the same input never disagree.
  static List<InterestedCandidate> rankInterested(
    List<InterestedCandidate> candidates,
  ) {
    final sorted = List<InterestedCandidate>.from(candidates);
    sorted.sort((a, b) {
      final byFit = a.fit.level.index.compareTo(b.fit.level.index);
      if (byFit != 0) return byFit;

      if (a.verifiedForRequestedTier != b.verifiedForRequestedTier) {
        return a.verifiedForRequestedTier ? -1 : 1;
      }

      final aVerified = a.verificationTier != VerificationTier.unverified;
      final bVerified = b.verificationTier != VerificationTier.unverified;
      if (aVerified != bVerified) return aVerified ? -1 : 1;

      final byScore = b.reliabilityScore.compareTo(a.reliabilityScore);
      if (byScore != 0) return byScore;

      return a.providerId.compareTo(b.providerId);
    });
    return sorted;
  }
}
