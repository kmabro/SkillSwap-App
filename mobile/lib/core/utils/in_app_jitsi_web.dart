import 'package:flutter/material.dart';
// ignore: depend_on_referenced_packages
import 'package:web/web.dart' as web;

Future<void> launchInAppJitsiPlatform({
  required BuildContext context,
  required String meetingUrl,
  required String exchangeTitle,
  VoidCallback? onClosed,
}) async {
  // Append Jitsi web parameters to bypass deep linking and prejoin prompts
  final separator = meetingUrl.contains('#') ? '&' : '#';
  final tunedUrl =
      '$meetingUrl${separator}config.prejoinPageEnabled=false&config.disableDeepLinking=true&config.startWithAudioMuted=false&config.startWithVideoMuted=false';

  final existing = web.document.getElementById('skillswap-jitsi-overlay');
  existing?.remove();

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
  iframe.allow = 'camera; microphone; display-capture; autoplay; clipboard-run';
  iframe.style.width = '100%';
  iframe.style.flex = '1';
  iframe.style.border = 'none';

  overlay.appendChild(bar);
  overlay.appendChild(iframe);

  web.document.body?.appendChild(overlay);

  closeBtn.onClick.listen((_) {
    overlay.remove();
    onClosed?.call();
  });
}
