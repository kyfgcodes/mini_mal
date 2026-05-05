// lib/services/jikan_service.dart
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

        // Voice Actors - Add all to the single list
        final voiceActors = data['voices'] as List<dynamic>? ?? [];

        // Clear existing list
        character.voiceActors.clear();

        for (var va in voiceActors) {
          final vaMap = va as Map<String, dynamic>;
          final language = vaMap['language'] as String?;
          final person = vaMap['person'] as Map<String, dynamic>?;

          if (person == null) continue;

          final name = person['name'] as String?;
          final imageUrl = person['images']?['jpg']?['image_url'] as String?;

          character.voiceActors.add(
            VoiceActor(
              name: name ?? 'Unknown',
              imageUrl: imageUrl,
              language: language ?? 'Unknown',
            ),
          );
        }
      }
    } catch (e) {
      debugPrint('Failed to load full details for ${character.name}: $e');
    }
  }

  // lib/services/jikan_service.dart (add this method)

  // Fetch voice actor details including anime they worked on
  // lib/services/jikan_service.dart (updated fetchVoiceActorDetails)

  // Future<VoiceActorDetails> fetchVoiceActorDetails(
  //   String voiceActorName,
  // ) async {
  //   debugPrint('Searching for voice actor: $voiceActorName');

  //   try {
  //     // First, search for the person by name
  //     final searchUrl = Uri.parse(
  //       '$_baseUrl/people?q=${Uri.encodeComponent(voiceActorName)}&limit=1',
  //     );
  //     final searchResponse = await http.get(searchUrl);

  //     debugPrint('Search response status: ${searchResponse.statusCode}');

  //     if (searchResponse.statusCode != 200) {
  //       throw Exception(
  //         'Failed to find voice actor (Status: ${searchResponse.statusCode})',
  //       );
  //     }

  //     final searchData =
  //         jsonDecode(searchResponse.body) as Map<String, dynamic>;
  //     final people = searchData['data'] as List<dynamic>? ?? [];

  //     if (people.isEmpty) {
  //       throw Exception('Voice actor "$voiceActorName" not found');
  //     }

  //     final personId = people[0]['mal_id'] as int;
  //     debugPrint('Found person ID: $personId for $voiceActorName');

  //     // Fetch full details for the person
  //     final detailsUrl = Uri.parse('$_baseUrl/people/$personId/full');
  //     final detailsResponse = await http.get(detailsUrl);

  //     debugPrint('Details response status: ${detailsResponse.statusCode}');

  //     if (detailsResponse.statusCode != 200) {
  //       throw Exception(
  //         'Failed to load voice actor details (Status: ${detailsResponse.statusCode})',
  //       );
  //     }

  //     final detailsData =
  //         jsonDecode(detailsResponse.body) as Map<String, dynamic>;
  //     final voiceActorDetails = VoiceActorDetails.fromJson(detailsData);
  //     debugPrint(
  //       'Found ${voiceActorDetails.animeWorks.length} anime works for $voiceActorName',
  //     );

  //     return voiceActorDetails;
  //   } catch (e) {
  //     debugPrint('Error in fetchVoiceActorDetails: $e');
  //     rethrow;
  //   }
  // }

  // Future<VoiceActorDetails> fetchVoiceActorDetailsPaginated(
  //   String voiceActorName, {
  //   int page = 1,
  //   int limit = 20, // Load 20 at a time
  // }) async {
  //   debugPrint('Searching for voice actor: $voiceActorName (Page $page)');

  //   try {
  //     // First, search for the person by name
  //     final searchUrl = Uri.parse(
  //       '$_baseUrl/people?q=${Uri.encodeComponent(voiceActorName)}&limit=1',
  //     );
  //     final searchResponse = await http.get(searchUrl);

  //     if (searchResponse.statusCode != 200) {
  //       throw Exception('Failed to find voice actor');
  //     }

  //     final searchData =
  //         jsonDecode(searchResponse.body) as Map<String, dynamic>;
  //     final people = searchData['data'] as List<dynamic>? ?? [];

  //     if (people.isEmpty) {
  //       throw Exception('Voice actor "$voiceActorName" not found');
  //     }

  //     final personId = people[0]['mal_id'] as int;
  //     debugPrint('Found person ID: $personId for $voiceActorName');

  //     // Fetch paginated anime for the person
  //     final detailsUrl = Uri.parse(
  //       '$_baseUrl/people/$personId/voices?page=$page&limit=$limit',
  //     );
  //     final detailsResponse = await http.get(detailsUrl);

  //     if (detailsResponse.statusCode != 200) {
  //       throw Exception('Failed to load voice actor details');
  //     }

  //     final detailsData =
  //         jsonDecode(detailsResponse.body) as Map<String, dynamic>;
  //     final data = detailsData['data'] as List<dynamic>? ?? [];
  //     final pagination =
  //         detailsData['pagination'] as Map<String, dynamic>? ?? {};

  //     final animeList = <VoiceActorAnime>[];

  //     for (var voice in data) {
  //       final anime = voice['anime'] as Map<String, dynamic>?;
  //       if (anime != null) {
  //         animeList.add(
  //           VoiceActorAnime(
  //             id: anime['mal_id'] as int,
  //             title: anime['title'] as String? ?? 'Unknown Title',
  //             imageUrl: anime['images']?['jpg']?['image_url'] as String?,
  //             role: voice['role'] as String? ?? 'Voice Actor',
  //           ),
  //         );
  //       }
  //     }

  //     return VoiceActorDetails(
  //       id: personId,
  //       name: voiceActorName,
  //       imageUrl: people[0]['images']?['jpg']?['image_url'] as String?,
  //       animeWorks: animeList,
  //       hasNextPage: pagination['has_next_page'] ?? false,
  //       currentPage: page,
  //     );
  //   } catch (e) {
  //     debugPrint('Error in fetchVoiceActorDetailsPaginated: $e');
  //     rethrow;
  //   }
  // }
  // In your jikan_service.dart, update the fetchVoiceActorBasicInfo method:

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
