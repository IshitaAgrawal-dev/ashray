import { onCall, HttpsError } from "firebase-functions/v2/https";
import * as logger from "firebase-functions/logger";

import { db } from "./firebaseAdmin";
import { offeredTiers } from "./matching";
import { RequestDoc, SKILL_TIERS, SkillTier, SupportType } from "./types";

// --- Shared auth and context helpers ---

interface PublicUserDoc {
  role: string;
  profile?: { displayName?: string };
}

interface PrivateUserDoc {
  institutionId: string | null;
  verificationStatus: string;
  pendingInstitutionName?: string | null;
}

async function getPublicUser(uid: string): Promise<PublicUserDoc | undefined> {
  const doc = await db.collection("users").doc(uid).get();
  return doc.data() as PublicUserDoc | undefined;
}

async function getPrivateProfile(uid: string): Promise<PrivateUserDoc | undefined> {
  const doc = await db.collection("users").doc(uid).collection("private").doc("profile").get();
  return doc.data() as PrivateUserDoc | undefined;
}

/**
 * Every admin callable derives scope from the caller's own server-read
 * documents and never from a client-supplied institutionId. A client claiming
 * to be institution X's admin in the request payload proves nothing; only the
 * uid from the verified auth token does.
 */
export async function assertActiveInstitutionAdmin(uid: string): Promise<string> {
  const [pub, priv] = await Promise.all([getPublicUser(uid), getPrivateProfile(uid)]);
  if (!pub || pub.role !== "institution_admin") {
    throw new HttpsError("permission-denied", "Institution Admin access required.");
  }
  if (!priv || priv.verificationStatus !== "active") {
    throw new HttpsError("permission-denied", "Your institution account isn't approved yet.");
  }
  if (!priv.institutionId) {
    // Should not happen after approval (respondToInstitutionAdminSignup always
    // sets this), but fail closed rather than silently scoping to everything.
    throw new HttpsError("failed-precondition", "No institution is linked to this account.");
  }
  return priv.institutionId;
}

async function assertActiveSuperAdmin(uid: string): Promise<void> {
  const [pub, priv] = await Promise.all([getPublicUser(uid), getPrivateProfile(uid)]);
  if (!pub || pub.role !== "super_admin") {
    throw new HttpsError("permission-denied", "Super Admin access required.");
  }
  if (!priv || priv.verificationStatus !== "active") {
    throw new HttpsError("permission-denied", "This account isn't active.");
  }
}

function requireUid(auth: { uid: string } | undefined): string {
  if (!auth) throw new HttpsError("unauthenticated", "Sign in required.");
  return auth.uid;
}

/**
 * Every uid whose private profile has institutionId equal to the given id. It
 * uses a collection-group query, which only works through the Admin SDK
 * (rules are bypassed). That is the kind of cross-user read the private
 * document split keeps out of client hands, and it is safe here because it only
 * runs server-side, scoped by a caller identity that has already been
 * verified.
 */
async function getUidsForInstitution(institutionId: string): Promise<string[]> {
  const snap = await db
    .collectionGroup("private")
    .where("institutionId", "==", institutionId)
    .get();
  return snap.docs.map((d) => d.ref.parent.parent!.id);
}

/** Every uid whose private profile has institutionId == null (independent). */
async function getIndependentUids(): Promise<string[]> {
  const snap = await db.collectionGroup("private").where("institutionId", "==", null).get();
  return snap.docs.map((d) => d.ref.parent.parent!.id);
}

async function filterUidsByRole(uids: string[], role: string): Promise<string[]> {
  if (uids.length === 0) return [];
  const docs = await Promise.all(uids.map((uid) => db.collection("users").doc(uid).get()));
  return docs
    .filter((d) => (d.data() as PublicUserDoc | undefined)?.role === role)
    .map((d) => d.id);
}

