import * as admin from "firebase-admin";

// Every other file imports `db` and `admin` from here instead of calling
// admin.initializeApp() itself. Module imports are fully evaluated before the
// importing module's own top-level code runs, so whichever file loads first,
// initializeApp() here always completes before any file calls
// admin.firestore(). That avoids a "default app does not exist" crash that
// depended on file load order.
if (!admin.apps.length) {
  admin.initializeApp();
}

export const db = admin.firestore();
export default admin;
