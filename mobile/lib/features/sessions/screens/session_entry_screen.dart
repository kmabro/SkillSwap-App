import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../core/routing/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/haptics.dart';
import '../../../core/utils/in_app_jitsi.dart';
import '../../../core/widgets/pressable_scale.dart';
import '../../../core/widgets/states.dart';
import '../../../core/widgets/three_d_elements.dart';
import '../../../core/widgets/user_widgets.dart';
import '../../../services/repository_providers.dart';
import '../../reviews/screens/rate_screen.dart' show requestProvider;

/// Live exchange-session screen: open the Jitsi meeting, heartbeat presence
/// every 20 s, leave on exit, complete when done (web session_entry parity).
class SessionEntryScreen extends ConsumerStatefulWidget {
  const SessionEntryScreen({super.key, required this.requestId});

  final String requestId;

  @override
  ConsumerState<SessionEntryScreen> createState() =>
      _SessionEntryScreenState();
}

class _SessionEntryScreenState extends ConsumerState<SessionEntryScreen> {
  Timer? _heartbeat;
  bool _opening = false;
  bool? _lastPartnerOnline;

  @override
  void dispose() {
    _heartbeat?.cancel();
    final uid = ref.read(currentUidProvider);
    if (uid != null) {
      // Best-effort leave ping (fire and forget).
      ref
          .read(requestsRepositoryProvider)
          .leaveSession(widget.requestId, uid)
          .catchError((_) {});
    }
    super.dispose();
  }

  /// Starts the session in Firestore and immediately opens the in-app video session.
  Future<void> _startAndLaunch(String otherName, {String? existingLink}) async {
    final uid = ref.read(currentUidProvider);
    if (uid == null || _opening) return;
    Haptics.selection();
    setState(() => _opening = true);
    String targetLink = existingLink ?? '';
    try {
      final updated = await ref
          .read(requestsRepositoryProvider)
          .openSession(widget.requestId, uid);
      if (targetLink.isEmpty) {
        targetLink = updated.sessionLink ?? '';
      }
      if (targetLink.contains('meet.jit.si')) {
        targetLink = targetLink.replaceAll('meet.jit.si', 'jitsi.riot.im');
      }
      _heartbeat?.cancel();
      _heartbeat = Timer.periodic(const Duration(seconds: 15), (_) {
        ref
            .read(requestsRepositoryProvider)
            .sessionHeartbeat(widget.requestId, uid)
            .catchError((_) {});
      });
    } catch (e) {
      if (mounted) showAppError(context, e);
      if (mounted) setState(() => _opening = false);
      return;
    } finally {
      if (mounted) setState(() => _opening = false);
    }

    if (mounted && targetLink.isNotEmpty) {
      await _launchMeeting(targetLink, otherName);
    } else if (mounted) {
      showAppMessage(context, 'Room initialized. Tap again to launch.');
    }
  }

