import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/routing/app_router.dart';
import '../../../core/widgets/fade_in.dart';
import '../../../core/widgets/states.dart';
import '../../../services/firebase/firebase_providers.dart';
import '../../../services/push/push_relay.dart';
import '../../../services/repository_providers.dart';

/// Admin → Platform settings: the six runtime feature flags from the web app.
class AdminSettingsScreen extends ConsumerStatefulWidget {
  const AdminSettingsScreen({super.key});

  @override
  ConsumerState<AdminSettingsScreen> createState() =>
      _AdminSettingsScreenState();
}

class _AdminSettingsScreenState extends ConsumerState<AdminSettingsScreen> {
  bool _busy = false;
  String _dataset = 'users';
  String _format = 'csv';
  bool _exporting = false;
  final _broadcastTitle = TextEditingController();
  final _broadcastBody = TextEditingController();
  bool _broadcasting = false;

  @override
  void dispose() {
    _broadcastTitle.dispose();
    _broadcastBody.dispose();
    super.dispose();
  }

  Future<void> _broadcast() async {
    final body = _broadcastBody.text.trim();
    if (body.isEmpty || _broadcasting) return;
    setState(() => _broadcasting = true);
    try {
      final error = await PushRelay.broadcast(
        title: _broadcastTitle.text.trim().isEmpty
            ? 'SkillSwap'
            : _broadcastTitle.text.trim(),
        body: body,
      );
      if (mounted) {
        showAppMessage(context, error ?? 'Broadcast sent to all devices.');
        if (error == null) {
          _broadcastTitle.clear();
          _broadcastBody.clear();
        }
      }
    } finally {
      if (mounted) setState(() => _broadcasting = false);
    }
  }

  // Keys ARE the real Firestore collection names — web parity datasets plus
  // blocks/notifications so every moderation-relevant collection can be
  // exported.
  static const _datasets = {
    'users': 'Users',
    'skills': 'Skills',
    'exchangeRequests': 'Exchange requests',
    'reviews': 'Feedback (reviews)',
    'reports': 'Reports',
    'blocks': 'Blocks',
    'notifications': 'Notifications',
  };

  Future<void> _toggle(String key, bool value) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await ref.read(adminRepositoryProvider).setSetting(key, value);
    } catch (e) {
      if (mounted) showAppError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _csv(List<Map<String, dynamic>> rows) {
    if (rows.isEmpty) return '';
    final keys = rows.first.keys.toList();
    String escape(Object? v) {
      final s = v?.toString() ?? '';
      return s.contains(',') || s.contains('"') || s.contains('\n')
          ? '"${s.replaceAll('"', '""')}"'
          : s;
    }

    final out = StringBuffer();
    out.writeln(keys.join(','));
    for (final row in rows) {
      out.writeln(keys.map((k) => escape(row[k])).join(','));
    }
    return out.toString();
  }

  Object? _jsonable(Object? v) {
    if (v is Timestamp) return v.toDate().toIso8601String();
    if (v is Iterable) return v.map(_jsonable).toList();
    if (v is Map) {
      return v.map((k, val) => MapEntry(k.toString(), _jsonable(val)));
    }
    return v;
  }

  Future<void> _export() async {
    if (_exporting) return;
    setState(() => _exporting = true);
    try {
      final db = ref.read(firebaseBootstrapProvider).firestore;
      final snap = await db.collection(_dataset).limit(10000).get();
      final rows = snap.docs
          .map((d) => {'id': d.id, ...d.data()})
          .map(_jsonable)
          .cast<Map<String, dynamic>>()
          .toList();

      final now = DateTime.now();
      final stamp =
          '${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}_${now.hour}${now.minute}';
      final ext = _format == 'csv' ? 'csv' : 'json';
      final content =
          _format == 'csv' ? _csv(rows) : const JsonEncoder.withIndent('  ').convert(rows);
      final dir = await getTemporaryDirectory();
      final file = File(
          '${dir.path}/skillswap_${_dataset}_$stamp.$ext');
      await file.writeAsString(content);
      await Share.shareXFiles(
        [XFile(file.path, mimeType: _format == 'csv' ? 'text/csv' : 'application/json')],
        subject: 'SkillSwap ${_datasets[_dataset]} export',
      );
    } catch (e) {
      if (mounted) showAppError(context, e);
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Platform settings')),
      body: settings.when(
        loading: () => const LoadingView(),
        error: (e, _) =>
            ErrorView(error: e, onRetry: () => ref.invalidate(settingsProvider)),
        data: (s) => ListView(
          children: [
            for (final (i, entry) in <(String, String, bool)>[
              (AppConstants.settingAllowNewRegistrations,
                  'Allow new registrations', s.allowNewRegistrations),
              (AppConstants.settingAllowUserReports,
                  'Allow user reports', s.allowUserReports),
              (AppConstants.settingAllowSessionCreation,
                  'Allow exchange sessions', s.allowSessionCreation),
              (AppConstants.settingAutoExpireInactiveSessions,
                  'Auto-expire inactive exchanges (30 days)',
                  s.autoExpireInactiveSessions),
              (AppConstants.settingAllowRatingAfterSession,
                  'Allow ratings after sessions', s.allowRatingAfterSession),
              (AppConstants.settingRequireFeedbackSubmission,
                  'Require written feedback with ratings',
                  s.requireFeedbackSubmission),
            ].indexed)
              FadeIn(
                delay: Duration(milliseconds: 40 * i),
                child: SwitchListTile(
                  secondary: const Icon(Icons.tune),
                  title: Text(entry.$2),
                  value: entry.$3,
                  onChanged: _busy ? null : (v) => _toggle(entry.$1, v),
                ),
              ),
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'Changes apply instantly to every mobile client.',
                style: TextStyle(color: Colors.grey),
              ),
            ),
            const Divider(),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: Text('Data export',
                  style: Theme.of(context)
                      .textTheme
                      .titleMedium
                      ?.copyWith(fontWeight: FontWeight.w700)),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: _dataset,
                      decoration: const InputDecoration(labelText: 'Dataset'),
                      items: [
                        for (final e in _datasets.entries)
                          DropdownMenuItem(value: e.key, child: Text(e.value)),
                      ],
                      onChanged: (v) => setState(() => _dataset = v ?? _dataset),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: _format,
                      decoration: const InputDecoration(labelText: 'Format'),
                      items: const [
                        DropdownMenuItem(value: 'csv', child: Text('CSV')),
                        DropdownMenuItem(value: 'json', child: Text('JSON')),
                      ],
                      onChanged: (v) => setState(() => _format = v ?? _format),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: FilledButton.icon(
                onPressed: _exporting ? null : _export,
                icon: _exporting
                    ? const SizedBox(
                        height: 18,
                        width: 18,
                        child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.download),
                label: const Text('Export & share'),
              ),
            ),
            const Divider(),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Text('Push broadcast',
                  style: Theme.of(context)
                      .textTheme
                      .titleMedium
                      ?.copyWith(fontWeight: FontWeight.w700)),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  TextField(
                    controller: _broadcastTitle,
                    decoration: const InputDecoration(
                        labelText: 'Title (optional)'),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _broadcastBody,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      labelText: 'Message',
                      hintText: 'Sent to every registered device.',
                    ),
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: _broadcasting ? null : _broadcast,
                    icon: _broadcasting
                        ? const SizedBox(
                            height: 18,
                            width: 18,
                            child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.notifications_active),
                    label: const Text('Send to all users'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
