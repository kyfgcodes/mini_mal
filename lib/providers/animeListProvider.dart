// ignore_for_file: constant_identifier_names

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:mini_mal/models/anime.dart';
import 'package:provider/provider.dart';
// import 'package:mini_mal/screens/categoryScreens/watchingScreen.dart';  // ← probably not needed here

enum AnimeListStatus {
  watching,
  plan_to_watch,
  completed,
  on_hold,
  dropped,
}

class UpdateResult {
  final bool success;
  final bool movedToCompleted;

  UpdateResult({
    required this.success,
    this.movedToCompleted = false,
  });
}

class Animelistprovider extends ChangeNotifier {
  final storage = FlutterSecureStorage();
  List<Anime> watching = [];
  List<Anime> planToWatch = [];
  List<Anime> completed = [];
  List<Anime> onHold = [];
  List<Anime> dropped = [];

  Future<void> getList(AnimeListStatus category) async {
    final String status = category.name;
    final String? accessToken = await storage.read(key: 'access_token');
    if (accessToken == null) {
      debugPrint('No access token found for $status');
      return;
    }

    debugPrint('Starting fetch for category: $status');

    List<Anime> fetchedItems = [];
    String? nextUrl;
    int page = 1;

    do {
      final Uri uri = nextUrl != null
          ? Uri.parse(nextUrl)
          : Uri.https('api.myanimelist.net', '/v2/users/@me/animelist', {
              'status': status,
              'limit': '1000',
              'nsfw': 'true',
              'fields':
                  'list_status,{score,num_episodes},title,alternative_titles,main_picture',
              'sort': 'list_updated_at',
            });

      debugPrint('Fetching page $page → $uri');

      try {
        final response = await http.get(
          uri,
          headers: {'Authorization': 'Bearer $accessToken'},
        );

        if (response.statusCode != 200) {
          debugPrint(
            'Error fetching $status page $page: ${response.statusCode} - ${response.body}',
          );
          break;
        }

        final Map<String, dynamic> data = json.decode(response.body);
        final List<dynamic> animePage = data['data'] ?? [];

        debugPrint(
          'Page $page received ${animePage.length} items (total so far: ${fetchedItems.length + animePage.length})',
        );

        for (var entry in animePage) {
          final node = entry['node'] as Map<String, dynamic>;
          final listStatus = entry['list_status'] as Map<String, dynamic>?;
          final userScore = listStatus?['score'] as int?;

          String displayTitle = node['title'] as String? ?? 'Unknown';

          final altTitles = node['alternative_titles'] as Map<String, dynamic>?;
          if (altTitles != null) {
            final enTitle = altTitles['en'] as String?;
            if (enTitle != null && enTitle.isNotEmpty) {
              displayTitle = enTitle;
            }
          }

          fetchedItems.add(
            Anime(
              id: node['id'] as int,
              title: displayTitle,
              mainPicture: node['main_picture'] as Map<String, dynamic>,
              numEpisodesWatched: listStatus?['num_episodes_watched'] as int?,
              numTotalEpisodes: node['num_episodes'] as int?,
              score: userScore,
              currentList: status,
              inList: true,
            ),
          );

          // print("$status fetched: $displayTitle (ID: ${node['id']})");
        }

        final Map<dynamic, dynamic>? paging = data['paging'] as Map?;
        nextUrl = paging?['next'] as String?;
        page++;
      } catch (e) {
        debugPrint('Exception while fetching $status page $page: $e');
        break;
      }
    } while (nextUrl != null && nextUrl.isNotEmpty);

    debugPrint(
      'Finished fetching $status → ${fetchedItems.length} total items',
    );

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

  // ───────────────────────────────────────────────────────────────
  // The rest of your class remains unchanged
  // ───────────────────────────────────────────────────────────────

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

  Future<bool> deleteAnimeFromMal(int animeId) async {
    final accessToken = await storage.read(key: 'access_token');
    if (accessToken == null) {
      debugPrint('No access token available');
      return false;
    }

    final url = Uri.parse(
      'https://api.myanimelist.net/v2/anime/$animeId/my_list_status',
    );
    //

    try {
      final response = await http.delete(
        url,
        headers: {'Authorization': 'Bearer $accessToken'},
      );

      if (response.statusCode == 200) {
        debugPrint('Successfully removed anime $animeId from MAL list');
        return true;
      } else if (response.statusCode == 404) {
        debugPrint('Anime $animeId was not in the list (already removed)');
        return true;
      } else {
        debugPrint('Delete failed: ${response.statusCode} - ${response.body}');
        return false;
      }
    } catch (e) {
      debugPrint('Exception during delete: $e');
      return false;
    }
  }

  Future<void> removeAnime(Anime anime, AnimeListStatus status) async {
    final success = await deleteAnimeFromMal(anime.id);

    if (!success) {
      debugPrint('Could not delete ${anime.title} from MAL – keeping locally');
      return;
    }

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
    AnimeListStatus currentStatus,
    int? newEpisode,
    BuildContext context,
  ) async {
    final accessToken = await storage.read(key: 'access_token');
    if (accessToken == null) return false;

    // Find the target list and anime
    List<Anime> targetList;
    switch (currentStatus) {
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
      debugPrint("Anime $animeId not found in $currentStatus list");
      return false;
    }

    final anime = targetList[index];
    final newWatched = newEpisode ?? 0;

    final url = Uri.parse(
      'https://api.myanimelist.net/v2/anime/$animeId/my_list_status',
    );

    try {
      // Step 1: Update episodes on API
      var body = 'num_watched_episodes=$newWatched';

      final response = await http.patch(
        url,
        headers: {
          'Authorization': 'Bearer $accessToken',
          'Content-Type': 'application/x-www-form-urlencoded',
        },
        body: body,
      );

      if (response.statusCode != 200) {
        debugPrint(
          "Episode update failed: ${response.statusCode} ${response.body}",
        );
        return false;
      }

      // Step 2: Check if this completes the anime
      bool shouldMoveToCompleted = false;
      int? selectedScore;

      final totalEp = anime.numTotalEpisodes ?? 0;
      final wouldBeCompleted = totalEp > 0 && newWatched >= totalEp;

      if (wouldBeCompleted) {
        await WidgetsBinding.instance.endOfFrame;

        final confirmed = await showDialog<bool>(
          context: context,
          barrierDismissible: true,
          builder: (dialogContext) => AlertDialog(
            title: const Text("Mark as Completed?"),
            content: Text(
              "You've watched all ${anime.numTotalEpisodes} episodes of ${anime.title}.\n"
              "Would you like to move it to Completed?",
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text("No"),
              ),
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                child: const Text("Yes", style: TextStyle(color: Colors.green)),
              ),
            ],
          ),
        );

        shouldMoveToCompleted = confirmed == true;

        // If user wants to complete → ask about scoring
        if (shouldMoveToCompleted) {
          final bool? wantToScore = await showDialog<bool>(
            context: context,
            barrierDismissible: true,
            builder: (scoreContext) => AlertDialog(
              title: const Text('Score this anime?'),
              content: const Text(
                'Do you want to rate it now before marking as Completed?',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(scoreContext, false),
                  child: const Text('No'),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(scoreContext, true),
                  child: const Text('Yes'),
                ),
              ],
            ),
          );

          if (wantToScore == true) {
            // Show vertical list of thin grey buttons with white dividers
            selectedScore = await showDialog<int>(
              context: context,
              barrierDismissible: true,
              builder: (pickerContext) {
                return AlertDialog(
                  title: const Text('Your Score (1–10)'),
                  content: SizedBox(
                    width: double.maxFinite,
                    height: 310, // enough for 10 thin buttons + some padding
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: List.generate(10, (index) {
                        final scoreValue = index + 1;

                        final button = Material(
                          color: Colors.grey[800], // dark grey background
                          child: InkWell(
                            onTap: () {
                              Navigator.pop(pickerContext, scoreValue);
                            },
                            child: SizedBox(
                              height:
                                  MediaQuery.sizeOf(context).height /
                                  30, // thin height
                              child: Center(
                                child: Text(
                                  '$scoreValue',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 20,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        );

                        // Add divider after every button except the last one
                        if (index < 9) {
                          return Column(
                            children: [
                              button,
                              const Divider(
                                height: 1,
                                thickness: 1,
                                color: Colors.white,
                              ),
                            ],
                          );
                        }

                        return button;
                      }),
                    ),
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(pickerContext),
                      child: const Text('Cancel'),
                    ),
                  ],
                );
              },
            );
          }
        }
      }

      // Step 3: Cap displayed watched episodes if over total
      int displayedWatched = newWatched;
      if (totalEp > 0 && newWatched > totalEp) {
        displayedWatched = totalEp;
      }

      // Step 4: If completing → update API with status + optional score
      if (shouldMoveToCompleted) {
        var moveBody = 'num_watched_episodes=$newWatched&status=completed';

        if (selectedScore != null) {
          moveBody += '&score=$selectedScore';
        }

        final moveResponse = await http.patch(
          url,
          headers: {
            'Authorization': 'Bearer $accessToken',
            'Content-Type': 'application/x-www-form-urlencoded',
          },
          body: moveBody,
        );

        if (moveResponse.statusCode != 200) {
          debugPrint(
            "Complete+score update failed: ${moveResponse.statusCode} ${moveResponse.body}",
          );
          shouldMoveToCompleted = false;
        }
      }

      // Step 5: Create updated local anime object
      final updatedAnime = Anime(
        id: anime.id,
        title: anime.title,
        mainPicture: anime.mainPicture,
        numEpisodesWatched: displayedWatched,
        numTotalEpisodes: anime.numTotalEpisodes,
        score: selectedScore ?? anime.score, // use new score if set
        currentList: shouldMoveToCompleted ? 'completed' : anime.currentList,
        inList: true,
      );

      // Step 6: Update local lists
      targetList.removeAt(index);

      if (shouldMoveToCompleted) {
        completed.insert(0, updatedAnime);
      } else {
        targetList.insert(0, updatedAnime);
      }

      notifyListeners();

      // Optional user feedback
      if (shouldMoveToCompleted) {
        String msg = 'Moved to Completed';
        if (selectedScore != null) {
          msg += ' • Scored $selectedScore ★';
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(msg)),
        );
      }

      debugPrint(
        "${anime.title} → $newWatched (API) / $displayedWatched (local) eps | "
        "${shouldMoveToCompleted ? 'Moved to Completed' : 'Stays in $currentStatus'} "
        "${selectedScore != null ? '(score: $selectedScore)' : ''}",
      );

      return true;
    } catch (e) {
      debugPrint("Exception in incrementEpisode: $e");
      return false;
    }
  }

  Anime? getAnimeById(int id) {
    for (final list in [watching, planToWatch, completed, onHold, dropped]) {
      try {
        return list.firstWhere((a) => a.id == id);
      } catch (_) {}
    }
    return null;
  }

  Future<bool> addOrUpdateAnimeToList(
    int animeId,
    AnimeListStatus newStatus,
    Anime anime,
    int newEpisode, // pass the current Anime object (from search/details)
  ) async {
    final accessToken = await storage.read(key: 'access_token');
    if (accessToken == null) return false;

    final url = Uri.parse(
      'https://api.myanimelist.net/v2/anime/$animeId/my_list_status',
    );

    final statusString = newStatus.name; // 'watching', 'plan_to_watch', etc.

    try {
      final response = await http.patch(
        url,
        headers: {
          'Authorization': 'Bearer $accessToken',
          'Content-Type': 'application/x-www-form-urlencoded',
        },
        body:
            'status=$statusString&num_watched_episodes=${newEpisode}', // start at 0 episodes
      );

      if (response.statusCode != 200) {
        debugPrint(
          'Add/update failed: ${response.statusCode} - ${response.body}',
        );
        return false;
      }

      // ── Local update ───────────────────────────────────────────────
      final rawStatus = newStatus.name; // e.g. 'watching'

      final updatedAnime = Anime(
        id: anime.id,
        title: anime.title,
        mainPicture: anime.mainPicture,
        numEpisodesWatched: newEpisode,
        numTotalEpisodes: anime.numTotalEpisodes,
        currentList: rawStatus,
        inList: true,
      );

      // Remove from any old list if it was somewhere (rare in this flow)
      for (final list in [watching, planToWatch, completed, onHold, dropped]) {
        list.removeWhere((a) => a.id == animeId);
      }

      // Add to the new list at the top
      switch (newStatus) {
        case AnimeListStatus.watching:
          watching.insert(0, updatedAnime);
          break;
        case AnimeListStatus.plan_to_watch:
          planToWatch.insert(0, updatedAnime);
          break;
        case AnimeListStatus.completed:
          completed.insert(0, updatedAnime);
          break;
        case AnimeListStatus.on_hold:
          onHold.insert(0, updatedAnime);
          break;
        case AnimeListStatus.dropped:
          dropped.insert(0, updatedAnime);
          break;
      }

      notifyListeners();
      debugPrint('Added/updated ${anime.title} to $statusString');
      return true;
    } catch (e) {
      debugPrint('Exception adding to list: $e');
      return false;
    }
  }

  Future<bool> isLoggedIn() async {
    final token = await storage.read(key: 'access_token');
    return token != null && token.isNotEmpty;
  }

  Future<void> logout() async {
    await storage.delete(key: 'access_token');
    await storage.delete(key: 'refresh_token');
    await storage.delete(key: 'expires_in');
    await storage.delete(key: 'token_timestamp');

    // Clear local lists too
    watching.clear();
    planToWatch.clear();
    completed.clear();
    onHold.clear();
    dropped.clear();

    notifyListeners();
  }

  Future<bool> showLogoutConfirmation(BuildContext context) async {
    return await showDialog<bool>(
          context: context,
          barrierDismissible: true,
          builder: (context) => AlertDialog(
            title: const Text('Log Out'),
            content: const Text('Are you sure you want to log out?'),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(false), // Cancel
                child: const Text('Cancel'),
              ),
              TextButton(
                onPressed: () => Navigator.of(context).pop(true), // Confirm
                child: const Text(
                  'Log Out',
                  style: TextStyle(color: Colors.red),
                ),
              ),
            ],
          ),
        ) ??
        false; // default to false if dialog dismissed
  }

  Future<int?> scoreAnime(
    BuildContext context,
    category,
    animeScore,
  ) async {
    int? selectedScore;

    debugPrint(category);

    if (category != "Completed") {
      debugPrint("$category");
      return animeScore;
    } else if (category == "Completed") {
      selectedScore = await showDialog<int>(
        context: context,
        barrierDismissible: true,
        builder: (pickerContext) {
          return AlertDialog(
            title: const Text('Your Score (1–10)'),
            content: SizedBox(
              width: double.maxFinite,
              height: 250, // enough for 10 thin buttons + some padding
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: List.generate(10, (index) {
                  final scoreValue = index + 1;

                  final button = Material(
                    color: Colors.grey[800], // dark grey background
                    child: InkWell(
                      onTap: () {
                        Navigator.pop(pickerContext, scoreValue);
                      },
                      child: SizedBox(
                        height:
                            MediaQuery.sizeOf(context).height /
                            38, // thin height
                        child: Center(
                          child: Text(
                            '$scoreValue',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 20,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ),
                  );

                  // Add divider after every button except the last one
                  if (index < 9) {
                    return Column(
                      children: [
                        button,
                        const Divider(
                          height: 1,
                          thickness: 1,
                          color: Colors.white,
                        ),
                      ],
                    );
                  }

                  return button;
                }),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(pickerContext),
                child: const Text('Cancel'),
              ),
            ],
          );
        },
      );
    }
  }
}
