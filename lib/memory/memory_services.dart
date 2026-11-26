/// In-memory implementations of the four Firebase-backed services. Each one
/// implements the real class, so screens keep calling the same methods and the
/// answers come from [MemoryStore] instead of Firebase.
library;

import "dart:io";

import "../core/availability_window.dart";
import "../core/coverage_zones.dart";
import "../models/admin_dashboard_models.dart";
import "../models/browse_models.dart";
import "../models/enums.dart";
import "../models/institution_model.dart";
import "../models/message_model.dart";
import "../models/provider_model.dart";
import "../models/sarthi_request_model.dart";
import "../models/user_model.dart";
import "../services/auth_service.dart";
import "../services/firestore_service.dart";
import "../services/push_service.dart";
import "../services/session_user.dart";
import "../services/storage_service.dart";
import "memory_store.dart";

class MemoryAuthService implements AuthService {
  final MemoryStore _store;

  MemoryAuthService(this._store);

  @override
  Stream<SessionUser?> get authStateChanges => _store.authStream();

  @override
  SessionUser? get currentUser {
    final uid = _store.currentUid;
    return uid == null ? null : SessionUser(uid);
  }

  @override
  Future<AshrayUser> signUp({
    required String email,
    required String password,
    required String displayName,
    required UserRole role,
    String? institutionId,
    String? pendingInstitutionName,
  }) =>
      _store.signUp(
        email: email,
        password: password,
        displayName: displayName,
        role: role,
        institutionId: institutionId,
        pendingInstitutionName: pendingInstitutionName,
      );

  @override
  Future<AshrayUser> signIn({
    required String email,
    required String password,
  }) =>
      _store.signIn(email: email, password: password);

  @override
  Future<void> signOut() => _store.signOut();
}

class MemoryStorageService implements StorageService {
  /// Nothing is uploaded; the picked file is ignored.
  @override
  Future<String> uploadDisabilityCertificate({
    required String uid,
    required File file,
    required String filename,
  }) async =>
      "memory://disability_certs/$uid/$filename";

  @override
  Future<String> uploadSarthiCredential({
    required String uid,
    required File file,
    required String filename,
  }) async =>
      "memory://sarthi_credentials/$uid/$filename";
}

class MemoryPushService implements PushService {
  @override
  Future<void> initialize() async {}

  @override
  Future<void> registerTokenForUser(String uid) async {}
}

class MemoryFirestoreService implements FirestoreService {
  final MemoryStore _store;

  MemoryFirestoreService(this._store);

  // --- Streams ---

  @override
  Stream<AshrayUser?> streamUser(String uid) =>
      _store.watch(() => _store.userById(uid));

  @override
  Stream<AshrayUserPrivate?> streamCurrentUserPrivate(String uid) =>
      _store.watch(() => _store.privateById(uid));

  @override
  Stream<SarthiProvider?> streamProviderByUserId(String uid) =>
      _store.watch(() => _store.providerByUserId(uid));

  @override
  Stream<List<SarthiRequest>> streamRequestsForRequester(String requesterId) =>
      _store.watch(() => _store.requestsForRequester(requesterId));

  @override
  Stream<List<SarthiRequest>> streamRequestsForProvider(String providerId) =>
      _store.watch(() => _store.requestsForProvider(providerId));

  @override
  Stream<SarthiRequest?> streamRequest(String requestId) =>
      _store.watch(() => _store.requestById(requestId));

  @override
  Stream<List<Institution>> streamInstitutions() =>
      _store.watch(() => _store.institutions());

  @override
  Stream<Institution?> streamInstitution(String institutionId) =>
      _store.watch(() => _store.institutionById(institutionId));

  @override
  Stream<List<ThreadMessage>> streamMessages(String requestId) =>
      _store.watch(() => _store.messagesFor(requestId));

  // --- Sarthi profile ---

  @override
  Future<void> createProviderProfile(SarthiProvider provider) =>
      _store.createProviderProfile(provider);

