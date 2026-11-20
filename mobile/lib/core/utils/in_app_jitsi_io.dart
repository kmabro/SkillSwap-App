import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

Future<void> launchInAppJitsiPlatform({
  required BuildContext context,
  required String meetingUrl,
  required String exchangeTitle,
  VoidCallback? onClosed,
}) async {
  final separator = meetingUrl.contains('#') ? '&' : '#';
  final tunedUrl =
      '$meetingUrl${separator}config.prejoinPageEnabled=false&config.disableDeepLinking=true';
  final uri = Uri.tryParse(tunedUrl);
  if (uri == null) return;

  await launchUrl(
    uri,
    mode: LaunchMode.inAppBrowserView,
  );
  onClosed?.call();
}
