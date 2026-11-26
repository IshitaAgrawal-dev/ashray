import "package:cloud_firestore/cloud_firestore.dart";
import "package:cloud_functions/cloud_functions.dart";

import "../core/coverage_zones.dart";
import "../core/availability_window.dart";
import "../models/admin_dashboard_models.dart";
import "../models/browse_models.dart";
import "../models/enums.dart";
import "../models/institution_model.dart";
import "../models/message_model.dart";
import "../models/provider_model.dart";
import "../models/sarthi_request_model.dart";
import "../models/user_model.dart";

/// Firestore access for the app: live streams for the UI and callable Cloud
/// Functions for anything that changes a request.
///
/// All SarthiRequest state transitions (publishing, expressing interest,
/// picking a Sarthi, cancelling) run server-side in functions/src/browse.ts
/// and are never written directly by the client. That keeps the guarantee
/// that two conflicting actions cannot both succeed in one place, and keeps
/// the security rules simple because clients do not need broad read access
/// to /providers.
class FirestoreService {
  final FirebaseFirestore _firestore;
  final FirebaseFunctions _functions;

  FirestoreService({FirebaseFirestore? firestore, FirebaseFunctions? functions})
      : _firestore = firestore ?? FirebaseFirestore.instance,
        _functions = functions ?? FirebaseFunctions.instance;

  // --- Reads -----------------------------------------------------------

  Stream<AshrayUser?> streamUser(String uid) {
    return _firestore.collection("users").doc(uid).snapshots().map(
          (doc) => doc.exists ? AshrayUser.fromMap(uid, doc.data()!) : null,
        );
  }

  /// The private profile document (phone, institutionId, fcmToken,
  /// verificationStatus). It is only meaningful for the signed-in user reading
  /// their own document, since the rules block reading anyone else's. There is
  /// deliberately no method to look up another user's private profile.
  Stream<AshrayUserPrivate?> streamCurrentUserPrivate(String uid) {
    return _firestore
        .collection("users")
        .doc(uid)
        .collection("private")
        .doc("profile")
        .snapshots()
        .map(
          (doc) => doc.exists ? AshrayUserPrivate.fromMap(uid, doc.data()!) : null,
        );
  }

  Stream<SarthiProvider?> streamProviderByUserId(String uid) {
    return _firestore
        .collection("providers")
        .where("userId", isEqualTo: uid)
        .limit(1)
        .snapshots()
        .map(
          (snap) => snap.docs.isEmpty
              ? null
              : SarthiProvider.fromMap(snap.docs.first.id, snap.docs.first.data()),
        );
  }

  /// Active requests for the requester home screen, most recent first.
  Stream<List<SarthiRequest>> streamRequestsForRequester(String requesterId) {
    return _firestore
        .collection("requests")
        .where("requesterId", isEqualTo: requesterId)
        .orderBy("datetime", descending: true)
        .snapshots()
        .map(
          (snap) => snap.docs
              .map((d) => SarthiRequest.fromMap(d.id, d.data()))
              .toList(),
        );
  }

  /// Every request this Sarthi has been picked for, soonest first. A Sarthi can
  /// only read requests they were picked for (see firestore.rules), so this is
  /// their confirmed list; requests they have only raised a hand for come from
  /// getOpenRequests. Filtering and sorting happen here instead of in the query
  /// so no composite index is needed.
  Stream<List<SarthiRequest>> streamRequestsForProvider(String providerId) {
    return _firestore
        .collection("requests")
        .where("selectedProviderIds", arrayContains: providerId)
        .snapshots()
        .map((snap) {
      final requests = snap.docs
          .map((d) => SarthiRequest.fromMap(d.id, d.data()))
          .where((r) =>
              r.status == RequestStatus.confirmed ||
              r.status == RequestStatus.open)
          .toList();
      requests.sort((a, b) => a.datetime.compareTo(b.datetime));
      return requests;
    });
  }