async function displayNamesFor(uids: string[]): Promise<Record<string, string>> {
  const docs = await Promise.all(uids.map((uid) => db.collection("users").doc(uid).get()));
  const names: Record<string, string> = {};
  docs.forEach((d) => {
    const data = d.data() as PublicUserDoc | undefined;
    names[d.id] = data?.profile?.displayName ?? "Unknown";
  });
  return names;
}

// --- Dashboard: fulfillment rate and unmet demand ---
// Shared by the institution admin (scoped to their own institution) and the
// super admin (cross-institution, no filter).

interface DashboardResponse {
  totalRequests: number;
  /** Requests with every slot filled (status confirmed or completed). */
  fulfilledCount: number;
  /** Requests still on the Sarthi board, waiting to be filled. */
  openCount: number;
  /** Requests whose date passed while still unfilled. */
  unmetCount: number;
  fulfillmentRate: number | null; // null when totalRequests == 0
  /** Volunteer spots across all counted requests, and how many are filled. */
  slotsNeeded: number;
  slotsFilled: number;
  unmetRequests: Array<{
    requestId: string;
    requesterName: string;
    supportType: string;
    coverageZone: string;
    datetime: string;
    slotsRemaining: number;
  }>;
}

/**
 * institutionId: when set, a request counts for this institution if it carries
 * that institutionId (every institution-raised request does, as does an
 * individual request from an affiliated requester) or its requester is one of
 * requesterUids (this covers requests written before institutionId was
 * denormalized onto the request). Null for both means no filter (super admin,
 * cross-institution).
 */
async function buildDashboard(
  institutionId: string | null,
  requesterUids: string[] | null
): Promise<DashboardResponse> {
  const allRequests = await db.collection("requests").get();
  const scoped = allRequests.docs
    .map((d) => ({ id: d.id, data: d.data() as RequestDoc }))
    .filter(({ data }) => {
      if (institutionId === null && requesterUids === null) return true;
      if (institutionId !== null && data.institutionId === institutionId) return true;
      return requesterUids !== null && requesterUids.includes(data.requesterId);
    })
    // A withdrawn request is neither demand that was met nor demand that was
    // missed, so it stays out of every figure.
    .filter(({ data }) => data.status !== "cancelled");

  const slotsOf = (data: RequestDoc) => data.slotsNeeded ?? 1;
  const filledOf = (data: RequestDoc) => (data.selectedProviderIds ?? []).length;

  const fulfilled = scoped.filter(
    ({ data }) => data.status === "confirmed" || data.status === "completed"
  );
  const open = scoped.filter(({ data }) => data.status === "open");
  const unmet = scoped.filter(({ data }) => data.status === "unmet");

  const names = await displayNamesFor([...new Set(unmet.map(({ data }) => data.requesterId))]);

  return {
    totalRequests: scoped.length,
    fulfilledCount: fulfilled.length,
    openCount: open.length,
    unmetCount: unmet.length,
    fulfillmentRate: scoped.length === 0 ? null : fulfilled.length / scoped.length,
    slotsNeeded: scoped.reduce((sum, { data }) => sum + slotsOf(data), 0),
    slotsFilled: scoped.reduce((sum, { data }) => sum + filledOf(data), 0),
    unmetRequests: unmet.map(({ id, data }) => ({
      requestId: id,
      requesterName: names[data.requesterId] ?? "Unknown",
      supportType: data.supportType,
      coverageZone: data.coverageZone,
      datetime: data.datetime,
      slotsRemaining: Math.max(0, slotsOf(data) - filledOf(data)),
    })),
  };
}

export const getInstitutionDashboard = onCall(async (request) => {
  const uid = requireUid(request.auth);
  const pub = await getPublicUser(uid);

  if (pub?.role === "super_admin") {
    await assertActiveSuperAdmin(uid);
    return buildDashboard(null, null);
  }

  const institutionId = await assertActiveInstitutionAdmin(uid);
  const requesterUids = await filterUidsByRole(
    await getUidsForInstitution(institutionId),
    "requester"
  );
  return buildDashboard(institutionId, requesterUids);
});

