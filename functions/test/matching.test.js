// Runs against the compiled output (npm test builds first). It mirrors the cases
// in ../../test/matching_engine_test.dart one for one. The Dart file is the
// reference; this checks that the hand-ported TypeScript behaves the same. It
// uses Node's built-in test runner, so there is no extra dependency.
const test = require("node:test");
const assert = require("node:assert/strict");

const {
  assessFit,
  canSee,
  isVerifiedFor,
  offeredTiers,
  rankInterested,
  requiredTier,
} = require("../lib/matching");

function provider(overrides = {}) {
  return {
    id: "p1",
    userId: "user_p1",
    coverageZones: ["duNorthCampus"],
    availabilityWindows: [{ weekday: 1, startMinute: 8 * 60, endMinute: 18 * 60 }],
    reliabilityScore: 4.5,
    verificationTier: "unverified",
    supportTypes: ["scribe"],
    createdAt: new Date(0).toISOString(),
    verifiedSkillTiers: [],
    ...overrides,
  };
}

function candidate(id, overrides = {}) {
  const level = overrides.level ?? "strong";
  return {
    providerId: id,
    fit: {
      level,
      offersType: level !== "unlikely",
      coversZone: level === "strong",
      availability: "covered",
    },
    verifiedForRequestedTier: overrides.verifiedForTier ?? false,
    verificationTier: overrides.tier ?? "unverified",
    reliabilityScore: overrides.reliability ?? 4.5,
  };
}

// Local-time constructors, matching how windowCovers reads the moment.
const mondayMorning = new Date(2026, 8, 7, 10, 0); // Monday 10:00
const tuesdayMorning = new Date(2026, 8, 8, 10, 0);

test("assessFit: offers type, covers zone, available -> strong", () => {
  const fit = assessFit(provider(), "scribe", "duNorthCampus", mondayMorning);
  assert.equal(fit.level, "strong");
  assert.equal(fit.availability, "covered");
});

test("assessFit: doesn't offer the type -> unlikely", () => {
  const fit = assessFit(provider({ supportTypes: ["notetaker"] }), "scribe", "duNorthCampus", mondayMorning);
  assert.equal(fit.level, "unlikely");
  assert.equal(fit.offersType, false);
});

test("assessFit: zone not covered -> possible", () => {
  const fit = assessFit(provider({ coverageZones: ["dwarka"] }), "scribe", "duNorthCampus", mondayMorning);
  assert.equal(fit.level, "possible");
  assert.equal(fit.coversZone, false);
});

test("assessFit: entered availability misses the time -> possible", () => {
  const fit = assessFit(provider(), "scribe", "duNorthCampus", tuesdayMorning);
  assert.equal(fit.level, "possible");
  assert.equal(fit.availability, "outside");
});

test("assessFit: availability never entered is unknown, not unavailable", () => {
  const fit = assessFit(provider({ availabilityWindows: [] }), "scribe", "duNorthCampus", tuesdayMorning);
  assert.equal(fit.availability, "unset");
  assert.equal(fit.level, "strong");
});

test("canSee: open request is visible to anyone", () => {
  for (const inst of [null, "inst_a", "inst_b"]) {
    assert.equal(canSee(provider(), inst, "open", "inst_a"), true);
  }
});

test("canSee: institution-only request only to that institution's Sarthis", () => {
  assert.equal(canSee(provider(), "inst_a", "institution_only", "inst_a"), true);
  assert.equal(canSee(provider(), "inst_b", "institution_only", "inst_a"), false);
  assert.equal(canSee(provider(), null, "institution_only", "inst_a"), false);
});

test("canSee: a Sarthi pulled out of a request never sees it again", () => {
  assert.equal(canSee(provider({ id: "gone" }), null, "open", null, ["gone"]), false);
  assert.equal(canSee(provider({ id: "stays" }), null, "open", null, ["gone"]), true);
});

test("verification gate: off by default, blocks new unverified, grandfathers old", () => {
  const cutover = new Date(2026, 8, 1);
  const fresh = provider({ createdAt: new Date(2026, 8, 5).toISOString() });
  const old = provider({ createdAt: new Date(2026, 7, 1).toISOString() });
  const verified = provider({
    createdAt: new Date(2026, 8, 5).toISOString(),
    verificationTier: "verified_by_ashray",
  });

  assert.equal(canSee(fresh, null, "open", null, [], null), true);
  assert.equal(canSee(fresh, null, "open", null, [], cutover), false);
  assert.equal(canSee(old, null, "open", null, [], cutover), true);
  assert.equal(canSee(verified, null, "open", null, [], cutover), true);
});

test("rankInterested: fit first, then tier-verified, then any verification, then reliability, then id", () => {
  const byFit = rankInterested([
    candidate("verified_but_possible", {
      level: "possible",
      verifiedForTier: true,
      tier: "verified_by_ashray",
      reliability: 5.0,
    }),
    candidate("plain_strong", { reliability: 3.0 }),
  ]);
  assert.deepEqual(byFit.map((c) => c.providerId), ["plain_strong", "verified_but_possible"]);

  const byTier = rankInterested([
    candidate("other_tier", { tier: "verified_by_ashray" }),
    candidate("right_tier", { verifiedForTier: true, tier: "verified_by_ashray" }),
  ]);
  assert.equal(byTier[0].providerId, "right_tier");

  const byAnyVerification = rankInterested([
    candidate("unverified", { reliability: 5.0 }),
    candidate("verified", { tier: "verified_by_institution", reliability: 4.0 }),
  ]);
  assert.equal(byAnyVerification[0].providerId, "verified");

  const byScoreThenId = rankInterested([
    candidate("b", { reliability: 4.0 }),
    candidate("c", { reliability: 4.8 }),
    candidate("a", { reliability: 4.0 }),
  ]);
  assert.deepEqual(byScoreThenId.map((c) => c.providerId), ["c", "a", "b"]);
});

test("rankInterested: does not mutate its input, handles empty", () => {
  const input = [candidate("b", { reliability: 3.0 }), candidate("a", { reliability: 4.0 })];
  rankInterested(input);
  assert.equal(input[0].providerId, "b");
  assert.deepEqual(rankInterested([]), []);
});

test("skill tiers: every support type maps to the same tier as the Dart enum", () => {
  assert.equal(requiredTier("scribe"), "transcription");
  assert.equal(requiredTier("notetaker"), "transcription");
  assert.equal(requiredTier("interpreter"), "interpretation");
  assert.equal(requiredTier("reading_assistant"), "facilitation");
  assert.equal(requiredTier("companion"), "facilitation");
  assert.equal(requiredTier("equipment"), null);
});

test("skill tiers: offered tiers derive from support types; equipment has none", () => {
  const tiers = offeredTiers(["scribe", "notetaker", "companion", "equipment"]);
  assert.deepEqual([...tiers].sort(), ["facilitation", "transcription"]);
  assert.deepEqual(offeredTiers(["equipment"]), []);
});

test("isVerifiedFor: equipment never reads as unverified; others need their tier", () => {
  const p = provider({
    supportTypes: ["interpreter", "equipment"],
    verifiedSkillTiers: ["transcription"],
  });
  assert.equal(isVerifiedFor(p, "equipment"), true);
  assert.equal(isVerifiedFor(p, "interpreter"), false);
  assert.equal(isVerifiedFor(p, "scribe"), true);
});
