import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/widgets/states.dart';
import '../../../core/widgets/user_widgets.dart';
import '../../../services/repository_providers.dart';
import '../../chat/screens/inbox_screen.dart'
    show userProfileProvider;

/// The signed-in user's bookmarked profile uids (live).
final savedProfilesProvider = StreamProvider<Set<String>>((ref) {
  final uid = ref.watch(currentUidProvider);
  if (uid == null) return Stream.value(const <String>{});
  return ref.watch(userRepositoryProvider).watchSavedUids(uid);
});

/// Bottom sheet listing bookmarked people; tap to open a profile, swipe the
/// row's trailing button to unsave.
Future<void> showSavedPeopleSheet(
    BuildContext context, WidgetRef ref) async {
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (_) => FractionallySizedBox(
      heightFactor: 0.7,
      child: Consumer(builder: (context, sheetRef, _) {
        final saved = sheetRef.watch(savedProfilesProvider);
        return SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 8, 6),
                child: Row(
                  children: [
                    const Expanded(
                      child: Text('Saved people',
                          style: TextStyle(
                              fontWeight: FontWeight.w800, fontSize: 16)),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: saved.when(
                  loading: () => const Center(
                      child: CircularProgressIndicator(strokeWidth: 2)),
                  error: (e, _) => ErrorView(error: e),
                  data: (uids) => uids.isEmpty
                      ? const EmptyState(
                          icon: Icons.bookmark_border,
                          title: 'No saved people yet',
                          message:
                              'Tap the bookmark on a profile to keep track '
                              'of interesting exchange partners.',
                        )
                      : ListView(
                          children: [
                            for (final uid in uids)
                              _SavedPersonTile(uid: uid),
                          ],
                        ),
                ),
              ),
            ],
          ),
        );
      }),
    ),
  );
}

class _SavedPersonTile extends ConsumerWidget {
  const _SavedPersonTile({required this.uid});

  final String uid;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(userProfileProvider(uid));
    return ListTile(
      leading: profile.when(
        loading: () => const CircleAvatar(
            radius: 20, child: SizedBox(width: 14, height: 14,
                child: CircularProgressIndicator(strokeWidth: 2))),
        error: (_, __) => const CircleAvatar(child: Icon(Icons.person_outline)),
        data: (user) => UserAvatar(profile: user),
      ),
      title: Text(profile.value?.name ?? 'Loading…',
          style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: profile.value == null
          ? null
          : Text('@${profile.value!.username}',
              style: const TextStyle(fontSize: 12)),
      trailing: IconButton(
        icon: const Icon(Icons.bookmark),
        tooltip: 'Remove',
        onPressed: () async {
          final myUid = ref.read(currentUidProvider);
          if (myUid == null) return;
          try {
            await ref
                .read(userRepositoryProvider)
                .setSaved(myUid, uid, false);
          } catch (_) {}
        },
      ),
      onTap: () {
        Navigator.pop(context);
        context.push('/users/$uid');
      },
    );
  }
}
