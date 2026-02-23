// ignore_for_file: constant_identifier_names

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:mini_mal/models/anime.dart';
import 'package:mini_mal/screens/categoryScreens/watchingScreen.dart';

enum AnimeListStatus {
  watching,
  plan_to_watch,
  completed,
  on_hold,
  dropped,
}

class Animelistprovider extends ChangeNotifier {
  final storage = FlutterSecureStorage();
  List<Anime> watching = [];
  List<Anime> planToWatch = [];
  List<Anime> completed = [];
  List<Anime> onHold = [];
  List<Anime> dropped = [];

  Future<void> getList(AnimeListStatus category) async {
    final List<Anime> fetchedItems = [];
    final String categoryString = category.name.toString();
    final String? accessToken = await storage.read(key: 'access_token');
    if (accessToken == null) return;

    const int limit = 1000; // max allowed
    int offset = 0;
    bool hasMore = true;

    final Uri url =
        Uri.parse(
          "https://api.myanimelist.net/v2/users/@me/animelist",
        ).replace(
          queryParameters: {
            'status': categoryString,
            'limit': limit.toString(),
            'offset': offset.toString(), // ← added
            'nsfw': 'true',
            'fields': 'list_status,num_episodes',
            'sort': 'list_updated_at',
          },
        );

    final response = await http.get(
      url,
      headers: {'Authorization': 'Bearer $accessToken'},
    );

    if (response.statusCode == 200) {
      final Map<String, dynamic> data = json.decode(response.body);
      final List animePage = data['data'] ?? [];

      for (var item in animePage) {
        final node = item['node'];
        final listStatus = item['list_status'] as Map<String, dynamic>?;

        final altTitles = node['alternative_titles'] as Map<String, dynamic>?;
        String displayTitle = node['title'] as String? ?? 'Unknown';

        if (altTitles != null) {
          final enTitle = altTitles['en'] as String?;
          if (enTitle != null && enTitle.isNotEmpty) {
            displayTitle = enTitle;
          }
        }
        fetchedItems.add(
          Anime(
            id: node["id"],
            title: displayTitle,
            mainPicture: node["main_picture"],
            numEpisodesWatched: listStatus?['num_episodes_watched'] as int?,
            numTotalEpisodes: node['num_episodes'] as int?,
          ),
        );
        print("${categoryString} fetched.");
      }

      ////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////
      ///////////////////////////////////////////////////////////
      // Need to handle Pagination if user list is over 1000

      // while (hasMore) {
      //   final Uri url =
      //       Uri.parse(
      //         "https://api.myanimelist.net/v2/users/@me/animelist",
      //       ).replace(
      //         queryParameters: {
      //           'status': categoryString,
      //           'limit': limit.toString(),
      //           'offset': offset.toString(), // ← added
      //           'nsfw': 'true',
      //           'fields': 'list_status,title,alternative_titles',
      //           'sort': 'list_updated_at',
      //         },
      //       );

      //   try {
      //     final response = await http.get(
      //       url,
      //       headers: {'Authorization': 'Bearer $accessToken'},
      //     );

      //     if (response.statusCode == 200) {
      //       final Map<String, dynamic> data = json.decode(response.body);
      //       final List animePage = data['data'] ?? [];

      //       for (var item in animePage) {
      //         final node = item['node'];

      //         final altTitles =
      //             node['alternative_titles'] as Map<String, dynamic>?;
      //         String displayTitle = node['title'] as String? ?? 'Unknown';

      //         if (altTitles != null) {
      //           final enTitle = altTitles['en'] as String?;
      //           if (enTitle != null && enTitle.isNotEmpty) {
      //             displayTitle = enTitle;
      //           }
      //         }
      //         fetchedItems.add(
      //           Anime(
      //             id: node["id"],
      //             title: displayTitle,
      //             mainPicture: node["main_picture"],
      //           ),
      //         );
      //       }

      //       // Check for next page
      //       final Map<String, dynamic>? paging = data['paging'];
      //       final String? nextUrl = paging?['next'];

      //       if (nextUrl == null || nextUrl.isEmpty) {
      //         hasMore = false;
      //       } else {
      //         offset += limit; // or parse offset from nextUrl if you prefer
      //       }

      //       print(
      //         "Fetched page: ${animePage.length} items, total so far: ${fetchedItems.length}",
      //       );
      //     } else {
      //       print("Error: ${response.statusCode} - ${response.body}");
      //       hasMore = false; // stop on error
      //     }
      //   } catch (e) {
      //     print("Exception: $e");
      //     hasMore = false;
      //   }
      // }

      switch (category) {
        case AnimeListStatus.watching:
          watching = fetchedItems;
          break;
        case AnimeListStatus.plan_to_watch:
          planToWatch = fetchedItems;
          break;
        case AnimeListStatus.completed:
          completed = fetchedItems;
          break;
        case AnimeListStatus.on_hold:
          onHold = fetchedItems;
          break;
        case AnimeListStatus.dropped:
          dropped = fetchedItems;
          break;
      }

      notifyListeners();
    }
  }

