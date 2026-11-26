// Production browse-and-suggest logic: this is the code path that actually
// runs (see the note in lib/matching/matching_engine.dart). The Dart file is
// the tested reference this was ported from. When one changes, update the
// other and re-check the cases in test/matching_engine_test.dart against
// this file (functions/test/matching.test.js mirrors them).
//
// Nothing here picks a Sarthi. It assesses fit, decides visibility and ranks
// the Sarthis who raised their hand; a person makes every choice.

import {
  AvailabilityFit,
  AvailabilityWindow,
  FitLevel,
  PoolScope,
  ProviderDoc,
  SkillTier,
  SupportType,
} from "./types";

export interface ProviderWithId extends ProviderDoc {
  id: string;
}

export interface FitAssessment {
  level: FitLevel;
  offersType: boolean;
  coversZone: boolean;
  availability: AvailabilityFit;
}

export interface InterestedCandidate {
  providerId: string;
  fit: FitAssessment;
  verifiedForRequestedTier: boolean;
  verificationTier: string;
  reliabilityScore: number;
}

/** Mirrors SupportTypeFirestore.requiredTier in enums.dart. */
export function requiredTier(supportType: SupportType): SkillTier | null {
  switch (supportType) {
    case "scribe":
    case "notetaker":
      return "transcription";
    case "interpreter":
      return "interpretation";
    case "reading_assistant":
    case "companion":
      return "facilitation";
    case "equipment":
      return null;
  }
}

/** Mirrors SarthiProvider.isVerifiedFor: equipment never reads as unverified. */
export function isVerifiedFor(provider: ProviderDoc, supportType: SupportType): boolean {
  const tier = requiredTier(supportType);
  if (tier === null) return true;
  return (provider.verifiedSkillTiers ?? []).includes(tier);
}

/** Tiers a Sarthi offers, derived from the kinds of support they offer. */
export function offeredTiers(supportTypes: SupportType[]): SkillTier[] {
  const tiers = new Set<SkillTier>();
  for (const t of supportTypes) {
    const tier = requiredTier(t);
    if (tier !== null) tiers.add(tier);
  }
  return [...tiers];
}

function windowCovers(window: AvailabilityWindow, moment: Date): boolean {
  const isoWeekday = moment.getDay() === 0 ? 7 : moment.getDay();
  if (isoWeekday !== window.weekday) return false;
  const minuteOfDay = moment.getHours() * 60 + moment.getMinutes();
  return minuteOfDay >= window.startMinute && minuteOfDay < window.endMinute;
}

/**
 * Compares a request's support type, zone and time to a Sarthi.
 *  - unlikely: the Sarthi does not offer this support type.
 *  - strong:   offers it, covers the zone, and is either available then or has
 *              not entered any availability yet (unknown, not "no").
 *  - possible: offers it, but the zone is not covered or their entered
 *              availability misses that time.
 */
export function assessFit(
  provider: ProviderDoc,
  supportType: SupportType,
  coverageZone: string,
  requestedMoment: Date
): FitAssessment {
  const offersType = provider.supportTypes.includes(supportType);
  const coversZone = provider.coverageZones.includes(coverageZone);
  const windows = provider.availabilityWindows ?? [];
  const availability: AvailabilityFit =
    windows.length === 0
      ? "unset"
      : windows.some((w) => windowCovers(w, requestedMoment))
        ? "covered"
        : "outside";

  let level: FitLevel;
  if (!offersType) {
    level = "unlikely";
  } else if (coversZone && availability !== "outside") {
    level = "strong";
  } else {
    level = "possible";
  }
  return { level, offersType, coversZone, availability };
}

/**
 * Verification gate: when verificationGateActivatedAt is non-null, an
 * unverified provider is let through only if created before that instant.
 */
export function passesVerificationGate(
  provider: ProviderDoc,
  verificationGateActivatedAt: Date | null = null
): boolean {
  if (verificationGateActivatedAt === null) return true;
  if (provider.verificationTier !== "unverified") return true;
  const createdAt = provider.createdAt ? new Date(provider.createdAt) : new Date(0);
  return createdAt.getTime() < verificationGateActivatedAt.getTime();
}

/**
 * Whether a request appears on this Sarthi's board at all: not one they were
 * pulled out of, the pool scope allows them, and they pass the verification
 * gate. providerInstitutionId comes from the Sarthi's own private profile,
 * read server-side, and never from the client.
 */
export function canSee(
  provider: ProviderWithId,
  providerInstitutionId: string | null,
  poolScope: PoolScope,
  requestInstitutionId: string | null,
  excludedProviderIds: string[] = [],
  verificationGateActivatedAt: Date | null = null
): boolean {
  if (excludedProviderIds.includes(provider.id)) return false;

  if (poolScope === "institution_only") {
    if (providerInstitutionId === null) return false;
    if (providerInstitutionId !== requestInstitutionId) return false;
  }

  return passesVerificationGate(provider, verificationGateActivatedAt);
}

const FIT_ORDER: Record<FitLevel, number> = { strong: 0, possible: 1, unlikely: 2 };

/**
 * Orders interested Sarthis for the person picking, best first: stronger fit,
 * then verified for this request's tier, then any verification, then
 * reliability, then id for a deterministic order.
 */
export function rankInterested(candidates: InterestedCandidate[]): InterestedCandidate[] {
  return [...candidates].sort((a, b) => {
    const byFit = FIT_ORDER[a.fit.level] - FIT_ORDER[b.fit.level];
    if (byFit !== 0) return byFit;

    if (a.verifiedForRequestedTier !== b.verifiedForRequestedTier) {
      return a.verifiedForRequestedTier ? -1 : 1;
    }

    const aVerified = a.verificationTier !== "unverified";
    const bVerified = b.verificationTier !== "unverified";
    if (aVerified !== bVerified) return aVerified ? -1 : 1;

    const byScore = b.reliabilityScore - a.reliabilityScore;
    if (byScore !== 0) return byScore;

    return a.providerId.localeCompare(b.providerId);
  });
}
