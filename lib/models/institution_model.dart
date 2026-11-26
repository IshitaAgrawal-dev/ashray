/// Firestore doc: /institutions/{id}
class Institution {
  final String id;
  final String name;
  final List<String> adminIds;
  final List<String> verifiedProviderIds;
  final List<String> verifiedRequesterIds;

  /// Shown on the unmet-request empty state for affiliated requesters as text
  /// and a tel: dial button. Nullable because an institution may not have
  /// provided one.
  final String? helplineNumber;

  const Institution({
    required this.id,
    required this.name,
    required this.adminIds,
    this.verifiedProviderIds = const [],
    this.verifiedRequesterIds = const [],
    this.helplineNumber,
  });

  Map<String, dynamic> toMap() => {
        "name": name,
        "adminIds": adminIds,
        "verifiedProviders": verifiedProviderIds,
        "verifiedRequesters": verifiedRequesterIds,
        "helplineNumber": helplineNumber,
      };

  factory Institution.fromMap(String id, Map<String, dynamic> map) =>
      Institution(
        id: id,
        name: map["name"] as String,
        adminIds: List<String>.from(map["adminIds"] as List? ?? const []),
        verifiedProviderIds: List<String>.from(
          map["verifiedProviders"] as List? ?? const [],
        ),
        verifiedRequesterIds: List<String>.from(
          map["verifiedRequesters"] as List? ?? const [],
        ),
        helplineNumber: map["helplineNumber"] as String?,
      );
}
