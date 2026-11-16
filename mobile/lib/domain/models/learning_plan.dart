import '../json_parser.dart';

/// A generated 4-week learning curriculum persisted on an exchange request
/// (`exchangeRequests/{id}.learningPlan`). Pure Dart — no service imports.
class LearningPlan {
  const LearningPlan({required this.weeks, this.generatedAt});

  final List<LearningWeek> weeks;
  final DateTime? generatedAt;

  factory LearningPlan.fromJson(Map<String, dynamic> json) {
    final weeksJson = json['weeks'];
    return LearningPlan(
      weeks: [
        if (weeksJson is List)
          for (final w in weeksJson)
            if (w is Map<String, dynamic>) LearningWeek.fromJson(w),
      ],
      generatedAt: DateTime.now(),
    );
  }

  /// Defensive parse from the exchange document — a malformed plan must never
  /// break request rendering.
  static LearningPlan? fromFirestore(Object? data) {
    if (data is! Map) return null;
    try {
      final weeksJson = data['weeks'];
      final plan = LearningPlan(
        weeks: [
          if (weeksJson is List)
            for (final w in weeksJson)
              if (w is Map)
                LearningWeek.fromJson(Map<String, dynamic>.from(w)),
        ],
        generatedAt: data['generatedAt'] is String
            ? DateTime.tryParse(data['generatedAt'] as String)
            : null,
      );
      return plan.weeks.isEmpty ? null : plan;
    } catch (_) {
      return null;
    }
  }

  Map<String, dynamic> toFirestore() => {
        'weeks': [for (final w in weeks) w.toFirestore()],
        'generatedAt': generatedAt?.toIso8601String(),
      };
}

class LearningWeek {
  const LearningWeek({
    required this.focus,
    required this.goals,
    required this.sessionIdea,
    required this.resources,
  });

  final String focus;
  final List<String> goals;
  final String sessionIdea;
  final List<PlanResource> resources;

  factory LearningWeek.fromJson(Map<String, dynamic> json) => LearningWeek(
        focus: (json['focus'] ?? '').toString(),
        goals: [
          if (json['goals'] is List)
            for (final g in json['goals'] as List) g.toString(),
        ],
        sessionIdea: (json['sessionIdea'] ?? '').toString(),
        resources: [
          if (json['resources'] is List)
            for (final r in json['resources'] as List)
              if (r is Map<String, dynamic>)
                PlanResource(
                  title: (r['title'] ?? 'Resource').toString(),
                  url: (r['url'] ?? '').toString(),
                ),
        ],
      );

  Map<String, dynamic> toFirestore() => {
        'focus': focus,
        'goals': goals,
        'sessionIdea': sessionIdea,
        'resources': [for (final r in resources) r.toFirestore()],
      };
}

class PlanResource {
  const PlanResource({required this.title, required this.url});

  final String title;
  final String url;

  Map<String, dynamic> toFirestore() => {'title': title, 'url': url};
}

/// One shared learning-log entry (`exchangeRequests/{id}/notes/{noteId}`).
/// Both partners read/write — a running portfolio of what was covered.
class ExchangeNote {
  const ExchangeNote({
    required this.id,
    required this.authorUid,
    required this.authorName,
    required this.text,
    this.createdAt,
  });

  final String id;
  final String authorUid;
  final String authorName;
  final String text;
  final DateTime? createdAt;

  factory ExchangeNote.fromFirestore(String id, Map<String, dynamic> map) =>
      ExchangeNote(
        id: id,
        authorUid: JsonParser.str(map, 'authorUid'),
        authorName: JsonParser.str(map, 'authorName'),
        text: JsonParser.str(map, 'text'),
        createdAt: JsonParser.dateOrNull(map, 'createdAt'),
      );

  Map<String, dynamic> toFirestore() => {
        'authorUid': authorUid,
        'authorName': authorName,
        'text': text,
      };
}
