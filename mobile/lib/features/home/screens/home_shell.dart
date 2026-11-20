import 'dart:async';
import 'dart:ui';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/routing/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/haptics.dart';
import '../../../core/widgets/overlay_banners.dart';
import '../../../domain/enums.dart';
import '../../../services/firebase/firebase_providers.dart';
import '../../../services/notifications/drawer_notification_service.dart';
import '../../../services/offline/offline_sync_host.dart';
import '../../../services/repository_providers.dart';
/*  */
/// Bottom-navigation shell: Home, Explore, Requests, Messages, Profile —
/// with live unread badges on Requests (incoming pending) and Messages.
///
/// Also runs the presence heartbeat (web `/update-activity` parity): while
/// the app is in use it refreshes `lastSeenAt` every 60 s so chat headers
/// and presence labels stay truthful.
class HomeShell extends ConsumerStatefulWidget {
  const HomeShell({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  @override
  ConsumerState<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends ConsumerState<HomeShell>
    with WidgetsBindingObserver {
  Timer? _presence;

  bool _blockedHandled = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _startPresence();
    final uid = ref.read(currentUidProvider);
    if (uid != null) {
      final bootstrap = ref.read(firebaseBootstrapProvider);
      DrawerNotificationService.startListening(bootstrap, uid);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _presence?.cancel();
    DrawerNotificationService.stopListening();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Web parity: only ping while the app is actually visible.
    if (state == AppLifecycleState.resumed) {
      _startPresence();
    } else {
      _presence?.cancel();
      _presence = null;
    }
  }

  void _startPresence() {
    _presence?.cancel();
    _pingPresence();
    _presence =
        Timer.periodic(const Duration(seconds: 60), (_) => _pingPresence());
  }

  void _pingPresence() {
    final uid = ref.read(currentUidProvider);
    if (uid == null) return;
    ref
        .read(firebaseBootstrapProvider)
        .firestore
        .collection('users')
        .doc(uid)
        .set({'lastSeenAt': FieldValue.serverTimestamp()},
            SetOptions(merge: true)).catchError((_) {});
  }

  /// Web parity: when an admin blocks the account mid-session, the user is
  /// signed out immediately (their profile doc is streamed live).
  Future<void> _handleBlockedOnce() async {
    if (_blockedHandled) return;
    _blockedHandled = true;
    try {
      await ref.read(authRepositoryProvider).logout();
    } catch (_) {}
    if (!mounted) return;
    showAppMessage(context, 'Your account has been blocked. Contact support.');
    context.go('/welcome');
  }

  @override
  Widget build(BuildContext context) {
    // Blocked accounts are ejected once. Without the guard this ran on every
    // rebuild (and on every profile heartbeat), firing a logout + snackbar +
    // navigation over and over while the sign-out was in flight.
    ref.listen(meProvider, (prev, next) {
      if (next.value?.isBlocked == true) _handleBlockedOnce();
    });
    ref.listen<String?>(currentUidProvider, (prev, next) {
      if (next != null && next.isNotEmpty) {
        final bootstrap = ref.read(firebaseBootstrapProvider);
        DrawerNotificationService.startListening(bootstrap, next);
      } else {
        DrawerNotificationService.stopListening();
      }
    });
    if (ref.read(meProvider).value?.isBlocked == true) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _handleBlockedOnce());
    }

    final unreadChats = ref.watch(unreadMessagesCountProvider);
    final incoming = ref.watch(incomingRequestsProvider).value ?? const [];
    final pendingRequests =
        incoming.where((r) => r.status == RequestStatus.pending).length;

    return OfflineSyncHost(
      child: Scaffold(
        body: Column(
          children: [
            const OfflineBar(),
            Expanded(
              child: Stack(
                children: [
                  widget.navigationShell,
                  const NotificationBannerHost(),
                ],
              ),
            ),
          ],
        ),
        bottomNavigationBar: _PillNavBar(
          currentIndex: widget.navigationShell.currentIndex,
          onTap: (i) {
            if (i == widget.navigationShell.currentIndex) return;
            // Selection tick — tab changes are the most frequent gesture in
            // the app, so they get the lightest possible feedback.
            Haptics.selection();
            widget.navigationShell.goBranch(
              i,
              initialLocation: i == widget.navigationShell.currentIndex,
            );
          },
          pendingRequests: pendingRequests,
          unreadChats: unreadChats,
        ),
      ),
    );
  }
}

/// Floating 2026 Glassmorphic Bottom Navigation Bar —
/// Elevated frosted glass dock, animated selected glowing capsule,
/// micro-spring icon transitions, and live indicator badges.
class _PillNavBar extends StatelessWidget {
  const _PillNavBar({
    required this.currentIndex,
    required this.onTap,
    required this.pendingRequests,
    required this.unreadChats,
  });

