import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'firebase/firebase_providers.dart';

/// Provider for popular skill categories with 24-hour persistent local cache.
final popularCategoriesProvider =
    FutureProvider<List<String>>((ref) async {
  final db = ref.watch(firebaseBootstrapProvider).firestore;
  return PopularCategoriesService.getPopularCategories(db);
});

class PopularCategoriesService {
  PopularCategoriesService._();

  static const String _prefCategoriesKey = 'cached_popular_categories';
  static const String _prefTimestampKey = 'cached_popular_categories_ts';
  static const int _refreshIntervalHours = 24;

  /// Default 12 curated disciplines used as baseline and fallback.
  static const List<String> defaultCategories = [
    'Programming',
    'UI Design',
    'Machine Learning',
    'Mobile App Development',
    'Cloud Computing',
    'Cybersecurity',
    'Data Science',
    'Languages and Linguistics',
    'DevOps Engineering',
    'Graphic Design',
    'Product Management',
    'Audio and Music Production',
  ];

  /// Returns the ranked popular categories.
  /// Uses SharedPreferences 24-hour cache when fresh; recalculates from
  /// Firestore userSkills (offered + wanted counts) when stale or on [forceRefresh].
  static Future<List<String>> getPopularCategories(
    FirebaseFirestore db, {
    bool forceRefresh = false,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();

      if (!forceRefresh) {
        final cached = prefs.getStringList(_prefCategoriesKey);
        final lastMs = prefs.getInt(_prefTimestampKey);

        if (cached != null && cached.isNotEmpty && lastMs != null) {
          final age = DateTime.now().difference(
            DateTime.fromMillisecondsSinceEpoch(lastMs),
          );
          if (age.inHours < _refreshIntervalHours) {
            return cached;
          }
        }
      }

      // 24 hours passed or forced refresh: query userSkills to rank by real activity
      final snap = await db.collection('userSkills').get();
      final counts = <String, int>{};

      for (final doc in snap.docs) {
        final data = doc.data();
        final cat = (data['category'] as String?)?.trim();
        if (cat != null && cat.isNotEmpty && cat != 'Other') {
          counts[cat] = (counts[cat] ?? 0) + 1;
        }
      }

      // Sort categories descending by popularity score (offered + wanted)
      final sortedActive = counts.entries.toList()
        ..sort((a, b) => b.value.compareTo(a.value));
      final ranked = sortedActive.map((e) => e.key).toList();

      // Backfill with defaultCategories so we always have a rich 12-item chain
      final combined = <String>[];
      final seen = <String>{};
      for (final c in [...ranked, ...defaultCategories]) {
        if (seen.add(c.toLowerCase())) {
          combined.add(c);
        }
      }

      final result = combined.take(12).toList();

      // Persist to local storage with current timestamp
      await prefs.setStringList(_prefCategoriesKey, result);
      await prefs.setInt(
        _prefTimestampKey,
        DateTime.now().millisecondsSinceEpoch,
      );

      return result;
    } catch (_) {
      // In case of any network or storage failure, serve cached or default baseline
      try {
        final prefs = await SharedPreferences.getInstance();
        final cached = prefs.getStringList(_prefCategoriesKey);
        if (cached != null && cached.isNotEmpty) return cached;
      } catch (_) {}
      return defaultCategories;
    }
  }

  /// Invalidate cache and force a fresh recalculation (e.g. pull-to-refresh).
  static Future<void> invalidateCache() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_prefCategoriesKey);
      await prefs.remove(_prefTimestampKey);
    } catch (_) {}
  }
}
