/// In-memory stand-in for the Firebase backend, selected with
/// BACKEND=memory (see memory_config.dart).
///
/// All state lives in memory. Nothing is sent anywhere or persisted, and it
/// resets when the app is closed. The rules deliberately mirror
/// functions/src/browse.ts, cancellation.ts and admin.ts, and fit and ranking
/// reuse the
/// real MatchingEngine, so the screens behave as they do against the deployed
/// functions.
library;

import "dart:async";

import "../core/availability_window.dart";
import "../core/coverage_zones.dart";
import "../matching/matching_engine.dart";
import "../models/admin_dashboard_models.dart";
import "../models/browse_models.dart";
import "../models/enums.dart";
import "../models/escalation_model.dart";
import "../models/institution_model.dart";
import "../models/message_model.dart";
import "../models/provider_model.dart";
import "../models/sarthi_request_model.dart";
import "../models/user_model.dart";
import "../services/session_user.dart";

/// An error whose message is safe to show to the user as-is.
class StoreException implements Exception {
  final String message;

  StoreException(this.message);

  @override
  String toString() => message;
}

/// A pre-seeded account that can sign in.
class SeedAccount {
  final String uid;
  final String email;
  final String password;
  final String name;
  final UserRole role;
  final String blurb;

  const SeedAccount({
    required this.uid,
    required this.email,
    required this.password,
    required this.name,
    required this.role,
    required this.blurb,
  });
}

class _Credentials {
  final String uid;
  final String password;

  const _Credentials(this.uid, this.password);
}

class MemoryStore {
  MemoryStore() {
    _seed();
  }

  static const institutionId = "seed-inst-spmc";
  static const institutionName = "Shyama Prasad Mukherji College";

  static const requesterAccount = SeedAccount(
    uid: "seed-requester",
    email: "aarav.mehta@example.com",
    password: "ashray123",
    name: "Aarav Mehta",
    role: UserRole.requester,
    blurb: "Needs a scribe for an exam. Raise a request, then pick a Sarthi.",
  );

  static const priyaAccount = SeedAccount(
    uid: "seed-sarthi-priya",
    email: "priya.sharma@example.com",
    password: "ashray123",
    name: "Priya Sharma",
    role: UserRole.sarthi,
    blurb: "Scribe and notetaker around DU. Browse the board, raise your hand.",
  );

  static const rohanAccount = SeedAccount(
    uid: "seed-sarthi-rohan",
    email: "rohan.verma@example.com",
    password: "ashray123",
    name: "Rohan Verma",
    role: UserRole.sarthi,
    blurb: "Interpreter and companion. See requests that suit a different Sarthi.",
  );

  static const samtaAccount = SeedAccount(
    uid: "seed-inst-admin",
    email: "samta@spmc.example.com",
    password: "ashray123",
    name: "SAMTA",
    role: UserRole.institutionAdmin,
    blurb: "Accessibility cell of Shyama Prasad Mukherji College.",
  );

  static const superAdminAccount = SeedAccount(
    uid: "seed-super-admin",
    email: "admin@ashray.example.com",
    password: "ashray123",
    name: "Ashray Admin",
    role: UserRole.superAdmin,
    blurb: "Approves institutions and verifies independent Sarthis.",
  );

  static const accounts = <SeedAccount>[
    requesterAccount,
    priyaAccount,
    rohanAccount,
    samtaAccount,
    superAdminAccount,
  ];

  // --- Plumbing ---

  final _changes = StreamController<void>.broadcast();
  final _authChanges = StreamController<SessionUser?>.broadcast();
  final List<Timer> _timers = [];
  bool _disposed = false;
  int _counter = 0;

  /// Whoever is signed in right now, or null.
  String? currentUid;

  final Map<String, AshrayUser> _users = {};
  final Map<String, AshrayUserPrivate> _privates = {};
  final Map<String, _Credentials> _credentials = {};
  final Map<String, SarthiProvider> _providers = {};
  final Map<String, SarthiRequest> _requests = {};
  final Map<String, List<ThreadMessage>> _messages = {};
  final Map<String, Institution> _institutions = {};
  final Map<String, Escalation> _escalations = {};

  /// The seeded Sarthis. Only these raise their hand on their own when the
  /// seeded requester publishes a new request.
  final Set<String> _simulatedSarthiIds = {};

  void dispose() {
    _disposed = true;
    for (final t in _timers) {
      t.cancel();
    }
    _changes.close();
    _authChanges.close();
  }

  void _notify() {
    if (!_disposed) _changes.add(null);
  }

  String _nextId(String prefix) => "$prefix-${++_counter}";

  /// Emits the current value now, and again after every change.
  Stream<T> watch<T>(T Function() read) {
    late StreamController<T> controller;
    StreamSubscription<void>? sub;
    controller = StreamController<T>(
      onListen: () {
        controller.add(read());
        sub = _changes.stream.listen((_) => controller.add(read()));
      },
      onCancel: () => sub?.cancel(),
    );
    return controller.stream;
  }

  Stream<SessionUser?> authStream() {
    late StreamController<SessionUser?> controller;
    StreamSubscription<SessionUser?>? sub;
    controller = StreamController<SessionUser?>(
      onListen: () {
        controller.add(_session());
        sub = _authChanges.stream.listen(controller.add);
      },
      onCancel: () => sub?.cancel(),
    );
    return controller.stream;
  }

  SessionUser? _session() {
    final uid = currentUid;
    return uid == null ? null : SessionUser(uid);
  }

  Future<void> _pause([int ms = 250]) =>
      Future<void>.delayed(Duration(milliseconds: ms));

  String get _me {
    final uid = currentUid;
    if (uid == null) throw StoreException("Please log in again.");
    return uid;
  }

  // --- Seed data ---