  final int currentIndex;
  final ValueChanged<int> onTap;
  final int pendingRequests;
  final int unreadChats;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final items = [
      (Icons.home_outlined, Icons.home_rounded, 'Home', 0),
      (Icons.explore_outlined, Icons.explore_rounded, 'Explore', 0),
      (
        Icons.swap_horiz_rounded,
        Icons.swap_horiz_rounded,
        'Requests',
        pendingRequests
      ),
      (Icons.chat_bubble_outline_rounded, Icons.chat_bubble_rounded, 'Messages', unreadChats),
      (Icons.person_outline_rounded, Icons.person_rounded, 'Profile', 0),
    ];

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(26),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
            child: Container(
              height: 66,
              decoration: BoxDecoration(
                color: dark
                    ? AppTheme.darkSurface.withValues(alpha: 0.82)
                    : Colors.white.withValues(alpha: 0.88),
                borderRadius: BorderRadius.circular(26),
                border: Border.all(
                  color: dark
                      ? Colors.white.withValues(alpha: 0.12)
                      : Colors.white.withValues(alpha: 0.80),
                  width: 1.2,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: dark ? 0.35 : 0.08),
                    blurRadius: 26,
                    offset: const Offset(0, 10),
                  ),
                  BoxShadow(
                    color: AppTheme.primaryColor.withValues(alpha: dark ? 0.20 : 0.08),
                    blurRadius: 20,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Row(
                children: [
                  for (final (index, item) in items.indexed)
                    Expanded(
                      child: _PillNavItem(
                        icon: item.$1,
                        activeIcon: item.$2,
                        label: item.$3,
                        badgeCount: item.$4,
                        selected: index == currentIndex,
                        onTap: () => onTap(index),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PillNavItem extends StatelessWidget {
  const _PillNavItem({
    required this.icon,
    required this.activeIcon,
    required this.label,
    required this.badgeCount,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final IconData activeIcon;
  final String label;
  final int badgeCount;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    Widget iconWidget = Icon(
      selected ? activeIcon : icon,
      size: selected ? 22 : 21,
      color: selected
          ? Colors.white
          : (isDark ? Colors.white60 : scheme.onSurface.withValues(alpha: 0.58)),
    );

    if (badgeCount > 0) {
      iconWidget = Badge(
        backgroundColor: AppTheme.dangerColor,
        label: Text(
          badgeCount > 9 ? '9+' : '$badgeCount',
          style: const TextStyle(
            fontSize: 9.5,
            fontWeight: FontWeight.w800,
            color: Colors.white,
          ),
        ),
        child: iconWidget,
      );
    }

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Center(
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOutCubic,
          margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
          padding: EdgeInsets.symmetric(
            horizontal: selected ? 12 : 8,
            vertical: 4,
          ),
          decoration: BoxDecoration(
            gradient: selected
                ? const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      Color(0xFF7515D5),
                      Color(0xFFA020F0),
                    ],
                  )
                : null,
            borderRadius: BorderRadius.circular(20),
            boxShadow: selected
                ? [
                    BoxShadow(
                      color: AppTheme.primaryColor.withValues(alpha: 0.38),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ]
                : null,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AnimatedScale(
                scale: selected ? 1.05 : 1.0,
                duration: const Duration(milliseconds: 240),
                curve: Curves.easeOutBack,
                child: iconWidget,
              ),
              const SizedBox(height: 2),
              AnimatedDefaultTextStyle(
                duration: const Duration(milliseconds: 200),
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                  color: selected
                      ? Colors.white
                      : (isDark
                          ? Colors.white60
                          : scheme.onSurface.withValues(alpha: 0.58)),
                  letterSpacing: -0.1,
                ),
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
