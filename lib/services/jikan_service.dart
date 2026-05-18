import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:flutter/foundation.dart';
import 'package:mini_mal/models/voice_actor.dart';
import '../models/character.dart';

class JikanService {
  static const String _baseUrl = 'https://api.jikan.moe/v4';

  // Fetch basic characters list (fast)
  Future<List<Character>> fetchAnimeCharacters(int animeId) async {
    final url = Uri.parse('$_baseUrl/anime/$animeId/characters');
    final response = await http.get(url);

    if (response.statusCode != 200) {
      throw Exception('Failed to load characters (${response.statusCode})');
    }

    final jsonData = jsonDecode(response.body) as Map<String, dynamic>;
    final List<dynamic> dataList = jsonData['data'] as List<dynamic>;

    return dataList
        .map((item) => Character.fromJson(item as Map<String, dynamic>))
        .toList();
  }

  // Fetch full details for a single character (age, birthday, height, about)
  // In your JikanService class
  Future<void> fetchCharacterFullDetails(Character character) async {
    debugPrint(
      '🌐 JikanService: Fetching details for character ID: ${character.id}',
    );

    final url = Uri.parse(
      'https://api.jikan.moe/v4/characters/${character.id}/full',
    );
    debugPrint('📡 Request URL: $url');

    try {
      final response = await http.get(url);
      debugPrint('📊 Response status code: ${response.statusCode}');

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        debugPrint('✅ Response received successfully');
        debugPrint('📦 Response data keys: ${data.keys}');

        // Log the first 500 characters of the response to see what's coming back
        final responsePreview = response.body.substring(
          0,
          response.body.length > 500 ? 500 : response.body.length,
        );
        debugPrint('📄 Response preview: $responsePreview...');

        // Parse the response here...
      } else if (response.statusCode == 429) {
        debugPrint('⚠️ Rate limited (429). Waiting and retrying...');
        await Future.delayed(const Duration(seconds: 2));
        // Retry logic here
      } else if (response.statusCode == 504) {
        debugPrint('⚠️ Gateway timeout (504) - Jikan API is slow or down');
        throw Exception('Jikan API gateway timeout (504)');
      } else {
        debugPrint('❌ HTTP error: ${response.statusCode}');
        debugPrint('❌ Response body: ${response.body}');
        throw Exception(
          'Failed to load character details: ${response.statusCode}',
        );
      }
    } catch (e) {
      debugPrint('❌ Exception in fetchCharacterFullDetails: $e');
      rethrow;
    }
  }

  Future<VoiceActorBasicInfo> fetchVoiceActorBasicInfo(String name) async {
    final encodedName = Uri.encodeComponent(name);
    final response = await http.get(
      Uri.parse('https://api.jikan.moe/v4/people?q=$encodedName&limit=1'),
    );

    if (response.statusCode != 200) {
      throw Exception('Failed to load voice actor info');
    }

    final data = json.decode(response.body);
    final people = data['data'] as List<dynamic>;

    if (people.isEmpty) {
      throw Exception('Voice actor not found');
    }

    final person = people[0];

    // Now fetch full details including about section
    final personId = person['mal_id'] as int;
    final detailResponse = await http.get(
      Uri.parse('https://api.jikan.moe/v4/people/$personId'),
    );

    if (detailResponse.statusCode != 200) {
      throw Exception('Failed to load voice actor details');
    }

    final detailData = json.decode(detailResponse.body);
    final detailPerson = detailData['data'] as Map<String, dynamic>;

    return VoiceActorBasicInfo.fromJson(detailPerson);
  }

  // Fetch paginated anime for a voice actor by ID
  // lib/services/jikan_service.dart

  // Fetch paginated anime for a voice actor by ID
  Future<List<VoiceActorAnime>> fetchVoiceActorAnimePaginated(
    int voiceActorId, {
    int page = 1,
    int limit = 20,
  }) async {
    debugPrint('Fetching anime for voice actor ID: $voiceActorId (Page $page)');

    final url = Uri.parse(
      '$_baseUrl/people/$voiceActorId/voices?page=$page&limit=$limit',
    );
    final response = await http.get(url);

    if (response.statusCode != 200) {
      throw Exception('Failed to load anime for voice actor');
    }

    final data = jsonDecode(response.body) as Map<String, dynamic>;
    final animeListData = data['data'] as List<dynamic>? ?? [];
    final pagination = data['pagination'] as Map<String, dynamic>? ?? {};

    final animeList = <VoiceActorAnime>[];

    for (var voice in animeListData) {
      final anime = voice['anime'] as Map<String, dynamic>?;
      if (anime != null) {
        // Get English title if available
        String displayTitle = anime['title'] as String? ?? 'Unknown Title';

        // Check for alternative titles
        final altTitles = anime['alternative_titles'] as Map<String, dynamic>?;
        if (altTitles != null) {
          final enTitle = altTitles['en'] as String?;
          if (enTitle != null && enTitle.isNotEmpty) {
            displayTitle = enTitle;
          }
        }

        animeList.add(
          VoiceActorAnime(
            id: anime['mal_id'] as int,
            title: displayTitle,
            imageUrl: anime['images']?['jpg']?['image_url'] as String?,
            role: voice['role'] as String? ?? 'Voice Actor',
          ),
        );
      }
    }

    debugPrint(
      'Fetched ${animeList.length} anime entries with English titles where available',
    );

    return animeList;
  }
}
