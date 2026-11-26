import "package:cloud_firestore/cloud_firestore.dart";
import "package:firebase_messaging/firebase_messaging.dart";
import "package:flutter_local_notifications/flutter_local_notifications.dart";

/// Push notification handling. It requests notification permission on first
/// launch (this also triggers the Android 13+ POST_NOTIFICATIONS prompt via
/// firebase_messaging), keeps the signed-in user's FCM token current in
/// Firestore so Cloud Functions have somewhere to send, and shows a local
/// notification when a push arrives while the app is in the foreground. FCM
/// only shows its own system-tray notification when the app is in the
/// background or terminated.
class PushService {
  final FirebaseMessaging _messaging;
  final FlutterLocalNotificationsPlugin _localNotifications;
  final FirebaseFirestore _firestore;

  static const _channel = AndroidNotificationChannel(
    "ashray_default",
    "Ashray notifications",
    description: "Match confirmations and Sarthi messages",
    importance: Importance.high,
    playSound: true,
  );

  PushService({
    FirebaseMessaging? messaging,
    FlutterLocalNotificationsPlugin? localNotifications,
    FirebaseFirestore? firestore,
  })  : _messaging = messaging ?? FirebaseMessaging.instance,
        _localNotifications = localNotifications ?? FlutterLocalNotificationsPlugin(),
        _firestore = firestore ?? FirebaseFirestore.instance;

  Future<void> initialize() async {
    await _localNotifications
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.createNotificationChannel(_channel);

    await _localNotifications.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings("@mipmap/ic_launcher"),
        iOS: DarwinInitializationSettings(),
      ),
    );

    // Triggers the system permission prompt: the POST_NOTIFICATIONS runtime
    // permission on Android 13+, the usual alert on iOS.
    await _messaging.requestPermission(alert: true, badge: true, sound: true);

    FirebaseMessaging.onMessage.listen(_showForegroundNotification);
  }

  /// Call once after sign-in, and again on token refresh, so Cloud Functions can
  /// find this device. Writes to the private profile document
  /// (/users/{uid}/private/profile) rather than the public one, since only the
  /// owner and Cloud Functions have any reason to read fcmToken.
  Future<void> registerTokenForUser(String uid) async {
    final privateRef =
        _firestore.collection("users").doc(uid).collection("private").doc("profile");
    final token = await _messaging.getToken();
    if (token != null) {
      await privateRef.update({"fcmToken": token});
    }
    _messaging.onTokenRefresh.listen((newToken) {
      privateRef.update({"fcmToken": newToken});
    });
  }

  Future<void> _showForegroundNotification(RemoteMessage message) async {
    final notification = message.notification;
    if (notification == null) return;

    await _localNotifications.show(
      id: notification.hashCode,
      title: notification.title,
      body: notification.body,
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          "ashray_default",
          "Ashray notifications",
          channelDescription: "Match confirmations and Sarthi messages",
          importance: Importance.high,
          priority: Priority.high,
          playSound: true,
        ),
        iOS: DarwinNotificationDetails(presentSound: true, presentAlert: true),
      ),
    );
  }
}