// --- Provider roster ---
// Institution admin: their own institution's providers, pending first.
// Super admin: independent (institutionId == null) providers only, not every
// institution's roster. The super admin's scope is verifying independent
// Sarthis, not general roster access to institutions they do not administer.

interface RosterEntry {
  providerId: string;
  displayName: string;
  bio: string;
  supportTypes: string[];
  /** Tiers the Sarthi offers, derived from supportTypes. */
  skillTiers: string[];
  /** Tiers an admin has already verified. */
  verifiedSkillTiers: string[];
  /** Offered tiers not yet verified. A non-empty list (or an unverified
   * verificationTier) means the Sarthi still needs an admin's attention. */
  pendingTiers: string[];
  coverageZones: string[];
  reliabilityScore: number;
  verificationTier: string;
}

async function buildRoster(providerUids: string[]): Promise<RosterEntry[]> {
  if (providerUids.length === 0) return [];
  const [providerDocs, names] = await Promise.all([
    Promise.all(providerUids.map((uid) => db.collection("providers").doc(uid).get())),
    displayNamesFor(providerUids),
  ]);

  const entries = providerDocs
    .filter((d) => d.exists)
    .map((d) => {
      const data = d.data() as any;
      const offered = offeredTiers((data.supportTypes ?? []) as SupportType[]);
      const verified: string[] = data.verifiedSkillTiers ?? [];
      return {
        providerId: d.id,
        displayName: names[d.id] ?? "Unknown",
        bio: data.bio ?? "",
        supportTypes: data.supportTypes ?? [],
        skillTiers: offered,
        verifiedSkillTiers: verified,
        pendingTiers: offered.filter((t) => !verified.includes(t)),
        coverageZones: data.coverageZones ?? [],
        reliabilityScore: data.reliabilityScore ?? 0,
        verificationTier: data.verificationTier ?? "unverified",
      };
    });

  // Pending verifications are shown before the active roster. A Sarthi is
  // pending if never verified at all, or if they offer a tier nobody has
  // verified yet (for example they added interpretation after being verified
  // for transcription).
  const isPending = (e: { verificationTier: string; pendingTiers: string[] }) =>
    e.verificationTier === "unverified" || e.pendingTiers.length > 0;
  entries.sort((a, b) => (isPending(a) ? 0 : 1) - (isPending(b) ? 0 : 1));
  return entries;
}

export const getProviderRoster = onCall(async (request) => {
  const uid = requireUid(request.auth);
  const pub = await getPublicUser(uid);

  if (pub?.role === "super_admin") {
    await assertActiveSuperAdmin(uid);
    const independentSarthiUids = await filterUidsByRole(await getIndependentUids(), "sarthi");
    return { roster: await buildRoster(independentSarthiUids) };
  }

  const institutionId = await assertActiveInstitutionAdmin(uid);
  const sarthiUids = await filterUidsByRole(
    await getUidsForInstitution(institutionId),
    "sarthi"
  );
  return { roster: await buildRoster(sarthiUids) };
});

// --- Verification actions ---

/**
 * Works out which tiers a verification call grants. The caller may pass a
 * subset of the Sarthi's offered tiers ("I'll vouch for their transcription,
 * not their interpretation"); omitted means every offered tier. Anything the
 * Sarthi does not offer is rejected, so an admin cannot grant a tier to
 * someone who never claimed it. Granted tiers are merged with any already
 * verified, so verifying again later only ever adds.
 */
