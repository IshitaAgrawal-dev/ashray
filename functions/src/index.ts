import { onCall, HttpsError } from "firebase-functions/v2/https";
import { onDocumentCreated } from "firebase-functions/v2/firestore";

import { sendPushToUser } from "./push";
import { db } from "./firebaseAdmin";
import { RequestDoc } from "./types";

// --- Browse and suggest ---
// See browse.ts and the README.
export {
  submitSarthiRequest,
  submitInstitutionRequest,
  countEligibleProviders,
  getOpenRequests,
  expressInterest,
  withdrawInterest,
  getInterestedSarthis,
  selectSarthi,
  expireUnfilledRequests,
} from "./browse";

// --- Cancellation ---
export { cancelConfirmedRequest } from "./cancellation";

// --- Institution and super admin dashboards ---
export {
  getInstitutionDashboard,
  getProviderRoster,
  verifySarthi,
  verifyIndependentSarthi,
  getEscalations,
  getReportedThreads,
  reviewReportedThread,
  getPendingInstitutionAdmins,
  respondToInstitutionAdminSignup,
} from "./admin";

/** Requester plus every picked Sarthi: the people on a request's thread. */
function participantsOf(data: RequestDoc): string[] {
  return [data.requesterId, ...(data.selectedProviderIds ?? [])];
}

// reportThread: flag a thread for review. It goes through a function because
// writes to /requests are otherwise server-only.
export const reportThread = onCall(async (request) => {
  const auth = request.auth;
  if (!auth) throw new HttpsError("unauthenticated", "Sign in required.");

  const { requestId, reportedByUserId, reason } = request.data as {
    requestId: string;
    reportedByUserId: string;
    reason: string;
  };

  if (auth.uid !== reportedByUserId) {
    throw new HttpsError("permission-denied", "reportedByUserId must match the caller.");
  }

  const requestRef = db.collection("requests").doc(requestId);
  const snap = await requestRef.get();
  if (!snap.exists) throw new HttpsError("not-found", "Request not found.");
  const data = snap.data() as RequestDoc;

  if (!participantsOf(data).includes(reportedByUserId)) {
    throw new HttpsError("permission-denied", "Only a participant in this thread can report it.");
  }

  await requestRef.update({
    reportStatus: "reported",
    reportedByUserId,
    reportedAt: new Date().toISOString(),
    reportReason: reason || null,
  });

  return { status: "reported" };
});

// New-message push: fires for every message added to a request's thread. A
// user message notifies everyone on the thread except the sender (one other
// person for an individual request, the whole group for a multi-volunteer
// institution request). A system notice, such as "a Sarthi has stepped back"
// from cancellation.ts, has no senderId to compare against, and generic "New
// message" copy would be worse than the notice text itself. It therefore gets
// its own title and body and goes to the requester, who is the party a
// reopened request matters to.
export const onMessageCreated = onDocumentCreated(
  "requests/{requestId}/messages/{messageId}",
  async (event) => {
    const snap = event.data;
    if (!snap) return;
    const message = snap.data() as { senderId: string | null; text: string; type?: string };
    const requestId = event.params.requestId;

    const requestSnap = await db.collection("requests").doc(requestId).get();
    if (!requestSnap.exists) return;
    const data = requestSnap.data() as RequestDoc;

    if (message.type === "system") {
      await sendPushToUser(data.requesterId, "Match update", message.text, {
        requestId,
        type: "system_notice",
      });
      return;
    }

    const recipients = participantsOf(data).filter((uid) => uid !== message.senderId);
    if (recipients.length === 0) return;

    const preview = message.text.length > 80 ? `${message.text.slice(0, 80)}...` : message.text;
    await Promise.all(
      recipients.map((uid) =>
        sendPushToUser(uid, "New message", preview, { requestId, type: "new_message" })
      )
    );
  }
);
