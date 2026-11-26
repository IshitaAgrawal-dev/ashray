// Mirrors the wire values from lib/models/enums.dart,
// lib/core/coverage_zones.dart and lib/core/availability_window.dart. Keep these
// string literal unions in sync with those Dart files by hand; see the note in
// lib/matching/matching_engine.dart for why the duplication exists.

export type SupportType =
  | "scribe"
  | "reading_assistant"
  | "interpreter"
  | "notetaker"
  | "companion"
  | "equipment";

export const SUPPORT_TYPES: SupportType[] = [
  "scribe",
  "reading_assistant",
  "interpreter",
  "notetaker",
  "companion",
  "equipment",
];

export type SkillTier = "transcription" | "interpretation" | "facilitation";

export const SKILL_TIERS: SkillTier[] = ["transcription", "interpretation", "facilitation"];

/**
 * Open: on the Sarthi board, waiting for interest and selection (a
 * multi-volunteer institution request stays open until every slot is filled).
 * Confirmed: every slot has a picked Sarthi. Unmet: the request's time passed
 * while still open. Cancelled: withdrawn by whoever raised it. Completed:
 * reserved, nothing writes it yet.
 */
export type RequestStatus = "open" | "confirmed" | "completed" | "unmet" | "cancelled";

export type RequestOrigin = "individual" | "institution";

export type PoolScope = "open" | "institution_only";

export type FitLevel = "strong" | "possible" | "unlikely";

export type AvailabilityFit = "covered" | "outside" | "unset";

export interface AvailabilityWindow {
  /** 1 = Monday ... 7 = Sunday, matching Dart's DateTime.weekday (ISO-8601). */
  weekday: number;
  startMinute: number;
  endMinute: number;
}

export interface ProviderDoc {
  userId: string;
  coverageZones: string[];
  availabilityWindows: AvailabilityWindow[];
  reliabilityScore: number;
  verificationTier: string;
  supportTypes: SupportType[];
  bio?: string;
  /** ISO 8601. Optional so providers created before this field existed still
   * parse; treat a missing value as the epoch (always before any real cutover),
   * as the Dart model does. */
  createdAt?: string;
  verifiedInstitutionName?: string | null;
  /** Tiers an admin has vouched for. Written only by verifySarthi and
   * verifyIndependentSarthi. Missing on older providers. */
  verifiedSkillTiers?: SkillTier[];
  /** Paused Sarthis can browse but not express interest. */
  paused?: boolean;
}

export interface RequestDoc {
  requesterId: string;
  origin: RequestOrigin;
  institutionId: string | null;
  institutionName: string | null;
  supportType: SupportType;
  datetime: string; // ISO 8601
  coverageZone: string;
  status: RequestStatus;
  slotsNeeded: number;
  selectedProviderIds: string[];
  interestedProviderIds: string[];
  poolScope: PoolScope;
  note: string | null;
  excludedProviderIds: string[];
  reportStatus: "none" | "reported" | "reviewed";
  reportedByUserId: string | null;
  reportedAt: string | null;
  reportReason: string | null;
  reportOutcome: "approved" | "dismissed" | null;
  reportReviewedByUserId: string | null;
  reportReviewedAt: string | null;
  completedAt: string | null;
}

export const LATE_CANCELLATION_HOURS = 4;

/** Upper bound on volunteers requested in one institution request. */
export const MAX_SLOTS_PER_REQUEST = 50;

/** Upper bound on dates submitted in one institution submission. */
export const MAX_DATES_PER_SUBMISSION = 14;

export const MAX_NOTE_LENGTH = 280;

/**
 * Verification gate, off by default (null). When null, nobody is filtered on
 * verificationTier at all. Set it to a real Date and redeploy to start requiring
 * verification for new provider signups. Anyone created before that instant
 * stays able to see and respond to requests even if never verified (see
 * passesVerificationGate in matching.ts and the doc comment on the same
 * parameter in lib/matching/matching_engine.dart). It is a deliberate manual
 * switch, so turning verification on never locks anyone out as a side effect of
 * shipping.
 */
export const VERIFICATION_GATE_ACTIVATED_AT: Date | null = null;
