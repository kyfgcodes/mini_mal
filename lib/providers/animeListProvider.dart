// ignore_for_file: constant_identifier_names

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:mini_mal/models/anime.dart';
import 'package:path_provider/path_provider.dart';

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

  // Inside Animelistprovider class

  String? _username;
  String? get username => _username;

  void setUsername(String username) {
    _username = username;
    notifyListeners();
  }

  // Optional: Clear username on logout
  void clearUsername() {
    _username = null;
    notifyListeners();
  }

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
                  'list_status,{score,num_episodes},title,alternative_titles,main_picture,mean,rank,media_type,status, start_date, end_date,studios, genres,',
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

          final dynamic meanValue = node['mean'];
          final double? globalScore = meanValue != null
              ? (meanValue is int ? meanValue.toDouble() : meanValue as double)
              : null;

          final mediaType = node['media_type'];
          final startDate = node['start_date'] as String?;
          final endDate = node['end_date'] as String?;
          final genresList = node['genres'] as List? ?? [];

          String displayTitle = node['title'] as String? ?? 'Unknown';

          final altTitles = node['alternative_titles'] as Map<String, dynamic>?;
          if (altTitles != null) {
            final enTitle = altTitles['en'] as String?;
            if (enTitle != null && enTitle.isNotEmpty) {
              displayTitle = enTitle;
            }
          }

          final studios = node['studios'] as List<dynamic>?;
          final mainStudio = studios != null && studios.isNotEmpty
              ? studios[0]['name'] as String
              : null;

          fetchedItems.add(
            Anime(
              id: node['id'] as int,
              title: displayTitle,
              mainPicture: node['main_picture'] as Map<String, dynamic>,
              numEpisodesWatched: listStatus?['num_episodes_watched'] as int?,
              numTotalEpisodes: node['num_episodes'] as int?,
              score: userScore,
              globalScore: globalScore,
              rank: node['rank'] as int?,
              mediaType: mediaType,
              airingStatus: node['status'],
              start_date: startDate,
              end_date: endDate,
              currentList: status,
              studio: mainStudio,
              genres: genresList,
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

    List<Anime> targetList = _getListByStatus(currentStatus);

    final index = targetList.indexWhere((a) => a.id == animeId);
    if (index == -1) {
      debugPrint("Anime $animeId not found in $currentStatus list");
      return false;
    }

    final anime = targetList[index];
    final newWatched = newEpisode ?? 0;
    final totalEp = anime.numTotalEpisodes ?? 0;

    final url = Uri.parse(
      'https://api.myanimelist.net/v2/anime/$animeId/my_list_status',
    );

    try {
      bool shouldMoveToWatching = false;
      bool shouldMoveToPlanToWatch = false;
      bool shouldMoveToCompleted = false;
      int? selectedScore;

      final wouldBeCompleted = totalEp > 0 && newWatched >= totalEp;
      final wouldMoveToPlanToWatch =
          newWatched == 0 && currentStatus == AnimeListStatus.watching;
      final wouldMoveToWatching =
          newWatched > 0 && currentStatus != AnimeListStatus.watching;

      // Step 1: Update episode count first
      final response = await http.patch(
        url,
        headers: {
          'Authorization': 'Bearer $accessToken',
          'Content-Type': 'application/x-www-form-urlencoded',
        },
        body: 'num_watched_episodes=$newWatched',
      );

      if (response.statusCode != 200) {
        debugPrint(
          "Initial episode update failed: ${response.statusCode} ${response.body}",
        );
        return false;
      }

      // Step 2: Handle confirmations
      if (wouldBeCompleted) {
        await WidgetsBinding.instance.endOfFrame;

        final confirmed = await showDialog<bool>(
          context: context,
          barrierDismissible: true,
          builder: (ctx) => AlertDialog(
            title: const Text("Mark as Completed?"),
            content: Text(
              "You've watched all ${anime.numTotalEpisodes} episodes of ${anime.title}.\n"
              "Would you like to move it to Completed?",
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text("No"),
              ),
              TextButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text("Yes", style: TextStyle(color: Colors.green)),
              ),
            ],
          ),
        );

        shouldMoveToCompleted = confirmed == true;

        if (shouldMoveToCompleted) {
          // === Ask if user wants to score ===
          final bool? wantToScore = await showDialog<bool>(
            context: context,
            barrierDismissible: true,
            builder: (ctx) => AlertDialog(
              title: const Text('Score this anime?'),
              content: const Text(
                'Do you want to rate it now before marking as Completed?',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: const Text('No'),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  child: const Text('Yes'),
                ),
              ],
            ),
          );

          if (wantToScore == true) {
            // Use your scoreAnime function — it will only show the picker
            selectedScore = await scoreAnime(
              context,
              currentStatus,
              anime,
              forceShowPicker: true,
            );
          }
        }
      } else if (wouldMoveToWatching) {
        await WidgetsBinding.instance.endOfFrame;

        final confirmed = await showDialog<bool>(
          context: context,
          barrierDismissible: true,
          builder: (ctx) => AlertDialog(
            title: const Text("Move to Watching?"),
            content: Text('Do you want to move "${anime.title}" to Watching?'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text("No"),
              ),
              TextButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text("Yes", style: TextStyle(color: Colors.green)),
              ),
            ],
          ),
        );
        shouldMoveToWatching = confirmed == true;
      } else if (wouldMoveToPlanToWatch) {
        await WidgetsBinding.instance.endOfFrame;

        final confirmed = await showDialog<bool>(
          context: context,
          barrierDismissible: true,
          builder: (ctx) => AlertDialog(
            title: const Text("Move to Plan to Watch?"),
            content: const Text(
              'Do you want to set this anime to "Plan to Watch"?',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text("No"),
              ),
              TextButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text("Yes", style: TextStyle(color: Colors.green)),
              ),
            ],
          ),
        );
        shouldMoveToPlanToWatch = confirmed == true;
      }

      // Step 3: Second API call if changing status
      String? newStatus;
      if (shouldMoveToCompleted)
        newStatus = 'completed';
      else if (shouldMoveToWatching)
        newStatus = 'watching';
      else if (shouldMoveToPlanToWatch)
        newStatus = 'plan_to_watch';

      if (newStatus != null) {
        var moveBody = 'num_watched_episodes=$newWatched&status=$newStatus';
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
          debugPrint("Status update failed: ${moveResponse.statusCode}");
        }
      }

      // Step 4: Prepare updated anime
      final displayedWatched = (totalEp > 0 && newWatched > totalEp)
          ? totalEp
          : newWatched;

      final updatedAnime = Anime(
        id: anime.id,
        title: anime.title,
        mainPicture: anime.mainPicture,
        numEpisodesWatched: displayedWatched,
        numTotalEpisodes: anime.numTotalEpisodes,
        score: selectedScore ?? anime.score,
        currentList: newStatus ?? anime.currentList,
        globalScore: anime.globalScore,
        studio: anime.studio,
        rank: anime.rank,
        mediaType: anime.mediaType,
        airingStatus: anime.airingStatus,
        start_date: anime.start_date,
        end_date: anime.end_date,
        inList: true,
      );

      // Step 5: Update local lists
      targetList.removeAt(index);

      if (shouldMoveToCompleted) {
        completed.insert(0, updatedAnime);
      } else if (shouldMoveToWatching) {
        watching.insert(0, updatedAnime);
      } else if (shouldMoveToPlanToWatch) {
        planToWatch.insert(0, updatedAnime);
      } else {
        targetList.insert(0, updatedAnime);
      }

      notifyListeners();

      // Feedback
      if (shouldMoveToCompleted) {
        String msg = 'Moved to Completed';
        if (selectedScore != null && selectedScore != anime.score) {
          msg += ' • Scored $selectedScore ★';
        }
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(msg)));
      } else if (shouldMoveToWatching) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Moved to Watching')));
      } else if (shouldMoveToPlanToWatch) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Moved to Plan to Watch')));
      }

      return true;
    } catch (e) {
      debugPrint("Exception in incrementEpisodeForAnime: $e");
      return false;
    }
  }

  // Helper methods (keep these in your class)
  List<Anime> _getListByStatus(AnimeListStatus status) {
    switch (status) {
      case AnimeListStatus.watching:
        return watching;
      case AnimeListStatus.plan_to_watch:
        return planToWatch;
      case AnimeListStatus.completed:
        return completed;
      case AnimeListStatus.on_hold:
        return onHold;
      case AnimeListStatus.dropped:
        return dropped;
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
        globalScore: anime.globalScore,
        mediaType: anime.mediaType,
        airingStatus: anime.airingStatus,
        start_date: anime.start_date,
        end_date: anime.end_date,
        rank: anime.rank,
        studio: anime.studio,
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
    clearUsername(); // ← Add this
    const storage = FlutterSecureStorage();
    await storage.delete(key: 'username');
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
    AnimeListStatus currentStatus,
    Anime anime, {
    bool forceShowPicker = false,
  }) async {
    // Always show picker if forceShowPicker is true, OR if it's in completed list
    final bool shouldShowPicker =
        forceShowPicker || anime.currentList == "completed";

    if (!shouldShowPicker) {
      debugPrint("Score picker skipped - not completed and not forced");
      return anime.score;
    }

    // Find the anime in the list using the CURRENT status passed
    List<Anime> targetList = _getListByStatus(currentStatus);
    final index = targetList.indexWhere((a) => a.id == anime.id);

    if (index == -1) {
      debugPrint("Anime ${anime.id} not found in $currentStatus");
      return anime.score;
    }

    // Show the picker
    final selectedScore = await showDialog<int>(
      context: context,
      barrierDismissible: true,
      builder: (pickerContext) {
        return AlertDialog(
          title: const Text('Your Score (1–10)'),
          content: SizedBox(
            width: double.maxFinite,
            height: 315,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: List.generate(10, (i) {
                final scoreValue = i + 1;
                final button = Material(
                  color: Colors.grey[800],
                  child: InkWell(
                    onTap: () => Navigator.pop(pickerContext, scoreValue),
                    child: SizedBox(
                      height: MediaQuery.sizeOf(context).height / 30,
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

                return i < 9
                    ? Column(
                        children: [
                          button,
                          const Divider(
                            height: 1,
                            thickness: 1,
                            color: Colors.white,
                          ),
                        ],
                      )
                    : button;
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

    if (selectedScore == null) return null;
    if (selectedScore == anime.score) {
      debugPrint("Score unchanged");
      return anime.score;
    }

    // === Always update MAL when we have a new score (this was the missing part) ===
    final accessToken = await storage.read(key: 'access_token');
    if (accessToken != null) {
      final url = Uri.parse(
        'https://api.myanimelist.net/v2/anime/${anime.id}/my_list_status',
      );

      final body =
          'status=completed'
          '&num_watched_episodes=${anime.numEpisodesWatched ?? 0}'
          '&score=$selectedScore';

      try {
        final response = await http.patch(
          url,
          headers: {
            'Authorization': 'Bearer $accessToken',
            'Content-Type': 'application/x-www-form-urlencoded',
          },
          body: body,
        );

        if (response.statusCode == 200) {
          debugPrint("✅ Score successfully updated to $selectedScore on MAL");
        } else {
          debugPrint(
            "Score update failed: ${response.statusCode} ${response.body}",
          );
        }
      } catch (e) {
        debugPrint("Exception updating score: $e");
      }
    }

    // Update local list (use the list from currentStatus)
    final updatedAnime = Anime(
      id: anime.id,
      title: anime.title,
      mainPicture: anime.mainPicture,
      numEpisodesWatched: anime.numEpisodesWatched,
      numTotalEpisodes: anime.numTotalEpisodes,
      score: selectedScore,
      globalScore: anime.globalScore,
      rank: anime.rank,
      mediaType: anime.mediaType,
      airingStatus: anime.airingStatus,
      start_date: anime.start_date,
      end_date: anime.end_date,
      studio: anime.studio,
      currentList: "completed", // force it to completed
      inList: true,
    );

    targetList.removeAt(index);
    targetList.insert(0, updatedAnime);
    notifyListeners();

    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text("${anime.title} score changed to $selectedScore ★"),
        ),
      );
    }

    return selectedScore;
  }

  // Add this to your Animelistprovider class

  /// Fetches complete details for a single anime, similar to how getList fetches list items
  /// This includes all fields like studio, rank, dates, etc.
  Future<Anime?> fetchSingleAnimeDetails(int animeId) async {
    final String? accessToken = await storage.read(key: 'access_token');
    if (accessToken == null) {
      debugPrint('No access token found');
      return null;
    }

    try {
      final Uri uri = Uri.https(
        'api.myanimelist.net',
        '/v2/anime/$animeId',
        {
          'fields':
              'id,title,main_picture,num_episodes,alternative_titles,mean,rank,media_type,status,start_date,end_date,studios,list_status',
          'nsfw': 'true',
        },
      );

      debugPrint('Fetching anime details for ID: $animeId');

      final response = await http.get(
        uri,
        headers: {'Authorization': 'Bearer $accessToken'},
      );

      if (response.statusCode != 200) {
        debugPrint(
          'Failed to fetch anime details: ${response.statusCode} - ${response.body}',
        );
        return null;
      }

      final data = json.decode(response.body);
      final node = data as Map<String, dynamic>;

      // Get list status if the anime is in user's list
      final listStatus = node['list_status'] as Map<String, dynamic>?;
      final userScore = listStatus?['score'] as int?;
      final numEpisodesWatched = listStatus?['num_episodes_watched'] as int?;
      final status = listStatus?['status'] as String?;

      // Get global score
      final dynamic meanValue = node['mean'];
      final double? globalScore = meanValue != null
          ? (meanValue is int ? meanValue.toDouble() : meanValue as double)
          : null;

      // Get media type and dates
      final mediaType = node['media_type'];
      final startDate = node['start_date'] as String?;
      final endDate = node['end_date'] as String?;
      final airingStatus = node['status'] as String?;
      final rank = node['rank'] as int?;

      // Get title (prefer English title if available)
      String displayTitle = node['title'] as String? ?? 'Unknown Title';
      final altTitles = node['alternative_titles'] as Map<String, dynamic>?;
      if (altTitles != null) {
        final enTitle = altTitles['en'] as String?;
        if (enTitle != null && enTitle.isNotEmpty) {
          displayTitle = enTitle;
        }
      }

      // Get main studio (first one in the list)
      final studios = node['studios'] as List<dynamic>?;
      final mainStudio = studios != null && studios.isNotEmpty
          ? studios[0]['name'] as String
          : null;

      final anime = Anime(
        id: node['id'] as int,
        title: displayTitle,
        mainPicture: node['main_picture'] as Map<String, dynamic>? ?? {},
        numEpisodesWatched: numEpisodesWatched ?? 0,
        numTotalEpisodes: node['num_episodes'] as int?,
        score: userScore,
        globalScore: globalScore,
        rank: rank,
        mediaType: mediaType,
        airingStatus: airingStatus,
        start_date: startDate,
        end_date: endDate,
        currentList: status,
        studio: mainStudio,
        inList: status != null,
      );

      debugPrint(
        'Successfully fetched complete anime: ${anime.title} (ID: ${anime.id})',
      );
      debugPrint('  - Studio: ${anime.studio ?? "Unknown"}');
      debugPrint(
        '  - Episodes: ${anime.numEpisodesWatched}/${anime.numTotalEpisodes ?? "?"}',
      );
      debugPrint('  - Status: ${anime.currentList ?? "Not in list"}');

      return anime;
    } catch (e) {
      debugPrint('Error fetching single anime: $e');
      return null;
    }
  }

  Future<List<String>> fetchGenres(int animeId) async {
    final accessToken = await storage.read(key: 'access_token');
    if (accessToken == null) return [];

    final url = Uri.parse(
      'https://api.myanimelist.net/v2/anime/$animeId?fields=genres',
    );

    try {
      final response = await http.get(
        url,
        headers: {'Authorization': 'Bearer $accessToken'},
      );

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        final genresList = data['genres'] as List?;

        if (genresList != null) {
          return genresList.map((genre) => genre['name'] as String).toList();
        }
        return [];
      } else {
        debugPrint('Failed to fetch genres: ${response.statusCode}');
        return [];
      }
    } catch (e) {
      debugPrint('Error fetching genres: $e');
      return [];
    }
  }

  Future<String?> fetchEpisodeLengthJikan(int animeId) async {
    final accessToken = await storage.read(key: 'access_token');
    if (accessToken == null) {
      debugPrint('No access token for episode length fetch');
      return null;
    }

    final url = Uri.parse(
      'https://api.myanimelist.net/v2/anime/$animeId?fields=average_episode_duration',
    );

    try {
      final response = await http.get(
        url,
        headers: {'Authorization': 'Bearer $accessToken'},
      );

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        final durationInSeconds = data['average_episode_duration'] as int?;

        if (durationInSeconds == null || durationInSeconds == 0) {
          debugPrint('No duration available for anime $animeId');
          return null;
        }

        // Convert seconds to minutes
        final totalMinutes = durationInSeconds ~/ 60;

        // Format the duration
        String formattedDuration;
        if (totalMinutes >= 60) {
          final hours = totalMinutes ~/ 60;
          final minutes = totalMinutes % 60;
          if (minutes > 0) {
            formattedDuration = '$hours hr $minutes min';
          } else {
            formattedDuration = '$hours hr';
          }
        } else {
          formattedDuration = '$totalMinutes min';
        }

        debugPrint(
          'MAL duration for anime $animeId: $formattedDuration per ep',
        );
        return formattedDuration;
      } else {
        debugPrint('MAL API failed: ${response.statusCode}');
        return null;
      }
    } catch (e) {
      debugPrint('Error fetching episode length: $e');
      return null;
    }
  }
}
