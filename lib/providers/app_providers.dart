import "package:flutter_riverpod/flutter_riverpod.dart";

import "../memory/memory_config.dart";
import "../memory/memory_services.dart";
import "../memory/memory_store.dart";
import "../models/admin_dashboard_models.dart";
import "../models/browse_models.dart";
import "../models/institution_model.dart";
import "../models/message_model.dart";
import "../models/provider_model.dart";
import "../models/sarthi_request_model.dart";
import "../models/user_model.dart";
import "../services/auth_service.dart";
import "../services/firestore_service.dart";
import "../services/push_service.dart";
import "../services/speech_service.dart";
import "../services/storage_service.dart";

// --- Services (one instance for the app's lifetime) ---

/// In-memory data used when the app is built with BACKEND=memory (see
/// lib/memory). Only the in-memory services read it.
final memoryStoreProvider = Provider<MemoryStore>((ref) {
  final store = MemoryStore();
  ref.onDispose(store.dispose);
  return store;
});

// Each service resolves to its in-memory implementation when the app is built
// with BACKEND=memory, and to the Firebase implementation otherwise.
final authServiceProvider = Provider<AuthService>((ref) {
  if (ref.watch(memoryBackendProvider)) {
    return MemoryAuthService(ref.watch(memoryStoreProvider));
  }
  return AuthService();
});

final firestoreServiceProvider = Provider<FirestoreService>((ref) {
  if (ref.watch(memoryBackendProvider)) {
    return MemoryFirestoreService(ref.watch(memoryStoreProvider));
  }
  return FirestoreService();
});

final storageServiceProvider = Provider<StorageService>((ref) {
  if (ref.watch(memoryBackendProvider)) return MemoryStorageService();
  return StorageService();
});

final pushServiceProvider = Provider<PushService>((ref) {
  if (ref.watch(memoryBackendProvider)) return MemoryPushService();
  return PushService();
});

final speechServiceProvider = Provider<SpeechService>((ref) {
  final service = SpeechService();
  ref.onDispose(service.stopListening);
  return service;
});

// --- Auth and session state ---

/// Auth state (signed in or out), used to decide which top-level flow to
/// show: role selector or home.
final authStateProvider = StreamProvider((ref) {
  return ref.watch(authServiceProvider).authStateChanges;
});

/// The signed-in user's Firestore profile (display name, role). Null while
/// signed out or before the document has loaded.
final currentUserProvider = StreamProvider<AshrayUser?>((ref) {
  final authState = ref.watch(authStateProvider);
  return authState.when(
    data: (user) {
      if (user == null) return Stream.value(null);
      return ref.watch(firestoreServiceProvider).streamUser(user.uid);
    },
    loading: () => const Stream.empty(),
    error: (_, __) => Stream.value(null),
  );
});

/// The signed-in user's private profile (phone, institutionId, fcmToken,
/// verificationStatus). Always the current user's own; there is no way to read
/// anyone else's, by design (see firestore.rules and AshrayUserPrivate).
final currentUserPrivateProvider = StreamProvider<AshrayUserPrivate?>((ref) {
  final authState = ref.watch(authStateProvider);
  return authState.when(
    data: (user) {
      if (user == null) return Stream.value(null);
      return ref.watch(firestoreServiceProvider).streamCurrentUserPrivate(user.uid);
    },
    loading: () => const Stream.empty(),
    error: (_, __) => Stream.value(null),
  );
});

/// The signed-in Sarthi's provider profile (coverage zones, reliability and
/// so on). Only meaningful when the current user's role is sarthi.
final currentProviderProvider = StreamProvider<SarthiProvider?>((ref) {
  final authState = ref.watch(authStateProvider);
  return authState.when(
    data: (user) {
      if (user == null) return Stream.value(null);
      return ref.watch(firestoreServiceProvider).streamProviderByUserId(user.uid);
    },
    loading: () => const Stream.empty(),
    error: (_, __) => Stream.value(null),
  );
});

// --- Requester home ---

