import 'dart:js_interop';
// ignore: depend_on_referenced_packages
import 'package:web/web.dart' as web;

Future<void> requestWebNotificationPermission() async {
  try {
    await web.Notification.requestPermission().toDart;
  } catch (_) {}
}

void showWebNotification({required String title, required String body}) {
  try {
    if (web.Notification.permission == 'granted') {
      final options = web.NotificationOptions(body: body, icon: 'favicon.png');
      web.Notification(title, options);
    }
  } catch (_) {}
}