  @override
  Future<void> updateProviderProfile({
    required String providerId,
    required List<SupportType> supportTypes,
    required List<CoverageZone> coverageZones,
    required List<AvailabilityWindow> availabilityWindows,
    required String bio,
  }) =>
      _store.updateProviderProfile(
        providerId: providerId,
        supportTypes: supportTypes,
        coverageZones: coverageZones,
        availabilityWindows: availabilityWindows,
        bio: bio,
      );

  @override
  Future<void> setProviderPaused({
    required String providerId,
    required bool paused,
  }) =>
      _store.setProviderPaused(providerId: providerId, paused: paused);

  // --- Requests ---

  @override
  Future<String> submitSarthiRequest({
    required String requesterId,
    required SupportType supportType,
    required CoverageZone coverageZone,
    required DateTime datetime,
  }) =>
      _store.submitRequest(
        requesterId: requesterId,
        supportType: supportType,
        coverageZone: coverageZone,
        datetime: datetime,
      );

  @override
  Future<List<String>> submitInstitutionRequest({
    required SupportType supportType,
    required CoverageZone coverageZone,
    required List<DateTime> datetimes,
    required int slotsNeeded,
    required PoolScope poolScope,
    String? note,
  }) =>
      _store.submitInstitutionRequest(
        supportType: supportType,
        coverageZone: coverageZone,
        datetimes: datetimes,
        slotsNeeded: slotsNeeded,
        poolScope: poolScope,
        note: note,
      );

  @override
  Future<int> countEligibleProviders({
    required SupportType supportType,
    required CoverageZone coverageZone,
  }) =>
      _store.countEligible(
        supportType: supportType,
        coverageZone: coverageZone,
      );

  @override
  Future<OpenRequestsResult> getOpenRequests() => _store.openRequests();

  @override
  Future<void> expressInterest(String requestId) =>
      _store.expressInterest(requestId);

  @override
  Future<void> withdrawInterest(String requestId) =>
      _store.withdrawInterest(requestId);

  @override
  Future<InterestedResult> getInterestedSarthis(String requestId) =>
      _store.interestedSarthis(requestId);

  @override
  Future<void> selectSarthi({
    required String requestId,
    required String providerId,
  }) =>
      _store.selectSarthi(requestId: requestId, providerId: providerId);

  @override
  Future<void> cancelConfirmedRequest({
    required String requestId,
    required String cancelledByUserId,
  }) =>
      _store.cancelRequest(
        requestId: requestId,
        cancelledByUserId: cancelledByUserId,
      );

  @override
  Future<void> sendMessage({
    required String requestId,
    required String senderId,
    required String text,
  }) =>
      _store.sendMessage(requestId: requestId, senderId: senderId, text: text);

  @override
  Future<void> reportThread({
    required String requestId,
    required String reportedByUserId,
    required String reason,
  }) =>
      _store.reportThread(
        requestId: requestId,
        reportedByUserId: reportedByUserId,
        reason: reason,
      );

  // --- Admin dashboards ---

  @override
  Future<DashboardSummary> getInstitutionDashboard() => _store.dashboard();

  @override
  Future<List<RosterEntry>> getProviderRoster() => _store.roster();

  @override
  Future<void> verifySarthi(String providerId, List<SkillTier> tiers) =>
      _store.verifySarthi(providerId, tiers);

  @override
  Future<void> verifyIndependentSarthi(
    String providerId,
    List<SkillTier> tiers,
  ) =>
      _store.verifyIndependentSarthi(providerId, tiers);

  @override
  Future<List<EscalationSummary>> getEscalations() => _store.escalations();

  @override
  Future<List<ReportedThreadSummary>> getReportedThreads() =>
      _store.reportedThreads();

  @override
  Future<void> reviewReportedThread({
    required String requestId,
    required bool approve,
  }) =>
      _store.reviewReportedThread(requestId: requestId, approve: approve);

  @override
  Future<List<PendingInstitutionAdmin>> getPendingInstitutionAdmins() =>
      _store.pendingInstitutionAdmins();

  @override
  Future<void> respondToInstitutionAdminSignup({
    required String targetUid,
    required bool approve,
  }) =>
      _store.respondToInstitutionAdminSignup(
        targetUid: targetUid,
        approve: approve,
      );
}
