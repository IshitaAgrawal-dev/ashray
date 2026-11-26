import "package:flutter_riverpod/flutter_riverpod.dart";

/// Selects the data layer at build time.
///
///   flutter run --dart-define=BACKEND=memory
///
/// "memory" runs the whole app against [MemoryStore] and never touches
/// Firebase. Any other value (the default) uses the Firebase services.
const String kBackend = String.fromEnvironment("BACKEND", defaultValue: "firebase");

const bool kUseMemoryBackend = kBackend == "memory";

/// True when the services below are the in-memory implementations.
final memoryBackendProvider = Provider<bool>((ref) => kUseMemoryBackend);