  /// Live document for a single request. The Meet Your Sarthi and message
  /// thread screens use it to react to status changes while they are open.
  Stream<SarthiRequest?> streamRequest(String requestId) {
    return _firestore.collection("requests").doc(requestId).snapshots().map(
          (doc) => doc.exists ? SarthiRequest.fromMap(doc.id, doc.data()!) : null,
        );
  }

  /// Institutions offered by the optional picker at signup. Institution
  /// documents are created when a super admin approves an institution admin
  /// account (see respondToInstitutionAdminSignup).
  Stream<List<Institution>> streamInstitutions() {
    return _firestore.collection("institutions").snapshots().map(
          (snap) => snap.docs.map((d) => Institution.fromMap(d.id, d.data())).toList(),
        );
  }

  /// A single institution, used by the helpline lookup on the unmet-request
  /// state for an affiliated requester.
  Stream<Institution?> streamInstitution(String institutionId) {
    return _firestore.collection("institutions").doc(institutionId).snapshots().map(
          (doc) => doc.exists ? Institution.fromMap(doc.id, doc.data()!) : null,
        );
  }

  /// Real-time message thread for a request, oldest first.
  Stream<List<ThreadMessage>> streamMessages(String requestId) {
    return _firestore
        .collection("requests")
        .doc(requestId)
        .collection("messages")
        .orderBy("sentAt")
        .snapshots()
        .map(
          (snap) =>
              snap.docs.map((d) => ThreadMessage.fromMap(d.id, d.data())).toList(),
        );
  }

  // --- Writes that don't change request state --------------------------

  Future<void> createProviderProfile(SarthiProvider provider) {
    return _firestore
        .collection("providers")
        .doc(provider.id)
        .set(provider.toMap());
  }

  /// Edits to the Sarthi's own profile: what they offer, where, when and their
  /// intro. Verification fields are deliberately absent because the rules freeze
  /// them against client writes.
  Future<void> updateProviderProfile({
    required String providerId,
    required List<SupportType> supportTypes,
    required List<CoverageZone> coverageZones,
    required List<AvailabilityWindow> availabilityWindows,
    required String bio,
  }) {
    return _firestore.collection("providers").doc(providerId).update({
      "supportTypes": supportTypes.map((t) => t.wireValue).toList(),
      "coverageZones": coverageZones.map((z) => z.wireValue).toList(),
      "availabilityWindows": availabilityWindows.map((w) => w.toMap()).toList(),
      "bio": bio,
    });
  }

  Future<void> setProviderPaused({
    required String providerId,
    required bool paused,
  }) {
    return _firestore.collection("providers").doc(providerId).update({
      "paused": paused,
    });
  }

  // --- Writes that change request state, routed through Cloud Functions ---

  /// Publishes an individual request to the Sarthi board and returns its id.
  /// Nothing is matched or offered; Sarthis respond and the requester picks.
  Future<String> submitSarthiRequest({
    required String requesterId,
    required SupportType supportType,
    required CoverageZone coverageZone,
    required DateTime datetime,
  }) async {
    final callable = _functions.httpsCallable("submitSarthiRequest");
    final result = await callable.call<Map<String, dynamic>>({
      "requesterId": requesterId,
      "supportType": supportType.wireValue,
      "coverageZone": coverageZone.wireValue,
      "datetime": datetime.toIso8601String(),
    });
    return result.data["requestId"] as String;
  }

  /// Institution admin only. Raises a need for [slotsNeeded] volunteers on each
  /// of [datetimes], creating one request per date, and returns the new ids.
  Future<List<String>> submitInstitutionRequest({
    required SupportType supportType,
    required CoverageZone coverageZone,
    required List<DateTime> datetimes,
    required int slotsNeeded,
    required PoolScope poolScope,
    String? note,
  }) async {
    final callable = _functions.httpsCallable("submitInstitutionRequest");
    final result = await callable.call<Map<String, dynamic>>({
      "supportType": supportType.wireValue,
      "coverageZone": coverageZone.wireValue,
      "datetimes": datetimes.map((d) => d.toIso8601String()).toList(),
      "slotsNeeded": slotsNeeded,
      "poolScope": poolScope.wireValue,
      "note": note,
    });
    return List<String>.from(result.data["requestIds"] as List);
  }

