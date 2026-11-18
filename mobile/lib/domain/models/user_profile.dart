import '../enums.dart';
import '../json_parser.dart';

/// User profile document (`users/{uid}`).
class UserProfile {
  const UserProfile({
    required this.uid,
    required this.name,
    required this.username,
    required this.email,
    this.role = 'user',
    this.isBlocked = false,
    this.availability = true,
    this.availabilityStatus = AvailabilityStatus.available,
    this.photoUrl,
    this.bio = '',
    this.location = '',
    this.showEmailOnProfile = false,
    this.preferredDays = const <int>[],
    this.preferredTimes = const <String>[],
    this.languages = const <String, String>{},
    this.socialLinks = const <String, String>{},
    this.ratingSum = 0,
    this.ratingCount = 0,
    this.completedExchanges = 0,
    this.receivedRequestCount = 0,
    this.acceptedRequestCount = 0,
    this.offeredCount = 0,
    this.wantedCount = 0,
    this.createdAt,
    this.lastSeenAt,
  });

  final String uid;
  final String name;
  final String username;
  final String email;
  final String role; // 'user' | 'admin' — write-restricted by rules
  final bool isBlocked;
  final bool availability;

  /// Kept in sync by the repository: availability == (status == Available).
  final AvailabilityStatus availabilityStatus;
  final String? photoUrl;
  final String bio;
  final String location;
  final bool showEmailOnProfile;

  /// Availability preferences: preferred weekdays (DateTime.monday..sunday,
  /// i.e. 1..7) and rough time windows ('morning'|'afternoon'|'evening').
  /// Used as soft hints when proposing session times.
  final List<int> preferredDays;
  final List<String> preferredTimes;

  /// Spoken languages mapped to proficiency:
  /// ('Basic' | 'Conversational' | 'Fluent' | 'Native/Bilingual').
  final Map<String, String> languages;

  /// Social & portfolio links ('portfolio', 'linkedin', 'github', 'twitter').
  final Map<String, String> socialLinks;

  // Denormalized aggregates (maintained transactionally on review submit).
  final int ratingSum;
  final int ratingCount;
  final int completedExchanges;
  final int receivedRequestCount;
  final int acceptedRequestCount;

  // Skill-list sizes (maintained on add/remove for cheap completion scores).
  final int offeredCount;
  final int wantedCount;

  final DateTime? createdAt;
  final DateTime? lastSeenAt;

  /// Mirrors the web app: mean of received ratings, 2 decimals, null if none.
  double? get averageRating =>
      ratingCount == 0 ? null : double.parse((ratingSum / ratingCount).toStringAsFixed(2));

  /// Strict real-time online presence: true only if lastSeenAt is within 5 minutes.
  bool get isOnline {
    if (lastSeenAt == null) return false;
    return DateTime.now().difference(lastSeenAt!).abs().inMinutes < 5;
  }

  bool get isAdmin => role == 'admin' || role == 'super_admin';

  bool get hasPhoto => photoUrl != null && photoUrl!.isNotEmpty;

