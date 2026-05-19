// ignore_for_file: constant_identifier_names

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:mini_mal/models/anime.dart';
import 'package:path_provider/path_provider.dart';
import 'package:mini_mal/providers/settings_provider.dart';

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

  String? _username;
  String? get username => _username;
  bool _isRefreshing = false;
  bool _isTokenInvalid = false;
  bool _showNSFW = false;

  bool get showNSFW => _showNSFW;

  void setUsername(String username) {
    _username = username;
    notifyListeners();
  }

  void clearUsername() {
    _username = null;
    notifyListeners();
  }

  Future<void> getList(AnimeListStatus category) async {
    final String status = category.name;
    final String? accessToken = await getValidAccessToken();
    if (accessToken == null) {
      debugPrint('No access token found for $status');
      return;
    }

    List<Anime> fetchedItems = [];
    String? nextUrl;
    int page = 1;

    do {
      final Uri uri = nextUrl != null
          ? Uri.parse(nextUrl)
          : Uri.https('api.myanimelist.net', '/v2/users/@me/animelist', {
              'status': status,
              'limit': '1000',
              'nsfw': _showNSFW ? 'true' : 'false',
              'fields':
                  'list_status,score,num_episodes_watched,num_episodes,updated_at,title,alternative_titles,main_picture,mean,rank,media_type,status,start_date,end_date,studios,genres,num_list_users', // Added num_list_users
              'sort': 'list_updated_at',
            });

      try {
        final response = await http.get(
          uri,
          headers: {'Authorization': 'Bearer $accessToken'},
        );

        if (response.statusCode != 200) {
          debugPrint(
            'Error fetching $status page $page: ${response.statusCode}',
          );
          break;
        }

        final Map<String, dynamic> data = json.decode(response.body);
        final List<dynamic> animePage = data['data'] ?? [];

        if (animePage.isEmpty) {
          break;
        }

        for (var entry in animePage) {
          final node = entry['node'] as Map<String, dynamic>;
          final listStatus = entry['list_status'] as Map<String, dynamic>?;

          final userScore = listStatus?['score'] as int?;
          final episodesWatched = listStatus?['num_episodes_watched'] as int?;
          final members = node['num_list_users'] as int?; // Get members count

          DateTime? updatedAt;
          if (listStatus?['updated_at'] != null) {
            try {
              updatedAt = DateTime.parse(listStatus!['updated_at']);
            } catch (e) {
              // Ignore parsing errors
            }
          }

          final dynamic meanValue = node['mean'];
          final double? globalScore = meanValue != null
              ? (meanValue is int ? meanValue.toDouble() : meanValue as double)
              : null;

          final mediaType = node['media_type'];
          final startDate = node['start_date'] as String?;
          final endDate = node['end_date'] as String?;
          final genresList = node['genres'] as List? ?? [];
          final rank = node['rank'] as int?;

          final romajiTitle = node['title'] as String?;
          final alt = node['alternative_titles'] as Map<String, dynamic>?;
          final englishTitle = alt != null ? alt['en'] as String? : null;

          // Build title with proper fallbacks
          String displayTitle;
          if (englishTitle != null && englishTitle.isNotEmpty) {
            displayTitle = englishTitle;
          } else if (romajiTitle != null && romajiTitle.isNotEmpty) {
            displayTitle = romajiTitle;
          } else {
            // Try to get any available title from alternative_titles
            final jaTitle = alt != null ? alt['ja'] as String? : null;
            displayTitle = jaTitle ?? 'Unknown Title';
          }

          final studiosList = node['studios'] as List<dynamic>?;
          final List<String> studioNames = studiosList != null
              ? studiosList.map((studio) => studio['name'] as String).toList()
              : [];
          final mainStudio = studioNames.isNotEmpty ? studioNames.first : null;

          fetchedItems.add(
            Anime(
              id: node['id'] as int,
              englishTitle: displayTitle,
              romajiTitle: romajiTitle,
              mainPicture: node['main_picture'] as Map<String, dynamic>? ?? {},
              numEpisodesWatched: episodesWatched ?? 0,
              numTotalEpisodes: node['num_episodes'] as int?,
              score: userScore,
              globalScore: globalScore,
              rank: rank,
              mediaType: mediaType,
              airingStatus: node['status'],
              start_date: startDate,
              end_date: endDate,
              currentList: status,
              studios: studioNames,
              studio: mainStudio,
              genres: genresList,
              inList: true,
              updatedAt: updatedAt,
              members: members!, // Add members to Anime object
            ),
          );
        }

        final Map<dynamic, dynamic>? paging = data['paging'] as Map?;
        nextUrl = paging?['next'] as String?;
        page++;
      } catch (e) {
        debugPrint('Exception while fetching $status page $page: $e');
        break;
      }
    } while (nextUrl != null && nextUrl.isNotEmpty);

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

  Future<void> updateNSFWPreference(bool value) async {
    _showNSFW = value;
    await storage.write(key: 'show_nsfw', value: value.toString());
    debugPrint('🔞 Animelistprovider: NSFW preference updated to: $value');

    // Notify listeners so UI updates
    notifyListeners();

    // Optionally refresh lists to apply filter
    await getList(AnimeListStatus.watching);
    await getList(AnimeListStatus.plan_to_watch);
    await getList(AnimeListStatus.completed);
    await getList(AnimeListStatus.on_hold);
    await getList(AnimeListStatus.dropped);
  }

  Future<String?> fetchSynopsis(int animeId) async {
    final accessToken = await getValidAccessToken();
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
    final accessToken = await getValidAccessToken();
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
      debugPrint(
        'Could not delete ${anime.englishTitle} from MAL – keeping locally',
      );
      return;
    }

    switch (status) {
      case AnimeListStatus.watching:
        watching.removeWhere((a) => a.id == anime.id);
        break;
      case AnimeListStatus.plan_to_watch:
        planToWatch.removeWhere((a) => a.id == anime.id);
        break;
      case AnimeListStatus.completed:
        completed.removeWhere((a) => a.id == anime.id);
        break;
      case AnimeListStatus.on_hold:
        onHold.removeWhere((a) => a.id == anime.id);
        break;
      case AnimeListStatus.dropped:
        dropped.removeWhere((a) => a.id == anime.id);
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
    final accessToken = await getValidAccessToken();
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

      if (wouldBeCompleted) {
        await WidgetsBinding.instance.endOfFrame;

        final confirmed = await showDialog<bool>(
          context: context,
          barrierDismissible: true,
          builder: (ctx) => AlertDialog(
            title: const Text("Mark as Completed?"),
            content: Text(
              "You've watched all ${anime.numTotalEpisodes} episodes of ${anime.englishTitle}.\n"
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
            // Get the button position for the score dropdown
            final RenderBox button = context.findRenderObject() as RenderBox;
            final Offset offset = button.localToGlobal(Offset.zero);
            final Size size = button.size;

            final selectedScoreValue = await showMenu<int>(
              context: context,
              position: RelativeRect.fromLTRB(
                offset.dx,
                offset.dy + 210,
                offset.dx + size.width,
                offset.dy + size.height + 200,
              ),
              items: [
                const PopupMenuItem(
                  value: 0,
                  child: Text(
                    'No Score',
                    style: TextStyle(color: Colors.white),
                  ),
                ),
                ...List.generate(10, (i) {
                  final scoreValue = 10 - i;
                  final Map<int, String> scoreLabels = {
                    10: 'Masterpiece',
                    9: 'Fantastic',
                    8: 'Very Good',
                    7: 'Good',
                    6: 'Okay',
                    5: 'Meh',
                    4: 'Bad',
                    3: 'Very Bad',
                    2: 'Terrible',
                    1: 'Dreadful',
                  };
                  return PopupMenuItem(
                    value: scoreValue,
                    child: Row(
                      children: [
                        Text(
                          '$scoreValue / ${scoreLabels[scoreValue]}',
                          style: const TextStyle(color: Colors.white),
                        ),
                        const Spacer(),
                      ],
                    ),
                  );
                }),
              ],
              elevation: 8,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              color: const Color(0xFF1E1E1E),
            );

            if (selectedScoreValue != null) {
              selectedScore = selectedScoreValue;
              // Use updateAnimeScore instead of scoreAnime
              await updateAnimeScore(
                animeId,
                selectedScoreValue,
                currentStatus,
                anime,
                context,
              );
            }
          }
        }
      } else if (wouldMoveToWatching) {
        await WidgetsBinding.instance.endOfFrame;

        final confirmed = await showDialog<bool>(
          context: context,
          barrierDismissible: true,
          builder: (ctx) => AlertDialog(
            title: const Text("Move to Watching?"),
            content: Text(
              'Do you want to move "${anime.englishTitle}" to Watching?',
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

      final displayedWatched = (totalEp > 0 && newWatched > totalEp)
          ? totalEp
          : newWatched;

      final updatedAnime = Anime(
        id: anime.id,
        englishTitle: anime.englishTitle,
        romajiTitle: anime.romajiTitle,
        mainPicture: anime.mainPicture,
        numEpisodesWatched: displayedWatched,
        numTotalEpisodes: anime.numTotalEpisodes,
        score: selectedScore ?? anime.score,
        currentList: newStatus ?? anime.currentList,
        globalScore: anime.globalScore,
        studios: anime.studios,
        studio: anime.studio,
        rank: anime.rank,
        mediaType: anime.mediaType,
        airingStatus: anime.airingStatus,
        start_date: anime.start_date,
        end_date: anime.end_date,
        inList: true,
        genres: anime.genres,
        updatedAt: DateTime.now(),
        members: anime.members,
      );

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
    int newEpisode,
    BuildContext? context, // Add BuildContext parameter
  ) async {
    final accessToken = await getValidAccessToken();
    if (accessToken == null) return false;

    final url = Uri.parse(
      'https://api.myanimelist.net/v2/anime/$animeId/my_list_status',
    );

    final statusString = newStatus.name;

    try {
      final response = await http.patch(
        url,
        headers: {
          'Authorization': 'Bearer $accessToken',
          'Content-Type': 'application/x-www-form-urlencoded',
        },
        body: 'status=$statusString&num_watched_episodes=$newEpisode',
      );

      if (response.statusCode != 200) {
        debugPrint(
          'Add/update failed: ${response.statusCode} - ${response.body}',
        );
        return false;
      }

      final rawStatus = newStatus.name;

      final updatedAnime = Anime(
        id: anime.id,
        englishTitle: anime.englishTitle,
        romajiTitle: anime.romajiTitle,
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
        studios: anime.studios,
        studio: anime.studio,
        inList: true,
        genres: anime.genres,
        updatedAt: DateTime.now(),
        members: anime.members,
      );

      for (final list in [watching, planToWatch, completed, onHold, dropped]) {
        list.removeWhere((a) => a.id == animeId);
      }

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
      debugPrint('Added/updated ${anime.englishTitle} to $statusString');

      // If added to Completed list and context is provided, ask if user wants to score
      if (newStatus == AnimeListStatus.completed &&
          context != null &&
          context.mounted) {
        final shouldScore = await showDialog<bool>(
          context: context,
          barrierDismissible: true,
          builder: (dialogContext) => AlertDialog(
            title: const Text('Rate this Anime?'),
            content: Text(
              'Would you like to rate ${anime.englishTitle}?',
              style: TextStyle(
                color: Color.fromARGB(255, 0, 0, 0),
                fontSize: MediaQuery.sizeOf(context).width / 22,
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text(
                  'No',
                  style: TextStyle(color: Color.fromARGB(179, 248, 1, 1)),
                ),
              ),
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                child: const Text(
                  'Yes',
                  style: TextStyle(color: Colors.blueAccent),
                ),
              ),
            ],
            backgroundColor: const Color.fromARGB(255, 255, 255, 255),
          ),
        );

        if (shouldScore == true && context.mounted) {
          // Get the updated anime from provider
          final updatedAnimeFromProvider =
              getAnimeById(animeId) ?? updatedAnime;
          final status = _parseAnimeCategory(
            updatedAnimeFromProvider.currentList!,
          );

          // Show the score dropdown menu using showMenu
          if (status != null) {
            // Get the button position (we'll use the list button as anchor)
            final RenderBox button = context.findRenderObject() as RenderBox;
            final Offset offset = button.localToGlobal(Offset.zero);
            final Size size = button.size;

            final selectedScore = await showMenu<int>(
              context: context,
              position: RelativeRect.fromLTRB(
                offset.dx,
                offset.dy + 210,
                offset.dx + size.width,
                offset.dy + size.height + 200,
              ),
              items: [
                const PopupMenuItem(
                  value: 0,
                  child: Text(
                    'No Score',
                    style: TextStyle(color: Colors.white),
                  ),
                ),
                ...List.generate(10, (i) {
                  final scoreValue = 10 - i;
                  final Map<int, String> scoreLabels = {
                    10: 'Masterpiece',
                    9: 'Fantastic',
                    8: 'Very Good',
                    7: 'Good',
                    6: 'Okay',
                    5: 'Meh',
                    4: 'Bad',
                    3: 'Very Bad',
                    2: 'Terrible',
                    1: 'Dreadful',
                  };
                  return PopupMenuItem(
                    value: scoreValue,
                    child: Row(
                      children: [
                        Text(
                          '$scoreValue / ${scoreLabels[scoreValue]}',
                          style: const TextStyle(color: Colors.white),
                        ),
                        const Spacer(),
                      ],
                    ),
                  );
                }),
              ],
              elevation: 8,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              color: const Color(0xFF1E1E1E),
            );

            if (selectedScore != null && context.mounted) {
              final success = await updateAnimeScore(
                animeId,
                selectedScore,
                status,
                updatedAnimeFromProvider,
                context,
              );
              if (success && context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      selectedScore == 0
                          ? "Score removed"
                          : "${anime.englishTitle} scored $selectedScore ",
                    ),
                    duration: const Duration(seconds: 1),
                    backgroundColor: selectedScore == 0
                        ? Colors.orange
                        : Colors.green,
                  ),
                );
              }
            }
          }
        }
      }

      return true;
    } catch (e) {
      debugPrint('Exception adding to list: $e');
      return false;
    }
  }

  // Helper method to parse anime category (add this if not already in your provider)
  AnimeListStatus? _parseAnimeCategory(String category) {
    final lower = category.toLowerCase().trim();
    switch (lower) {
      case 'watching':
        return AnimeListStatus.watching;
      case 'plan to watch':
      case 'plantowatch':
      case 'plan_to_watch':
        return AnimeListStatus.plan_to_watch;
      case 'completed':
      case 'complete':
        return AnimeListStatus.completed;
      case 'on hold':
      case 'onhold':
        return AnimeListStatus.on_hold;
      case 'dropped':
        return AnimeListStatus.dropped;
      default:
        return null;
    }
  }

  Future<void> debugExpireRefreshToken() async {
    await storage.write(
      key: 'refresh_token',
      value: 'expired_refresh_token_mock',
    );
    await storage.write(key: 'token_timestamp', value: '0');
    _isTokenInvalid = false;
    debugPrint('🔧 Refresh token manually corrupted for testing');
  }

  Future<Map<String, dynamic>> testTokenStatus() async {
    final accessToken = await storage.read(key: 'access_token');
    final refreshToken = await storage.read(key: 'refresh_token');
    final timestamp = await storage.read(key: 'token_timestamp');
    final expiresIn = await storage.read(key: 'expires_in');

    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final tokenAge = timestamp != null ? now - int.parse(timestamp) : null;
    final expiresAt = timestamp != null && expiresIn != null
        ? int.parse(timestamp) + int.parse(expiresIn)
        : null;

    return {
      'has_access_token': accessToken != null,
      'has_refresh_token': refreshToken != null,
      'token_age_seconds': tokenAge,
      'expires_in_seconds': expiresIn != null ? int.parse(expiresIn) : null,
      'expires_at': expiresAt != null
          ? DateTime.fromMillisecondsSinceEpoch(expiresAt * 1000)
          : null,
      'is_valid': await isTokenValid(),
    };
  }

  Future<bool> isLoggedIn() async {
    if (_isTokenInvalid) return false;

    final token = await getValidAccessToken();
    final isValid = token != null && token.isNotEmpty;
    debugPrint('🔐 isLoggedIn: $isValid');
    return isValid;
  }

  void resetTokenInvalidFlag() {
    _isTokenInvalid = false;
  }

  Future<void> logout() async {
    debugPrint('🚪 Logging out - clearing all tokens and lists');
    _isTokenInvalid = false;
    _isRefreshing = false;
    clearUsername();
    const storage = FlutterSecureStorage();
    await storage.delete(key: 'username');
    await storage.delete(key: 'access_token');
    await storage.delete(key: 'refresh_token');
    await storage.delete(key: 'expires_in');
    await storage.delete(key: 'token_timestamp');

    watching.clear();
    planToWatch.clear();
    completed.clear();
    onHold.clear();
    dropped.clear();

    notifyListeners();
  }

  Future<bool> isTokenAboutToExpire() async {
    final timestampStr = await storage.read(key: 'token_timestamp');
    final expiresInStr = await storage.read(key: 'expires_in');

    if (timestampStr == null || expiresInStr == null) return false;

    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final tokenTimestamp = int.parse(timestampStr);
    final expiresIn = int.parse(expiresInStr);
    final tokenAge = now - tokenTimestamp;
    final timeUntilExpiry = expiresIn - tokenAge;

    const sevenDaysInSeconds = 7 * 24 * 60 * 60;
    debugPrint('⏰ Time until token expiry: ${timeUntilExpiry / 86400} days');
    return timeUntilExpiry < sevenDaysInSeconds;
  }

  Future<bool> proactiveRefreshToken() async {
    if (await isTokenAboutToExpire()) {
      debugPrint('🔄 Token about to expire - proactively refreshing...');
      return await refreshAccessToken();
    }
    return true;
  }

  Future<void> ensureValidToken() async {
    if (await isTokenAboutToExpire()) {
      await refreshAccessToken();
    }
  }

  Future<bool> refreshAccessToken() async {
    if (_isRefreshing) {
      debugPrint('⏳ Refresh already in progress, waiting...');
      await Future.delayed(const Duration(milliseconds: 500));
      return !_isTokenInvalid && await isTokenValid();
    }

    _isRefreshing = true;

    try {
      final refreshToken = await storage.read(key: 'refresh_token');
      debugPrint('🔄 Starting token refresh...');

      if (refreshToken == null) {
        _isRefreshing = false;
        _isTokenInvalid = true;
        return false;
      }

      final response = await http.post(
        Uri.parse('https://myanimelist.net/v1/oauth2/token'),
        headers: {'Content-Type': 'application/x-www-form-urlencoded'},
        body: {
          'client_id': 'd0bc225b046cdf15a2fb29f7d36c513c',
          'grant_type': 'refresh_token',
          'refresh_token': refreshToken,
        },
      );

      debugPrint('📊 Refresh response status: ${response.statusCode}');

      if (response.statusCode == 200) {
        final Map<String, dynamic> data = json.decode(response.body);

        final newAccessToken = data['access_token'];
        final newRefreshToken = data['refresh_token'];
        final expiresIn = data['expires_in'];
        final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;

        await storage.write(key: 'access_token', value: newAccessToken);
        await storage.write(key: 'refresh_token', value: newRefreshToken);
        await storage.write(key: 'expires_in', value: expiresIn.toString());
        await storage.write(key: 'token_timestamp', value: now.toString());

        debugPrint('✅ Token refreshed successfully');
        _isRefreshing = false;
        _isTokenInvalid = false;
        return true;
      } else if (response.statusCode == 400 || response.statusCode == 401) {
        debugPrint('❌ Token refresh failed - invalid grant');
        _isTokenInvalid = true;
        _isRefreshing = false;
        await logout();
        return false;
      } else {
        debugPrint('❌ Token refresh failed: ${response.statusCode}');
        _isRefreshing = false;
        return false;
      }
    } catch (e) {
      debugPrint('❌ Error refreshing token: $e');
      _isRefreshing = false;
      return false;
    }
  }

  void resetRefreshFlag() {
    _isRefreshing = false;
  }

  Future<void> debugSimulateInvalidGrant() async {
    await storage.write(
      key: 'refresh_token',
      value: 'expired_refresh_token_mock',
    );
    await storage.write(key: 'token_timestamp', value: '0');
    debugPrint('🔧 Simulated invalid grant');
  }

  Future<bool> isTokenValid() async {
    if (_isTokenInvalid) return false;

    final timestampStr = await storage.read(key: 'token_timestamp');
    final expiresInStr = await storage.read(key: 'expires_in');
    final accessToken = await storage.read(key: 'access_token');
    final refreshToken = await storage.read(key: 'refresh_token');

    if (accessToken == null || refreshToken == null) return false;
    if (timestampStr == null || expiresInStr == null) return false;

    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final tokenTimestamp = int.parse(timestampStr);
    final expiresIn = int.parse(expiresInStr);

    return (now - tokenTimestamp) < (expiresIn - 300);
  }

  Future<String?> getValidAccessToken() async {
    if (await isTokenAboutToExpire()) {
      debugPrint('🔄 Token about to expire - refreshing proactively');
      final refreshed = await refreshAccessToken();
      if (refreshed) {
        return await storage.read(key: 'access_token');
      }
    }

    if (await isTokenValid()) {
      return await storage.read(key: 'access_token');
    }

    debugPrint('🔄 Token expired, attempting refresh...');
    final refreshed = await refreshAccessToken();
    if (refreshed) {
      return await storage.read(key: 'access_token');
    }

    debugPrint('❌ Unable to get valid access token');
    await logout();
    return null;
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
                onPressed: () => Navigator.of(context).pop(false),
                child: const Text('Cancel'),
              ),
              TextButton(
                onPressed: () => Navigator.of(context).pop(true),
                child: const Text(
                  'Log Out',
                  style: TextStyle(color: Colors.red),
                ),
              ),
            ],
          ),
        ) ??
        false;
  }

  // Add this new method to your Animelistprovider class
  // Add this helper method to get the button position and show the score menu
  Future<int?> _showScoreMenuWithButtonPosition(
    BuildContext context,
    int currentScore,
  ) async {
    // Get the button position (you need to pass the button's RenderBox)
    // This method expects to be called with a button context
    final RenderBox button = context.findRenderObject() as RenderBox;
    final Offset offset = button.localToGlobal(Offset.zero);
    final Size size = button.size;

    int tempScore = currentScore;

    return showMenu<int>(
      context: context,
      position: RelativeRect.fromLTRB(
        offset.dx,
        offset.dy + 230,
        offset.dx + size.width,
        offset.dy + size.height + 200,
      ),
      items: [
        const PopupMenuItem(
          value: 0,
          child: Text(
            'No Score',
            style: TextStyle(color: Colors.white),
          ),
        ),
        ...List.generate(10, (i) {
          final scoreValue = 10 - i;
          final Map<int, String> scoreLabels = {
            10: 'Masterpiece',
            9: 'Fantastic',
            8: 'Very Good',
            7: 'Good',
            6: 'Okay',
            5: 'Meh',
            4: 'Bad',
            3: 'Very Bad',
            2: 'Terrible',
            1: 'Dreadful',
          };
          return PopupMenuItem(
            value: scoreValue,
            child: Row(
              children: [
                Text(
                  '$scoreValue / ${scoreLabels[scoreValue]}',
                  style: const TextStyle(color: Colors.white),
                ),
                const Spacer(),
              ],
            ),
          );
        }),
      ],
      elevation: 8,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
      ),
      color: const Color(0xFF1E1E1E),
    );
  }

  // Updated updateAnimeScore method
  Future<bool> updateAnimeScore(
    int animeId,
    int newScore,
    AnimeListStatus currentStatus,
    Anime anime,
    BuildContext context, {
    RenderBox?
    buttonRenderBox, // Optional: pass the button's RenderBox for positioning
  }) async {
    List<Anime> targetList = _getListByStatus(currentStatus);
    final index = targetList.indexWhere((a) => a.id == animeId);

    if (index == -1) {
      debugPrint("Anime $animeId not found in $currentStatus");
      return false;
    }

    int finalScore = newScore;

    // If newScore is -1, show the score picker
    if (newScore == -1) {
      int? selectedScore;

      // Try to get button position from parameter, or find a suitable RenderBox
      if (buttonRenderBox != null) {
        final offset = buttonRenderBox.localToGlobal(Offset.zero);
        final size = buttonRenderBox.size;

        selectedScore = await showMenu<int>(
          context: context,
          position: RelativeRect.fromLTRB(
            offset.dx,
            offset.dy + 230,
            offset.dx + size.width,
            offset.dy + size.height + 200,
          ),
          items: [
            const PopupMenuItem(
              value: 0,
              child: Text(
                'No Score',
                style: TextStyle(color: Colors.white),
              ),
            ),
            ...List.generate(10, (i) {
              final scoreValue = 10 - i;
              final Map<int, String> scoreLabels = {
                10: 'Masterpiece',
                9: 'Fantastic',
                8: 'Very Good',
                7: 'Good',
                6: 'Okay',
                5: 'Meh',
                4: 'Bad',
                3: 'Very Bad',
                2: 'Terrible',
                1: 'Dreadful',
              };
              return PopupMenuItem(
                value: scoreValue,
                child: Row(
                  children: [
                    Text(
                      '$scoreValue / ${scoreLabels[scoreValue]}',
                      style: const TextStyle(color: Colors.white),
                    ),
                    const Spacer(),
                  ],
                ),
              );
            }),
          ],
          elevation: 8,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          color: const Color(0xFF1E1E1E),
        );
      } else {
        // Fallback: show a dialog-based picker if no button context is available
        selectedScore = await showDialog<int>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: const Text('Rate this Anime'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('Select your score (1-10)'),
                const SizedBox(height: 16),
                ...List.generate(10, (i) {
                  final scoreValue = 10 - i;
                  return ListTile(
                    title: Text('$scoreValue / 10'),
                    onTap: () => Navigator.pop(dialogContext, scoreValue),
                  );
                }),
                ListTile(
                  title: const Text('No Score'),
                  onTap: () => Navigator.pop(dialogContext, 0),
                ),
              ],
            ),
          ),
        );
      }

      if (selectedScore == null) return false;
      finalScore = selectedScore;
    }

    // Update the score on MAL
    final accessToken = await getValidAccessToken();
    if (accessToken != null) {
      final url = Uri.parse(
        'https://api.myanimelist.net/v2/anime/$animeId/my_list_status',
      );

      final body =
          'status=${currentStatus.name}&num_watched_episodes=${anime.numEpisodesWatched ?? 0}&score=$finalScore';

      try {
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
            "Score update failed: ${response.statusCode} ${response.body}",
          );
          return false;
        }
      } catch (e) {
        debugPrint("Exception updating score: $e");
        return false;
      }
    }

    // Update local state
    final updatedAnime = Anime(
      id: anime.id,
      englishTitle: anime.englishTitle,
      romajiTitle: anime.romajiTitle,
      mainPicture: anime.mainPicture,
      numEpisodesWatched: anime.numEpisodesWatched,
      numTotalEpisodes: anime.numTotalEpisodes,
      score: finalScore == 0 ? null : finalScore,
      globalScore: anime.globalScore,
      rank: anime.rank,
      mediaType: anime.mediaType,
      airingStatus: anime.airingStatus,
      start_date: anime.start_date,
      end_date: anime.end_date,
      studios: anime.studios,
      studio: anime.studio,
      currentList: anime.currentList,
      inList: true,
      updatedAt: DateTime.now(),
      members: anime.members,
    );

    // Replace in the list
    targetList.removeAt(index);
    targetList.insert(0, updatedAnime);

    notifyListeners();

    return true;
  }

  Future<int?> scoreAnime(
    BuildContext context,
    AnimeListStatus currentStatus,
    Anime anime, {
    bool forceShowPicker = false,
  }) async {
    final bool shouldShowPicker =
        forceShowPicker || anime.currentList == "completed";

    if (!shouldShowPicker) {
      debugPrint("Score picker skipped - not completed and not forced");
      return anime.score;
    }

    List<Anime> targetList = _getListByStatus(currentStatus);
    final index = targetList.indexWhere((a) => a.id == anime.id);

    if (index == -1) {
      debugPrint("Anime ${anime.id} not found in $currentStatus");
      return anime.score;
    }

    int tempScore = anime.score ?? 0;

    // Show Bottom Sheet with transparent background
    final selectedScore = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent, // Make the background transparent
      isDismissible: true,
      enableDrag: true,
      builder: (BuildContext bottomSheetContext) {
        return StatefulBuilder(
          builder: (context, setBottomSheetState) {
            return Container(
              decoration: const BoxDecoration(
                color: Color(0xFF1E1E1E), // Keep the content dark
                borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
              ),
              child: Padding(
                padding: EdgeInsets.only(
                  left: 20,
                  right: 20,
                  top: 24,
                  bottom: MediaQuery.of(context).viewInsets.bottom + 24,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: Colors.grey[600],
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),

                    const Text(
                      'Rate This Anime',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Select your score (1-10)',
                      style: TextStyle(color: Colors.white70, fontSize: 16),
                    ),
                    const SizedBox(height: 24),

                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        border: Border.all(color: Colors.grey[700]!),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: DropdownButton<int>(
                        value: tempScore == 0 ? null : tempScore,
                        dropdownColor: const Color(0xFF1E1E1E),
                        underline: const SizedBox(),
                        isExpanded: true,
                        icon: const Icon(
                          Icons.arrow_drop_down,
                          color: Colors.white,
                        ),
                        hint: const Text(
                          'Select score',
                          style: TextStyle(color: Colors.white54),
                        ),
                        items: [
                          const DropdownMenuItem<int>(
                            value: null,
                            child: Text(
                              'None',
                              style: TextStyle(color: Colors.white),
                            ),
                          ),
                          ...List.generate(10, (i) {
                            final scoreValue = i + 1;
                            return DropdownMenuItem<int>(
                              value: scoreValue,
                              child: Row(
                                children: [
                                  Text(
                                    scoreValue.toString(),
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 18,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Row(
                                    children: List.generate(
                                      scoreValue,
                                      (_) => const Icon(
                                        Icons.star,
                                        size: 20,
                                        color: Colors.amber,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }),
                        ],
                        onChanged: (value) {
                          setBottomSheetState(() {
                            tempScore = value ?? 0;
                          });
                        },
                      ),
                    ),

                    const SizedBox(height: 32),

                    Row(
                      children: [
                        Expanded(
                          child: TextButton(
                            onPressed: () => Navigator.pop(bottomSheetContext),
                            style: TextButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 16),
                            ),
                            child: const Text(
                              'Cancel',
                              style: TextStyle(
                                fontSize: 16,
                                color: Colors.white70,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: ElevatedButton(
                            onPressed: () =>
                                Navigator.pop(bottomSheetContext, tempScore),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.blueAccent,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 16),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            child: const Text(
                              'Save',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );

    if (selectedScore == null) return null;

    if (selectedScore == 0) {
      // User selected "None" - remove the score
      final accessToken = await getValidAccessToken();
      if (accessToken != null) {
        final url = Uri.parse(
          'https://api.myanimelist.net/v2/anime/${anime.id}/my_list_status',
        );

        final body =
            'status=completed'
            '&num_watched_episodes=${anime.numEpisodesWatched ?? 0}'
            '&score=0';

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
            debugPrint("✅ Score successfully removed on MAL");
          } else {
            debugPrint(
              "Score removal failed: ${response.statusCode} ${response.body}",
            );
          }
        } catch (e) {
          debugPrint("Exception removing score: $e");
        }
      }

      final updatedAnime = Anime(
        id: anime.id,
        englishTitle: anime.englishTitle,
        mainPicture: anime.mainPicture,
        numEpisodesWatched: anime.numTotalEpisodes,
        numTotalEpisodes: anime.numTotalEpisodes,
        score: null,
        globalScore: anime.globalScore,
        rank: anime.rank,
        mediaType: anime.mediaType,
        airingStatus: anime.airingStatus,
        start_date: anime.start_date,
        end_date: anime.end_date,
        studio: anime.studio,
        currentList: "completed",
        inList: true,
        updatedAt: DateTime.now(),
        members: anime.members,
      );

      // Remove from original list
      targetList.removeAt(index);

      // Add to completed list
      completed.insert(0, updatedAnime);

      notifyListeners();

      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Score removed and moved to Completed")),
        );
      }

      return 0;
    }

    if (selectedScore == anime.score) {
      debugPrint("Score unchanged");
      return anime.score;
    }

    // Update score logic
    final accessToken = await getValidAccessToken();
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

    final updatedAnime = Anime(
      id: anime.id,
      englishTitle: anime.englishTitle,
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
      currentList: "completed",
      inList: true,
      updatedAt: DateTime.now(),
      members: anime.members,
    );

    // Remove from original list
    targetList.removeAt(index);

    // Add to completed list
    completed.insert(0, updatedAnime);

    notifyListeners();

    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            "${anime.englishTitle} scored $selectedScore ★ and moved to Completed",
          ),
          duration: const Duration(seconds: 2),
        ),
      );
    }

    return selectedScore;
  }

  Future<Anime?> fetchSingleAnimeDetails(int animeId) async {
    final String? accessToken = await getValidAccessToken();
    if (accessToken == null) {
      debugPrint('❌ No access token found');
      return null;
    }

    try {
      final Uri uri = Uri.https(
        'api.myanimelist.net',
        '/v2/anime/$animeId',
        {
          'fields':
              'id,title,main_picture,num_episodes,alternative_titles,mean,rank,media_type,status,start_date,end_date,studios,list_status,related_anime{node{alternative_titles}},genres,num_list_users', // Added num_list_users
          'nsfw': _showNSFW ? 'true' : 'false',
        },
      );

      debugPrint('🌐 Fetching anime details for ID: $animeId');
      debugPrint('📡 API URL: $uri');

      final response = await http.get(
        uri,
        headers: {'Authorization': 'Bearer $accessToken'},
      );

      debugPrint('📊 Response status code: ${response.statusCode}');

      if (response.statusCode == 404) {
        debugPrint('❌ Anime $animeId not found on MAL (404)');
        return null;
      }

      if (response.statusCode != 200) {
        debugPrint(
          '❌ Failed to fetch anime details: ${response.statusCode} - ${response.body}',
        );
        return null;
      }

      final Map<String, dynamic> data = json.decode(response.body);

      // ============================================================
      // DEBUG: Print ALL data from the API response
      // ============================================================
      debugPrint('═══════════════════════════════════════════════════════════');
      debugPrint('📦 FULL API RESPONSE for anime ID: $animeId');
      debugPrint('═══════════════════════════════════════════════════════════');

      // Print basic info
      debugPrint('🔹 ID: ${data['id']}');
      debugPrint('🔹 Title: ${data['title']}');
      debugPrint('🔹 Type: ${data['media_type']}');
      debugPrint('🔹 Status: ${data['status']}');
      debugPrint('🔹 Episodes: ${data['num_episodes']}');
      debugPrint('🔹 Score: ${data['mean']}');
      debugPrint('🔹 Rank: ${data['rank']}');
      debugPrint('🔹 Members: ${data['num_list_users']}'); // Print members

      // Print alternative titles (important!)
      debugPrint('🔸 ALTERNATIVE TITLES:');
      if (data['alternative_titles'] != null) {
        final altTitles = data['alternative_titles'] as Map<String, dynamic>;
        debugPrint('  - en (English): ${altTitles['en']}');
        debugPrint('  - ja (Japanese/Romaji): ${altTitles['ja']}');
        debugPrint('  - synonyms: ${altTitles['synonyms']}');
      } else {
        debugPrint('  - No alternative titles available');
      }

      // Print main picture
      debugPrint('🔸 MAIN PICTURE:');
      if (data['main_picture'] != null) {
        final mainPic = data['main_picture'] as Map<String, dynamic>;
        debugPrint('  - medium: ${mainPic['medium']}');
        debugPrint('  - large: ${mainPic['large']}');
      }

      // Print start and end dates
      debugPrint('🔸 DATES:');
      debugPrint('  - Start: ${data['start_date']}');
      debugPrint('  - End: ${data['end_date']}');

      // Print studios
      debugPrint('🔸 STUDIOS:');
      if (data['studios'] != null && data['studios'] is List) {
        final studios = data['studios'] as List;
        for (var i = 0; i < studios.length; i++) {
          final studio = studios[i] as Map<String, dynamic>;
          debugPrint('  - ${i + 1}. ${studio['name']} (ID: ${studio['id']})');
        }
      } else {
        debugPrint('  - No studios available');
      }

      // Print genres
      debugPrint('🔸 GENRES:');
      if (data['genres'] != null && data['genres'] is List) {
        final genres = data['genres'] as List;
        for (var i = 0; i < genres.length; i++) {
          final genre = genres[i] as Map<String, dynamic>;
          debugPrint('  - ${i + 1}. ${genre['name']}');
        }
      } else {
        debugPrint('  - No genres available');
      }

      // Print list status (if in user's list)
      debugPrint('🔸 LIST STATUS:');
      if (data['list_status'] != null) {
        final listStatus = data['list_status'] as Map<String, dynamic>;
        debugPrint('  - Status: ${listStatus['status']}');
        debugPrint('  - Score: ${listStatus['score']}');
        debugPrint(
          '  - Episodes watched: ${listStatus['num_episodes_watched']}',
        );
        debugPrint('  - Updated at: ${listStatus['updated_at']}');
      } else {
        debugPrint('  - Not in user\'s list');
      }

      // Print related anime
      debugPrint('🔸 RELATED ANIME:');
      if (data['related_anime'] != null && data['related_anime'] is List) {
        final related = data['related_anime'] as List;
        for (var i = 0; i < related.length; i++) {
          final relation = related[i] as Map<String, dynamic>;
          final node = relation['node'] as Map<String, dynamic>;
          final altTitles = node['alternative_titles'] as Map<String, dynamic>?;
          debugPrint(
            '  - ${i + 1}. ${node['title']} (${relation['relation_type_formatted']})',
          );
          if (altTitles != null) {
            debugPrint('      English: ${altTitles['en']}');
            debugPrint('      Romaji: ${altTitles['ja']}');
          }
        }
      } else {
        debugPrint('  - No related anime');
      }

      debugPrint('═══════════════════════════════════════════════════════════');
      // ============================================================

      final List<RelatedAnime> relatedAnimeList = [];
      final relatedAnimeData = data['related_anime'];

      if (relatedAnimeData != null && relatedAnimeData is List) {
        for (final item in relatedAnimeData) {
          if (item is Map<String, dynamic>) {
            final nodeData = item['node'] as Map<String, dynamic>;
            final relationType =
                item['relation_type_formatted'] as String? ??
                item['relation_type'] as String? ??
                'Related';

            if (relationType == 'Adaptation' || relationType == 'Source') {
              continue;
            }

            final altTitles =
                nodeData['alternative_titles'] as Map<String, dynamic>?;
            final englishTitle = altTitles?['en'] as String?;

            relatedAnimeList.add(
              RelatedAnime(
                id: nodeData['id'] as int,
                romajiTitle: nodeData['title'] as String? ?? 'Unknown',
                englishTitle: englishTitle,
                relationType: relationType,
                imageUrl: null,
              ),
            );
          }
        }
      }

      final listStatus = data['list_status'] as Map<String, dynamic>?;
      final userScore = listStatus?['score'] as int?;
      final numEpisodesWatched = listStatus?['num_episodes_watched'] as int?;
      final status = listStatus?['status'] as String?;
      final members = data['num_list_users'] as int?; // Get members count

      DateTime? updatedAt;
      if (listStatus?['updated_at'] != null) {
        try {
          updatedAt = DateTime.parse(listStatus!['updated_at']);
        } catch (e) {
          debugPrint('Error parsing updated_at: $e');
        }
      }

      final dynamic meanValue = data['mean'];
      final double? globalScore = meanValue != null
          ? (meanValue is int ? meanValue.toDouble() : meanValue as double)
          : null;

      final mediaType = data['media_type'];
      final startDate = data['start_date'] as String?;
      final endDate = data['end_date'] as String?;
      final airingStatus = data['status'] as String?;
      final rank = data['rank'] as int?;

      // Get studios
      final studiosList = data['studios'] as List<dynamic>?;
      final List<String> studioNames = studiosList != null
          ? studiosList.map((studio) => studio['name'] as String).toList()
          : [];
      final mainStudio = studioNames.isNotEmpty ? studioNames.first : null;

      // Get genres
      final genresList = data['genres'] as List? ?? [];

      // ============================================================
      // FIXED: Title mapping with proper fallbacks
      // ============================================================
      // Get the original title from MAL (this is typically Romaji for Japanese anime)
      final originalRomajiTitle = data['title'] as String?;

      // Get alternative titles
      final alt = data['alternative_titles'] as Map<String, dynamic>?;
      final String? englishTitleFromAlt = alt != null
          ? alt['en'] as String?
          : null;
      final String? romajiTitleFromAlt = alt != null
          ? alt['ja'] as String?
          : null;

      // Determine the best title to use
      String mainTitle =
          (originalRomajiTitle != null && originalRomajiTitle.isNotEmpty)
          ? originalRomajiTitle
          : 'Unknown Title';

      String englishTitleToUse =
          (englishTitleFromAlt != null && englishTitleFromAlt.isNotEmpty)
          ? englishTitleFromAlt
          : mainTitle;

      // Special handling: If englishTitleToUse is empty or 'Unknown Title', try to use something else
      if (englishTitleToUse.isEmpty || englishTitleToUse == 'Unknown Title') {
        if (romajiTitleFromAlt != null && romajiTitleFromAlt.isNotEmpty) {
          englishTitleToUse = romajiTitleFromAlt;
        } else if (mainTitle.isNotEmpty && mainTitle != 'Unknown Title') {
          englishTitleToUse = mainTitle;
        }
      }

      // Ensure mainTitle is never empty
      if (mainTitle.isEmpty || mainTitle == 'Unknown Title') {
        if (englishTitleFromAlt != null && englishTitleFromAlt.isNotEmpty) {
          mainTitle = englishTitleFromAlt;
        } else if (romajiTitleFromAlt != null &&
            romajiTitleFromAlt.isNotEmpty) {
          mainTitle = romajiTitleFromAlt;
        } else if (originalRomajiTitle != null &&
            originalRomajiTitle.isNotEmpty) {
          mainTitle = originalRomajiTitle;
        } else {
          mainTitle = 'Unknown Title';
        }
      }

      final String finalEnglishTitle = englishTitleToUse.isEmpty
          ? mainTitle
          : englishTitleToUse;
      final String finalRomajiTitle = mainTitle.isEmpty
          ? finalEnglishTitle
          : mainTitle;

      // Log the titles for debugging
      debugPrint('📋 FINAL TITLE MAPPING for anime ID $animeId:');
      debugPrint('  - Main Title (Romaji/Original): $mainTitle');
      debugPrint('  - English Title: $englishTitleToUse');
      debugPrint(
        '  - Romaji Title (from alternative_titles): $romajiTitleFromAlt',
      );
      debugPrint('  - Original API Title: $originalRomajiTitle');
      debugPrint('  - Episodes Watched: $numEpisodesWatched');
      debugPrint('  - Members: $members'); // Log members
      debugPrint('  - Main Studio: $mainStudio');
      debugPrint('  - Genres: $genresList');
      // ============================================================
      debugPrint('📊 Studios for ${finalEnglishTitle}: ${studioNames}');
      debugPrint('📊 Main studio: ${mainStudio}');
      final anime = Anime(
        id: data['id'] as int,
        romajiTitle: finalRomajiTitle,
        englishTitle: finalEnglishTitle,
        mainPicture: data['main_picture'] as Map<String, dynamic>? ?? {},
        numEpisodesWatched: numEpisodesWatched ?? 0,
        numTotalEpisodes: data['num_episodes'] as int?,
        score: userScore,
        globalScore: globalScore,
        rank: rank,
        mediaType: mediaType,
        airingStatus: airingStatus,
        start_date: startDate,
        end_date: endDate,
        currentList: status,
        studios: studioNames,
        studio: mainStudio,
        genres: genresList,
        inList: status != null,
        relatedAnime: relatedAnimeList,
        updatedAt: updatedAt,
        members: members!, // Add members to Anime object
      );

      debugPrint(
        '✅ Successfully fetched complete anime: ${anime.englishTitle} (Watched: ${anime.numEpisodesWatched}/${anime.numTotalEpisodes}, Members: ${anime.members})',
      );
      return anime;
    } catch (e) {
      debugPrint('❌ Error fetching single anime: $e');
      return null;
    }
  }

  Future<List<String>> fetchGenres(int animeId) async {
    final accessToken = await getValidAccessToken();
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
    final accessToken = await getValidAccessToken();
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

        final totalMinutes = durationInSeconds ~/ 60;

        String formattedDuration;
        if (totalMinutes >= 60) {
          final hours = totalMinutes ~/ 60;
          final minutes = totalMinutes % 60;
          if (minutes > 0) {
            formattedDuration = '$hours hr $minutes min.';
          } else {
            formattedDuration = '$hours hr.';
          }
        } else {
          formattedDuration = '$totalMinutes min. per ep.';
        }

        debugPrint('MAL duration for anime $animeId: $formattedDuration');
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

  Future<List<RelatedAnime>> fetchRelatedAnimeMAL(int animeId) async {
    final String? accessToken = await getValidAccessToken();
    if (accessToken == null) return [];

    try {
      final Uri uri = Uri.https(
        'api.myanimelist.net',
        '/v2/anime/$animeId',
        {'fields': 'related_anime{node{alternative_titles}}'},
      );

      final response = await http.get(
        uri,
        headers: {'Authorization': 'Bearer $accessToken'},
      );

      if (response.statusCode == 200) {
        final Map<String, dynamic> data = json.decode(response.body);
        final List<RelatedAnime> relatedAnimeList = [];
        final relatedAnimeData = data['related_anime'];

        if (relatedAnimeData != null && relatedAnimeData is List) {
          for (final item in relatedAnimeData) {
            if (item is Map<String, dynamic>) {
              final nodeData = item['node'] as Map<String, dynamic>;
              final relationType =
                  item['relation_type_formatted'] as String? ??
                  item['relation_type'] as String? ??
                  'Related';

              if (relationType == 'Adaptation' || relationType == 'Source') {
                continue;
              }

              if (nodeData['id'] == null) {
                continue;
              }

              final altTitles =
                  nodeData['alternative_titles'] as Map<String, dynamic>?;
              final englishTitle = altTitles?['en'] as String?;
              final title = nodeData['title'] as String? ?? 'Unknown';

              relatedAnimeList.add(
                RelatedAnime(
                  id: nodeData['id'] as int,
                  romajiTitle: title,
                  englishTitle: englishTitle,
                  relationType: relationType,
                  imageUrl: null,
                ),
              );
            }
          }
        }
        return relatedAnimeList;
      } else {
        return [];
      }
    } catch (e) {
      debugPrint('Error fetching related anime: $e');
      return [];
    }
  }

  Future<String?> fetchEnglishTitle(int animeId) async {
    try {
      final url = Uri.parse('https://api.jikan.moe/v4/anime/$animeId');
      final response = await http.get(url);

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        return data['data']['title_english'] as String?;
      }
      return null;
    } catch (e) {
      return null;
    }
  }
}
