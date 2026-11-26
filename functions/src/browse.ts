import { onCall, HttpsError } from "firebase-functions/v2/https";
import { onSchedule } from "firebase-functions/v2/scheduler";
import * as logger from "firebase-functions/logger";

import admin, { db } from "./firebaseAdmin";
import { assertActiveInstitutionAdmin } from "./admin";
import {
  assessFit,
  canSee,
  FitAssessment,
  InterestedCandidate,
  isVerifiedFor,
  offeredTiers,
  ProviderWithId,
  rankInterested,
} from "./matching";
import { sendPushToUser } from "./push";
import { wallClockNow } from "./time";
import {
  MAX_DATES_PER_SUBMISSION,
  MAX_NOTE_LENGTH,
  MAX_SLOTS_PER_REQUEST,
  PoolScope,
  ProviderDoc,
  RequestDoc,
  SUPPORT_TYPES,
  SupportType,
  VERIFICATION_GATE_ACTIVATED_AT,
} from "./types";

// --- Shared helpers ---

function requireUid(auth: { uid: string } | undefined): string {
  if (!auth) throw new HttpsError("unauthenticated", "Sign in required.");
  return auth.uid;
}

function assertSupportType(value: unknown): SupportType {
  if (typeof value !== "string" || !SUPPORT_TYPES.includes(value as SupportType)) {
    throw new HttpsError("invalid-argument", "Unknown kind of support.");
  }
  return value as SupportType;
}

function assertZone(value: unknown): string {
  if (typeof value !== "string" || value.trim() === "") {
    throw new HttpsError("invalid-argument", "A location is required.");
  }
  return value;
}

/** Parses a wall-clock ISO string and insists it is still in the future. */
function parseFutureDatetime(value: unknown): Date {
  if (typeof value !== "string") {
    throw new HttpsError("invalid-argument", "A date and time are required.");
  }
  const parsed = new Date(value);
  if (Number.isNaN(parsed.getTime())) {
    throw new HttpsError("invalid-argument", "That date and time couldn't be read.");
  }
  if (parsed.getTime() <= wallClockNow().getTime()) {
    throw new HttpsError("invalid-argument", "Please choose a time that hasn't passed yet.");
  }
  return parsed;
}

async function getPublicRole(uid: string): Promise<string | undefined> {
  const doc = await db.collection("users").doc(uid).get();
  return (doc.data() as { role?: string } | undefined)?.role;
}

async function getInstitutionIdOf(uid: string): Promise<string | null> {
  const doc = await db.collection("users").doc(uid).collection("private").doc("profile").get();
  return ((doc.data() as { institutionId?: string | null } | undefined)?.institutionId ?? null);
}

async function getProviderWithId(uid: string): Promise<ProviderWithId | null> {
  const snap = await db.collection("providers").doc(uid).get();
  if (!snap.exists) return null;
  return { id: snap.id, ...(snap.data() as ProviderDoc) };
}

async function displayNameOf(uid: string): Promise<string> {
  const doc = await db.collection("users").doc(uid).get();
  const data = doc.data() as { profile?: { displayName?: string } } | undefined;
  return data?.profile?.displayName ?? "Someone";
}

function slotsRemaining(data: RequestDoc): number {
  return Math.max(0, data.slotsNeeded - data.selectedProviderIds.length);
}

/** Older documents may lack the newer array fields, so read them defensively. */
function normalized(data: RequestDoc): RequestDoc {
  return {
    ...data,
    slotsNeeded: data.slotsNeeded ?? 1,
    selectedProviderIds: data.selectedProviderIds ?? [],
    interestedProviderIds: data.interestedProviderIds ?? [],
    excludedProviderIds: data.excludedProviderIds ?? [],
  };
}

function newRequestDoc(fields: {
  requesterId: string;
  origin: "individual" | "institution";
  institutionId: string | null;
  institutionName: string | null;
  supportType: SupportType;
  datetime: string;
  coverageZone: string;
  slotsNeeded: number;
  poolScope: PoolScope;
  note: string | null;
}): RequestDoc {
  return {
    ...fields,
    status: "open",
    selectedProviderIds: [],
    interestedProviderIds: [],
    excludedProviderIds: [],
    reportStatus: "none",
    reportedByUserId: null,
    reportedAt: null,
    reportReason: null,
    reportOutcome: null,
    reportReviewedByUserId: null,
    reportReviewedAt: null,
    completedAt: null,
  };
}