function tiersToGrant(
  requested: unknown,
  providerData: { supportTypes?: SupportType[]; verifiedSkillTiers?: SkillTier[] }
): SkillTier[] {
  const offered = offeredTiers(providerData.supportTypes ?? []);
  let granted: SkillTier[];
  if (requested === undefined || requested === null) {
    granted = offered;
  } else {
    if (!Array.isArray(requested)) {
      throw new HttpsError("invalid-argument", "tiers must be a list.");
    }
    for (const t of requested) {
      if (!SKILL_TIERS.includes(t as SkillTier)) {
        throw new HttpsError("invalid-argument", `Unknown skill tier: ${String(t)}`);
      }
      if (!offered.includes(t as SkillTier)) {
        throw new HttpsError("invalid-argument", "This Sarthi doesn't offer one of those tiers.");
      }
    }
    if (requested.length === 0 && offered.length > 0) {
      throw new HttpsError("invalid-argument", "Choose at least one skill to verify.");
    }
    granted = requested as SkillTier[];
  }
  return [...new Set([...(providerData.verifiedSkillTiers ?? []), ...granted])];
}

/**
 * An institution admin verifies a Sarthi affiliated with their own institution,
 * for the skill tiers they choose. Sets verificationTier to
 * institution-verified, records the verified tiers, and denormalizes the
 * institution's name onto the provider document for the "Verified by
 * [Institution]" badge (see the doc comment on verifiedInstitutionName in
 * provider_model.dart for why only the name is exposed).
 *
 * This only ever adds verification. It never removes it or unmatches anyone,
 * and the matching gate (VERIFICATION_GATE_ACTIVATED_AT in types.ts) is off
 * by default regardless.
 */
export const verifySarthi = onCall(async (request) => {
  const uid = requireUid(request.auth);
  const institutionId = await assertActiveInstitutionAdmin(uid);

  const { providerId, tiers } = request.data as { providerId: string; tiers?: unknown };
  const providerPriv = await getPrivateProfile(providerId);
  if (!providerPriv || providerPriv.institutionId !== institutionId) {
    throw new HttpsError(
      "permission-denied",
      "This Sarthi isn't affiliated with your institution."
    );
  }

  const providerRef = db.collection("providers").doc(providerId);
  const providerSnap = await providerRef.get();
  if (!providerSnap.exists) throw new HttpsError("not-found", "Sarthi profile not found.");
  const verifiedSkillTiers = tiersToGrant(tiers, providerSnap.data() as any);

  const institutionDoc = await db.collection("institutions").doc(institutionId).get();
  const institutionName = (institutionDoc.data()?.name as string | undefined) ?? "your institution";

  await providerRef.update({
    verificationTier: "verified_by_institution",
    verifiedInstitutionName: institutionName,
    verifiedSkillTiers,
  });

  logger.info("verifySarthi", { providerId, institutionId, verifiedSkillTiers });
  return { status: "verified" };
});

/**
 * The super admin verifies an independent Sarthi (no institution affiliation)
 * for the skill tiers they choose. This is the slower, more substantive gate.
 * Sets verificationTier to ashray-verified and records the verified tiers;
 * verifiedInstitutionName stays null, since the "Verified by Ashray" badge
 * depends on the tier alone.
 */
export const verifyIndependentSarthi = onCall(async (request) => {
  const uid = requireUid(request.auth);
  await assertActiveSuperAdmin(uid);

  const { providerId, tiers } = request.data as { providerId: string; tiers?: unknown };
  const providerPriv = await getPrivateProfile(providerId);
  if (!providerPriv || providerPriv.institutionId) {
    throw new HttpsError(
      "failed-precondition",
      "This Sarthi is affiliated with an institution, so their own institution admin verifies them, not the super admin."
    );
  }

  const providerRef = db.collection("providers").doc(providerId);
  const providerSnap = await providerRef.get();
  if (!providerSnap.exists) throw new HttpsError("not-found", "Sarthi profile not found.");
  const verifiedSkillTiers = tiersToGrant(tiers, providerSnap.data() as any);

  await providerRef.update({
    verificationTier: "verified_by_ashray",
    verifiedSkillTiers,
  });

  logger.info("verifyIndependentSarthi", { providerId, verifiedSkillTiers });
  return { status: "verified" };
});

