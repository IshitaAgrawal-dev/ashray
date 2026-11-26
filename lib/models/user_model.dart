import "enums.dart";

/// Public profile fields only; anything sensitive lives on
/// [AshrayUserPrivate]. `phone` is not collected by any signup screen yet but
/// is reserved for the private document so a future field cannot land on the
/// public one by accident.
class UserProfile {
  final String displayName;

  const UserProfile({required this.displayName});

  Map<String, dynamic> toMap() => {"displayName": displayName};

  factory UserProfile.fromMap(Map<String, dynamic> map) =>
      UserProfile(displayName: map["displayName"] as String? ?? "");
}

/// Firestore doc: /users/{id}. Public: readable by any signed-in user (see
/// firestore.rules), so it holds only what genuinely needs broad read access,
/// which is the display name and the role. Institution affiliation, push
/// token, phone and verification status live on [AshrayUserPrivate].
class AshrayUser {
  final String id;
  final UserRole role;
  final UserProfile profile;

  const AshrayUser({
    required this.id,
    required this.role,
    required this.profile,
  });

  Map<String, dynamic> toMap() => {
        "role": role.wireValue,
        "profile": profile.toMap(),
      };

  factory AshrayUser.fromMap(String id, Map<String, dynamic> map) =>
      AshrayUser(
        id: id,
        role: UserRoleFirestore.fromWire(map["role"] as String),
        profile: UserProfile.fromMap(
          Map<String, dynamic>.from(map["profile"] as Map),
        ),
      );
}

/// Firestore doc: /users/{id}/private/profile. Readable by the owner only,
/// plus Cloud Functions through the Admin SDK, which bypasses rules.
///
/// This is split from [AshrayUser] because a single document exposed
/// institutionId, fcmToken and verificationStatus to every signed-in user.
/// The broad read rule on /users/{uid} only needs displayName and role for
/// name lookups on the Meet Your Sarthi screen.
class AshrayUserPrivate {
  final String uid;
  final String? phone;
  final String? institutionId;
  final String? fcmToken;
  final VerificationStatus verificationStatus;

  /// The institution name an institution admin typed at signup. It is held
  /// only until a super admin approves the account. At that point
  /// respondToInstitutionAdminSignup creates the /institutions/{id} document
  /// from it, sets institutionId to the new id and clears this field. Null for
  /// every other role, and null again once consumed.
  final String? pendingInstitutionName;

  const AshrayUserPrivate({
    required this.uid,
    required this.verificationStatus,
    this.phone,
    this.institutionId,
    this.fcmToken,
    this.pendingInstitutionName,
  });

  /// Institution admins cannot log in until a super admin approves them. Every
  /// other role is active immediately at signup.
  bool get canLogIn => verificationStatus != VerificationStatus.pendingVerification;

  Map<String, dynamic> toMap() => {
        "phone": phone,
        "institutionId": institutionId,
        "fcmToken": fcmToken,
        "verificationStatus": verificationStatus.wireValue,
        "pendingInstitutionName": pendingInstitutionName,
      };

  factory AshrayUserPrivate.fromMap(String uid, Map<String, dynamic> map) =>
      AshrayUserPrivate(
        uid: uid,
        phone: map["phone"] as String?,
        institutionId: map["institutionId"] as String?,
        fcmToken: map["fcmToken"] as String?,
        verificationStatus: VerificationStatusFirestore.fromWire(
          map["verificationStatus"] as String,
        ),
        pendingInstitutionName: map["pendingInstitutionName"] as String?,
      );
}