  /// Opens the Jitsi meeting in-app (overlay iframe on web, inAppBrowserView on mobile).
  Future<void> _launchMeeting(String link, String otherName) async {
    if (link.isEmpty) {
      if (mounted) showAppMessage(context, 'Meeting link is not available yet.');
      return;
    }
    Haptics.selection();
    final myName = ref.read(meProvider).value?.name ?? 'Member';
    await InAppJitsi.launchSession(
      context: context,
      meetingUrl: link,
      exchangeTitle: 'Session with $otherName',
      displayName: myName,
      onClosed: () {
        if (mounted) {
          ref.invalidate(requestProvider(widget.requestId));
        }
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final myUid = ref.watch(currentUidProvider);
    final request = ref.watch(requestProvider(widget.requestId));
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Exchange Session'),
      ),
      body: request.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorView(error: e),
        data: (request) {
          if (request == null) {
            return const EmptyState(
                icon: Icons.search_off_rounded, title: 'Exchange not found');
          }
          final r = request;
          if (myUid == null || !r.involves(myUid)) {
            return const EmptyState(
                icon: Icons.lock_outline_rounded,
                title: 'Participants only',
                message: 'You are not part of this exchange.');
          }
          if (r.sessionCompletedAt != null || !r.status.isAcceptedLike) {
            return EmptyState(
              icon: Icons.celebration_rounded,
              title: 'Session ended',
              message: 'This exchange session is no longer active.',
              action: FilledButton(
                onPressed: () => context.push('/requests/${r.id}'),
                child: const Text('View exchange details'),
              ),
            );
          }

          final started = r.sessionStartedAt != null;
          final link = r.sessionLink ?? '';
          final iAmSender = r.senderUid == myUid;
          final otherName = iAmSender ? r.receiverName : r.senderName;
          final giveSkill = iAmSender
              ? r.effectiveOfferedSkillName
              : r.effectiveRequestedSkillName;
          final getSkill = iAmSender
              ? r.effectiveRequestedSkillName
              : r.effectiveOfferedSkillName;

          final otherPing = iAmSender ? r.receiverLastPingAt : r.senderLastPingAt;
          final isPartnerOnline = otherPing != null &&
              DateTime.now().difference(otherPing).inSeconds < 45;

          if (_lastPartnerOnline == false && isPartnerOnline) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) {
                Haptics.success();
                showAppMessage(context, '🎉 $otherName has joined the video session!');
              }
            });
          }
          _lastPartnerOnline = isPartnerOnline;

          return MeshAtmosphere(
            primaryGlow: started ? const Color(0xFF32C985) : const Color(0xFF7515D5),
            secondaryGlow: const Color(0xFFA020F0),
            intensity: started ? 0.16 : 0.12,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
              children: [
                // 1. 3D Status Hero Card
                BentoCard(
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 22),
                  radius: 26,
                  accentGlow: started ? AppTheme.successColor : AppTheme.primaryColor,
                  child: Column(
                    children: [
                      ThreeDIconPlate(
                        icon: started ? Icons.videocam_rounded : Icons.videocam_outlined,
                        size: 64,
                        primaryColor: started
                            ? const Color(0xFF32C985)
                            : const Color(0xFF7515D5),
                        secondaryColor: started
                            ? const Color(0xFF00E5FF)
                            : const Color(0xFFA020F0),
                        elevation: 6,
                      ),
                      const SizedBox(height: 14),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: started
                              ? AppTheme.successColor.withValues(alpha: 0.14)
                              : AppTheme.primaryColor.withValues(alpha: 0.10),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: started
                                ? AppTheme.successColor.withValues(alpha: 0.35)
                                : AppTheme.primaryColor.withValues(alpha: 0.25),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            NeonPulseDot(
                              size: 7,
                              color: started
                                  ? AppTheme.successColor
                                  : AppTheme.primaryColor,
                            ),
                            const SizedBox(width: 7),
                            Text(
                              started ? 'JITSI ROOM ACTIVE' : 'ROOM READY TO LAUNCH',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 0.6,
                                color: started
                                    ? AppTheme.successColor
                                    : AppTheme.primaryColor,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        started ? 'Video Session Live' : 'Start Your Exchange',
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.4,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        started
                            ? 'Your private encrypted Jitsi room is open. Join now to begin sharing skills.'
                            : 'Click Start to initialize the room and notify $otherName.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 12.5,
                          height: 1.35,
                          color: theme.colorScheme.onSurface.withValues(alpha: 0.60),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                // 2. Exchange Overview Card
                BentoCard(
                  padding: const EdgeInsets.all(16),
                  radius: 20,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          UserAvatar(name: otherName, radius: 20),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Partner: $otherName',
                                  style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                if (r.sessionScheduledFor != null) ...[
                                  const SizedBox(height: 2),
                                  Text(
                                    'Scheduled: ${DateFormat('EEE, d MMM · h:mm a').format(r.sessionScheduledFor!.toLocal())}',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: theme.colorScheme.onSurface.withValues(alpha: 0.55),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      const Divider(height: 1),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: AppTheme.successColor.withValues(alpha: 0.08),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: AppTheme.successColor.withValues(alpha: 0.20),
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'YOU TEACH',
                                    style: TextStyle(
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: 0.4,
                                      color: AppTheme.successColor,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    giveSkill,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: AppTheme.primaryColor.withValues(alpha: 0.08),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: AppTheme.primaryColor.withValues(alpha: 0.20),
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'YOU LEARN',
                                    style: TextStyle(
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: 0.4,
                                      color: AppTheme.primaryColor,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    getSkill,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),

                // 3. Action Controls: Direct In-App Video Launch
                PressableScale(
                  onTap: _opening ? null : () => _startAndLaunch(otherName, existingLink: link),
                  child: Container(
                    height: 54,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: started
                            ? const [Color(0xFF32C985), Color(0xFF00C49F)]
                            : const [Color(0xFF7515D5), Color(0xFFA020F0)],
                      ),
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: [
                        BoxShadow(
                          color: (started ? AppTheme.successColor : AppTheme.primaryColor)
                              .withValues(alpha: 0.38),
                          blurRadius: 16,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    child: Center(
                      child: _opening
                          ? const SizedBox(
                              height: 22,
                              width: 22,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.2,
                                color: Colors.white,
                              ),
                            )
                          : Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  started ? Icons.videocam_rounded : Icons.play_arrow_rounded,
                                  color: Colors.white,
                                  size: 24,
                                ),
                                const SizedBox(width: 10),
                                Text(
                                  started ? 'Enter Video Session' : 'Start Video Session',
                                  style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w800,
                                    color: Colors.white,
                                    letterSpacing: -0.2,
                                  ),
                                ),
                              ],
                            ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
