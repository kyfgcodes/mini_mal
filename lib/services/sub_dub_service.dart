// lib/services/sub_dub_service.dart

import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:flutter/foundation.dart';

class SubDubService {
  static final Map<int, CachedDubInfo> _memoryCache = {};
  static const _storage = FlutterSecureStorage();

  // Cache for 30 days
  static const int _cacheDurationDays = 10;

  // Track pending requests to prevent duplicate simultaneous calls
  static final Map<int, Future<bool>> _pendingRequests = {};

  static Future<bool> hasEnglishDub(int malId) async {
    debugPrint("🔍 Checking dub status for MAL ID: $malId");

    // Check memory cache first
    if (_memoryCache.containsKey(malId)) {
      final cached = _memoryCache[malId]!;
      if (!_isExpired(cached.timestamp)) {
        debugPrint("📦 Using memory cache for $malId: ${cached.hasDub}");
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
          debugPrint("💾 Using persistent cache for $malId: $hasDub");
          return hasDub;
        }
        // Expired, delete it
        await _storage.delete(key: 'dub_$malId');
      } catch (e) {
        debugPrint("Error parsing cached data: $e");
      }
    }

    // Check if there's already a pending request for this anime
    if (_pendingRequests.containsKey(malId)) {
      debugPrint("⏳ Waiting for pending request for MAL ID: $malId");
      return await _pendingRequests[malId]!;
    }

    // Fetch fresh data from Jikan with retry logic
    final future = _fetchWithRetry(malId);
    _pendingRequests[malId] = future;

    try {
      final result = await future;
      return result;
    } finally {
      _pendingRequests.remove(malId);
    }
  }

  static Future<bool> _fetchWithRetry(int malId, {int retryCount = 0}) async {
    const maxRetries = 2;

    try {
      return await _fetchFromJikan(malId);
    } catch (e) {
      debugPrint("❌ Attempt ${retryCount + 1} failed for $malId: $e");

      if (retryCount < maxRetries) {
        // Wait 1 second before retrying
        await Future.delayed(Duration(seconds: 1));
        return await _fetchWithRetry(malId, retryCount: retryCount + 1);
      }

      debugPrint("❌ All retries failed for $malId");
      return _saveResult(malId, false);
    }
  }

  static Future<bool> _fetchFromJikan(int malId) async {
    debugPrint("🌐 Fetching from Jikan API for MAL ID: $malId");

    try {
      // First, try to get characters with voice actors
      final url = Uri.parse('https://api.jikan.moe/v4/anime/$malId/characters');
      final response = await http
          .get(url)
          .timeout(
            const Duration(seconds: 10),
            onTimeout: () {
              throw Exception('Request timeout');
            },
          );

      debugPrint("📡 Jikan response status for $malId: ${response.statusCode}");

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        final characters = data['data'] as List?;

        if (characters == null || characters.isEmpty) {
          debugPrint("❌ No characters found for anime $malId");
          return _saveResult(malId, false);
        }

        // Check all characters for English voice actors
        bool hasEnglishVA = false;
        int totalVoiceActors = 0;

        for (var character in characters) {
          final voiceActors = character['voice_actors'] as List?;
          if (voiceActors != null && voiceActors.isNotEmpty) {
            totalVoiceActors += voiceActors.length;
            for (var va in voiceActors) {
              final language = va['language'] as String?;
              if (language?.toLowerCase() == 'english') {
                hasEnglishVA = true;
                final actorName = va['person']?['name'] as String?;
                debugPrint("🎤 Found English voice actor: $actorName");
                break;
              }
            }
          }
          if (hasEnglishVA) break;
        }

        debugPrint(
          "✅ Jikan result for $malId: hasEnglishVA = $hasEnglishVA (checked $totalVoiceActors voice actors)",
        );
        return _saveResult(malId, hasEnglishVA);
      } else if (response.statusCode == 429) {
        // Rate limited - wait and retry
        debugPrint("⚠️ Rate limited for $malId, waiting 1 second...");
        await Future.delayed(Duration(seconds: 1));
        throw Exception('Rate limited');
      } else {
        debugPrint("❌ Jikan API error for $malId: ${response.statusCode}");
        return _saveResult(malId, false);
      }
    } catch (e) {
      debugPrint("❌ Error fetching from Jikan for $malId: $e");
      rethrow;
    }
  }

  static bool _saveResult(int malId, bool hasEnglish) {
    final now = DateTime.now().millisecondsSinceEpoch;
    final cacheInfo = CachedDubInfo(hasDub: hasEnglish, timestamp: now);

    // Save to both caches
    _memoryCache[malId] = cacheInfo;

    // Save to persistent storage (don't await to avoid blocking)
    _storage
        .write(
          key: 'dub_$malId',
          value: json.encode({'hasDub': hasEnglish, 'timestamp': now}),
        )
        .catchError((e) {
          debugPrint("Error saving to persistent cache: $e");
        });

    return hasEnglish;
  }

  static bool _isExpired(int timestamp) {
    final cacheDate = DateTime.fromMillisecondsSinceEpoch(timestamp);
    final expiryDate = cacheDate.add(Duration(days: _cacheDurationDays));
    return DateTime.now().isAfter(expiryDate);
  }

  static Future<void> clearCache() async {
    debugPrint("🧹 Clearing dub cache...");
    _memoryCache.clear();
    _pendingRequests.clear();
    final allKeys = await _storage.readAll();
    int deletedCount = 0;
    for (final key in allKeys.keys) {
      if (key.startsWith('dub_')) {
        await _storage.delete(key: key);
        deletedCount++;
      }
    }
    debugPrint("🧹 Cleared $deletedCount dub cache entries");
  }

  // Clear only expired entries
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
    debugPrint("🧹 Cleared $deletedCount expired dub cache entries");
  }

  // Force refresh for a specific anime
  static Future<bool> refreshDubStatus(int malId) async {
    debugPrint("🔄 Force refreshing dub status for $malId");
    await _storage.delete(key: 'dub_$malId');
    _memoryCache.remove(malId);
    _pendingRequests.remove(malId);
    return await hasEnglishDub(malId);
  }
}

class CachedDubInfo {
  final bool hasDub;
  final int timestamp;

  CachedDubInfo({required this.hasDub, required this.timestamp});
}