// --- Escalations (view only; there is no resolve action) ---

interface EscalationSummary {
  escalationId: string;
  requestId: string;
  requesterName: string;
  previousProviderName: string;
  cancelledByRole: string;
  reason: string;
  createdAt: string;
}

async function buildEscalationSummaries(docs: FirebaseFirestore.QueryDocumentSnapshot[]) {
  const requesterIds = docs.map((d) => d.data().requesterId as string);
  const providerIds = docs.map((d) => d.data().previousProviderId as string);
  const names = await displayNamesFor([...new Set([...requesterIds, ...providerIds])]);

  const summaries: EscalationSummary[] = docs.map((d) => {
    const data = d.data();
    return {
      escalationId: d.id,
      requestId: data.requestId,
      requesterName: names[data.requesterId] ?? "Unknown",
      previousProviderName: names[data.previousProviderId] ?? "Unknown",
      cancelledByRole: data.cancelledByRole,
      reason: data.reason,
      createdAt: data.createdAt,
    };
  });
  return summaries;
}

export const getEscalations = onCall(async (request) => {
  const uid = requireUid(request.auth);
  const pub = await getPublicUser(uid);

  if (pub?.role === "super_admin") {
    await assertActiveSuperAdmin(uid);
    const snap = await db
      .collection("escalations")
      .where("target", "==", "super_admin")
      .get();
    return { escalations: await buildEscalationSummaries(snap.docs) };
  }

  const institutionId = await assertActiveInstitutionAdmin(uid);
  const snap = await db
    .collection("escalations")
    .where("target", "==", "institution_admin")
    .where("institutionId", "==", institutionId)
    .get();
  return { escalations: await buildEscalationSummaries(snap.docs) };
});

// --- Reported message threads (institution admin only) ---

interface ReportedThreadSummary {
  requestId: string;
  requesterName: string;
  providerName: string;
  reportedByName: string;
  reportReason: string | null;
  reportedAt: string | null;
}

export const getReportedThreads = onCall(async (request) => {
  const uid = requireUid(request.auth);
  const institutionId = await assertActiveInstitutionAdmin(uid);

  const institutionUids = new Set(await getUidsForInstitution(institutionId));

  const snap = await db.collection("requests").where("reportStatus", "==", "reported").get();
  const scoped = snap.docs.filter((d) => {
    const data = d.data() as RequestDoc;
    return (
      data.institutionId === institutionId ||
      institutionUids.has(data.requesterId) ||
      (data.selectedProviderIds ?? []).some((id) => institutionUids.has(id))
    );
  });

  const requesterIds = scoped.map((d) => (d.data() as RequestDoc).requesterId);
  const providerIds = scoped.flatMap((d) => (d.data() as RequestDoc).selectedProviderIds ?? []);
  const reporterIds = scoped
    .map((d) => d.data().reportedByUserId as string | null)
    .filter((id): id is string => !!id);
  const names = await displayNamesFor([
    ...new Set([...requesterIds, ...providerIds, ...reporterIds]),
  ]);

  const threads: ReportedThreadSummary[] = scoped.map((d) => {
    const data = d.data() as RequestDoc & { reportedByUserId: string | null };
    return {
      requestId: d.id,
      requesterName: names[data.requesterId] ?? "Unknown",
      providerName:
        (data.selectedProviderIds ?? []).length === 0
          ? "n/a"
          : (data.selectedProviderIds ?? []).map((id) => names[id] ?? "Unknown").join(", "),
      reportedByName: data.reportedByUserId ? names[data.reportedByUserId] ?? "Unknown" : "Unknown",
      reportReason: data.reportReason,
      reportedAt: data.reportedAt,
    };
  });

  return { threads };
});

