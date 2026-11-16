import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/failures.dart';
import '../../../core/routing/app_router.dart';
import '../../../domain/enums.dart';
import '../../../domain/models/user_profile.dart';
import '../../../services/repository_providers.dart';

/// Report + block bottom sheet (web parity: report reasons, one-active-report
/// rule; blocking auto-rejects active requests).
Future<void> showReportBlockSheet(
    BuildContext context, WidgetRef ref, UserProfile target) async {
  final myUid = ref.read(currentUidProvider);
  if (myUid == null || myUid == target.uid) return;

  final blocked = await ref
      .read(userRepositoryProvider)
      .isBlockedEitherDirection(myUid, target.uid);

  if (!context.mounted) return;
  await showModalBottomSheet<void>(
    context: context,
    builder: (sheetContext) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.flag_outlined),
            title: const Text('Report user'),
            subtitle: const Text('Spam, abuse, fake profile…'),
            onTap: () {
              Navigator.pop(sheetContext);
              _showReportForm(context, ref, target);
            },
          ),
          ListTile(
            leading: Icon(blocked ? Icons.lock_open : Icons.block),
            title: Text(blocked ? 'Unblock user' : 'Block user'),
            subtitle: Text(blocked
                ? 'Allow new exchanges and messages again'
                : 'Active requests will be rejected automatically'),
            onTap: () async {
              Navigator.pop(sheetContext);
              try {
                if (blocked) {
                  await ref
                      .read(userRepositoryProvider)
                      .unblockUser(myUid, target.uid);
                  if (context.mounted) {
                    showAppMessage(context, 'Unblocked.');
                  }
                } else {
                  await ref
                      .read(userRepositoryProvider)
                      .blockUser(myUid, target.uid, target.name);
                  if (context.mounted) {
                    showAppMessage(context, 'Blocked. Active requests were rejected.');
                  }
                }
              } on Failure catch (e) {
                if (context.mounted) showAppError(context, e);
              }
            },
          ),
        ],
      ),
    ),
  );
}

Future<void> _showReportForm(
    BuildContext context, WidgetRef ref, UserProfile target) async {
  var reason = ReportReason.spam;
  var attachments = <PlatformFile>[];
  final description = TextEditingController();

  final confirmed = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    builder: (sheetContext) => StatefulBuilder(
      builder: (sheetContext, setSheetState) => Padding(
        padding: EdgeInsets.only(
          left: 16,
          right: 16,
          top: 16,
          bottom: MediaQuery.of(sheetContext).viewInsets.bottom + 16,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Report ${target.name}'),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              children: [
                for (final r in ReportReason.values)
                  ChoiceChip(
                    label: Text(r.label),
                    selected: reason == r,
                    onSelected: (_) => setSheetState(() => reason = r),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: description,
              maxLines: 3,
              maxLength: 1000,
              decoration: const InputDecoration(
                labelText: 'What happened? (optional)',
              ),
            ),
            const SizedBox(height: 4),
            OutlinedButton.icon(
              onPressed: () async {
                final result = await FilePicker.platform.pickFiles(
                  type: FileType.any,
                  allowMultiple: true,
                  withData: true,
                );
                if (result != null && result.files.isNotEmpty) {
                  setSheetState(() => attachments.addAll(result.files));
                }
              },
              icon: const Icon(Icons.attach_file),
              label: Text(attachments.isEmpty
                  ? 'Attach proof (optional)'
                  : '${attachments.length} file(s) attached — tap to add more'),
            ),
            if (attachments.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    for (final (i, f) in attachments.indexed)
                      InputChip(
                        label: Text(f.name,
                            overflow: TextOverflow.ellipsis, maxLines: 1),
                        onDeleted: () =>
                            setSheetState(() => attachments.removeAt(i)),
                      ),
                  ],
                ),
              ),
            const SizedBox(height: 8),
            FilledButton(
              onPressed: () => Navigator.pop(sheetContext, true),
              child: const Text('Submit report'),
            ),
          ],
        ),
      ),
    ),
  );
  if (confirmed != true) return;

  final myUid = ref.read(currentUidProvider);
  if (myUid == null) return;
  try {
    // Upload proof files first (web parity: report attachments).
    final urls = <String>[];
    for (final file in attachments) {
      final bytes = file.bytes;
      if (bytes == null) continue;
      final uploaded = await ref
          .read(cloudinaryClientProvider)
          .uploadAttachment(
              bytes: bytes, fileName: file.name, uid: myUid);
      urls.add(uploaded.url);
    }
    await ref.read(reportsRepositoryProvider).submitReport(
          reporterUid: myUid,
          targetUid: target.uid,
          reasonLabel: reason.label,
          description: description.text,
          attachmentUrls: urls,
        );
    if (context.mounted) {
      showAppMessage(context, 'Report submitted. Thank you.');
    }
  } on Failure catch (e) {
    if (context.mounted) showAppError(context, e);
  } catch (e) {
    if (context.mounted) showAppError(context, e);
  }
}
