import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/branded_loader.dart';
import '../../../domain/models/learning_plan.dart';
import 'learning_log_providers.dart';

/// AI-generated 4-week curriculum card: generate/regenerate button, then an
/// expandable week-by-week view (focus, goals, session idea, resources).
class LearningPlanCard extends StatelessWidget {
  const LearningPlanCard({
    super.key,
    required this.plan,
    required this.generating,
    required this.onGenerate,
  });

  final LearningPlan? plan;
  final bool generating;
  final VoidCallback onGenerate;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
            decoration: const BoxDecoration(gradient: AppGradients.brand),
            child: Row(
              children: [
                const Icon(Icons.auto_awesome, color: Colors.white, size: 18),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text('AI learning plan',
                      style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                          fontSize: 14.5)),
                ),
                if (plan != null)
                  IconButton(
                    tooltip: 'Regenerate plan',
                    icon: const Icon(Icons.refresh,
                        color: Colors.white70, size: 20),
                    onPressed: generating ? null : onGenerate,
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(14),
            child: generating
                ? const Column(
                    children: [
                      SkeletonList(itemCount: 2, shrinkWrap: true),
                      SizedBox(height: 8),
                      Text('Designing your 4-week plan…',
                          style: TextStyle(color: Colors.grey, fontSize: 12)),
                    ],
                  )
                : plan == null
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Let AI turn this exchange into a 4-week curriculum: '
                            'weekly focus, goals, session ideas and resources.',
                            style: TextStyle(
                                color: Colors.grey.shade600, fontSize: 13),
                          ),
                          const SizedBox(height: 10),
                          FilledButton.tonalIcon(
                            onPressed: onGenerate,
                            icon: const Icon(Icons.auto_awesome, size: 18),
                            label: const Text('Generate learning plan'),
                          ),
                        ],
                      )
                    : Column(
                        children: [
                          for (var i = 0; i < plan!.weeks.length; i++)
                            _weekTile(
                                context, i, plan!.weeks[i], scheme),
                        ],
                      ),
          ),
        ],
      ),
    );
  }

  Widget _weekTile(BuildContext context, int index, LearningWeek week,
      ColorScheme scheme) {
    return Theme(
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        tilePadding: const EdgeInsets.symmetric(horizontal: 4),
        childrenPadding: const EdgeInsets.only(left: 4, right: 4, bottom: 10),
        initiallyExpanded: index == 0,
        leading: CircleAvatar(
          radius: 14,
          backgroundColor: scheme.primaryContainer,
          child: Text('${index + 1}',
              style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: scheme.onPrimaryContainer)),
        ),
        title: Text(week.focus,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
        subtitle: week.sessionIdea.isEmpty
            ? null
            : Text('Session: ${week.sessionIdea}',
                style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                maxLines: 2,
                overflow: TextOverflow.ellipsis),
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final goal in week.goals)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Row(
                      children: [
                        Icon(Icons.check_circle_outline,
                            size: 15, color: scheme.primary),
                        const SizedBox(width: 6),
                        Expanded(
                            child: Text(goal,
                                style: const TextStyle(fontSize: 13))),
                      ],
                    ),
                  ),
                for (final resource in week.resources)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Row(
                      children: [
                        const Icon(Icons.link, size: 15, color: Colors.teal),
                        const SizedBox(width: 6),
                        Expanded(
                          child: InkWell(
                            onTap: resource.url.isEmpty
                                ? null
                                : () => launchUrl(Uri.parse(resource.url),
                                    mode: LaunchMode.externalApplication),
                            child: Text(resource.title,
                                style: const TextStyle(
                                    fontSize: 13,
                                    color: Colors.teal,
                                    decoration: TextDecoration.underline)),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Shared per-exchange learning log: both partners add entries; becomes a
/// portfolio of everything learned in this exchange.
class LearningLogCard extends ConsumerWidget {
  const LearningLogCard({
    super.key,
    required this.requestId,
    required this.myUid,
    required this.myName,
    required this.noteController,
    required this.onSubmit,
  });

  final String requestId;
  final String myUid;
  final String myName;
  final TextEditingController noteController;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notes = ref.watch(exchangeNotesProvider(requestId));
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.menu_book_outlined, size: 18),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text('Learning log',
                      style: TextStyle(
                          fontWeight: FontWeight.w800, fontSize: 14.5)),
                ),
                Text('shared notes',
                    style:
                        TextStyle(fontSize: 11, color: Colors.grey.shade500)),
              ],
            ),
            const SizedBox(height: 10),
            notes.when(
              loading: () => const Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: LinearProgressIndicator(minHeight: 2),
              ),
              error: (e, _) => Text('$e',
                  style:
                      const TextStyle(color: Colors.redAccent, fontSize: 12)),
              data: (list) => list.isEmpty
                  ? Text(
                      'Track what you covered, homework and links — both of '
                      'you can add entries.',
                      style:
                          TextStyle(color: Colors.grey.shade600, fontSize: 13))
                  : Column(
                      children: [
                        for (final note in list)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                CircleAvatar(
                                  radius: 12,
                                  backgroundColor: note.authorUid == myUid
                                      ? Theme.of(context)
                                          .colorScheme
                                          .primaryContainer
                                      : Theme.of(context)
                                          .colorScheme
                                          .secondaryContainer,
                                  child: Text(
                                      note.authorName.isNotEmpty
                                          ? note.authorName[0].toUpperCase()
                                          : '?',
                                      style: const TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700)),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        '${note.authorName}'
                                        '${note.createdAt != null ? ' · ${note.createdAt!.toLocal()}'.substring(0, 16) : ''}',
                                        style: TextStyle(
                                            fontSize: 10.5,
                                            color: Colors.grey.shade600),
                                      ),
                                      Text(note.text,
                                          style:
                                              const TextStyle(fontSize: 13)),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: noteController,
                    minLines: 1,
                    maxLines: 3,
                    textInputAction: TextInputAction.send,
                    onSubmitted: (_) => onSubmit(),
                    decoration: const InputDecoration(
                      hintText: 'What did you cover? Homework? Links?',
                      isDense: true,
                    ),
                  ),
                ),
                IconButton(
                  onPressed: onSubmit,
                  icon: const Icon(Icons.send),
                  tooltip: 'Add note',
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
