// lib/services/jikan_service.dart
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:flutter/foundation.dart';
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
  Future<void> fetchCharacterFullDetails(Character character) async {
    if (character.id <= 0) return;

    try {
      final url = Uri.parse('$_baseUrl/characters/${character.id}/full');
      final response = await http.get(url);

      if (response.statusCode == 200) {
        final jsonData = jsonDecode(response.body) as Map<String, dynamic>;
        final data = jsonData['data'] as Map<String, dynamic>;

        character.age = data['age'] as String?;
        character.birthday = data['birthday'] as String?;
        character.height = data['height'] as String?;
        character.about = data['about'] as String?;

        // Voice Actors
        final voiceActors = data['voices'] as List<dynamic>? ?? [];

        for (var va in voiceActors) {
          final vaMap = va as Map<String, dynamic>;
          final language = vaMap['language'] as String?;
          final person = vaMap['person'] as Map<String, dynamic>?;

          if (person == null) continue;

          final name = person['name'] as String?;
          final imageUrl = person['images']?['jpg']?['image_url'] as String?;

          if (language?.toLowerCase() == 'japanese') {
            character.japaneseVoiceActor = name;
            character.japaneseVoiceActorImage = imageUrl;
          } else if (language?.toLowerCase() == 'english') {
            character.englishVoiceActor = name;
            character.englishVoiceActorImage = imageUrl;
          }
        }
      }
    } catch (e) {
      debugPrint('Failed to load full details for ${character.name}: $e');
    }
  }
}
