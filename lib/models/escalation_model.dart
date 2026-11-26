import "enums.dart";

/// Firestore doc: /escalations/{id}
///
/// Created when a confirmed match is cancelled less than 4 hours before the
/// request time (see functions/src/cancellation.ts). The admin escalations
/// screen lists these records.
class Escalation {
  final String id;
  final String requestId;
  final String requesterId;

  /// The provider matched immediately before this escalation was raised: the
  /// one who cancelled, or who was matched when the requester cancelled.
  final String previousProviderId;
  final String cancelledByUserId;
  final UserRole cancelledByRole;
  final EscalationTarget target;

  /// Set when target is institutionAdmin. The escalation is routed through the
  /// requester's institutionId, since their exam or need is what is at risk.
  /// Null when target is superAdmin.
  final String? institutionId;

  final String reason;

  /// Review state of the escalation. Always "open" for now; nothing sets it to
  /// another value yet.
  final String status;

  final DateTime createdAt;

  const Escalation({
    required this.id,
    required this.requestId,
    required this.requesterId,
    required this.previousProviderId,
    required this.cancelledByUserId,
    required this.cancelledByRole,
    required this.target,
    required this.institutionId,
    required this.reason,
    required this.createdAt,
    this.status = "open",
  });

  factory Escalation.fromMap(String id, Map<String, dynamic> map) =>
      Escalation(
        id: id,
        requestId: map["requestId"] as String,
        requesterId: map["requesterId"] as String,
        previousProviderId: map["previousProviderId"] as String,
        cancelledByUserId: map["cancelledByUserId"] as String,
        cancelledByRole: UserRoleFirestore.fromWire(map["cancelledByRole"] as String),
        target: EscalationTargetFirestore.fromWire(map["target"] as String),
        institutionId: map["institutionId"] as String?,
        reason: map["reason"] as String,
        status: map["status"] as String? ?? "open",
        createdAt: DateTime.parse(map["createdAt"] as String),
      );
}
