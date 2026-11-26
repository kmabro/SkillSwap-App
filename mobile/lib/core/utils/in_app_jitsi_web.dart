import 'package:flutter/material.dart';
// ignore: depend_on_referenced_packages
import 'package:web/web.dart' as web;

Future<void> launchInAppJitsiPlatform({
  required BuildContext context,
  required String meetingUrl,
  required String exchangeTitle,
  String? displayName,
  VoidCallback? onClosed,
}) async {
  // Validate origin: only permit trusted Jitsi domains (prevents untrusted origin embedding)
  final parsedUri = Uri.tryParse(meetingUrl);
  String activeUrl;
  if (parsedUri != null && (parsedUri.host == 'jitsi.riot.im' || parsedUri.host == 'meet.jit.si')) {
    activeUrl = meetingUrl.contains('meet.jit.si')
        ? meetingUrl.replaceAll('meet.jit.si', 'jitsi.riot.im')
        : meetingUrl;
  } else {
    // If not a recognized trusted Jitsi domain, safely extract room path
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
    // WhatsApp-like 1-on-1 layout: remote partner full screen, self in small floating corner PiP
    'config.tileView.enabled=false',
    'config.disableTileView=true',
    'config.disableSelfView=false',
    'config.filmStripOnly=false',
    'config.channelLastN=1',
    'config.p2p.enabled=true',
    'interfaceConfig.SHOW_JITSI_WATERMARK=false',
    'interfaceConfig.SHOW_WATERMARK_FOR_GUESTS=false',
  ].join('&');

  final separator = activeUrl.contains('#') ? '&' : '#';
  final tunedUrl = '$activeUrl$separator$queryConfig';

  // Ensure any existing session iframe terminates WebRTC immediately to avoid duplicate participants
  final existing = web.document.getElementById('skillswap-jitsi-overlay');
  if (existing != null) {
    final oldIframes = existing.querySelectorAll('iframe');
    for (var i = 0; i < oldIframes.length; i++) {
      (oldIframes.item(i) as web.HTMLIFrameElement).src = 'about:blank';
    }
    existing.remove();
  }

  final overlay = web.document.createElement('div') as web.HTMLDivElement;
  overlay.id = 'skillswap-jitsi-overlay';
  overlay.style.position = 'fixed';
  overlay.style.top = '0';
  overlay.style.left = '0';
  overlay.style.width = '100vw';
  overlay.style.height = '100vh';
  overlay.style.zIndex = '999999';
  overlay.style.backgroundColor = '#18122B';
  overlay.style.display = 'flex';
  overlay.style.flexDirection = 'column';

  // In-app header bar
  final bar = web.document.createElement('div') as web.HTMLDivElement;
  bar.style.height = '52px';
  bar.style.backgroundColor = '#21102F';
  bar.style.display = 'flex';
  bar.style.alignItems = 'center';
  bar.style.justifyContent = 'space-between';
  bar.style.padding = '0 16px';
  bar.style.boxSizing = 'border-box';
  bar.style.borderBottom = '1px solid rgba(255,255,255,0.12)';

  final titleEl = web.document.createElement('div') as web.HTMLDivElement;
  titleEl.style.display = 'flex';
  titleEl.style.alignItems = 'center';
  titleEl.style.gap = '8px';

  final dot = web.document.createElement('span') as web.HTMLSpanElement;
  dot.style.width = '10px';
  dot.style.height = '10px';
  dot.style.backgroundColor = '#32C985';
  dot.style.borderRadius = '50%';
  dot.style.display = 'inline-block';

  final text = web.document.createElement('span') as web.HTMLSpanElement;
  text.innerText = exchangeTitle;
  text.style.color = '#FFFFFF';
  text.style.fontWeight = '700';
  text.style.fontFamily = 'PlusJakartaSans, system-ui, sans-serif';
  text.style.fontSize = '14px';

  titleEl.appendChild(dot);
  titleEl.appendChild(text);

  final closeBtn = web.document.createElement('button') as web.HTMLButtonElement;
  closeBtn.innerText = '✕ Leave Session';
  closeBtn.style.backgroundColor = '#7515D5';
  closeBtn.style.color = '#FFFFFF';
  closeBtn.style.border = 'none';
  closeBtn.style.borderRadius = '10px';
  closeBtn.style.padding = '8px 16px';
  closeBtn.style.fontSize = '13px';
  closeBtn.style.fontWeight = '700';
  closeBtn.style.fontFamily = 'PlusJakartaSans, system-ui, sans-serif';
  closeBtn.style.cursor = 'pointer';

  bar.appendChild(titleEl);
  bar.appendChild(closeBtn);

  final iframe = web.document.createElement('iframe') as web.HTMLIFrameElement;
  iframe.src = tunedUrl;
  iframe.setAttribute('allow', 'camera *; microphone *; display-capture *; autoplay *; clipboard-read; clipboard-write; fullscreen *');
  iframe.setAttribute('allowfullscreen', 'true');
  iframe.title = 'In-app video session';
  iframe.style.width = '100%';
  iframe.style.height = 'calc(100vh - 52px)';
  iframe.style.flex = '1';
  iframe.style.border = 'none';
  iframe.style.backgroundColor = '#18122B';

  overlay.appendChild(bar);
  overlay.appendChild(iframe);

  web.document.body?.appendChild(overlay);

  closeBtn.onClick.listen((_) {
    iframe.src = 'about:blank';
    overlay.remove();
    onClosed?.call();
  });
}
