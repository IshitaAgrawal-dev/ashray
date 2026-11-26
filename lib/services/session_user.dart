/// What the rest of the app needs to know about a signed-in account: its uid.
/// Keeping firebase_auth's `User` type out of the providers and screens lets
/// the Firebase and in-memory auth services be swapped for each other.
class SessionUser {
  final String uid;

  const SessionUser(this.uid);

  @override
  bool operator ==(Object other) => other is SessionUser && other.uid == uid;

  @override
  int get hashCode => uid.hashCode;
}