final requesterActiveRequestsProvider =
    StreamProvider.family<List<SarthiRequest>, String>((ref, requesterId) {
  return ref
      .watch(firestoreServiceProvider)
      .streamRequestsForRequester(requesterId);
});

// --- Sarthi home ---

/// Requests this Sarthi has been picked for (confirmed, or still open
/// with some slots unfilled).
final requestsForProviderProvider =
    StreamProvider.family<List<SarthiRequest>, String>((ref, providerId) {
  return ref.watch(firestoreServiceProvider).streamRequestsForProvider(providerId);
});

/// The Sarthi board: open requests this Sarthi can see, best fit first. It is a
/// FutureProvider rather than a stream because it pulls from a callable, like
/// the admin dashboards. Screens invalidate it after expressing or withdrawing
/// interest and on pull-to-refresh.
final openRequestsProvider = FutureProvider.autoDispose<OpenRequestsResult>((ref) {
  return ref.watch(firestoreServiceProvider).getOpenRequests();
});

/// Sarthis who have raised their hand for one of the caller's requests.
final interestedSarthisProvider =
    FutureProvider.autoDispose.family<InterestedResult, String>((ref, requestId) {
  return ref.watch(firestoreServiceProvider).getInterestedSarthis(requestId);
});

// --- Meet Your Sarthi, message thread and signup ---

final requestDetailProvider =
    StreamProvider.family<SarthiRequest?, String>((ref, requestId) {
  return ref.watch(firestoreServiceProvider).streamRequest(requestId);
});

final messagesProvider =
    StreamProvider.family<List<ThreadMessage>, String>((ref, requestId) {
  return ref.watch(firestoreServiceProvider).streamMessages(requestId);
});

/// Looks up any user by id. Used for the matched provider's name and bio on
/// Meet Your Sarthi and for the requester's name on the Sarthi-side thread
/// screen.
final userByIdProvider = StreamProvider.family<AshrayUser?, String>((ref, uid) {
  return ref.watch(firestoreServiceProvider).streamUser(uid);
});

final providerByIdProvider =
    StreamProvider.family<SarthiProvider?, String>((ref, providerId) {
  return ref.watch(firestoreServiceProvider).streamProviderByUserId(providerId);
});

final institutionsListProvider = StreamProvider<List<Institution>>((ref) {
  return ref.watch(firestoreServiceProvider).streamInstitutions();
});

/// Single institution lookup, used by the helpline section of the unmet-state
/// view for an affiliated requester.
final institutionByIdProvider =
    StreamProvider.family<Institution?, String>((ref, institutionId) {
  return ref.watch(firestoreServiceProvider).streamInstitution(institutionId);
});

// --- Institution and super admin dashboards ---
// These are FutureProviders rather than StreamProviders because they pull from
// Cloud Function callables, not live Firestore listeners. Each is autoDispose
// so it fetches fresh data whenever the screen is opened instead of serving a
// stale cache. Screens call ref.invalidate(...) after an action (verify,
// approve, review) to force a refresh.

final institutionDashboardProvider = FutureProvider.autoDispose<DashboardSummary>((ref) {
  return ref.watch(firestoreServiceProvider).getInstitutionDashboard();
});

final providerRosterProvider = FutureProvider.autoDispose<List<RosterEntry>>((ref) {
  return ref.watch(firestoreServiceProvider).getProviderRoster();
});

final adminEscalationsProvider = FutureProvider.autoDispose<List<EscalationSummary>>((ref) {
  return ref.watch(firestoreServiceProvider).getEscalations();
});

final reportedThreadsProvider = FutureProvider.autoDispose<List<ReportedThreadSummary>>((ref) {
  return ref.watch(firestoreServiceProvider).getReportedThreads();
});

final pendingInstitutionAdminsProvider =
    FutureProvider.autoDispose<List<PendingInstitutionAdmin>>((ref) {
  return ref.watch(firestoreServiceProvider).getPendingInstitutionAdmins();
});
