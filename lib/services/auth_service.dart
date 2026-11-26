import "package:cloud_firestore/cloud_firestore.dart";
import "package:firebase_auth/firebase_auth.dart";

import "../models/enums.dart";
import "../models/user_model.dart";
import "session_user.dart";

class AuthService {
  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;

  AuthService({FirebaseAuth? auth, FirebaseFirestore? firestore})
      : _auth = auth ?? FirebaseAuth.instance,
        _firestore = firestore ?? FirebaseFirestore.instance;

  Stream<SessionUser?> get authStateChanges => _auth
      .authStateChanges()
      .map((u) => u == null ? null : SessionUser(u.uid));

  SessionUser? get currentUser {
    final u = _auth.currentUser;
    return u == null ? null : SessionUser(u.uid);
  }

  /// Creates the Firebase Auth account, the public /users/{id} document
  /// (displayName, role) and the private /users/{id}/private/profile document
  /// (institutionId, verificationStatus, phone, fcmToken) in one batched write,
  /// so the two documents cannot drift apart if one write succeeds and the other
  /// fails. Institution admins are written as pendingVerification and cannot log
  /// in until a super admin approves them; every other role is active
  /// immediately.
  Future<AshrayUser> signUp({
    required String email,
    required String password,
    required String displayName,
    required UserRole role,
    String? institutionId,
    String? pendingInstitutionName,
  }) async {
    final credential = await _auth.createUserWithEmailAndPassword(
      email: email,
      password: password,
    );
    final uid = credential.user!.uid;

    final status = role == UserRole.institutionAdmin
        ? VerificationStatus.pendingVerification
        : VerificationStatus.active;

    final user = AshrayUser(
      id: uid,
      role: role,
      profile: UserProfile(displayName: displayName),
    );
    final private = AshrayUserPrivate(
      uid: uid,
      verificationStatus: status,
      institutionId: institutionId,
      pendingInstitutionName: pendingInstitutionName,
    );

    final batch = _firestore.batch();
    batch.set(_firestore.collection("users").doc(uid), user.toMap());
    batch.set(
      _firestore.collection("users").doc(uid).collection("private").doc("profile"),
      private.toMap(),
    );
    await batch.commit();

    return user;
  }

  /// Signs in, then checks verificationStatus on the private document. A
  /// pending institution admin is signed straight back out with a clear reason
  /// instead of being let into the app half-approved.
  Future<AshrayUser> signIn({
    required String email,
    required String password,
  }) async {
    final credential = await _auth.signInWithEmailAndPassword(
      email: email,
      password: password,
    );
    final uid = credential.user!.uid;

    final privateDoc = await _firestore
        .collection("users")
        .doc(uid)
        .collection("private")
        .doc("profile")
        .get();
    final private = AshrayUserPrivate.fromMap(uid, privateDoc.data()!);

    if (!private.canLogIn) {
      await _auth.signOut();
      throw StateError(
        "Your institution account is still waiting for approval. "
        "We'll let you know as soon as it's ready.",
      );
    }

    final publicDoc = await _firestore.collection("users").doc(uid).get();
    return AshrayUser.fromMap(uid, publicDoc.data()!);
  }

  Future<void> signOut() => _auth.signOut();
}