// --- submitSarthiRequest (individual) ---
// Publishes an individual request to the board. Nothing is matched or
// offered: Sarthis browse and express interest, and the requester picks.
export const submitSarthiRequest = onCall(async (request) => {
  const uid = requireUid(request.auth);

  const data = request.data as {
    requesterId: string;
    supportType: unknown;
    coverageZone: unknown;
    datetime: unknown;
  };

  if (uid !== data.requesterId) {
    throw new HttpsError("permission-denied", "requesterId must match the caller.");
  }
  if ((await getPublicRole(uid)) !== "requester") {
    throw new HttpsError("permission-denied", "Only a requester account can raise this kind of request.");
  }

  const supportType = assertSupportType(data.supportType);
  const coverageZone = assertZone(data.coverageZone);
  parseFutureDatetime(data.datetime);

  const institutionId = await getInstitutionIdOf(uid);
  const requestRef = db.collection("requests").doc();
  await requestRef.set(
    newRequestDoc({
      requesterId: uid,
      origin: "individual",
      institutionId,
      institutionName: null,
      supportType,
      datetime: data.datetime as string,
      coverageZone,
      slotsNeeded: 1,
      poolScope: "open",
      note: null,
    })
  );

  logger.info("submitSarthiRequest", { requestId: requestRef.id });
  return { requestId: requestRef.id, status: "open" };
});

// --- submitInstitutionRequest ---
// An institution admin raises a need on behalf of the institution: N
// volunteers across one or more dates. One request document is created per
// date, so each date fills, confirms, expires and escalates on its own.
export const submitInstitutionRequest = onCall(async (request) => {
  const uid = requireUid(request.auth);
  const institutionId = await assertActiveInstitutionAdmin(uid);

  const data = request.data as {
    supportType: unknown;
    coverageZone: unknown;
    datetimes: unknown;
    slotsNeeded: unknown;
    poolScope: unknown;
    note?: unknown;
  };

  const supportType = assertSupportType(data.supportType);
  const coverageZone = assertZone(data.coverageZone);

  if (!Array.isArray(data.datetimes) || data.datetimes.length === 0) {
    throw new HttpsError("invalid-argument", "Add at least one date.");
  }
  if (data.datetimes.length > MAX_DATES_PER_SUBMISSION) {
    throw new HttpsError(
      "invalid-argument",
      `You can add up to ${MAX_DATES_PER_SUBMISSION} dates at a time.`
    );
  }
  const datetimes = data.datetimes.map((d) => {
    parseFutureDatetime(d);
    return d as string;
  });

  const slotsNeeded = data.slotsNeeded;
  if (
    typeof slotsNeeded !== "number" ||
    !Number.isInteger(slotsNeeded) ||
    slotsNeeded < 1 ||
    slotsNeeded > MAX_SLOTS_PER_REQUEST
  ) {
    throw new HttpsError(
      "invalid-argument",
      `Volunteers needed must be a whole number from 1 to ${MAX_SLOTS_PER_REQUEST}.`
    );
  }

  if (data.poolScope !== "open" && data.poolScope !== "institution_only") {
    throw new HttpsError("invalid-argument", "Choose who can see this request.");
  }
  const poolScope = data.poolScope as PoolScope;

  let note: string | null = null;
  if (typeof data.note === "string" && data.note.trim() !== "") {
    note = data.note.trim();
    if (note.length > MAX_NOTE_LENGTH) {
      throw new HttpsError("invalid-argument", `Keep the note under ${MAX_NOTE_LENGTH} characters.`);
    }
  }

  const institutionDoc = await db.collection("institutions").doc(institutionId).get();
  const institutionName = (institutionDoc.data()?.name as string | undefined) ?? "An institution";

  const batch = db.batch();
  const requestIds: string[] = [];
  for (const datetime of datetimes) {
    const ref = db.collection("requests").doc();
    requestIds.push(ref.id);
    batch.set(
      ref,
      newRequestDoc({
        requesterId: uid,
        origin: "institution",
        institutionId,
        institutionName,
        supportType,
        datetime,
        coverageZone,
        slotsNeeded,
        poolScope,
        note,
      })
    );
  }
  await batch.commit();

  logger.info("submitInstitutionRequest", { institutionId, count: requestIds.length });
  return { requestIds };
});

