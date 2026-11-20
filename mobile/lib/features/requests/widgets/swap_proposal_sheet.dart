import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/haptics.dart';
import '../../../core/widgets/user_widgets.dart';
import '../../../domain/enums.dart';
import '../../../domain/models/user_profile.dart';
import '../../../services/repository_providers.dart';
import '../../matching/controllers/matches_controller.dart';

/// Modal bottom sheet to propose a direct skill exchange with another user.
Future<void> showSwapProposalSheet(
  BuildContext context,
  WidgetRef ref,
  UserProfile targetUser, {
  String? preselectedTheirSkillId,
  String? preselectedMySkillId,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _SwapProposalSheetDialog(
      targetUser: targetUser,
      preselectedTheirSkillId: preselectedTheirSkillId,
      preselectedMySkillId: preselectedMySkillId,
    ),
  );
}

class _SwapProposalSheetDialog extends ConsumerStatefulWidget {
  const _SwapProposalSheetDialog({
    required this.targetUser,
    this.preselectedTheirSkillId,
    this.preselectedMySkillId,
  });

  final UserProfile targetUser;
  final String? preselectedTheirSkillId;
  final String? preselectedMySkillId;

  @override
  ConsumerState<_SwapProposalSheetDialog> createState() =>
      _SwapProposalSheetDialogState();
}

