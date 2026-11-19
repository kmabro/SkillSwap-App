import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/haptics.dart';
import '../../../core/widgets/pressable_scale.dart';
import '../../../core/widgets/states.dart';
import '../../../core/widgets/three_d_elements.dart';
import '../../../core/routing/app_router.dart';
import '../../../services/repository_providers.dart';

class AdminBroadcastScreen extends ConsumerStatefulWidget {
  const AdminBroadcastScreen({super.key});

  @override
  ConsumerState<AdminBroadcastScreen> createState() =>
      _AdminBroadcastScreenState();
}

class _AdminBroadcastScreenState extends ConsumerState<AdminBroadcastScreen> {
  final _titleController = TextEditingController();
  final _messageController = TextEditingController();
  String _selectedCategory = 'update';
  bool _submitting = false;

  static const _categories = [
    ('update', '📢 Platform Update', Color(0xFF7515D5)),
    ('maintenance', '🛠️ Maintenance', Color(0xFFE65100)),
    ('issue', '⚠️ System Notice', Color(0xFFF57F17)),
    ('announcement', '💡 General Announcement', Color(0xFF1976D2)),
  ];

  @override
  void dispose() {
    _titleController.dispose();
    _messageController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final message = _messageController.text.trim();
    if (message.isEmpty) {
      showAppError(context, 'Please enter an announcement message.');
      return;
    }

    final title = _titleController.text.trim();

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.campaign_rounded, color: AppTheme.primaryColor),
            SizedBox(width: 8),
            Text('Broadcast Announcement?'),
          ],
        ),
        content: Text(
          'This notification will be delivered immediately to all registered users.\n\n'
          'Preview: "${title.isNotEmpty ? "$title: " : ""}$message"',
          style: const TextStyle(fontSize: 13.5, height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppTheme.primaryColor,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Send Broadcast'),
          ),
        ],
      ),
    );

    if (confirm != true || !mounted) return;

    setState(() => _submitting = true);
    Haptics.light();
    try {
      final repo = ref.read(adminRepositoryProvider);
      final count = await repo.broadcastAnnouncement(
        message: message,
        category: _selectedCategory,
        title: title.isEmpty ? null : title,
      );
      if (mounted) {
        ref.invalidate(adminAnnouncementsProvider);
        showAppMessage(
          context,
          'Announcement broadcast successfully to $count users!',
        );
        _titleController.clear();
        _messageController.clear();
      }
    } catch (e) {
      if (mounted) showAppError(context, e);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final pastBroadcasts = ref.watch(adminAnnouncementsProvider);

    final currentTitle = _titleController.text.trim();
    final currentMessage = _messageController.text.trim();
    final previewText = currentMessage.isEmpty
        ? 'Your announcement message will appear here for all users…'
        : (currentTitle.isNotEmpty
            ? '$currentTitle: $currentMessage'
            : currentMessage);

    final activeColor = _categories
        .firstWhere((c) => c.$1 == _selectedCategory,
            orElse: () => _categories.first)
        .$3;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Broadcast Announcement'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          tooltip: '',
          onPressed: () => Navigator.of(context).maybePop(),
        ),
      ),
      body: MeshAtmosphere(
        child: ListView(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          children: [
            // Composer Bento Card
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: isDark
                    ? AppTheme.darkSurface.withValues(alpha: 0.90)
                    : Colors.white.withValues(alpha: 0.95),
                borderRadius: BorderRadius.circular(22),
                border: Border.all(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.12)
                      : AppTheme.primaryColor.withValues(alpha: 0.14),
                ),
                boxShadow: [
                  BoxShadow(
                    color: AppTheme.primaryColor
                        .withValues(alpha: isDark ? 0.20 : 0.08),
                    blurRadius: 20,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Create Announcement',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.2,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Select category, compose your update, and broadcast to all users.',
                    style: TextStyle(
                      fontSize: 12,
                      color: theme.colorScheme.onSurface
                          .withValues(alpha: isDark ? 0.65 : 0.60),
                    ),
                  ),
                  const SizedBox(height: 14),

                  // Category selector
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final cat in _categories)
                          Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: ChoiceChip(
                              label: Text(cat.$2),
                              labelStyle: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: _selectedCategory == cat.$1
                                    ? Colors.white
                                    : null,
                              ),
                              selected: _selectedCategory == cat.$1,
                              selectedColor: cat.$3,
                              onSelected: (selected) {
                                if (selected) {
                                  Haptics.selection();
                                  setState(() => _selectedCategory = cat.$1);
                                }
                              },
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),

                  // Title field
                  TextField(
                    controller: _titleController,
                    onChanged: (_) => setState(() {}),
                    maxLength: 60,
                    decoration: InputDecoration(
                      labelText: 'Announcement Title (optional)',
                      hintText: 'e.g., Scheduled Maintenance Tonight',
                      counterText: '',
                      filled: true,
                      fillColor: isDark
                          ? Colors.white.withValues(alpha: 0.04)
                          : AppTheme.primaryColor.withValues(alpha: 0.04),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide(
                          color: isDark
                              ? Colors.white.withValues(alpha: 0.12)
                              : AppTheme.primaryColor.withValues(alpha: 0.18),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),

                  // Message field
                  TextField(
                    controller: _messageController,
                    onChanged: (_) => setState(() {}),
                    maxLines: 4,
                    maxLength: 250,
                    decoration: InputDecoration(
                      labelText: 'Message Body *',
                      hintText:
                          'Write your platform update or announcement (max 250 characters)…',
                      filled: true,
                      fillColor: isDark
                          ? Colors.white.withValues(alpha: 0.04)
                          : AppTheme.primaryColor.withValues(alpha: 0.04),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide(
                          color: isDark
                              ? Colors.white.withValues(alpha: 0.12)
                              : AppTheme.primaryColor.withValues(alpha: 0.18),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Live Preview
                  const Text(
                    'Live Notification Preview',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 12),
                    decoration: BoxDecoration(
                      color: activeColor.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: activeColor.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: activeColor.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(Icons.campaign_rounded,
                              size: 20, color: activeColor),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                previewText,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  height: 1.35,
                                  color: currentMessage.isEmpty
                                      ? theme.colorScheme.onSurface
                                          .withValues(alpha: 0.45)
                                      : null,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'just now · Tap to view details',
                                style: TextStyle(
                                  fontSize: 10.5,
                                  color: theme.colorScheme.onSurface
                                      .withValues(alpha: 0.50),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),

                  // Send button
                  SizedBox(
                    width: double.infinity,
                    child: PressableScale(
                      onTap: _submitting ? null : _submit,
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [Color(0xFF6510B8), Color(0xFFA020F0)],
                          ),
                          borderRadius: BorderRadius.circular(14),
                          boxShadow: [
                            BoxShadow(
                              color:
                                  AppTheme.primaryColor.withValues(alpha: 0.35),
                              blurRadius: 10,
                              offset: const Offset(0, 3),
                            ),
                          ],
                        ),
                        alignment: Alignment.center,
                        child: _submitting
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  valueColor: AlwaysStoppedAnimation<Color>(
                                      Colors.white),
                                ),
                              )
                            : const Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(Icons.send_rounded,
                                      size: 17, color: Colors.white),
                                  SizedBox(width: 8),
                                  Text(
                                    'Broadcast to All Users',
                                    style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w800,
                                      color: Colors.white,
                                    ),
                                  ),
                                ],
                              ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),

            // Past Announcements Header
            const Text(
              'Past Broadcast Announcements',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.2,
              ),
            ),
            const SizedBox(height: 8),

            // Past Announcements List
            pastBroadcasts.when(
              loading: () => const Center(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: CircularProgressIndicator(),
                ),
              ),
              error: (e, _) => ErrorView(error: e),
              data: (list) {
                if (list.isEmpty) {
                  return const Padding(
                    padding: EdgeInsets.symmetric(vertical: 16),
                    child: EmptyState(
                      icon: Icons.campaign_outlined,
                      title: 'No past announcements',
                      message:
                          'Announcements broadcast to all users will be recorded here.',
                    ),
                  );
                }

                return Column(
                  children: [
                    for (final item in list)
                      Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: isDark
                              ? AppTheme.darkSurface.withValues(alpha: 0.75)
                              : Colors.white.withValues(alpha: 0.90),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: isDark
                                ? Colors.white.withValues(alpha: 0.08)
                                : AppTheme.primaryColor.withValues(alpha: 0.10),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: AppTheme.primaryColor
                                        .withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Text(
                                    (item['category'] as String? ?? 'general')
                                        .toUpperCase(),
                                    style: const TextStyle(
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.w800,
                                      color: AppTheme.primaryColor,
                                    ),
                                  ),
                                ),
                                const Spacer(),
                                if (item['recipientCount'] != null)
                                  Row(
                                    children: [
                                      const Icon(Icons.people_outline_rounded,
                                          size: 13),
                                      const SizedBox(width: 4),
                                      Text(
                                        '${item['recipientCount']} recipients',
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: theme.colorScheme.onSurface
                                              .withValues(alpha: 0.55),
                                        ),
                                      ),
                                    ],
                                  ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            if ((item['title'] as String?)?.isNotEmpty ?? false)
                              Text(
                                item['title'] as String,
                                style: const TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            Text(
                              item['message'] as String? ?? '',
                              style: TextStyle(
                                fontSize: 12.5,
                                height: 1.35,
                                color: theme.colorScheme.onSurface
                                    .withValues(alpha: 0.8),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
