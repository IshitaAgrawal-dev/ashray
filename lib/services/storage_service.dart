import "dart:io";

import "package:firebase_storage/firebase_storage.dart";

/// Disability certificate and Sarthi credential uploads. The storage rules
/// (storage.rules) restrict each file to its owner and the relevant
/// institution admin. This service only fixes the path convention those rules
/// match against; it does not enforce access itself.
class StorageService {
  final FirebaseStorage _storage;

  StorageService({FirebaseStorage? storage})
      : _storage = storage ?? FirebaseStorage.instance;

  /// Path: disability_certs/{uid}/{filename}, matching storage.rules.
  Future<String> uploadDisabilityCertificate({
    required String uid,
    required File file,
    required String filename,
  }) async {
    final ref = _storage.ref("disability_certs/$uid/$filename");
    await ref.putFile(file);
    return ref.getDownloadURL();
  }

  /// Path: sarthi_credentials/{uid}/{filename}, matching storage.rules.
  Future<String> uploadSarthiCredential({
    required String uid,
    required File file,
    required String filename,
  }) async {
    final ref = _storage.ref("sarthi_credentials/$uid/$filename");
    await ref.putFile(file);
    return ref.getDownloadURL();
  }
}