// --- countEligibleProviders ---
// Read-only preview for the "N Sarthis in this area" line while a requester is
// still filling in the form. It deliberately ignores the time: the date and
// time are not chosen yet at that step, and an availability check against a
// stand-in moment would show a misleadingly low number.
export const countEligibleProviders = onCall(async (request) => {
  requireUid(request.auth);

  const data = request.data as { supportType: unknown; coverageZone: unknown };
  const supportType = assertSupportType(data.supportType);
  const coverageZone = assertZone(data.coverageZone);

  const snap = await db.collection("providers").get();
  let count = 0;
  for (const doc of snap.docs) {
    const p = { id: doc.id, ...(doc.data() as ProviderDoc) };
    if (p.paused) continue;
    if (!p.supportTypes.includes(supportType)) continue;
    if (!p.coverageZones.includes(coverageZone)) continue;
    if (
      !canSee(p, null, "open", null, [], VERIFICATION_GATE_ACTIVATED_AT)
    ) {
      continue;
    }
    count += 1;
  }
  return { count };
});

// --- getOpenRequests (the Sarthi board) ---
// Everything a Sarthi can browse: open requests that still need someone and
// that their pool scope allows, annotated with how well each fits them. This
// runs server-side, like the admin dashboards, so a requester's identity is
// never exposed to every Sarthi and no Firestore rule has to be loosened to
// let clients read other people's requests.
interface BoardEntry {
  requestId: string;
  origin: string;
  supportType: string;
  datetime: string;
  coverageZone: string;
  institutionName: string | null;
  note: string | null;
  slotsNeeded: number;
  slotsFilled: number;
  interestCount: number;
  interested: boolean;
  fit: FitAssessment;
  canExpressInterest: boolean;
}

export const getOpenRequests = onCall(async (request) => {
  const uid = requireUid(request.auth);

  const provider = await getProviderWithId(uid);
  if (!provider) {
    throw new HttpsError("permission-denied", "A Sarthi profile is required to browse requests.");
  }
  const providerInstitutionId = await getInstitutionIdOf(uid);

  const snap = await db.collection("requests").where("status", "==", "open").get();
  const nowWall = wallClockNow().getTime();
  const paused = provider.paused ?? false;

  const entries: BoardEntry[] = [];
  for (const doc of snap.docs) {
    const data = normalized(doc.data() as RequestDoc);

    if (new Date(data.datetime).getTime() <= nowWall) continue;
    if (slotsRemaining(data) === 0) continue;
    if (data.selectedProviderIds.includes(uid)) continue;
    if (
      !canSee(
        provider,
        providerInstitutionId,
        data.poolScope ?? "open",
        data.institutionId,
        data.excludedProviderIds,
        VERIFICATION_GATE_ACTIVATED_AT
      )
    ) {
      continue;
    }

    const fit = assessFit(provider, data.supportType, data.coverageZone, new Date(data.datetime));
    const isInstitution = data.origin === "institution";
    entries.push({
      requestId: doc.id,
      origin: data.origin ?? "individual",
      supportType: data.supportType,
      datetime: data.datetime,
      coverageZone: data.coverageZone,
      institutionName: isInstitution ? data.institutionName : null,
      note: isInstitution ? data.note : null,
      slotsNeeded: data.slotsNeeded,
      slotsFilled: data.selectedProviderIds.length,
      interestCount: data.interestedProviderIds.length,
      interested: data.interestedProviderIds.includes(uid),
      fit,
      canExpressInterest: fit.level !== "unlikely" && !paused,
    });
  }

  const order = { strong: 0, possible: 1, unlikely: 2 } as const;
  entries.sort((a, b) => {
    const byFit = order[a.fit.level] - order[b.fit.level];
    if (byFit !== 0) return byFit;
    return new Date(a.datetime).getTime() - new Date(b.datetime).getTime();
  });

  return { requests: entries, paused };
});

