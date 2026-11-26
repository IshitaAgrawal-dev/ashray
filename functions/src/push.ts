import * as logger from "firebase-functions/logger";

import admin, { db } from "./firebaseAdmin";

/**
 * Looks up a user's fcmToken (kept current by lib/services/push_service.dart)
 * and sends a notification-payload push. It does nothing if the user has no
 * token yet (never registered, or permission denied): push is a courtesy and
 * no request's correctness depends on it.
 */
export async function sendPushToUser(
  uid: string,
  title: string,
  body: string,
  data: Record<string, string> = {}
): Promise<void> {
  // fcmToken lives on the private profile document, not the public
  // /users/{uid} one. The Admin SDK bypasses rules, so the read works either
  // way; only the path differs.
  const privateDoc = await db
    .collection("users")
    .doc(uid)
    .collection("private")
    .doc("profile")
    .get();
  const token = privateDoc.data()?.fcmToken as string | undefined;
  if (!token) {
    logger.info("sendPushToUser: no fcmToken on file, skipping", { uid });
    return;
  }

  try {
    await admin.messaging().send({
      token,
      notification: { title, body },
      data,
      android: { priority: "high" },
      apns: { payload: { aps: { sound: "default" } } },
    });
  } catch (err) {
    // A stale or unregistered token should not fail the caller's real work
    // (confirming a match, sending a message). Log it and move on.
    logger.warn("sendPushToUser: send failed", { uid, err: String(err) });
  }
}
