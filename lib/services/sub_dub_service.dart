// lib/services/sub_dub_service.dart
import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

class SubDubService {
  static final Map<int, CachedDubInfo> _memoryCache = {};
  static const _storage = FlutterSecureStorage();

  // Cache for 30 days
  static const int _cacheDurationDays = 10;

  static Future<bool> hasEnglishDub(int malId) async {
    // Check memory cache first
    if (_memoryCache.containsKey(malId)) {
      final cached = _memoryCache[malId]!;
      if (!_isExpired(cached.timestamp)) {
        print("📦 Using memory cache for $malId: ${cached.hasDub}");
        return cached.hasDub;
      }
      // Remove expired from memory
      _memoryCache.remove(malId);
    }

    // Check persistent storage
    final cachedData = await _storage.read(key: 'dub_$malId');
    if (cachedData != null) {
      try {
        final data = json.decode(cachedData);
        final timestamp = data['timestamp'] as int;

        if (!_isExpired(timestamp)) {
          final hasDub = data['hasDub'] as bool;
          _memoryCache[malId] = CachedDubInfo(
            hasDub: hasDub,
            timestamp: timestamp,
          );
          print("💾 Using persistent cache for $malId: $hasDub");
          return hasDub;
        }
        // Expired, delete it
        await _storage.delete(key: 'dub_$malId');
      } catch (e) {
        print("Error parsing cached data: $e");
      }
    }

    // Fetch fresh data from AniList
    print("🌐 Fetching from AniList for MAL ID: $malId");
    final hasEnglish = await _fetchFromAniList(malId);

    final now = DateTime.now().millisecondsSinceEpoch;
    final cacheInfo = CachedDubInfo(hasDub: hasEnglish, timestamp: now);

    // Save to both caches
    _memoryCache[malId] = cacheInfo;
    await _storage.write(
      key: 'dub_$malId',
      value: json.encode({'hasDub': hasEnglish, 'timestamp': now}),
    );

    return hasEnglish;
  }

  static Future<bool> _fetchFromAniList(int malId) async {
    // GraphQL query to get just the first character's English voice actors
    const String query = '''
      query (\$idMal: Int) {
        Media(idMal: \$idMal) {
          characters(perPage: 1, sort: ROLE) {
            edges {
              node {
                name {
                  full
                }
              }
              voiceActors(language: ENGLISH, sort: RELEVANCE) {
                id
                name {
                  full
                }
                languageV2
              }
            }
          }
        }
      }
    ''';

    try {
      final response = await http
          .post(
            Uri.parse('https://graphql.anilist.co'),
            headers: {
              'Content-Type': 'application/json',
              'Accept': 'application/json',
            },
            body: json.encode({
              'query': query,
              'variables': {'idMal': malId},
            }),
          )
          .timeout(const Duration(seconds: 3));

      print("📡 AniList response status: ${response.statusCode}");

      if (response.statusCode == 200) {
        final data = json.decode(response.body);

        // Check for GraphQL errors
        if (data.containsKey('errors')) {
          print("❌ GraphQL errors: ${data['errors']}");
          return false;
        }

        final media = data['data']?['Media'];
        if (media == null) {
          print("❌ No Media found for MAL ID: $malId");
          return false;
        }

        final characters = media['characters']?['edges'] as List?;

        if (characters == null || characters.isEmpty) {
          print("❌ No characters found for anime $malId");
          return false;
        }

        // Get the first character
        final firstCharacter = characters[0];
        final voiceActors = firstCharacter['voiceActors'] as List?;

        if (voiceActors == null || voiceActors.isEmpty) {
          print("❌ No voice actors found for first character");
          return false;
        }

        // Check if there's at least one English voice actor
        final hasEnglishVA = voiceActors.any((va) {
          final language = va['languageV2'] as String?;
          return language?.toLowerCase() == 'english';
        });

        print("✅ AniList result for $malId: hasEnglishVA = $hasEnglishVA");

        if (hasEnglishVA) {
          print(
            "🎤 Found English voice actor: ${voiceActors[0]['name']?['full']}",
          );
        }

        return hasEnglishVA;
      } else {
        print("❌ AniList API error: ${response.statusCode}");
        print("Response body: ${response.body}");
        return false;
      }
    } catch (e) {
      print("❌ Error fetching from AniList for $malId: $e");
      return false;
    }
  }

  static bool _isExpired(int timestamp) {
    final cacheDate = DateTime.fromMillisecondsSinceEpoch(timestamp);
    final expiryDate = cacheDate.add(Duration(days: _cacheDurationDays));
    return DateTime.now().isAfter(expiryDate);
  }

  static Future<void> clearCache() async {
    print("🧹 Clearing dub cache...");
    _memoryCache.clear();
    final allKeys = await _storage.readAll();
    int deletedCount = 0;
    for (final key in allKeys.keys) {
      if (key.startsWith('dub_')) {
        await _storage.delete(key: key);
        deletedCount++;
      }
    }
    print("🧹 Cleared $deletedCount dub cache entries");
  }

  // Optional: Clear only expired entries
  static Future<void> clearExpiredCache() async {
    final allKeys = await _storage.readAll();
    int deletedCount = 0;
    for (final entry in allKeys.entries) {
      if (entry.key.startsWith('dub_')) {
        try {
          final data = json.decode(entry.value);
          final timestamp = data['timestamp'] as int;
          if (_isExpired(timestamp)) {
            await _storage.delete(key: entry.key);
            deletedCount++;
          }
        } catch (e) {
          // Invalid data, delete it
          await _storage.delete(key: entry.key);
          deletedCount++;
        }
      }
    }
    print("🧹 Cleared $deletedCount expired dub cache entries");
  }
}

class CachedDubInfo {
  final bool hasDub;
  final int timestamp;

  CachedDubInfo({required this.hasDub, required this.timestamp});
}
