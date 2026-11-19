import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../domain/enums.dart' show NotificationType;
import '../../domain/models/app_notification.dart' show AppNotification;
import '../../services/offline/offline_queue.dart';
import '../../services/repository_providers.dart';

/// A banner request any part of the app (or FCM foreground messages) can
/// surface through the [NotificationBannerHost].
class BannerRequest {
  const BannerRequest(
      {required this.title,
      required this.message,
      this.onTap,
      this.icon = Icons.notifications_active_outlined});

  final String title;
  final String message;
  final VoidCallback? onTap;
  final IconData icon;
}

/// Global notifier so platform-level pushes (FCM foreground) can reuse the
/// same in-app banner UI.
final inAppBannerProvider = ValueNotifier<BannerRequest?>(null);

/// Slide-in notification banners (toast-style) + the offline bar. Mount once
/// covering the shell; watches the notifications stream and banners genuinely
/// NEW unread arrivals.
class NotificationBannerHost extends ConsumerStatefulWidget {
  const NotificationBannerHost({super.key});

  @override
  ConsumerState<NotificationBannerHost> createState() =>
      _NotificationBannerHostState();
}

class _NotificationBannerHostState extends ConsumerState<NotificationBannerHost> {
  BannerRequest? _current;
  Timer? _autoDismiss;
  String? _lastSeenNotificationId;
  bool _streamInitialized = false;

  @override
  void initState() {
    super.initState();
    inAppBannerProvider.addListener(_onExternalBanner);
  }

  @override
  void dispose() {
    inAppBannerProvider.removeListener(_onExternalBanner);
    _autoDismiss?.cancel();
    super.dispose();
  }

  void _onExternalBanner() {
    final request = inAppBannerProvider.value;
    if (request != null) _show(request);
  }

  void _show(BannerRequest request) {
    _autoDismiss?.cancel();
    setState(() => _current = request);
    _autoDismiss = Timer(const Duration(seconds: 4), _hide);
  }

  void _hide() {
    _autoDismiss?.cancel();
    if (mounted) setState(() => _current = null);
  }

  IconData _iconFor(AppNotification n) => switch (n.type) {
        NotificationType.request => Icons.swap_horiz,
        NotificationType.rating => Icons.star,
        NotificationType.completionConfirmation => Icons.check_circle_outline,
        NotificationType.newMatch => Icons.person_add_alt,
        NotificationType.system => Icons.admin_panel_settings_outlined,
        NotificationType.announcement => Icons.campaign_rounded,
      };

  void _onNotifications(List<AppNotification> list) {
    if (list.isEmpty) return;
    final newest = list.first;
    if (!_streamInitialized) {
      // First snapshot: baseline so only genuinely NEW arrivals banner.
      _streamInitialized = true;
      _lastSeenNotificationId = newest.id;
      return;
    }
    if (newest.id == _lastSeenNotificationId || newest.isRead) return;
    _lastSeenNotificationId = newest.id;
    final uid = ref.read(currentUidProvider);
    final repo = ref.read(notificationsRepositoryProvider);
    final route = newest.route;
    _show(BannerRequest(
      title: newest.type.name[0].toUpperCase() + newest.type.name.substring(1),
      message: newest.message,
      icon: _iconFor(newest),
      onTap: () {
        if (uid != null && !newest.isRead) repo.markRead(uid, newest.id);
        if (route != null && route.isNotEmpty) context.go(route);
      },
    ));
  }

  @override
  Widget build(BuildContext context) {
    final list = ref.watch(notificationsProvider).value ?? const <AppNotification>[];
    if (list.isNotEmpty) _onNotifications(list);

    final scheme = Theme.of(context).colorScheme;
    final current = _current;
    final visible = current != null;

    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      child: SafeArea(
        child: AnimatedSlide(
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOutCubic,
          offset: visible ? Offset.zero : const Offset(0, -1.2),
          child: AnimatedOpacity(
            duration: const Duration(milliseconds: 250),
            opacity: visible ? 1 : 0,
            child: current == null
                ? const SizedBox(width: double.infinity)
                : Padding(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                    child: Material(
                      elevation: 6,
                      borderRadius: BorderRadius.circular(14),
                      color: scheme.surface,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () {
                          final onTap = current.onTap;
                          _hide();
                          onTap?.call();
                        },
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Row(
                            children: [
                              Icon(current.icon, color: scheme.primary),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(current.title,
                                        style: const TextStyle(
                                            fontWeight: FontWeight.w700)),
                                    const SizedBox(height: 2),
                                    Text(current.message,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis),
                                  ],
                                ),
                              ),
                              IconButton(
                                icon: const Icon(Icons.close, size: 18),
                                onPressed: _hide,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}

/// Thin connectivity bar shown while the device has no network.
class OfflineBar extends StatefulWidget {
  const OfflineBar({super.key});

  @override
  State<OfflineBar> createState() => _OfflineBarState();
}

class _OfflineBarState extends State<OfflineBar> {
  late final Stream<List<ConnectivityResult>> _stream =
      Connectivity().onConnectivityChanged;
  bool _offline = false;
  bool _justReconnected = false;
  Timer? _reconnectedTimer;

  @override
  void initState() {
    super.initState();
    Connectivity().checkConnectivity().then((results) {
      if (mounted) {
        setState(() => _offline = results.contains(ConnectivityResult.none));
      }
    });
  }

  @override
  void dispose() {
    _reconnectedTimer?.cancel();
    super.dispose();
  }

  void _setConnectivity(List<ConnectivityResult> results) {
    final offline = results.contains(ConnectivityResult.none);
    if (offline == _offline) return;
    _offline = offline;
    if (!offline) {
      // Transition offline → online: confirm the reconnection briefly.
      _justReconnected = true;
      _reconnectedTimer?.cancel();
      _reconnectedTimer = Timer(const Duration(milliseconds: 2500), () {
        if (mounted) setState(() => _justReconnected = false);
      });
    } else {
      _justReconnected = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<ConnectivityResult>>(
      stream: _stream,
      builder: (context, snapshot) {
        final results = snapshot.data;
        if (results != null) {
          _setConnectivity(results);
        }
        final showOffline = _offline;
        final showBackOnline = !_offline && _justReconnected;
        return AnimatedSize(
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
          alignment: Alignment.topCenter,
          child: showOffline
              ? ValueListenableBuilder<int>(
                  valueListenable: OfflineQueue.pendingCount,
                  builder: (context, pending, _) => Container(
                    width: double.infinity,
                    padding:
                        const EdgeInsets.symmetric(vertical: 6, horizontal: 12),
                    color: Colors.orange.shade700,
                    child: Text(
                      pending == 0
                          ? 'You are offline — changes will sync when you '
                              'reconnect.'
                          : 'You are offline — $pending action'
                              '${pending == 1 ? '' : 's'} queued and will send '
                              'automatically.',
                      textAlign: TextAlign.center,
                      style:
                          const TextStyle(color: Colors.white, fontSize: 12.5),
                    ),
                  ),
                )
              : showBackOnline
                  ? Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                          vertical: 6, horizontal: 12),
                      color: const Color(0xFF2E9E5B),
                      child: const Text(
                        'Back online — syncing your changes…',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.white, fontSize: 12.5),
                      ),
                    )
                  : const SizedBox(width: double.infinity, height: 0),
        );
      },
    );
  }
}