  Future<String?> fetchSynopsis(int animeId) async {
    final accessToken = await storage.read(key: 'access_token');
    if (accessToken == null) return null;

    final url = Uri.parse(
      'https://api.myanimelist.net/v2/anime/$animeId?fields=synopsis',
    );

    final response = await http.get(
      url,
      headers: {'Authorization': 'Bearer $accessToken'},
    );

    if (response.statusCode == 200) {
      final data = json.decode(response.body);
      return data['synopsis'] as String?;
    }
    return null;
  }

  /// Delete the anime from MAL list.

  Future<bool> deleteAnimeFromMal(int animeId) async {
    final accessToken = await storage.read(key: 'access_token');
    if (accessToken == null) {
      debugPrint('No access token available');
      return false;
    }

    final url = Uri.parse(
      'https://api.myanimelist.net/v2/anime/$animeId/my_list_status',
    );

    try {
      final response = await http.delete(
        url,
        headers: {
          'Authorization': 'Bearer $accessToken',
        },
      );

      if (response.statusCode == 200) {
        debugPrint('Successfully removed anime $animeId from MAL list');
        return true;
      } else if (response.statusCode == 404) {
        debugPrint('Anime $animeId was not in the list (already removed)');
        return true; // treat as success – safe to remove locally
      } else {
        debugPrint('Delete failed: ${response.statusCode} - ${response.body}');
        // 401 → token expired/invalid → you may want to trigger re-login
        return false;
      }
    } catch (e) {
      debugPrint('Exception during delete: $e');
      return false;
    }
  }

  /// Removes anime from local list AND from MAL (if possible).
  /// Only removes locally if MAL delete succeeds or was already gone.
  Future<void> removeAnime(Anime anime, AnimeListStatus status) async {
    final success = await deleteAnimeFromMal(anime.id);

    if (!success) {
      // Optional: show error in UI (you can throw or return a result)
      debugPrint('Could not delete ${anime.title} from MAL – keeping locally');
      return; // ← do NOT remove locally if API failed
    }

    // Only remove locally if API call was ok (200 or 404)
    switch (status) {
      case AnimeListStatus.watching:
        watching.remove(anime);
        break;
      case AnimeListStatus.plan_to_watch:
        planToWatch.remove(anime);
        break;
      case AnimeListStatus.completed:
        completed.remove(anime);
        break;
      case AnimeListStatus.on_hold:
        onHold.remove(anime);
        break;
      case AnimeListStatus.dropped:
        dropped.remove(anime);
        break;
    }

    notifyListeners();
  }

  Future<bool> incrementEpisodeForAnime(
    int animeId,
    AnimeListStatus status,
  ) async {
    final accessToken = await storage.read(key: 'access_token');
    if (accessToken == null) return false;

    // Find the anime in the correct local list
    List<Anime> targetList;
    switch (status) {
      case AnimeListStatus.watching:
        targetList = watching;
        break;
      case AnimeListStatus.plan_to_watch:
        targetList = planToWatch;
        break;
      case AnimeListStatus.completed:
        targetList = completed;
        break;
      case AnimeListStatus.on_hold:
        targetList = onHold;
        break;
      case AnimeListStatus.dropped:
        targetList = dropped;
        break;
    }

    final index = targetList.indexWhere((a) => a.id == animeId);
    if (index == -1) {
      debugPrint("Anime $animeId not found in $status list");
      return false;
    }

    final anime = targetList[index];
    final newWatched = (anime.numEpisodesWatched ?? 0) + 1;

    final url = Uri.parse(
      'https://api.myanimelist.net/v2/anime/$animeId/my_list_status',
    );

    try {
      final response = await http.patch(
        url,
        headers: {
          'Authorization': 'Bearer $accessToken',
          'Content-Type': 'application/x-www-form-urlencoded',
        },
        body: 'num_watched_episodes=$newWatched',
      );

      if (response.statusCode != 200) {
        debugPrint("API failed: ${response.statusCode} ${response.body}");
        return false;
      }

      // ── Success: update local object ───────────────────────────────
      targetList[index] = Anime(
        id: anime.id,
        title: anime.title,
        mainPicture: anime.mainPicture,
        numEpisodesWatched: newWatched,
        numTotalEpisodes: anime.numTotalEpisodes,
        // copy other fields if your Anime has more
      );

      final updatedAnime = targetList.removeAt(index);

      // Insert at the top
      targetList.insert(0, updatedAnime);

      notifyListeners();
      debugPrint("${anime.title} → $newWatched episodes (local + API updated)");
      return true;
    } catch (e) {
      debugPrint("Exception: $e");
      return false;
    }
  }

  Anime? getAnimeById(int id) {
    // Search across all lists (or just the ones that make sense)
    for (final list in [watching, planToWatch, completed, onHold, dropped]) {
      try {
        return list.firstWhere((a) => a.id == id);
      } catch (_) {}
    }
    return null;
  }
}
