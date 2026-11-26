import 'package:flutter/material.dart';

import 'in_app_jitsi_stub.dart'
    if (dart.library.js_interop) 'in_app_jitsi_web.dart'
    if (dart.library.io) 'in_app_jitsi_io.dart';

class InAppJitsi {
  /// Launches the private video exchange session in-app.
  /// On Web: renders in an in-app overlay iframe with a close bar.
  /// On Mobile: launches in-app browser view (Chrome Custom Tabs / Safari VC).
  static Future<void> launchSession({
    required BuildContext context,
    required String meetingUrl,
    required String exchangeTitle,
    String? displayName,
    VoidCallback? onClosed,
  }) async {
    await launchInAppJitsiPlatform(
      context: context,
      meetingUrl: meetingUrl,
      exchangeTitle: exchangeTitle,
      displayName: displayName,
      onClosed: onClosed,
    );
  }
}