// --- expressInterest / withdrawInterest ---
export const expressInterest = onCall(async (request) => {
  const uid = requireUid(request.auth);
  const { requestId } = request.data as { requestId: string };

  const provider = await getProviderWithId(uid);
  if (!provider) {
    throw new HttpsError("permission-denied", "A Sarthi profile is required to respond to requests.");
  }
  if (provider.paused) {
    throw new HttpsError(
      "failed-precondition",
      "You're paused right now. Resume to respond to requests."
    );
  }
  const providerInstitutionId = await getInstitutionIdOf(uid);

  const requestRef = db.collection("requests").doc(requestId);
  const outcome = await db.runTransaction(async (tx) => {
    const snap = await tx.get(requestRef);
    if (!snap.exists) throw new HttpsError("not-found", "Request not found.");
    const data = normalized(snap.data() as RequestDoc);

    if (data.status !== "open" || slotsRemaining(data) === 0) {
      throw new HttpsError("failed-precondition", "This request isn't looking for anyone any more.");
    }
    if (new Date(data.datetime).getTime() <= wallClockNow().getTime()) {
      throw new HttpsError("failed-precondition", "This request's time has already passed.");
    }
    if (data.selectedProviderIds.includes(uid)) {
      throw new HttpsError("failed-precondition", "You've already been picked for this one.");
    }
    if (
      !canSee(
        provider,
        providerInstitutionId,
        data.poolScope ?? "open",
        data.institutionId,
        data.excludedProviderIds,
        VERIFICATION_GATE_ACTIVATED_AT
      )
    ) {
      throw new HttpsError("permission-denied", "This request isn't available to you.");
    }

    const fit = assessFit(provider, data.supportType, data.coverageZone, new Date(data.datetime));
    if (fit.level === "unlikely") {
      throw new HttpsError(
        "failed-precondition",
        "This needs something outside what your profile offers. Update your profile if you do offer it."
      );
    }

    if (data.interestedProviderIds.includes(uid)) {
      return { requesterId: data.requesterId, alreadyInterested: true };
    }

    tx.update(requestRef, {
      interestedProviderIds: admin.firestore.FieldValue.arrayUnion(uid),
    });
    return { requesterId: data.requesterId, alreadyInterested: false };
  });

  if (!outcome.alreadyInterested) {
    await sendPushToUser(
      outcome.requesterId,
      "A Sarthi is interested",
      "Someone is willing to help with your request. Tap to see who.",
      { requestId, type: "interest" }
    );
  }
  return { status: "interested" };
});

export const withdrawInterest = onCall(async (request) => {
  const uid = requireUid(request.auth);
  const { requestId } = request.data as { requestId: string };

  const requestRef = db.collection("requests").doc(requestId);
  await db.runTransaction(async (tx) => {
    const snap = await tx.get(requestRef);
    if (!snap.exists) throw new HttpsError("not-found", "Request not found.");
    const data = normalized(snap.data() as RequestDoc);

    if (data.selectedProviderIds.includes(uid)) {
      throw new HttpsError(
        "failed-precondition",
        "You've already been picked for this one. Cancel the match instead."
      );
    }
    if (!data.interestedProviderIds.includes(uid)) return;

    tx.update(requestRef, {
      interestedProviderIds: admin.firestore.FieldValue.arrayRemove(uid),
    });
  });
  return { status: "withdrawn" };
});

// --- getInterestedSarthis ---
// For whoever raised the request (a requester, or the institution admin for an
// institution request): the Sarthis who raised their hand, best fit first,
// with enough detail about each to choose between them.
interface InterestedEntry {
  providerId: string;
  displayName: string;
  bio: string;
  supportTypes: string[];
  skillTiers: string[];
  verifiedSkillTiers: string[];
  verifiedForRequestedTier: boolean;
  verificationTier: string;
  verifiedInstitutionName: string | null;
  reliabilityScore: number;
  fit: FitAssessment;
}

export const getInterestedSarthis = onCall(async (request) => {
  const uid = requireUid(request.auth);
  const { requestId } = request.data as { requestId: string };

  const snap = await db.collection("requests").doc(requestId).get();
  if (!snap.exists) throw new HttpsError("not-found", "Request not found.");
  const data = normalized(snap.data() as RequestDoc);

  if (data.requesterId !== uid) {
    throw new HttpsError("permission-denied", "Only whoever raised this request can see who's interested.");
  }

  const moment = new Date(data.datetime);
  const providers = await Promise.all(data.interestedProviderIds.map(getProviderWithId));
  const names = await Promise.all(data.interestedProviderIds.map(displayNameOf));

  const rows: Array<{ entry: InterestedEntry; candidate: InterestedCandidate }> = [];
  providers.forEach((p, i) => {
    if (!p) return; // profile deleted since they raised their hand
    const fit = assessFit(p, data.supportType, data.coverageZone, moment);
    const verifiedForRequestedTier = isVerifiedFor(p, data.supportType);
    const entry: InterestedEntry = {
      providerId: p.id,
      displayName: names[i],
      bio: p.bio ?? "",
      supportTypes: p.supportTypes,
      skillTiers: offeredTiers(p.supportTypes),
      verifiedSkillTiers: p.verifiedSkillTiers ?? [],
      verifiedForRequestedTier,
      verificationTier: p.verificationTier,
      verifiedInstitutionName: p.verifiedInstitutionName ?? null,
      reliabilityScore: p.reliabilityScore,
      fit,
    };
    rows.push({
      entry,
      candidate: {
        providerId: p.id,
        fit,
        verifiedForRequestedTier,
        verificationTier: p.verificationTier,
        reliabilityScore: p.reliabilityScore,
      },
    });
  });

  const rankedIds = rankInterested(rows.map((r) => r.candidate)).map((c) => c.providerId);
  const byId = new Map(rows.map((r) => [r.entry.providerId, r.entry]));
  const interested = rankedIds.map((id) => byId.get(id)!);

  return {
    interested,
    slotsNeeded: data.slotsNeeded,
    slotsFilled: data.selectedProviderIds.length,
  };
});

