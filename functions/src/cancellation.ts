import { onCall, HttpsError } from "firebase-functions/v2/https";
import * as logger from "firebase-functions/logger";

import { LATE_CANCELLATION_HOURS, RequestDoc } from "./types";
import { sendPushToUser } from "./push";
import { wallClockNow } from "./time";
import admin, { db } from "./firebaseAdmin";

interface PublicUserDoc {
  role: string;
}

interface PrivateUserDoc {
  institutionId: string | null;
}

/**
 * Cancels a request that already has someone picked, or is still open. Either
 * side may call it, and what happens depends on who:
 *
 *  - Whoever raised the request (the requester, or the institution admin for an
 *    institution request) is withdrawing it: status becomes cancelled and every
 *    picked Sarthi is told.
 *
 *  - A picked Sarthi is stepping back: they are removed from the selection and
 *    added to excludedProviderIds so the request never reappears on their
 *    board, the slot reopens, and the request goes back to `open` so other
 *    Sarthis can raise their hand, including anyone who already had before the
 *    pick. A system message in the thread tells the requester what happened.
 *
 * The read, the permission checks and the write happen in one transaction so
 * two concurrent cancels cannot both pass the status check before either
 * writes.
 *
 * A Sarthi stepping back less than LATE_CANCELLATION_HOURS before the request
 * creates an Escalation record, routed to the request's institution if it has
 * one and to the super admin otherwise, because that is the case where the
 * requester is genuinely at risk. A requester withdrawing never escalates,
 * since nobody is left stranded by that.
 */
export const cancelConfirmedRequest = onCall(async (request) => {
  const auth = request.auth;
  if (!auth) throw new HttpsError("unauthenticated", "Sign in required.");

  const { requestId, cancelledByUserId } = request.data as {
    requestId: string;
    cancelledByUserId: string;
  };

  if (auth.uid !== cancelledByUserId) {
    throw new HttpsError("permission-denied", "cancelledByUserId must match the caller.");
  }

  const requestRef = db.collection("requests").doc(requestId);

  const outcome = await db.runTransaction(async (tx) => {
    const snap = await tx.get(requestRef);
    if (!snap.exists) throw new HttpsError("not-found", "Request not found.");
    const raw = snap.data() as RequestDoc;
    const data: RequestDoc = {
      ...raw,
      selectedProviderIds: raw.selectedProviderIds ?? [],
      excludedProviderIds: raw.excludedProviderIds ?? [],
    };

    const isOwner = cancelledByUserId === data.requesterId;
    const isPickedSarthi = data.selectedProviderIds.includes(cancelledByUserId);
    if (!isOwner && !isPickedSarthi) {
      throw new HttpsError(
        "permission-denied",
        "Only whoever raised this request or a picked Sarthi can cancel it."
      );
    }
    if (data.status !== "open" && data.status !== "confirmed") {
      throw new HttpsError("failed-precondition", "This request can't be cancelled any more.");
    }

    if (isOwner) {
      tx.update(requestRef, { status: "cancelled" });
      return {
        kind: "withdrawn" as const,
        status: "cancelled" as const,
        requesterId: data.requesterId,
        datetime: data.datetime,
        institutionId: data.institutionId ?? null,
        notifyProviderIds: data.selectedProviderIds,
      };
    }

    tx.update(requestRef, {
      status: "open",
      selectedProviderIds: data.selectedProviderIds.filter((id) => id !== cancelledByUserId),
      excludedProviderIds: [...data.excludedProviderIds, cancelledByUserId],
    });

    // A system message in the thread so everyone on it can see why the request is
    // open again. It has no senderId, which is what marks it as a system notice
    // (see ThreadMessage.isSystemMessage on the client and onMessageCreated, which
    // gives it a distinct push).
    const systemMessageRef = requestRef.collection("messages").doc();
    tx.set(systemMessageRef, {
      senderId: null,
      type: "system",
      text:
        data.slotsNeeded > 1
          ? "A Sarthi has stepped back. A spot is open again."
          : "Your Sarthi has stepped back. Your request is open again.",
      sentAt: admin.firestore.FieldValue.serverTimestamp(),
    });

    return {
      kind: "stepped_back" as const,
      status: "open" as const,
      requesterId: data.requesterId,
      datetime: data.datetime,
      institutionId: data.institutionId ?? null,
      notifyProviderIds: [] as string[],
    };
  });

  if (outcome.kind === "withdrawn") {
    await Promise.all(
      outcome.notifyProviderIds.map((uid) =>
        sendPushToUser(
          uid,
          "Request withdrawn",
          "The request you were picked for has been withdrawn.",
          { requestId, type: "withdrawn" }
        )
      )
    );
  } else {
    // Compare against wall-clock time, not Date.now(); see time.ts for why
    // Date.now() would be off by 5.5 hours here.
    const hoursUntilRequest =
      (new Date(outcome.datetime).getTime() - wallClockNow().getTime()) / 3600000;
    if (hoursUntilRequest < LATE_CANCELLATION_HOURS) {
      await createEscalation(
        outcome.requesterId,
        outcome.institutionId,
        requestId,
        cancelledByUserId
      );
    }
  }

  logger.info("cancelConfirmedRequest", { requestId, outcome: outcome.kind, cancelledByUserId });
  return { status: outcome.status };
});

async function createEscalation(
  requesterId: string,
  requestInstitutionId: string | null,
  requestId: string,
  cancelledByUserId: string
) {
  // The request's own institutionId (set at submit time) wins; older requests
  // fall back to the requester's private profile.
  let institutionId = requestInstitutionId;
  if (!institutionId) {
    const requesterPrivateDoc = await db
      .collection("users")
      .doc(requesterId)
      .collection("private")
      .doc("profile")
      .get();
    institutionId = (requesterPrivateDoc.data() as PrivateUserDoc | undefined)?.institutionId ?? null;
  }

  const cancellerDoc = await db.collection("users").doc(cancelledByUserId).get();
  const cancellerRole = (cancellerDoc.data() as PublicUserDoc | undefined)?.role ?? "sarthi";

  await db.collection("escalations").add({
    requestId,
    requesterId,
    previousProviderId: cancelledByUserId,
    cancelledByUserId,
    cancelledByRole: cancellerRole,
    target: institutionId ? "institution_admin" : "super_admin",
    institutionId,
    reason: "late_cancellation",
    status: "open",
    createdAt: new Date().toISOString(),
  });
}