  /// Preview count for the "N Sarthis in this area" line shown while the
  /// requester is still filling in the form: Sarthis who offer this kind of
  /// support in this zone. It ignores time, which has not been chosen yet at
  /// that step. A preview, not a reservation.
  Future<int> countEligibleProviders({
    required SupportType supportType,
    required CoverageZone coverageZone,
  }) async {
    final callable = _functions.httpsCallable("countEligibleProviders");
    final result = await callable.call<Map<String, dynamic>>({
      "supportType": supportType.wireValue,
      "coverageZone": coverageZone.wireValue,
    });
    return result.data["count"] as int;
  }

  // --- Sarthi board ------------------------------------------------------

  /// Open requests this Sarthi can see, best fit first, each annotated
  /// with how well it suits them.
  Future<OpenRequestsResult> getOpenRequests() async {
    final callable = _functions.httpsCallable("getOpenRequests");
    final result = await callable.call<Map<String, dynamic>>();
    return OpenRequestsResult.fromJson(Map<String, dynamic>.from(result.data));
  }

  Future<void> expressInterest(String requestId) async {
    final callable = _functions.httpsCallable("expressInterest");
    await callable.call<Map<String, dynamic>>({"requestId": requestId});
  }

  Future<void> withdrawInterest(String requestId) async {
    final callable = _functions.httpsCallable("withdrawInterest");
    await callable.call<Map<String, dynamic>>({"requestId": requestId});
  }

  /// For the person who raised the request: the Sarthis who raised their
  /// hand, best fit first.
  Future<InterestedResult> getInterestedSarthis(String requestId) async {
    final callable = _functions.httpsCallable("getInterestedSarthis");
    final result = await callable.call<Map<String, dynamic>>({"requestId": requestId});
    return InterestedResult.fromJson(Map<String, dynamic>.from(result.data));
  }

  /// The person who raised the request picks one of the interested Sarthis.
  /// This is the only step that commits anyone.
  Future<void> selectSarthi({
    required String requestId,
    required String providerId,
  }) async {
    final callable = _functions.httpsCallable("selectSarthi");
    await callable.call<Map<String, dynamic>>({
      "requestId": requestId,
      "providerId": providerId,
    });
  }

  /// Cancels a request. The effect depends on the caller: whoever raised the
  /// request is withdrawing it, while a picked Sarthi is stepping back, which
  /// reopens the request for others. The Cloud Function decides which, and
  /// creates an escalation record for a late step-back.
  Future<void> cancelConfirmedRequest({
    required String requestId,
    required String cancelledByUserId,
  }) async {
    final callable = _functions.httpsCallable("cancelConfirmedRequest");
    await callable.call<Map<String, dynamic>>({
      "requestId": requestId,
      "cancelledByUserId": cancelledByUserId,
    });
  }

  /// Sends a message in a request's thread. Messages live in a subcollection
  /// under the request document. Sending is a plain client write, restricted by
  /// the rules to the request's participants, rather than a Cloud Function call
  /// because it is not a request state transition. A Firestore trigger
  /// (functions/src/index.ts) picks up each new message and sends the FCM push
  /// to the other party.
  ///
  /// sentAt uses FieldValue.serverTimestamp() instead of the client clock so a
  /// device with a wrong clock cannot disturb ordering. Firestore resolves it to
  /// null on the client's own optimistic snapshot until the server value
  /// arrives; ThreadMessage.fromMap handles that case.
  Future<void> sendMessage({
    required String requestId,
    required String senderId,
    required String text,
  }) {
    return _firestore
        .collection("requests")
        .doc(requestId)
        .collection("messages")
        .add({
      "senderId": senderId,
      "text": text,
      "type": "user",
      "sentAt": FieldValue.serverTimestamp(),
    });
  }

