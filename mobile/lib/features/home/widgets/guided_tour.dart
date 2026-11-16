import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';

/// First-launch guided tour: a one-time, five-step walkthrough of the bottom
/// tabs. Shown once per install (SharedPreferences flag checked by the
/// caller); skippable at any point.
class GuidedTourSheet extends StatefulWidget {
  const GuidedTourSheet({super.key, required this.onDone});

  final VoidCallback onDone;

  static Future<void> maybeShow(
      BuildContext context, SharedPreferencesLike prefs) async {
    const seenKey = 'skillswap_tour_seen';
    if (await prefs.getBool(seenKey) == true) return;
    if (!context.mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      isDismissible: false,
      enableDrag: false,
      backgroundColor: Colors.transparent,
      builder: (_) => GuidedTourSheet(
        onDone: () => prefs.setBool(seenKey, true),
      ),
    );
  }

  @override
  State<GuidedTourSheet> createState() => _GuidedTourSheetState();
}

/// Minimal indirection so tests can inject an in-memory store.
abstract class SharedPreferencesLike {
  Future<bool?> getBool(String key);
  Future<void> setBool(String key, bool value);
}

class _GuidedTourSheetState extends State<GuidedTourSheet> {
  final _controller = PageController();
  int _page = 0;

  static const _steps = [
    (
      Icons.home_rounded,
      'Your dashboard',
      'Weekly stats, your streak, popular skills and top exchangers — '
          'everything that matters, right here.',
    ),
    (
      Icons.explore_rounded,
      'Explore',
      'Browse the skill catalog and search people by name or username. The '
          'demand radar shows what others want to learn.',
    ),
    (
      Icons.swap_horiz_rounded,
      'Exchanges',
      'Send a request, counter-offer, accept — then meet over Jitsi and '
          'track everything in a shared learning log.',
    ),
    (
      Icons.chat_bubble_rounded,
      'Messages',
      'Chat with attachments, seen receipts and smart reply suggestions '
          'powered by AI.',
    ),
    (
      Icons.person_rounded,
      'Profile',
      'List what you offer and want, collect trust badges, ratings and '
          'skill endorsements. Complete profiles match better!',
    ),
  ];

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _finish() {
    widget.onDone();
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final isLast = _page == _steps.length - 1;
    return SafeArea(
      child: Container(
        margin: const EdgeInsets.all(12),
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(24),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: _finish,
                child: const Text('Skip'),
              ),
            ),
            SizedBox(
              height: 300,
              child: PageView.builder(
                controller: _controller,
                itemCount: _steps.length,
                onPageChanged: (i) => setState(() => _page = i),
                itemBuilder: (context, i) {
                  final (icon, title, message) = _steps[i];
                  return Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(22),
                          decoration: const BoxDecoration(
                            gradient: AppGradients.brand,
                            shape: BoxShape.circle,
                          ),
                          child:
                              Icon(icon, color: Colors.white, size: 44),
                        ),
                        const SizedBox(height: 22),
                        Text(title,
                            style: const TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w800)),
                        const SizedBox(height: 10),
                        Text(message,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                                fontSize: 14,
                                height: 1.5,
                                color: Colors.grey.shade700)),
                      ],
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < _steps.length; i++)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 250),
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    width: i == _page ? 22 : 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: i == _page
                          ? AppTheme.primaryColor
                          : Colors.black12,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () {
                  if (isLast) {
                    _finish();
                  } else {
                    _controller.nextPage(
                      duration: const Duration(milliseconds: 300),
                      curve: Curves.easeOutCubic,
                    );
                  }
                },
                child: Text(isLast ? "Let's go!" : 'Next'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