  UserProfile copyWith({
    String? name,
    String? username,
    String? email,
    String? role,
    bool? isBlocked,
    bool? availability,
    AvailabilityStatus? availabilityStatus,
    String? photoUrl,
    String? bio,
    String? location,
    bool? showEmailOnProfile,
    List<int>? preferredDays,
    List<String>? preferredTimes,
    Map<String, String>? languages,
    Map<String, String>? socialLinks,
    int? ratingSum,
    int? ratingCount,
    int? completedExchanges,
    int? receivedRequestCount,
    int? acceptedRequestCount,
    int? offeredCount,
    int? wantedCount,
    DateTime? createdAt,
    DateTime? lastSeenAt,
  }) {
    return UserProfile(
      uid: uid,
      name: name ?? this.name,
      username: username ?? this.username,
      email: email ?? this.email,
      role: role ?? this.role,
      isBlocked: isBlocked ?? this.isBlocked,
      availability: availability ?? this.availability,
      availabilityStatus: availabilityStatus ?? this.availabilityStatus,
      photoUrl: photoUrl ?? this.photoUrl,
      bio: bio ?? this.bio,
      location: location ?? this.location,
      showEmailOnProfile: showEmailOnProfile ?? this.showEmailOnProfile,
      preferredDays: preferredDays ?? this.preferredDays,
      preferredTimes: preferredTimes ?? this.preferredTimes,
      languages: languages ?? this.languages,
      socialLinks: socialLinks ?? this.socialLinks,
      ratingSum: ratingSum ?? this.ratingSum,
      ratingCount: ratingCount ?? this.ratingCount,
      completedExchanges: completedExchanges ?? this.completedExchanges,
      receivedRequestCount: receivedRequestCount ?? this.receivedRequestCount,
      acceptedRequestCount: acceptedRequestCount ?? this.acceptedRequestCount,
      offeredCount: offeredCount ?? this.offeredCount,
      wantedCount: wantedCount ?? this.wantedCount,
      createdAt: createdAt ?? this.createdAt,
      lastSeenAt: lastSeenAt ?? this.lastSeenAt,
    );
  }

  factory UserProfile.fromFirestore(String uid, Map<String, dynamic> map) {
    return UserProfile(
      uid: uid,
      name: JsonParser.str(map, 'name'),
      username: JsonParser.str(map, 'username'),
      email: JsonParser.str(map, 'email'),
      role: JsonParser.str(map, 'role', 'user'),
      isBlocked: JsonParser.boolOf(map, 'isBlocked'),
      availability: JsonParser.boolOf(map, 'availability', true),
      availabilityStatus: AvailabilityStatus.fromLabel(
        JsonParser.strOrNull(map, 'availabilityStatus'),
      ),
      photoUrl: JsonParser.strOrNull(map, 'photoUrl'),
      bio: JsonParser.str(map, 'bio'),
      location: JsonParser.str(map, 'location'),
      showEmailOnProfile: JsonParser.boolOf(map, 'showEmailOnProfile'),
      preferredDays: JsonParser.intListOf(map, 'preferredDays'),
      preferredTimes: JsonParser.stringListOf(map, 'preferredTimes'),
      languages: JsonParser.stringMapOf(map, 'languages'),
      socialLinks: JsonParser.stringMapOf(map, 'socialLinks'),
      ratingSum: JsonParser.intOf(map, 'ratingSum'),
      ratingCount: JsonParser.intOf(map, 'ratingCount'),
      completedExchanges: JsonParser.intOf(map, 'completedExchanges'),
      receivedRequestCount: JsonParser.intOf(map, 'receivedRequestCount'),
      acceptedRequestCount: JsonParser.intOf(map, 'acceptedRequestCount'),
      offeredCount: JsonParser.intOf(map, 'offeredCount'),
      wantedCount: JsonParser.intOf(map, 'wantedCount'),
      createdAt: JsonParser.dateOrNull(map, 'createdAt'),
      lastSeenAt: JsonParser.dateOrNull(map, 'lastSeenAt'),
    );
  }

  Map<String, dynamic> toFirestore() => {
        'name': name,
        'username': username,
        'email': email,
        'role': role,
        'isBlocked': isBlocked,
        'availability': availability,
        'availabilityStatus': availabilityStatus.label,
        'photoUrl': photoUrl ?? '',
        'bio': bio,
        'location': location,
        'showEmailOnProfile': showEmailOnProfile,
        'preferredDays': preferredDays,
        'preferredTimes': preferredTimes,
        'languages': languages,
        'socialLinks': socialLinks,
        'ratingSum': ratingSum,
        'ratingCount': ratingCount,
        'completedExchanges': completedExchanges,
        'receivedRequestCount': receivedRequestCount,
        'acceptedRequestCount': acceptedRequestCount,
        'offeredCount': offeredCount,
        'wantedCount': wantedCount,
        'createdAt': createdAt?.toIso8601String(),
        'lastSeenAt': lastSeenAt?.toIso8601String(),
      };
}