  /// Flags the thread for admin review. Goes through a Cloud Function because
  /// writes to /requests are otherwise server-only.
  Future<void> reportThread({
    required String requestId,
    required String reportedByUserId,
    required String reason,
  }) async {
    final callable = _functions.httpsCallable("reportThread");
    await callable.call<Map<String, dynamic>>({
      "requestId": requestId,
      "reportedByUserId": reportedByUserId,
      "reason": reason,
    });
  }

  // --- Institution and super admin dashboards ---
  // These callables are pull-based, with no live Firestore streams. They work
  // the same for an institution admin (scoped to their own institution) and a
  // super admin (cross-institution or independent-only, depending on the
  // action). The server derives which from the caller's identity and never
  // from anything the client passes.

  Future<DashboardSummary> getInstitutionDashboard() async {
    final callable = _functions.httpsCallable("getInstitutionDashboard");
    final result = await callable.call<Map<String, dynamic>>();
    return DashboardSummary.fromJson(Map<String, dynamic>.from(result.data));
  }

  Future<List<RosterEntry>> getProviderRoster() async {
    final callable = _functions.httpsCallable("getProviderRoster");
    final result = await callable.call<Map<String, dynamic>>();
    final roster = (result.data["roster"] as List)
        .map((e) => RosterEntry.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
    return roster;
  }

  /// Institution admin only. Verifies a Sarthi affiliated with their own
  /// institution; the server checks the affiliation.
  Future<void> verifySarthi(String providerId, List<SkillTier> tiers) async {
    final callable = _functions.httpsCallable("verifySarthi");
    await callable.call<Map<String, dynamic>>({
      "providerId": providerId,
      "tiers": tiers.map((t) => t.wireValue).toList(),
    });
  }

  /// Super admin only. Verifies an independent Sarthi.
  Future<void> verifyIndependentSarthi(
    String providerId,
    List<SkillTier> tiers,
  ) async {
    final callable = _functions.httpsCallable("verifyIndependentSarthi");
    await callable.call<Map<String, dynamic>>({
      "providerId": providerId,
      "tiers": tiers.map((t) => t.wireValue).toList(),
    });
  }

  Future<List<EscalationSummary>> getEscalations() async {
    final callable = _functions.httpsCallable("getEscalations");
    final result = await callable.call<Map<String, dynamic>>();
    return (result.data["escalations"] as List)
        .map((e) => EscalationSummary.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  /// Institution admin only; not part of the super admin's scoped actions.
  Future<List<ReportedThreadSummary>> getReportedThreads() async {
    final callable = _functions.httpsCallable("getReportedThreads");
    final result = await callable.call<Map<String, dynamic>>();
    return (result.data["threads"] as List)
        .map((e) => ReportedThreadSummary.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  Future<void> reviewReportedThread({
    required String requestId,
    required bool approve,
  }) async {
    final callable = _functions.httpsCallable("reviewReportedThread");
    await callable.call<Map<String, dynamic>>({
      "requestId": requestId,
      "action": approve ? "approve" : "dismiss",
    });
  }

  Future<List<PendingInstitutionAdmin>> getPendingInstitutionAdmins() async {
    final callable = _functions.httpsCallable("getPendingInstitutionAdmins");
    final result = await callable.call<Map<String, dynamic>>();
    return (result.data["pending"] as List)
        .map((e) => PendingInstitutionAdmin.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  Future<void> respondToInstitutionAdminSignup({
    required String targetUid,
    required bool approve,
  }) async {
    final callable = _functions.httpsCallable("respondToInstitutionAdminSignup");
    await callable.call<Map<String, dynamic>>({
      "targetUid": targetUid,
      "approve": approve,
    });
  }
}