/**
 * Approve or dismiss. Both outcomes only move reportStatus to reviewed, with an
 * outcome flag for the audit trail. No further moderation action (blocking a
 * user, for example) is built, and dispute resolution is out of scope.
 */
export const reviewReportedThread = onCall(async (request) => {
  const uid = requireUid(request.auth);
  const institutionId = await assertActiveInstitutionAdmin(uid);

  const { requestId, action } = request.data as {
    requestId: string;
    action: "approve" | "dismiss";
  };

  const requestRef = db.collection("requests").doc(requestId);
  const snap = await requestRef.get();
  if (!snap.exists) throw new HttpsError("not-found", "Request not found.");
  const data = snap.data() as RequestDoc;

  const institutionUids = new Set(await getUidsForInstitution(institutionId));
  const inScope =
    data.institutionId === institutionId ||
    institutionUids.has(data.requesterId) ||
    (data.selectedProviderIds ?? []).some((id) => institutionUids.has(id));
  if (!inScope) {
    throw new HttpsError("permission-denied", "This thread isn't in your institution's scope.");
  }

  await requestRef.update({
    reportStatus: "reviewed",
    reportOutcome: action === "approve" ? "approved" : "dismissed",
    reportReviewedByUserId: uid,
    reportReviewedAt: new Date().toISOString(),
  });

  return { status: "reviewed" };
});

// --- Super admin: institution admin approval ---

interface PendingInstitutionAdmin {
  uid: string;
  displayName: string;
  pendingInstitutionName: string;
}

export const getPendingInstitutionAdmins = onCall(async (request) => {
  const uid = requireUid(request.auth);
  await assertActiveSuperAdmin(uid);

  const pendingSnap = await db.collection("users").where("role", "==", "institution_admin").get();
  const results: PendingInstitutionAdmin[] = [];

  for (const doc of pendingSnap.docs) {
    const priv = await getPrivateProfile(doc.id);
    if (priv?.verificationStatus === "pending_verification") {
      results.push({
        uid: doc.id,
        displayName: (doc.data() as PublicUserDoc).profile?.displayName ?? "Unknown",
        pendingInstitutionName: priv.pendingInstitutionName ?? "(no name given)",
      });
    }
  }
  return { pending: results };
});

/**
 * Approve: creates the real /institutions/{id} document from the organisation
 * name the admin typed at signup, links the admin's own private document to it,
 * and sets verificationStatus to active. Reject: sets verificationStatus to
 * rejected.
 */
export const respondToInstitutionAdminSignup = onCall(async (request) => {
  const uid = requireUid(request.auth);
  await assertActiveSuperAdmin(uid);

  const { targetUid, approve } = request.data as { targetUid: string; approve: boolean };

  const targetPrivateRef = db
    .collection("users")
    .doc(targetUid)
    .collection("private")
    .doc("profile");
  const targetPriv = await getPrivateProfile(targetUid);
  if (!targetPriv || targetPriv.verificationStatus !== "pending_verification") {
    throw new HttpsError("failed-precondition", "This account isn't awaiting approval.");
  }

  if (!approve) {
    await targetPrivateRef.update({
      verificationStatus: "rejected",
      pendingInstitutionName: null,
    });
    return { status: "rejected" };
  }

  const institutionRef = db.collection("institutions").doc();
  const batch = db.batch();
  batch.set(institutionRef, {
    name: targetPriv.pendingInstitutionName ?? "Unnamed institution",
    adminIds: [targetUid],
    verifiedProviders: [],
    verifiedRequesters: [],
    helplineNumber: null,
  });
  batch.update(targetPrivateRef, {
    verificationStatus: "active",
    institutionId: institutionRef.id,
    pendingInstitutionName: null,
  });
  await batch.commit();

  logger.info("respondToInstitutionAdminSignup: approved", {
    targetUid,
    institutionId: institutionRef.id,
  });
  return { status: "approved", institutionId: institutionRef.id };
});
