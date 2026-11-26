import "package:cloud_firestore/cloud_firestore.dart";

enum MessageType { user, system }

extension MessageTypeFirestore on MessageType {
  String get wireValue => switch (this) {
        MessageType.user => "user",
        MessageType.system => "system",
      };

  static MessageType fromWire(String? value) => switch (value) {
        "system" => MessageType.system,
        _ => MessageType.user, // covers null/"user"/anything unrecognized
      };
}

/// Firestore doc: /requests/{requestId}/messages/{messageId}
class ThreadMessage {
  final String id;

  /// Null for a system-generated notice, such as the one posted when a Sarthi
  /// steps back (see [type]).
  final String? senderId;

  final String text;
  final MessageType type;

  /// Written with FieldValue.serverTimestamp() rather than the client clock so
  /// a device with a wrong clock cannot disturb message ordering. It is null on
  /// the sender's own optimistic local snapshot until the server value arrives,
  /// so callers should treat null as "just sent" and not as missing data.
  final DateTime? sentAt;

  const ThreadMessage({
    required this.id,
    required this.senderId,
    required this.text,
    required this.sentAt,
    this.type = MessageType.user,
  });

  bool get isSystemMessage => type == MessageType.system;

  factory ThreadMessage.fromMap(String id, Map<String, dynamic> map) {
    final rawSentAt = map["sentAt"];
    DateTime? sentAt;
    if (rawSentAt is Timestamp) {
      sentAt = rawSentAt.toDate();
    } else if (rawSentAt is String) {
      // Legacy only: nothing writes an ISO string any more, but older messages
      // may still have one and must not crash the parser.
      sentAt = DateTime.tryParse(rawSentAt);
    }
    // Any other value, including null for a pending server timestamp on this
    // client's own optimistic write, is left as null.

    return ThreadMessage(
      id: id,
      senderId: map["senderId"] as String?,
      text: map["text"] as String,
      type: MessageTypeFirestore.fromWire(map["type"] as String?),
      sentAt: sentAt,
    );
  }
}