class _SwapProposalSheetDialogState
    extends ConsumerState<_SwapProposalSheetDialog> {
  String? _selectedTheirSkillId;
  String? _selectedTheirSkillName;
  String? _selectedMySkillId;
  String? _selectedMySkillName;
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    _selectedTheirSkillId = widget.preselectedTheirSkillId;
    _selectedMySkillId = widget.preselectedMySkillId;
  }

  Future<void> _submit() async {
    if (_selectedTheirSkillId == null || _selectedMySkillId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select both skills for the swap.')),
      );
      return;
    }
    setState(() => _sending = true);
    Haptics.light();

    final error = await sendExchangeRequest(
      ref,
      widget.targetUser.uid,
      teachSkillId: _selectedMySkillId!,
      teachSkillName: _selectedMySkillName ?? 'Offered Skill',
      receiveSkillId: _selectedTheirSkillId!,
      receiveSkillName: _selectedTheirSkillName ?? 'Requested Skill',
    );

    if (!mounted) return;
    setState(() => _sending = false);

    if (error != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error), backgroundColor: AppTheme.dangerColor),
      );
    } else {
      Haptics.success();
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Swap request sent to ${widget.targetUser.name}! You can track it in Requests.',
          ),
          backgroundColor: AppTheme.successColor,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final myUid = ref.watch(currentUidProvider) ?? '';

    final theirSkillsAsync =
        ref.watch(userSkillsForProvider(widget.targetUser.uid));
    final mySkillsAsync = ref.watch(userSkillsForProvider(myUid));

    return Container(
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E172A) : Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.25),
            blurRadius: 30,
            offset: const Offset(0, -6),
          ),
        ],
      ),
      padding: EdgeInsets.fromLTRB(
        22,
        14,
        22,
        MediaQuery.of(context).viewInsets.bottom + 28,
      ),
      child: SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Grab handle
              Center(
                child: Container(
                  width: 40,
                  height: 4.5,
                  decoration: BoxDecoration(
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.22),
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // Header
              Row(
                children: [
                  UserAvatar(profile: widget.targetUser, radius: 24),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Propose Skill Swap',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                            fontSize: 17,
                          ),
                        ),
                        Text(
                          'Exchange skills with ${widget.targetUser.name}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurface
                                .withValues(alpha: 0.65),
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              const SizedBox(height: 20),

              // Step 1: Skill you want to learn from them
              Text(
                '1. What you want to learn from ${widget.targetUser.name.split(' ').first}:',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.primaryColor,
                ),
              ),
              const SizedBox(height: 8),
              theirSkillsAsync.when(
                loading: () => const Center(
                  child: SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
                error: (_, __) => const Text('Could not load skills.'),
                data: (skills) {
                  final offered =
                      skills.where((s) => s.kind == SkillKind.offered).toList();
                  if (offered.isEmpty) {
                    return Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.grey.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        '${widget.targetUser.name} has not listed offered skills yet.',
                        style: const TextStyle(fontSize: 12.5),
                      ),
                    );
                  }
                  if (_selectedTheirSkillId != null) {
                    final match = offered.where((s) => s.skillId == _selectedTheirSkillId);
                    if (match.isNotEmpty) {
                      _selectedTheirSkillName = match.first.displayLabel;
                    }
                  } else if (offered.isNotEmpty) {
                    _selectedTheirSkillId = offered.first.skillId;
                    _selectedTheirSkillName = offered.first.displayLabel;
                  }
                  return DropdownButtonFormField<String>(
                    initialValue: _selectedTheirSkillId,
                    isExpanded: true,
                    decoration: InputDecoration(
                      prefixIcon: const Icon(Icons.school_rounded,
                          color: AppTheme.primaryColor, size: 20),
                      filled: true,
                      fillColor: theme.colorScheme.surface,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: BorderSide(
                            color: theme.colorScheme.outlineVariant),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: BorderSide(
                            color: theme.colorScheme.outlineVariant),
                      ),
                    ),
                    items: [
                      for (final s in offered)
                        DropdownMenuItem(
                          value: s.skillId,
                          child: Text(
                            '${s.displayLabel} (${s.level.label})',
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                    ],
                    onChanged: (v) {
                      setState(() {
                        _selectedTheirSkillId = v;
                        _selectedTheirSkillName = offered
                            .firstWhere((s) => s.skillId == v)
                            .displayLabel;
                      });
                    },
                  );
                },
              ),
              const SizedBox(height: 18),

              // Swap Divider Icon
              const Center(
                child: CircleAvatar(
                  radius: 16,
                  backgroundColor: Color(0xFFF3EEFA),
                  child: Icon(Icons.swap_vert_rounded,
                      color: AppTheme.primaryColor, size: 20),
                ),
              ),
              const SizedBox(height: 14),

              // Step 2: Skill you will teach in return
              const Text(
                '2. What you will teach in return:',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.secondaryColor,
                ),
              ),
              const SizedBox(height: 8),
              mySkillsAsync.when(
                loading: () => const Center(
                  child: SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
                error: (_, __) => const Text('Could not load your skills.'),
                data: (skills) {
                  final myOffered =
                      skills.where((s) => s.kind == SkillKind.offered).toList();
                  if (myOffered.isEmpty) {
                    return Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppTheme.dangerColor.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                            color:
                                AppTheme.dangerColor.withValues(alpha: 0.2)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'You have not added any skills you can teach yet.',
                            style: TextStyle(
                                fontSize: 12.5, fontWeight: FontWeight.w600),
                          ),
                          const SizedBox(height: 6),
                          TextButton.icon(
                            style: TextButton.styleFrom(
                                padding: EdgeInsets.zero,
                                visualDensity: VisualDensity.compact),
                            onPressed: () {
                              Navigator.pop(context);
                              context.push('/profile/skills');
                            },
                            icon: const Icon(Icons.add_circle_outline_rounded,
                                size: 16),
                            label: const Text('Add a skill you can teach'),
                          ),
                        ],
                      ),
                    );
                  }
                  if (_selectedMySkillId != null) {
                    final match = myOffered.where((s) => s.skillId == _selectedMySkillId);
                    if (match.isNotEmpty) {
                      _selectedMySkillName = match.first.displayLabel;
                    }
                  } else if (myOffered.isNotEmpty) {
                    _selectedMySkillId = myOffered.first.skillId;
                    _selectedMySkillName = myOffered.first.displayLabel;
                  }
                  return DropdownButtonFormField<String>(
                    initialValue: _selectedMySkillId,
                    isExpanded: true,
                    decoration: InputDecoration(
                      prefixIcon: const Icon(Icons.handshake_rounded,
                          color: AppTheme.secondaryColor, size: 20),
                      filled: true,
                      fillColor: theme.colorScheme.surface,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: BorderSide(
                            color: theme.colorScheme.outlineVariant),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: BorderSide(
                            color: theme.colorScheme.outlineVariant),
                      ),
                    ),
                    items: [
                      for (final s in myOffered)
                        DropdownMenuItem(
                          value: s.skillId,
                          child: Text(
                            '${s.displayLabel} (${s.level.label})',
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                    ],
                    onChanged: (v) {
                      setState(() {
                        _selectedMySkillId = v;
                        _selectedMySkillName = myOffered
                            .firstWhere((s) => s.skillId == v)
                            .displayLabel;
                      });
                    },
                  );
                },
              ),
              const SizedBox(height: 24),

              // Action button
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16)),
                  backgroundColor: AppTheme.primaryColor,
                ),
                onPressed: _sending ? null : _submit,
                icon: _sending
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white),
                      )
                    : const Icon(Icons.send_rounded, size: 18),
                label: Text(
                  _sending ? 'Sending Request...' : 'Send Swap Request',
                  style: const TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