  DateTime _at(int daysFromNow, int hour, [int minute = 0]) {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day + daysFromNow, hour, minute);
  }

  List<AvailabilityWindow> _everyDay(int fromHour, int toHour) => [
        for (var day = 1; day <= 7; day++)
          AvailabilityWindow(
            weekday: day,
            startMinute: fromHour * 60,
            endMinute: toHour * 60,
          ),
      ];

  List<AvailabilityWindow> _weekdays(int fromHour, int toHour) => [
        for (var day = 1; day <= 5; day++)
          AvailabilityWindow(
            weekday: day,
            startMinute: fromHour * 60,
            endMinute: toHour * 60,
          ),
      ];

  void _addUser(
    String uid,
    String name,
    UserRole role, {
    String? email,
    String? password,
    String? instId,
    VerificationStatus status = VerificationStatus.active,
    String? pendingName,
  }) {
    _users[uid] = AshrayUser(
      id: uid,
      role: role,
      profile: UserProfile(displayName: name),
    );
    _privates[uid] = AshrayUserPrivate(
      uid: uid,
      verificationStatus: status,
      institutionId: instId,
      pendingInstitutionName: pendingName,
    );
    if (email != null && password != null) {
      _credentials[email.toLowerCase()] = _Credentials(uid, password);
    }
  }

  void _addRequest(SarthiRequest r) => _requests[r.id] = r;

  void _seed() {
    _institutions[institutionId] = const Institution(
      id: institutionId,
      name: institutionName,
      adminIds: ["seed-inst-admin"],
      helplineNumber: "1800-123-4567",
    );

    // Accounts that can sign in.
    _addUser(
      requesterAccount.uid,
      requesterAccount.name,
      UserRole.requester,
      email: requesterAccount.email,
      password: requesterAccount.password,
      instId: institutionId,
    );
    _addUser(
      priyaAccount.uid,
      priyaAccount.name,
      UserRole.sarthi,
      email: priyaAccount.email,
      password: priyaAccount.password,
      instId: institutionId,
    );
    _addUser(
      rohanAccount.uid,
      rohanAccount.name,
      UserRole.sarthi,
      email: rohanAccount.email,
      password: rohanAccount.password,
    );

    // A third Sarthi, so there is someone else to choose between.
    _addUser("seed-sarthi-meera", "Meera Iyer", UserRole.sarthi);

    // Other people who have raised requests (names only).
    _addUser("seed-other-kabir", "Kabir Singh", UserRole.requester);
    _addUser("seed-other-ananya", "Ananya Rao", UserRole.requester,
        instId: institutionId);
    _addUser("seed-other-vikram", "Vikram Nair", UserRole.requester);
    _addUser(
      samtaAccount.uid,
      samtaAccount.name,
      UserRole.institutionAdmin,
      email: samtaAccount.email,
      password: samtaAccount.password,
      instId: institutionId,
    );
    _addUser(
      superAdminAccount.uid,
      superAdminAccount.name,
      UserRole.superAdmin,
      email: superAdminAccount.email,
      password: superAdminAccount.password,
    );

    // An institution admin who signed up and is waiting for the super admin.
    _addUser(
      "seed-pending-admin",
      "Neha Kapoor",
      UserRole.institutionAdmin,
      email: "neha.kapoor@example.com",
      password: "ashray123",
      status: VerificationStatus.pendingVerification,
      pendingName: "Northfield College Accessibility Cell",
    );

    // A Sarthi affiliated with the institution who has not been verified yet.
    _addUser("seed-sarthi-karan", "Karan Malhotra", UserRole.sarthi,
        instId: institutionId);

    final longAgo = DateTime.now().subtract(const Duration(days: 60));

    _providers[priyaAccount.uid] = SarthiProvider(
      id: priyaAccount.uid,
      userId: priyaAccount.uid,
      coverageZones: const [
        CoverageZone.duNorthCampus,
        CoverageZone.karolBagh,
        CoverageZone.connaughtPlace,
      ],
      availabilityWindows: _everyDay(9, 20),
      reliabilityScore: 4.9,
      verificationTier: VerificationTier.verifiedByInstitution,
      supportTypes: const [SupportType.scribe, SupportType.notetaker],
      createdAt: longAgo,
      bio: "Final-year English student at DU. I've scribed for six exams "
          "and I write clearly and quickly. Patient with any pace.",
      verifiedInstitutionName: institutionName,
      verifiedSkillTiers: const [SkillTier.transcription],
    );

    _providers["seed-sarthi-meera"] = SarthiProvider(
      id: "seed-sarthi-meera",
      userId: "seed-sarthi-meera",
      coverageZones: const [
        CoverageZone.duNorthCampus,
        CoverageZone.noidaSector62,
        CoverageZone.noidaSector18,
      ],
      availabilityWindows: _weekdays(10, 16),
      reliabilityScore: 4.6,
      verificationTier: VerificationTier.unverified,
      supportTypes: const [SupportType.scribe, SupportType.readingAssistant],
      createdAt: longAgo,
      bio: "Commerce graduate. Happy to read questions aloud and write "
          "answers word for word.",
    );

    _providers[rohanAccount.uid] = SarthiProvider(
      id: rohanAccount.uid,
      userId: rohanAccount.uid,
      coverageZones: const [
        CoverageZone.duNorthCampus,
        CoverageZone.saket,
        CoverageZone.dwarka,
      ],
      availabilityWindows: _everyDay(8, 22),
      reliabilityScore: 4.7,
      verificationTier: VerificationTier.verifiedByAshray,
      supportTypes: const [SupportType.interpreter, SupportType.companion],
      createdAt: longAgo,
      bio: "ISL interpreter with four years of classroom experience. "
          "Also glad to accompany you to and from exam centres.",
      verifiedSkillTiers: const [
        SkillTier.interpretation,
        SkillTier.facilitation,
      ],
    );

    _providers["seed-sarthi-karan"] = SarthiProvider(
      id: "seed-sarthi-karan",
      userId: "seed-sarthi-karan",
      coverageZones: const [
        CoverageZone.duSouthCampus,
        CoverageZone.duNorthCampus,
      ],
      availabilityWindows: _everyDay(10, 18),
      reliabilityScore: 4.5,
      verificationTier: VerificationTier.unverified,
      supportTypes: const [SupportType.readingAssistant, SupportType.companion],
      createdAt: longAgo,
      bio: "Second-year student and NSS volunteer. Comfortable reading aloud "
          "and accompanying candidates to the exam hall.",
    );

    _simulatedSarthiIds.addAll([
      priyaAccount.uid,
      "seed-sarthi-meera",
      rohanAccount.uid,
      "seed-sarthi-karan",
    ]);

    // The seeded requester already has one request out, with two Sarthis waiting
    // to be picked, so the picking flow can be exercised straight away.
    _addRequest(SarthiRequest(
      id: "seed-req-aarav-1",
      requesterId: requesterAccount.uid,
      institutionId: institutionId,
      supportType: SupportType.scribe,
      datetime: _at(1, 11),
      coverageZone: CoverageZone.duNorthCampus,
      status: RequestStatus.open,
      interestedProviderIds: [priyaAccount.uid, "seed-sarthi-meera"],
    ));

    // Requests from other people, for the Sarthi board.
    _addRequest(SarthiRequest(
      id: "seed-req-kabir",
      requesterId: "seed-other-kabir",
      supportType: SupportType.interpreter,
      datetime: _at(3, 10),
      coverageZone: CoverageZone.duNorthCampus,
      status: RequestStatus.open,
    ));
    _addRequest(SarthiRequest(
      id: "seed-req-ananya",
      requesterId: "seed-other-ananya",
      institutionId: institutionId,
      supportType: SupportType.notetaker,
      datetime: _at(2, 15),
      coverageZone: CoverageZone.karolBagh,
      status: RequestStatus.open,
    ));
    _addRequest(SarthiRequest(
      id: "seed-req-vikram",
      requesterId: "seed-other-vikram",
      supportType: SupportType.readingAssistant,
      datetime: _at(4, 12),
      coverageZone: CoverageZone.noidaSector62,
      status: RequestStatus.open,
    ));
    _addRequest(SarthiRequest(
      id: "seed-req-companion",
      requesterId: "seed-other-kabir",
      supportType: SupportType.companion,
      datetime: _at(3, 16),
      coverageZone: CoverageZone.saket,
      status: RequestStatus.open,
    ));
    _addRequest(SarthiRequest(
      id: "seed-req-inst",
      requesterId: "seed-inst-admin",
      origin: RequestOrigin.institution,
      institutionId: institutionId,
      institutionName: institutionName,
      supportType: SupportType.scribe,
      datetime: _at(5, 9, 30),
      coverageZone: CoverageZone.duSouthCampus,
      status: RequestStatus.open,
      slotsNeeded: 3,
      note: "NSS volunteers for the semester exams, Block C",
    ));

    // A request whose date passed with nobody picked, so the unmet state
    // (with the institution helpline) and the dashboard figure have data.
    _addRequest(SarthiRequest(
      id: "seed-req-unmet",
      requesterId: requesterAccount.uid,
      institutionId: institutionId,
      supportType: SupportType.notetaker,
      datetime: _at(-2, 14),
      coverageZone: CoverageZone.duNorthCampus,
      status: RequestStatus.unmet,
    ));

    // A confirmed request, so Rohan has something under "Picked for you"
    // and the fulfilment rate is not zero.
    _addRequest(SarthiRequest(
      id: "seed-req-confirmed",
      requesterId: "seed-other-ananya",
      institutionId: institutionId,
      supportType: SupportType.interpreter,
      datetime: _at(4, 11),
      coverageZone: CoverageZone.saket,
      status: RequestStatus.confirmed,
      selectedProviderIds: [rohanAccount.uid],
    ));

    // A thread that was reported, waiting for the institution admin.
    _addRequest(SarthiRequest(
      id: "seed-req-reported",
      requesterId: "seed-other-ananya",
      institutionId: institutionId,
      supportType: SupportType.companion,
      datetime: _at(6, 10),
      coverageZone: CoverageZone.duSouthCampus,
      status: RequestStatus.confirmed,
      selectedProviderIds: const ["seed-sarthi-karan"],
      reportStatus: ReportStatus.reported,
      reportedByUserId: "seed-other-ananya",
      reportedAt: DateTime.now().subtract(const Duration(days: 1)),
      reportReason: "The messages kept moving off topic.",
    ));

    // Escalations: one for the institution admin, one for the super admin.
    _escalations["seed-esc-1"] = Escalation(
      id: "seed-esc-1",
      requestId: "seed-req-unmet",
      requesterId: requesterAccount.uid,
      previousProviderId: "seed-sarthi-karan",
      cancelledByUserId: "seed-sarthi-karan",
      cancelledByRole: UserRole.sarthi,
      target: EscalationTarget.institutionAdmin,
      institutionId: institutionId,
      reason: "late_cancellation",
      createdAt: DateTime.now().subtract(const Duration(days: 3)),
    );
    _escalations["seed-esc-2"] = Escalation(
      id: "seed-esc-2",
      requestId: "seed-req-vikram",
      requesterId: "seed-other-vikram",
      previousProviderId: rohanAccount.uid,
      cancelledByUserId: rohanAccount.uid,
      cancelledByRole: UserRole.sarthi,
      target: EscalationTarget.superAdmin,
      institutionId: null,
      reason: "late_cancellation",
      createdAt: DateTime.now().subtract(const Duration(days: 1)),
    );
  }

  // --- Auth ---

  Future<AshrayUser> signUp({
    required String email,
    required String password,
    required String displayName,
    required UserRole role,
    String? institutionId,
    String? pendingInstitutionName,
  }) async {
    await _pause();
    final key = email.trim().toLowerCase();
    if (_credentials.containsKey(key)) {
      throw StoreException("That email is already in use.");
    }
    final isAdmin = role == UserRole.institutionAdmin;
    final uid = _nextId("seed-user");
    _users[uid] = AshrayUser(
      id: uid,
      role: role,
      profile: UserProfile(displayName: displayName),
    );
    _privates[uid] = AshrayUserPrivate(
      uid: uid,
      verificationStatus: isAdmin
          ? VerificationStatus.pendingVerification
          : VerificationStatus.active,
      institutionId: institutionId,
      pendingInstitutionName: pendingInstitutionName,
    );
    _credentials[key] = _Credentials(uid, password);
    // A pending institution admin cannot log in until approved.
    if (!isAdmin) _signInAs(uid);
    return _users[uid]!;
  }

  Future<AshrayUser> signIn({
    required String email,
    required String password,
  }) async {
    await _pause();
    final cred = _credentials[email.trim().toLowerCase()];
    if (cred == null || cred.password != password) {
      throw StoreException("Couldn't log you in. Check your details and try again.");
    }
    final private = _privates[cred.uid];
    if (private != null && !private.canLogIn) {
      throw StateError(
        "Your institution account is still waiting for approval. "
        "We'll let you know as soon as it's ready.",
      );
    }
    _signInAs(cred.uid);
    return _users[cred.uid]!;
  }

  void _signInAs(String uid) {
    currentUid = uid;
    if (!_disposed) _authChanges.add(_session());
    _notify();
  }

  Future<void> signOut() async {
    currentUid = null;
    if (!_disposed) _authChanges.add(null);
  }

  // --- Reads ---

  AshrayUser? userById(String uid) => _users[uid];

  AshrayUserPrivate? privateById(String uid) => _privates[uid];

  SarthiProvider? providerByUserId(String uid) {
    for (final p in _providers.values) {
      if (p.userId == uid) return p;
    }
    return null;
  }

  /// Moves requests whose date passed while still open to unmet, the way the
  /// scheduled expireUnfilledRequests function does.
  void _expireOverdue() {
    final now = DateTime.now();
    for (final r in List<SarthiRequest>.of(_requests.values)) {
      if (r.status == RequestStatus.open && !r.datetime.isAfter(now)) {
        _requests[r.id] = _copyRequest(r, status: RequestStatus.unmet);
      }
    }
  }

  List<SarthiRequest> requestsForRequester(String requesterId) {
    _expireOverdue();
    final list = _requests.values
        .where((r) => r.requesterId == requesterId)
        .toList();
    list.sort((a, b) => b.datetime.compareTo(a.datetime));
    return list;
  }

  List<SarthiRequest> requestsForProvider(String providerId) {
    _expireOverdue();
    final list = _requests.values
        .where((r) =>
            r.selectedProviderIds.contains(providerId) &&
            (r.status == RequestStatus.confirmed ||
                r.status == RequestStatus.open))
        .toList();
    list.sort((a, b) => a.datetime.compareTo(b.datetime));
    return list;
  }

  SarthiRequest? requestById(String id) {
    _expireOverdue();
    return _requests[id];
  }

  List<Institution> institutions() => _institutions.values.toList();

  Institution? institutionById(String id) => _institutions[id];

  List<ThreadMessage> messagesFor(String requestId) {
    final list = List<ThreadMessage>.from(_messages[requestId] ?? const []);
    list.sort((a, b) {
      final at = a.sentAt ?? DateTime.now();
      final bt = b.sentAt ?? DateTime.now();
      return at.compareTo(bt);
    });
    return list;
  }

  // --- Sarthi profile ---

  Future<void> createProviderProfile(SarthiProvider provider) async {
    await _pause(150);
    _providers[provider.id] = provider;
    _notify();
  }

  SarthiProvider _copyProvider(
    SarthiProvider p, {
    List<SupportType>? supportTypes,
    List<CoverageZone>? coverageZones,
    List<AvailabilityWindow>? availabilityWindows,
    String? bio,
    bool? paused,
    VerificationTier? verificationTier,
    String? verifiedInstitutionName,
    List<SkillTier>? verifiedSkillTiers,
  }) =>
      SarthiProvider(
        id: p.id,
        userId: p.userId,
        coverageZones: coverageZones ?? p.coverageZones,
        availabilityWindows: availabilityWindows ?? p.availabilityWindows,
        reliabilityScore: p.reliabilityScore,
        verificationTier: verificationTier ?? p.verificationTier,
        supportTypes: supportTypes ?? p.supportTypes,
        createdAt: p.createdAt,
        bio: bio ?? p.bio,
        verifiedInstitutionName: verifiedInstitutionName ?? p.verifiedInstitutionName,
        verifiedSkillTiers: verifiedSkillTiers ?? p.verifiedSkillTiers,
        paused: paused ?? p.paused,
      );

  Future<void> updateProviderProfile({
    required String providerId,
    required List<SupportType> supportTypes,
    required List<CoverageZone> coverageZones,
    required List<AvailabilityWindow> availabilityWindows,
    required String bio,
  }) async {
    await _pause(150);
    final p = _providers[providerId];
    if (p == null) throw StoreException("Profile not found.");
    _providers[providerId] = _copyProvider(
      p,
      supportTypes: supportTypes,
      coverageZones: coverageZones,
      availabilityWindows: availabilityWindows,
      bio: bio,
    );
    _notify();
  }

  Future<void> setProviderPaused({
    required String providerId,
    required bool paused,
  }) async {
    final p = _providers[providerId];
    if (p == null) throw StoreException("Profile not found.");
    _providers[providerId] = _copyProvider(p, paused: paused);
    _notify();
  }

  // --- Requests ---

  SarthiRequest _copyRequest(
    SarthiRequest r, {
    RequestStatus? status,
    List<String>? selected,
    List<String>? interested,
    List<String>? excluded,
    ReportStatus? reportStatus,
    String? reportedBy,
    DateTime? reportedAt,
    String? reportReason,
    ReportOutcome? reportOutcome,
    String? reviewedBy,
    DateTime? reviewedAt,
  }) =>
      SarthiRequest(
        id: r.id,
        requesterId: r.requesterId,
        supportType: r.supportType,
        datetime: r.datetime,
        coverageZone: r.coverageZone,
        status: status ?? r.status,
        origin: r.origin,
        institutionId: r.institutionId,
        institutionName: r.institutionName,
        slotsNeeded: r.slotsNeeded,
        selectedProviderIds: selected ?? r.selectedProviderIds,
        interestedProviderIds: interested ?? r.interestedProviderIds,
        poolScope: r.poolScope,
        note: r.note,
        excludedProviderIds: excluded ?? r.excludedProviderIds,
        reportStatus: reportStatus ?? r.reportStatus,
        reportedByUserId: reportedBy ?? r.reportedByUserId,
        reportedAt: reportedAt ?? r.reportedAt,
        reportReason: reportReason ?? r.reportReason,
        reportOutcome: reportOutcome ?? r.reportOutcome,
        reportReviewedByUserId: reviewedBy ?? r.reportReviewedByUserId,
        reportReviewedAt: reviewedAt ?? r.reportReviewedAt,
        completedAt: r.completedAt,
      );

  Future<String> submitRequest({
    required String requesterId,
    required SupportType supportType,
    required CoverageZone coverageZone,
    required DateTime datetime,
  }) async {
    await _pause(400);
    if (_me != requesterId) {
      throw StoreException("requesterId must match the caller.");
    }
    if (_users[requesterId]?.role != UserRole.requester) {
      throw StoreException("Only a requester account can raise this kind of request.");
    }
    if (!datetime.isAfter(DateTime.now())) {
      throw StoreException("Pick a time in the future.");
    }
    final id = _nextId("seed-req");
    _addRequest(SarthiRequest(
      id: id,
      requesterId: requesterId,
      supportType: supportType,
      datetime: datetime,
      coverageZone: coverageZone,
      status: RequestStatus.open,
      institutionId: _privates[requesterId]?.institutionId,
    ));
    _notify();
    _simulateInterest(id);
    return id;
  }

  /// A few seconds after a new request is published, the seeded Sarthis who suit
  /// it raise their hand. This lets one device exercise the whole flow.
  void _simulateInterest(String requestId) {
    final r = _requests[requestId];
    if (r == null) return;

    final suitable = <String>[];
    for (final id in _simulatedSarthiIds) {
      final p = _providers[id];
      if (p == null || p.paused) continue;
      final fit = MatchingEngine.assessFit(
        provider: p,
        supportType: r.supportType,
        coverageZone: r.coverageZone,
        requestedMoment: r.datetime,
      );
      if (fit.level != FitLevel.unlikely) suitable.add(id);
    }

    for (var i = 0; i < suitable.length && i < 2; i++) {
      final sarthiId = suitable[i];
      _timers.add(Timer(Duration(seconds: 4 + i * 5), () {
        final current = _requests[requestId];
        if (_disposed || current == null) return;
        if (current.status != RequestStatus.open) return;
        if (current.interestedProviderIds.contains(sarthiId)) return;
        _requests[requestId] = _copyRequest(
          current,
          interested: [...current.interestedProviderIds, sarthiId],
        );
        _notify();
      }));
    }
  }

  Future<int> countEligible({
    required SupportType supportType,
    required CoverageZone coverageZone,
  }) async {
    await _pause(150);
    return _providers.values
        .where((p) =>
            !p.paused &&
            p.supportTypes.contains(supportType) &&
            p.coverageZones.contains(coverageZone))
        .length;
  }

  // --- Sarthi board ---

  FitInfo _fitInfo(FitAssessment a) => FitInfo(
        level: a.level,
        offersType: a.offersType,
        coversZone: a.coversZone,
        availability: a.availability,
      );

  bool _canSee(SarthiProvider p, String uid, SarthiRequest r) =>
      MatchingEngine.canSee(
        provider: p,
        providerInstitutionId: _privates[uid]?.institutionId,
        poolScope: r.poolScope,
        requestInstitutionId: r.institutionId,
        excludedProviderIds: r.excludedProviderIds,
      );

  Future<OpenRequestsResult> openRequests() async {
    await _pause();
    _expireOverdue();
    final uid = _me;
    final provider = providerByUserId(uid);
    if (provider == null) {
      throw StoreException("A Sarthi profile is required to browse requests.");
    }
    final now = DateTime.now();
    final entries = <OpenRequestEntry>[];

    for (final r in _requests.values) {
      if (r.status != RequestStatus.open) continue;
      if (!r.datetime.isAfter(now)) continue;
      if (r.slotsRemaining == 0) continue;
      if (r.selectedProviderIds.contains(uid)) continue;
      if (!_canSee(provider, uid, r)) continue;

      final fit = MatchingEngine.assessFit(
        provider: provider,
        supportType: r.supportType,
        coverageZone: r.coverageZone,
        requestedMoment: r.datetime,
      );
      final isInstitution = r.origin == RequestOrigin.institution;
      entries.add(OpenRequestEntry(
        requestId: r.id,
        origin: r.origin,
        supportType: r.supportType,
        datetime: r.datetime,
        coverageZone: r.coverageZone,
        institutionName: isInstitution ? r.institutionName : null,
        note: isInstitution ? r.note : null,
        slotsNeeded: r.slotsNeeded,
        slotsFilled: r.slotsFilled,
        interestCount: r.interestCount,
        interested: r.interestedProviderIds.contains(uid),
        fit: _fitInfo(fit),
        canExpressInterest: fit.level != FitLevel.unlikely && !provider.paused,
      ));
    }

    entries.sort((a, b) {
      final byFit = a.fit.level.index.compareTo(b.fit.level.index);
      if (byFit != 0) return byFit;
      return a.datetime.compareTo(b.datetime);
    });
    return OpenRequestsResult(requests: entries, paused: provider.paused);
  }

  Future<void> expressInterest(String requestId) async {
    await _pause();
    final uid = _me;
    final provider = providerByUserId(uid);
    if (provider == null) {
      throw StoreException("A Sarthi profile is required to respond to requests.");
    }
    if (provider.paused) {
      throw StoreException("You're paused right now. Resume to respond to requests.");
    }
    final r = _requests[requestId];
    if (r == null) throw StoreException("Request not found.");
    if (r.status != RequestStatus.open || r.slotsRemaining == 0) {
      throw StoreException("This request isn't looking for anyone any more.");
    }
    if (!r.datetime.isAfter(DateTime.now())) {
      throw StoreException("This request's time has already passed.");
    }
    if (r.selectedProviderIds.contains(uid)) {
      throw StoreException("You've already been picked for this one.");
    }
    if (!_canSee(provider, uid, r)) {
      throw StoreException("This request isn't available to you.");
    }
    final fit = MatchingEngine.assessFit(
      provider: provider,
      supportType: r.supportType,
      coverageZone: r.coverageZone,
      requestedMoment: r.datetime,
    );
    if (fit.level == FitLevel.unlikely) {
      throw StoreException(
        "This needs something outside what your profile offers. "
        "Update your profile if you do offer it.",
      );
    }
    if (r.interestedProviderIds.contains(uid)) return;
    _requests[requestId] = _copyRequest(
      r,
      interested: [...r.interestedProviderIds, uid],
    );
    _notify();
  }

  Future<void> withdrawInterest(String requestId) async {
    await _pause();
    final uid = _me;
    final r = _requests[requestId];
    if (r == null) throw StoreException("Request not found.");
    if (r.selectedProviderIds.contains(uid)) {
      throw StoreException(
        "You've already been picked for this one. Cancel the match instead.",
      );
    }
    if (!r.interestedProviderIds.contains(uid)) return;
    _requests[requestId] = _copyRequest(
      r,
      interested: r.interestedProviderIds.where((id) => id != uid).toList(),
    );
    _notify();
  }

  Future<InterestedResult> interestedSarthis(String requestId) async {
    await _pause();
    final uid = _me;
    final r = _requests[requestId];
    if (r == null) throw StoreException("Request not found.");
    if (r.requesterId != uid) {
      throw StoreException(
        "Only whoever raised this request can see who's interested.",
      );
    }

    final rows = <InterestedSarthi>[];
    final candidates = <InterestedCandidate>[];
    for (final id in r.interestedProviderIds) {
      final p = _providers[id];
      if (p == null) continue;
      final fit = MatchingEngine.assessFit(
        provider: p,
        supportType: r.supportType,
        coverageZone: r.coverageZone,
        requestedMoment: r.datetime,
      );
      final verifiedForTier = p.isVerifiedFor(r.supportType);
      rows.add(InterestedSarthi(
        providerId: p.id,
        displayName: _users[p.userId]?.profile.displayName ?? "A Sarthi",
        bio: p.bio,
        supportTypes: p.supportTypes,
        skillTiers: p.skillTiers.toList(),
        verifiedSkillTiers: p.verifiedSkillTiers,
        verifiedForRequestedTier: verifiedForTier,
        verificationTier: p.verificationTier,
        verifiedInstitutionName: p.verifiedInstitutionName,
        reliabilityScore: p.reliabilityScore,
        fit: _fitInfo(fit),
      ));
      candidates.add(InterestedCandidate(
        providerId: p.id,
        fit: fit,
        verifiedForRequestedTier: verifiedForTier,
        verificationTier: p.verificationTier,
        reliabilityScore: p.reliabilityScore,
      ));
    }

    final rankedIds =
        MatchingEngine.rankInterested(candidates).map((c) => c.providerId);
    final byId = {for (final row in rows) row.providerId: row};
    return InterestedResult(
      interested: [for (final id in rankedIds) byId[id]!],
      slotsNeeded: r.slotsNeeded,
      slotsFilled: r.slotsFilled,
    );
  }

  Future<void> selectSarthi({
    required String requestId,
    required String providerId,
  }) async {
    await _pause(400);
    final uid = _me;
    final r = _requests[requestId];
    if (r == null) throw StoreException("Request not found.");
    if (r.requesterId != uid) {
      throw StoreException("Only whoever raised this request can pick a Sarthi.");
    }
    if (r.status != RequestStatus.open || r.slotsRemaining == 0) {
      throw StoreException("This request isn't looking for anyone any more.");
    }
    if (!r.interestedProviderIds.contains(providerId)) {
      throw StoreException("That Sarthi hasn't expressed interest in this request.");
    }
    if (r.selectedProviderIds.contains(providerId)) {
      throw StoreException("That Sarthi is already picked.");
    }
    final selected = [...r.selectedProviderIds, providerId];
    _requests[requestId] = _copyRequest(
      r,
      selected: selected,
      interested:
          r.interestedProviderIds.where((id) => id != providerId).toList(),
      status: selected.length >= r.slotsNeeded
          ? RequestStatus.confirmed
          : RequestStatus.open,
    );
    _notify();
  }

  Future<void> cancelRequest({
    required String requestId,
    required String cancelledByUserId,
  }) async {
    await _pause(400);
    if (_me != cancelledByUserId) {
      throw StoreException("cancelledByUserId must match the caller.");
    }
    final r = _requests[requestId];
    if (r == null) throw StoreException("Request not found.");

    final isOwner = cancelledByUserId == r.requesterId;
    final isPicked = r.selectedProviderIds.contains(cancelledByUserId);
    if (!isOwner && !isPicked) {
      throw StoreException(
        "Only whoever raised this request or a picked Sarthi can cancel it.",
      );
    }
    if (r.status != RequestStatus.open && r.status != RequestStatus.confirmed) {
      throw StoreException("This request can't be cancelled any more.");
    }

    if (isOwner) {
      _requests[requestId] = _copyRequest(r, status: RequestStatus.cancelled);
    } else {
      // A picked Sarthi stepping back: the slot reopens and they never see this
      // request again.
      _requests[requestId] = _copyRequest(
        r,
        status: RequestStatus.open,
        selected:
            r.selectedProviderIds.where((id) => id != cancelledByUserId).toList(),
        excluded: [...r.excludedProviderIds, cancelledByUserId],
      );
      (_messages[requestId] ??= []).add(ThreadMessage(
        id: _nextId("seed-msg"),
        senderId: null,
        type: MessageType.system,
        text: r.slotsNeeded > 1
            ? "A Sarthi has stepped back. A spot is open again."
            : "Your Sarthi has stepped back. Your request is open again.",
        sentAt: DateTime.now(),
      ));
      final hoursAway = r.datetime.difference(DateTime.now()).inMinutes / 60;
      if (hoursAway < _lateCancellationHours) {
        _createEscalation(r, cancelledByUserId);
      }
    }
    _notify();
  }

  // --- Messages ---

  static const _sarthiReplies = [
    "Thanks for getting in touch! Happy to help. I'll arrive about ten minutes early.",
    "Sounds good. Let me know if anything changes before then.",
    "Understood. I'll bring spare pens and be there on time.",
  ];

  static const _requesterReplies = [
    "Thank you so much, that works for me!",
    "Great, see you then.",
    "Perfect, thanks for confirming.",
  ];

  Future<void> sendMessage({
    required String requestId,
    required String senderId,
    required String text,
  }) async {
    final r = _requests[requestId];
    if (r == null) throw StoreException("Request not found.");
    final thread = _messages[requestId] ??= [];
    thread.add(ThreadMessage(
      id: _nextId("seed-msg"),
      senderId: senderId,
      text: text,
      sentAt: DateTime.now(),
    ));
    _notify();

    // The other side is a seeded person, so reply briefly to keep the
    // conversation moving.
    final fromRequester = senderId == r.requesterId;
    final replyFrom = fromRequester ? r.primaryProviderId : r.requesterId;
    if (replyFrom == null || replyFrom == currentUid) return;
    final userMessages = thread.where((m) => !m.isSystemMessage).length;
    final pool = fromRequester ? _sarthiReplies : _requesterReplies;
    final reply = pool[(userMessages ~/ 2) % pool.length];

    _timers.add(Timer(const Duration(milliseconds: 1800), () {
      if (_disposed) return;
      thread.add(ThreadMessage(
        id: _nextId("seed-msg"),
        senderId: replyFrom,
        text: reply,
        sentAt: DateTime.now(),
      ));
      _notify();
    }));
  }

  Future<void> reportThread({
    required String requestId,
    required String reportedByUserId,
    required String reason,
  }) async {
    await _pause();
    final r = _requests[requestId];
    if (r == null) throw StoreException("Request not found.");
    _requests[requestId] = _copyRequest(
      r,
      reportStatus: ReportStatus.reported,
      reportedBy: reportedByUserId,
      reportedAt: DateTime.now(),
      reportReason: reason,
    );
    _notify();
  }

  // --- Escalations ---

  /// A step back closer than this to the request time raises an escalation,
  /// matching LATE_CANCELLATION_HOURS in functions/src/types.ts.
  static const _lateCancellationHours = 4;

  void _createEscalation(SarthiRequest r, String cancelledByUserId) {
    final institution =
        r.institutionId ?? _privates[r.requesterId]?.institutionId;
    final id = _nextId("seed-esc");
    _escalations[id] = Escalation(
      id: id,
      requestId: r.id,
      requesterId: r.requesterId,
      previousProviderId: cancelledByUserId,
      cancelledByUserId: cancelledByUserId,
      cancelledByRole: _users[cancelledByUserId]?.role ?? UserRole.sarthi,
      target: institution != null
          ? EscalationTarget.institutionAdmin
          : EscalationTarget.superAdmin,
      institutionId: institution,
      reason: "late_cancellation",
      createdAt: DateTime.now(),
    );
  }

  // --- Admin helpers ---

  /// The caller's institution id, if they are an active institution admin.
  String _assertInstitutionAdmin() {
    final uid = _me;
    if (_users[uid]?.role != UserRole.institutionAdmin) {
      throw StoreException("This is only available to institution admins.");
    }
    final private = _privates[uid];
    if (private == null ||
        private.verificationStatus != VerificationStatus.active) {
      throw StoreException("Your institution account isn't active yet.");
    }
    final id = private.institutionId;
    if (id == null) {
      throw StoreException("No institution is linked to this account.");
    }
    return id;
  }

  void _assertSuperAdmin() {
    final uid = _me;
    if (_users[uid]?.role != UserRole.superAdmin) {
      throw StoreException("This is only available to the super admin.");
    }
  }

  bool get _callerIsSuperAdmin => _users[currentUid]?.role == UserRole.superAdmin;

  /// Every user whose private profile points at the institution, optionally
  /// limited to one role.
  Set<String> _uidsForInstitution(String id, {UserRole? role}) => {
        for (final entry in _privates.entries)
          if (entry.value.institutionId == id &&
              (role == null || _users[entry.key]?.role == role))
            entry.key,
      };

  String _nameOf(String uid) => _users[uid]?.profile.displayName ?? "Unknown";

  // --- Dashboard ---

  DashboardSummary _buildDashboard(String? institution, Set<String>? requesterUids) {
    final scoped = _requests.values.where((r) {
      if (institution == null && requesterUids == null) return true;
      if (institution != null && r.institutionId == institution) return true;
      return requesterUids != null && requesterUids.contains(r.requesterId);
    }).where((r) => r.status != RequestStatus.cancelled).toList();

    final fulfilled = scoped
        .where((r) =>
            r.status == RequestStatus.confirmed ||
            r.status == RequestStatus.completed)
        .length;
    final unmet = scoped.where((r) => r.status == RequestStatus.unmet).toList();

    return DashboardSummary(
      totalRequests: scoped.length,
      fulfilledCount: fulfilled,
      openCount: scoped.where((r) => r.status == RequestStatus.open).length,
      unmetCount: unmet.length,
      slotsNeeded: scoped.fold(0, (sum, r) => sum + r.slotsNeeded),
      slotsFilled: scoped.fold(0, (sum, r) => sum + r.selectedProviderIds.length),
      fulfillmentRate: scoped.isEmpty ? null : fulfilled / scoped.length,
      unmetRequests: [
        for (final r in unmet)
          UnmetRequestSummary(
            requestId: r.id,
            requesterName: _nameOf(r.requesterId),
            supportType: r.supportType.wireValue,
            coverageZone: r.coverageZone.wireValue,
            datetime: r.datetime,
            slotsRemaining: r.slotsRemaining,
          ),
      ],
    );
  }

  Future<DashboardSummary> dashboard() async {
    await _pause();
    _expireOverdue();
    if (_callerIsSuperAdmin) return _buildDashboard(null, null);
    final institution = _assertInstitutionAdmin();
    return _buildDashboard(
      institution,
      _uidsForInstitution(institution, role: UserRole.requester),
    );
  }

  // --- Roster and verification ---

  List<RosterEntry> _buildRoster(Iterable<String> uids) {
    final pending = <RosterEntry>[];
    final rest = <RosterEntry>[];
    for (final uid in uids) {
      final p = providerByUserId(uid);
      if (p == null) continue;
      final offered = p.skillTiers.toList();
      final entry = RosterEntry(
        providerId: p.id,
        displayName: _nameOf(uid),
        bio: p.bio,
        supportTypes: p.supportTypes.map((t) => t.wireValue).toList(),
        skillTiers: offered.map((t) => t.wireValue).toList(),
        verifiedSkillTiers: p.verifiedSkillTiers.map((t) => t.wireValue).toList(),
        pendingTiers: offered
            .where((t) => !p.verifiedSkillTiers.contains(t))
            .map((t) => t.wireValue)
            .toList(),
        coverageZones: p.coverageZones.map((z) => z.wireValue).toList(),
        reliabilityScore: p.reliabilityScore,
        verificationTier: p.verificationTier.wireValue,
      );
      (entry.isPending ? pending : rest).add(entry);
    }
    return [...pending, ...rest];
  }

  Future<List<RosterEntry>> roster() async {
    await _pause();
    if (_callerIsSuperAdmin) {
      return _buildRoster([
        for (final entry in _privates.entries)
          if (entry.value.institutionId == null &&
              _users[entry.key]?.role == UserRole.sarthi)
            entry.key,
      ]);
    }
    final institution = _assertInstitutionAdmin();
    return _buildRoster(_uidsForInstitution(institution, role: UserRole.sarthi));
  }

  /// The tiers a verification grants. A null request means every tier the
  /// Sarthi offers; anything they do not offer is rejected. Granted tiers are
  /// merged with those already verified, so verifying again only adds.
  List<SkillTier> _tiersToGrant(List<SkillTier>? requested, SarthiProvider p) {
    final offered = p.skillTiers.toList();
    List<SkillTier> granted;
    if (requested == null) {
      granted = offered;
    } else {
      for (final tier in requested) {
        if (!offered.contains(tier)) {
          throw StoreException("This Sarthi doesn't offer one of those tiers.");
        }
      }
      if (requested.isEmpty && offered.isNotEmpty) {
        throw StoreException("Choose at least one skill to verify.");
      }
      granted = requested;
    }
    return {...p.verifiedSkillTiers, ...granted}.toList();
  }

  Future<void> verifySarthi(String providerId, List<SkillTier> tiers) async {
    await _pause();
    final institution = _assertInstitutionAdmin();
    if (_privates[providerId]?.institutionId != institution) {
      throw StoreException("This Sarthi isn't affiliated with your institution.");
    }
    final p = _providers[providerId];
    if (p == null) throw StoreException("Sarthi profile not found.");
    _providers[providerId] = _copyProvider(
      p,
      verificationTier: VerificationTier.verifiedByInstitution,
      verifiedInstitutionName:
          _institutions[institution]?.name ?? "your institution",
      verifiedSkillTiers: _tiersToGrant(tiers, p),
    );
    _notify();
  }

  Future<void> verifyIndependentSarthi(
    String providerId,
    List<SkillTier> tiers,
  ) async {
    await _pause();
    _assertSuperAdmin();
    if (_privates[providerId]?.institutionId != null) {
      throw StoreException(
        "This Sarthi is affiliated with an institution, so their own "
        "institution admin verifies them, not the super admin.",
      );
    }
    final p = _providers[providerId];
    if (p == null) throw StoreException("Sarthi profile not found.");
    _providers[providerId] = _copyProvider(
      p,
      verificationTier: VerificationTier.verifiedByAshray,
      verifiedSkillTiers: _tiersToGrant(tiers, p),
    );
    _notify();
  }

  // --- Escalations and reported threads ---

  Future<List<EscalationSummary>> escalations() async {
    await _pause();
    Iterable<Escalation> scoped;
    if (_callerIsSuperAdmin) {
      scoped = _escalations.values
          .where((e) => e.target == EscalationTarget.superAdmin);
    } else {
      final institution = _assertInstitutionAdmin();
      scoped = _escalations.values.where((e) =>
          e.target == EscalationTarget.institutionAdmin &&
          e.institutionId == institution);
    }
    return [
      for (final e in scoped)
        EscalationSummary(
          escalationId: e.id,
          requestId: e.requestId,
          requesterName: _nameOf(e.requesterId),
          previousProviderName: _nameOf(e.previousProviderId),
          cancelledByRole: e.cancelledByRole.wireValue,
          reason: e.reason,
          createdAt: e.createdAt,
        ),
    ];
  }

  bool _threadInScope(SarthiRequest r, String institution) {
    final members = _uidsForInstitution(institution);
    return r.institutionId == institution ||
        members.contains(r.requesterId) ||
        r.selectedProviderIds.any(members.contains);
  }

  Future<List<ReportedThreadSummary>> reportedThreads() async {
    await _pause();
    final institution = _assertInstitutionAdmin();
    final reported = _requests.values.where((r) =>
        r.reportStatus == ReportStatus.reported &&
        _threadInScope(r, institution));
    return [
      for (final r in reported)
        ReportedThreadSummary(
          requestId: r.id,
          requesterName: _nameOf(r.requesterId),
          providerName: r.selectedProviderIds.isEmpty
              ? "n/a"
              : r.selectedProviderIds.map(_nameOf).join(", "),
          reportedByName: r.reportedByUserId == null
              ? "Unknown"
              : _nameOf(r.reportedByUserId!),
          reportReason: r.reportReason,
          reportedAt: r.reportedAt,
        ),
    ];
  }

  Future<void> reviewReportedThread({
    required String requestId,
    required bool approve,
  }) async {
    await _pause();
    final institution = _assertInstitutionAdmin();
    final r = _requests[requestId];
    if (r == null) throw StoreException("Request not found.");
    if (!_threadInScope(r, institution)) {
      throw StoreException("This thread isn't in your institution's scope.");
    }
    _requests[requestId] = _copyRequest(
      r,
      reportStatus: ReportStatus.reviewed,
      reportOutcome: approve ? ReportOutcome.approved : ReportOutcome.dismissed,
      reviewedBy: _me,
      reviewedAt: DateTime.now(),
    );
    _notify();
  }

  // --- Institution admin approval ---

  Future<List<PendingInstitutionAdmin>> pendingInstitutionAdmins() async {
    await _pause();
    _assertSuperAdmin();
    return [
      for (final entry in _privates.entries)
        if (_users[entry.key]?.role == UserRole.institutionAdmin &&
            entry.value.verificationStatus ==
                VerificationStatus.pendingVerification)
          PendingInstitutionAdmin(
            uid: entry.key,
            displayName: _nameOf(entry.key),
            pendingInstitutionName:
                entry.value.pendingInstitutionName ?? "(no name given)",
          ),
    ];
  }

  Future<void> respondToInstitutionAdminSignup({
    required String targetUid,
    required bool approve,
  }) async {
    await _pause();
    _assertSuperAdmin();
    final private = _privates[targetUid];
    if (private == null ||
        private.verificationStatus != VerificationStatus.pendingVerification) {
      throw StoreException("This account isn't awaiting approval.");
    }
    if (!approve) {
      _privates[targetUid] = AshrayUserPrivate(
        uid: targetUid,
        verificationStatus: VerificationStatus.rejected,
        institutionId: private.institutionId,
      );
      _notify();
      return;
    }
    final id = _nextId("seed-inst");
    _institutions[id] = Institution(
      id: id,
      name: private.pendingInstitutionName ?? "Unnamed institution",
      adminIds: [targetUid],
    );
    _privates[targetUid] = AshrayUserPrivate(
      uid: targetUid,
      verificationStatus: VerificationStatus.active,
      institutionId: id,
    );
    _notify();
  }

  // --- Institution requests ---

  static const _maxDatesPerSubmission = 14;
  static const _maxSlotsPerRequest = 50;
  static const _maxNoteLength = 280;

  Future<List<String>> submitInstitutionRequest({
    required SupportType supportType,
    required CoverageZone coverageZone,
    required List<DateTime> datetimes,
    required int slotsNeeded,
    required PoolScope poolScope,
    String? note,
  }) async {
    await _pause(400);
    final institution = _assertInstitutionAdmin();
    if (datetimes.isEmpty) throw StoreException("Add at least one date.");
    if (datetimes.length > _maxDatesPerSubmission) {
      throw StoreException(
        "You can add up to $_maxDatesPerSubmission dates at a time.",
      );
    }
    final now = DateTime.now();
    if (datetimes.any((d) => !d.isAfter(now))) {
      throw StoreException("Pick a time in the future.");
    }
    if (slotsNeeded < 1 || slotsNeeded > _maxSlotsPerRequest) {
      throw StoreException(
        "Volunteers needed must be a whole number from 1 to $_maxSlotsPerRequest.",
      );
    }
    final cleanNote = note?.trim();
    if (cleanNote != null && cleanNote.length > _maxNoteLength) {
      throw StoreException("Keep the note under $_maxNoteLength characters.");
    }

    final ids = <String>[];
    for (final when in datetimes) {
      final id = _nextId("seed-req");
      ids.add(id);
      _addRequest(SarthiRequest(
        id: id,
        requesterId: _me,
        origin: RequestOrigin.institution,
        institutionId: institution,
        institutionName: _institutions[institution]?.name ?? "An institution",
        supportType: supportType,
        datetime: when,
        coverageZone: coverageZone,
        status: RequestStatus.open,
        slotsNeeded: slotsNeeded,
        poolScope: poolScope,
        note: (cleanNote == null || cleanNote.isEmpty) ? null : cleanNote,
      ));
    }
    _notify();
    return ids;
  }
}
