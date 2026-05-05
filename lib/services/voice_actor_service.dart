// lib/services/voice_actor_service.dart

import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:mini_mal/models/voice_actor.dart';

class VoiceActorService {
  final FlutterSecureStorage _storage = const FlutterSecureStorage();

  // Search for a voice actor by name using Jikan
  Future<VoiceActorBasicInfo?> searchVoiceActor(String name) async {
    try {
      final encodedName = Uri.encodeComponent(name);
      final response = await http.get(
        Uri.parse('https://api.jikan.moe/v4/people?q=$encodedName&limit=5'),
      );

      if (response.statusCode != 200) return null;

      final data = json.decode(response.body);
      final people = data['data'] as List<dynamic>;

      if (people.isEmpty) return null;

      final person = people[0];
      final personId = person['mal_id'] as int;

      // Get full details
      final detailResponse = await http.get(
        Uri.parse('https://api.jikan.moe/v4/people/$personId'),
      );

      if (detailResponse.statusCode != 200) return null;

      final detailData = json.decode(detailResponse.body);
      final detailPerson = detailData['data'] as Map<String, dynamic>;

      return VoiceActorBasicInfo(
        id: personId,
        name: detailPerson['name'] as String? ?? name,
        imageUrl: detailPerson['images']?['jpg']?['image_url'] as String?,
        about: detailPerson['about'] as String?,
      );
    } catch (e) {
      debugPrint('Error searching voice actor: $e');
      return null;
    }
  }

  // Get anime where voice actor worked by searching for characters they voiced
  Future<List<VoiceActorAnime>> getVoiceActorAnime(
    String voiceActorName,
  ) async {
    final Map<int, VoiceActorAnime> animeMap = {};

    try {
      // First, try to get the voice actor's ID
      final voiceActor = await searchVoiceActor(voiceActorName);
      if (voiceActor == null) return [];

      // Get voice acting roles from Jikan
      final response = await http.get(
        Uri.parse('https://api.jikan.moe/v4/people/${voiceActor.id}/voices'),
      );

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        final roles = data['data'] as List<dynamic>;

        for (final role in roles) {
          final anime = role['anime'] as Map<String, dynamic>?;
          if (anime != null) {
            final id = anime['mal_id'] as int;
            if (!animeMap.containsKey(id)) {
              animeMap[id] = VoiceActorAnime(
                id: id,
                title: anime['title'] as String? ?? 'Unknown',
                imageUrl: anime['images']['jpg']['image_url'] as String?,
                role: role['character']?['name'] as String,
              );
            }
          }
        }
      }

      return animeMap.values.toList();
    } catch (e) {
      debugPrint('Error getting voice actor anime: $e');
      return [];
    }
  }
}
