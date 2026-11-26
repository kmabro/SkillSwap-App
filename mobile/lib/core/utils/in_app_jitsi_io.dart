import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

Future<void> launchInAppJitsiPlatform({
  required BuildContext context,
  required String meetingUrl,
  required String exchangeTitle,
  String? displayName,
  VoidCallback? onClosed,
}) async {
  // Validate origin: only permit trusted Jitsi domains
  final parsedUri = Uri.tryParse(meetingUrl);
  String activeUrl;
  if (parsedUri != null &&
      (parsedUri.host == 'jitsi.riot.im' || parsedUri.host == 'meet.jit.si')) {
    activeUrl = meetingUrl.contains('meet.jit.si')
        ? meetingUrl.replaceAll('meet.jit.si', 'jitsi.riot.im')
        : meetingUrl;
  } else {
    final room = parsedUri?.pathSegments.isNotEmpty == true
        ? parsedUri!.pathSegments.last
        : 'skillswap-room';
    activeUrl = 'https://jitsi.riot.im/$room';
  }

  final namePart = displayName != null && displayName.isNotEmpty
      ? 'userInfo.displayName=${Uri.encodeComponent(displayName)}'
      : '';

  final queryConfig = [
    if (namePart.isNotEmpty) namePart,
    'config.prejoinConfig.enabled=true',
    'config.prejoinPageEnabled=true',
    'config.enableLobby=false',
    'config.disableDeepLinking=true',
    'config.startWithAudioMuted=false',
    'config.startWithVideoMuted=false',
    'config.tileView.enabled=false',
    'config.disableTileView=true',
    'config.disableSelfView=false',
    'config.channelLastN=1',
    'config.p2p.enabled=true',
    'interfaceConfig.SHOW_JITSI_WATERMARK=false',
    'interfaceConfig.SHOW_WATERMARK_FOR_GUESTS=false',
  ].join('&');

  final separator = activeUrl.contains('#') ? '&' : '#';
  final tunedUrl = '$activeUrl$separator$queryConfig';
  final uri = Uri.tryParse(tunedUrl);
  if (uri == null) return;

  await launchUrl(
    uri,
    mode: LaunchMode.inAppBrowserView,
  );
  onClosed?.call();
}