// --- selectSarthi ---
// The one step that commits anyone. Only whoever raised the request can call
// it, and only for a Sarthi who has expressed interest. Picking fills a slot,
// and when every slot is filled the request is confirmed.
export const selectSarthi = onCall(async (request) => {
  const uid = requireUid(request.auth);
  const { requestId, providerId } = request.data as { requestId: string; providerId: string };

  const requestRef = db.collection("requests").doc(requestId);
  const outcome = await db.runTransaction(async (tx) => {
    const snap = await tx.get(requestRef);
    if (!snap.exists) throw new HttpsError("not-found", "Request not found.");
    const data = normalized(snap.data() as RequestDoc);

    if (data.requesterId !== uid) {
      throw new HttpsError("permission-denied", "Only whoever raised this request can pick a Sarthi.");
    }
    if (data.status !== "open" || slotsRemaining(data) === 0) {
      throw new HttpsError("failed-precondition", "This request isn't looking for anyone any more.");
    }
    if (!data.interestedProviderIds.includes(providerId)) {
      throw new HttpsError("failed-precondition", "That Sarthi hasn't expressed interest in this request.");
    }
    if (data.selectedProviderIds.includes(providerId)) {
      throw new HttpsError("failed-precondition", "That Sarthi is already picked.");
    }

    const selected = [...data.selectedProviderIds, providerId];
    const interested = data.interestedProviderIds.filter((id) => id !== providerId);
    const status = selected.length >= data.slotsNeeded ? "confirmed" : "open";

    tx.update(requestRef, {
      selectedProviderIds: selected,
      interestedProviderIds: interested,
      status,
    });
    return { status, slotsFilled: selected.length, slotsNeeded: data.slotsNeeded };
  });

  await sendPushToUser(
    providerId,
    "You've been picked",
    "Someone chose you for a request. Tap to open the conversation.",
    { requestId, type: "selected" }
  );

  logger.info("selectSarthi", { requestId, providerId, status: outcome.status });
  return outcome;
});

// --- expireUnfilledRequests (scheduled) ---
// The only clock in the system. A request that reaches its own date while still
// open, including a multi-volunteer one only partly filled, becomes `unmet`.
// The institution dashboard's unmet-demand figure counts these. There is no
// per-Sarthi timeout.
//
// It queries on status alone and filters the date in memory, so no composite
// index is needed. That is fine at this project's scale.
export const expireUnfilledRequests = onSchedule("every 30 minutes", async () => {
  const nowWall = wallClockNow().getTime();
  const openSnap = await db.collection("requests").where("status", "==", "open").get();

  const overdue = openSnap.docs.filter(
    (d) => new Date((d.data() as RequestDoc).datetime).getTime() <= nowWall
  );
  logger.info("expireUnfilledRequests: overdue", { count: overdue.length });

  for (const doc of overdue) {
    const expiredRequesterId = await db.runTransaction(async (tx) => {
      const snap = await tx.get(doc.ref);
      const data = snap.data() as RequestDoc | undefined;
      // Re-check inside the transaction: the request may have been filled or
      // withdrawn between the query above and this write.
      if (!data || data.status !== "open") return null;
      if (new Date(data.datetime).getTime() > nowWall) return null;
      tx.update(doc.ref, { status: "unmet" });
      return data.requesterId;
    });

    if (expiredRequesterId) {
      await sendPushToUser(
        expiredRequesterId,
        "Your request wasn't filled in time",
        "No Sarthi was confirmed before the date. Open the app for next steps.",
        { requestId: doc.id, type: "unmet" }
      );
    }
  }
});
