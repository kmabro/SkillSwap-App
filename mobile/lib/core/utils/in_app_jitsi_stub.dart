import 'package:flutter/material.dart';

Future<void> launchInAppJitsiPlatform({
  required BuildContext context,
  required String meetingUrl,
  required String exchangeTitle,
  String? displayName,
  VoidCallback? onClosed,
}) async {
  throw UnsupportedError('InAppJitsi is not supported on this platform');
}
