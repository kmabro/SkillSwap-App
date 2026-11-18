import 'package:flutter_test/flutter_test.dart';
import 'package:skillswap_mobile/domain/enums.dart';
import 'package:skillswap_mobile/domain/logic/user_ranking.dart';
import 'package:skillswap_mobile/domain/models/user_profile.dart';

void main() {
  group('UserRanking', () {
    test('score awards more points to high exchangers with high ratings', () {
      final topUser = UserProfile(
        uid: 'user1',
        name: 'Top Exchanger',
        username: 'topexchanger',
        email: 'top@test.com',
        completedExchanges: 10,
        ratingSum: 25,
        ratingCount: 5, // 5.0
        receivedRequestCount: 10,
        acceptedRequestCount: 10, // 100%
        photoUrl: 'https://example.com/p.png',
        bio: 'Expert software engineer and mentor',
        location: 'Karachi, PK',
        offeredCount: 3,
        wantedCount: 2,
        lastSeenAt: DateTime.now(), // Online
      );

      final newUser = const UserProfile(
        uid: 'user2',
        name: 'New User',
        username: 'newuser',
        email: 'new@test.com',
      );

      final topScore = UserRanking.score(topUser);
      final newScore = UserRanking.score(newUser);

      expect(topScore, greaterThan(newScore));
      expect(topScore, closeTo(100.0, 5.0));
      expect(newScore, lessThan(40.0));
    });

    test('UserRanking.sort orders by recommended score descending', () {
      final low = const UserProfile(
        uid: 'low',
        name: 'Low',
        username: 'low',
        email: 'low@test.com',
        completedExchanges: 0,
      );
      final high = const UserProfile(
        uid: 'high',
        name: 'High',
        username: 'high',
        email: 'high@test.com',
        completedExchanges: 15,
        ratingSum: 20,
        ratingCount: 4,
      );

      final sorted = UserRanking.sort([low, high], CommunitySortOption.recommended);
      expect(sorted.first.uid, equals('high'));
      expect(sorted.last.uid, equals('low'));
    });

    test('UserRanking.sort orders alphabetically A-Z and Z-A', () {
      final a = const UserProfile(
        uid: '1',
        name: 'Alice',
        username: 'alice',
        email: 'a@test.com',
      );
      final z = const UserProfile(
        uid: '2',
        name: 'Zoe',
        username: 'zoe',
        email: 'z@test.com',
      );

      final asc = UserRanking.sort([z, a], CommunitySortOption.nameAsc);
      expect(asc.first.name, equals('Alice'));
      expect(asc.last.name, equals('Zoe'));

      final desc = UserRanking.sort([a, z], CommunitySortOption.nameDesc);
      expect(desc.first.name, equals('Zoe'));
      expect(desc.last.name, equals('Alice'));
    });

    test('UserProfile.isOnline accurately returns true within 5 minutes', () {
      final onlineUser = UserProfile(
        uid: 'u1',
        name: 'Online',
        username: 'online',
        email: 'o@test.com',
        lastSeenAt: DateTime.now().subtract(const Duration(minutes: 2)),
      );
      final offlineUser = UserProfile(
        uid: 'u2',
        name: 'Offline',
        username: 'offline',
        email: 'off@test.com',
        lastSeenAt: DateTime.now().subtract(const Duration(minutes: 15)),
      );

      expect(onlineUser.isOnline, isTrue);
      expect(offlineUser.isOnline, isFalse);
    });
  });
}
