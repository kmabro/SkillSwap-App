import '../enums.dart';
import '../json_parser.dart';
import '../logic/validators.dart';

/// Global skill catalog entry (`skills/{skillId}`). Status "blocked" makes a
/// skill unusable in matching and new requests (admin moderation).
class Skill {
  const Skill({
    required this.id,
    required this.nameUpper,
    this.nameDisplay,
    this.category = 'Other',
    this.status = 'active',
    this.createdAt,
  });

  final String id;

  /// Canonical uppercase name; unique across the catalog.
  final String nameUpper;
  final String? nameDisplay;
  final String category;
  final String status; // 'active' | 'blocked'
  final DateTime? createdAt;

  bool get isActive => status == 'active';

  String get displayLabel =>
      (nameDisplay != null && nameDisplay!.trim().isNotEmpty)
          ? nameDisplay!.trim()
          : Validators.formatSkillDisplayName(nameUpper);

  factory Skill.fromFirestore(String id, Map<String, dynamic> map) {
    return Skill(
      id: id,
      nameUpper: JsonParser.str(map, 'nameUpper').toUpperCase(),
      nameDisplay: JsonParser.strOrNull(map, 'nameDisplay'),
      category: JsonParser.str(map, 'category', 'Other'),
      status: JsonParser.str(map, 'status', 'active'),
      createdAt: JsonParser.dateOrNull(map, 'createdAt'),
    );
  }

  Map<String, dynamic> toFirestore() => {
        'nameUpper': nameUpper,
        'nameDisplay': displayLabel,
        'category': category,
        'status': status,
        'createdAt': createdAt?.toIso8601String(),
      };
}

/// A user's offered/wanted skill link (`userSkills/{uid}_{skillId}_{kind}`).
class UserSkill {
  const UserSkill({
    required this.uid,
    required this.skillId,
    required this.skillNameUpper,
    this.skillNameDisplay,
    required this.kind,
    this.level = SkillLevel.beginner,
    this.category = 'Other',
  });

  final String uid;
  final String skillId;
  final String skillNameUpper;
  final String? skillNameDisplay;
  final SkillKind kind;
  final SkillLevel level;
  final String category;

  String get displayLabel =>
      (skillNameDisplay != null && skillNameDisplay!.trim().isNotEmpty)
          ? skillNameDisplay!.trim()
          : Validators.formatSkillDisplayName(skillNameUpper);

  String get documentId => '${uid}_${skillId}_${kind.value}';

  UserSkill copyWith({SkillLevel? level, String? skillNameDisplay}) => UserSkill(
        uid: uid,
        skillId: skillId,
        skillNameUpper: skillNameUpper,
        skillNameDisplay: skillNameDisplay ?? this.skillNameDisplay,
        kind: kind,
        level: level ?? this.level,
        category: category,
      );

  factory UserSkill.fromFirestore(String id, Map<String, dynamic> map) {
    final parts = id.split('_');
    return UserSkill(
      uid: JsonParser.str(map, 'uid', parts.isNotEmpty ? parts.first : ''),
      skillId: JsonParser.str(map, 'skillId'),
      skillNameUpper: JsonParser.str(map, 'skillNameUpper').toUpperCase(),
      skillNameDisplay: JsonParser.strOrNull(map, 'skillNameDisplay'),
      kind: SkillKind.fromValue(JsonParser.str(map, 'kind')),
      level: SkillLevel.fromLabel(JsonParser.strOrNull(map, 'level')),
      category: JsonParser.str(map, 'category', 'Other'),
    );
  }

  Map<String, dynamic> toFirestore() => {
        'uid': uid,
        'skillId': skillId,
        'skillNameUpper': skillNameUpper,
        'skillNameDisplay': displayLabel,
        'kind': kind.value,
        'level': level.label,
        'category': category,
      };
}
