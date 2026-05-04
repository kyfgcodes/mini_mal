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
  bool _isRefreshing = false;
  bool _isTokenInvalid = false;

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
    final String? accessToken = await getValidAccessToken();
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

  // Add this debug method to simulate expired refresh token
  Future<void> debugExpireRefreshToken() async {
    // Corrupt the refresh token to simulate expiration
    await storage.write(
      key: 'refresh_token',
      value: 'expired_refresh_token_mock',
    );
    await storage.write(key: 'token_timestamp', value: '0');
    _isTokenInvalid = false; // Reset the flag so the test can run
    debugPrint('🔧 Refresh token manually corrupted for testing');
    debugPrint('🔧 Token timestamp set to 0');
  }

  // Add this to check token status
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
    // If we know the token is invalid, return false immediately
    if (_isTokenInvalid) return false;

    final token = await getValidAccessToken();
    final isValid = token != null && token.isNotEmpty;
    debugPrint(
      '🔐 isLoggedIn: $isValid (token invalid flag: $_isTokenInvalid)',
    );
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

    // Clear local lists too
    watching.clear();
    planToWatch.clear();
    completed.clear();
    onHold.clear();
    dropped.clear();

    notifyListeners();
  }

  // Check if token is about to expire (within 7 days)
  Future<bool> isTokenAboutToExpire() async {
    final timestampStr = await storage.read(key: 'token_timestamp');
    final expiresInStr = await storage.read(key: 'expires_in');

    if (timestampStr == null || expiresInStr == null) return false;

    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final tokenTimestamp = int.parse(timestampStr);
    final expiresIn = int.parse(expiresInStr);
    final tokenAge = now - tokenTimestamp;
    final timeUntilExpiry = expiresIn - tokenAge;

    // Refresh if less than 7 days (604800 seconds) remaining
    // You can adjust this value
    const sevenDaysInSeconds = 7 * 24 * 60 * 60;

    debugPrint('⏰ Time until token expiry: ${timeUntilExpiry / 86400} days');
    return timeUntilExpiry < sevenDaysInSeconds;
  }

  // Proactive token refresh - call this periodically
  Future<bool> proactiveRefreshToken() async {
    // Check if token is about to expire
    if (await isTokenAboutToExpire()) {
      debugPrint('🔄 Token about to expire - proactively refreshing...');
      return await refreshAccessToken();
    }
    return true; // Token is still fresh
  }

  // Call this on app start and periodically
  Future<void> ensureValidToken() async {
    // Try to refresh proactively if token is aging
    if (await isTokenAboutToExpire()) {
      await refreshAccessToken();
    }
  }

  Future<bool> refreshAccessToken() async {
    // Prevent multiple simultaneous refresh attempts
    if (_isRefreshing) {
      debugPrint('⏳ Refresh already in progress, waiting...');
      await Future.delayed(const Duration(milliseconds: 500));
      return !_isTokenInvalid && await isTokenValid();
    }

    _isRefreshing = true;

    try {
      final refreshToken = await storage.read(key: 'refresh_token');
      debugPrint('🔄 Starting token refresh...');
      debugPrint('   Refresh token exists: ${refreshToken != null}');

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
        debugPrint(
          '❌ Token refresh failed - invalid grant: ${response.statusCode}',
        );
        debugPrint('   Response: ${response.body}');
        // Mark token as invalid and clear all tokens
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
    // Corrupt the refresh token to simulate expiration
    await storage.write(
      key: 'refresh_token',
      value: 'expired_refresh_token_mock',
    );
    await storage.write(key: 'token_timestamp', value: '0');
    debugPrint('🔧 Simulated invalid grant - refresh token corrupted');
  }

  Future<bool> isTokenValid() async {
    // If we already know the token is invalid, return false immediately
    if (_isTokenInvalid) return false;

    final timestampStr = await storage.read(key: 'token_timestamp');
    final expiresInStr = await storage.read(key: 'expires_in');
    final accessToken = await storage.read(key: 'access_token');
    final refreshToken = await storage.read(key: 'refresh_token');

    // Check if we have tokens
    if (accessToken == null || refreshToken == null) return false;
    if (timestampStr == null || expiresInStr == null) return false;

    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final tokenTimestamp = int.parse(timestampStr);
    final expiresIn = int.parse(expiresInStr);

    // Check if token is still valid (add 5 minutes buffer)
    return (now - tokenTimestamp) < (expiresIn - 300);
  }

  Future<String?> getValidAccessToken() async {
    // First, check if we need to proactively refresh
    if (await isTokenAboutToExpire()) {
      debugPrint('🔄 Token about to expire - refreshing proactively');
      final refreshed = await refreshAccessToken();
      if (refreshed) {
        return await storage.read(key: 'access_token');
      }
    }

    // Then check if token is still valid
    if (await isTokenValid()) {
      return await storage.read(key: 'access_token');
    }

    // Token expired, try normal refresh
    debugPrint('🔄 Token expired, attempting refresh...');
    final refreshed = await refreshAccessToken();
    if (refreshed) {
      return await storage.read(key: 'access_token');
    }

    // Refresh failed (refresh token expired), need re-login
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
    final String? accessToken = await getValidAccessToken();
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
              'id,title,main_picture,num_episodes,alternative_titles,mean,rank,media_type,status,start_date,end_date,studios,list_status,related_anime{node{alternative_titles}}',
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

      final Map<String, dynamic> data = json.decode(response.body);

      // Parse related anime - it's a List
      final List<RelatedAnime> relatedAnimeList = [];
      final relatedAnimeData = data['related_anime'];

      if (relatedAnimeData != null && relatedAnimeData is List) {
        debugPrint('Found ${relatedAnimeData.length} related anime entries');

        for (final item in relatedAnimeData) {
          if (item is Map<String, dynamic>) {
            final nodeData = item['node'] as Map<String, dynamic>;
            final relationType =
                item['relation_type_formatted'] as String? ??
                item['relation_type'] as String? ??
                'Related';

            // ONLY skip Adaptation and Source
            if (relationType == 'Adaptation' || relationType == 'Source') {
              debugPrint('Skipping relation type: $relationType');
              continue;
            }

            final altTitles =
                nodeData['alternative_titles'] as Map<String, dynamic>?;
            final englishTitle = altTitles?['en'] as String?;

            final relatedAnime = RelatedAnime(
              id: nodeData['id'] as int,
              title: nodeData['title'] as String? ?? 'Unknown',
              englishTitle: englishTitle,
              relationType: relationType,
              imageUrl: null,
            );

            relatedAnimeList.add(relatedAnime);
            debugPrint(
              'Added related anime: ${relatedAnime.title} (${relatedAnime.relationType})',
            );
          }
        }
      }

      debugPrint('Total related anime found: ${relatedAnimeList.length}');

      // Get list status if the anime is in user's list
      final listStatus = data['list_status'] as Map<String, dynamic>?;
      final userScore = listStatus?['score'] as int?;
      final numEpisodesWatched = listStatus?['num_episodes_watched'] as int?;
      final status = listStatus?['status'] as String?;

      // Get global score
      final dynamic meanValue = data['mean'];
      final double? globalScore = meanValue != null
          ? (meanValue is int ? meanValue.toDouble() : meanValue as double)
          : null;

      // Get media type and dates
      final mediaType = data['media_type'];
      final startDate = data['start_date'] as String?;
      final endDate = data['end_date'] as String?;
      final airingStatus = data['status'] as String?;
      final rank = data['rank'] as int?;

      // Get title (prefer English title if available)
      String displayTitle = data['title'] as String? ?? 'Unknown Title';
      final altTitles = data['alternative_titles'] as Map<String, dynamic>?;
      if (altTitles != null) {
        final enTitle = altTitles['en'] as String?;
        if (enTitle != null && enTitle.isNotEmpty) {
          displayTitle = enTitle;
        }
      }

      // Get main studio (first one in the list)
      final studios = data['studios'] as List<dynamic>?;
      final mainStudio = studios != null && studios.isNotEmpty
          ? studios[0]['name'] as String
          : null;

      // Get genres if available
      final genresList = data['genres'] as List? ?? [];

      final anime = Anime(
        id: data['id'] as int,
        title: displayTitle,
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
        studio: mainStudio,
        genres: genresList,
        inList: status != null,
        relatedAnime: relatedAnimeList,
      );

      debugPrint(
        'Successfully fetched complete anime: ${anime.title} (ID: ${anime.id})',
      );
      debugPrint('  - Related anime count: ${relatedAnimeList.length}');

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
            formattedDuration = '$hours hr $minutes min.';
          } else {
            formattedDuration = '$hours hr.';
          }
        } else {
          formattedDuration = '$totalMinutes min. per ep.';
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

  // Future<List<RelatedAnime>> fetchRelatedAnimeMAL(int animeId) async {
  //   final String? accessToken = await storage.read(key: 'access_token');
  //   if (accessToken == null) return [];

  //   try {
  //     final Uri uri = Uri.https(
  //       'api.myanimelist.net',
  //       '/v2/anime/$animeId',
  //       {'fields': 'related_anime{node{alternative_titles}}'},
  //     );

  //     debugPrint('🔍 Fetching related anime for ID: $animeId from MAL');
  //     debugPrint('📡 URL: $uri');

  //     final response = await http.get(
  //       uri,
  //       headers: {'Authorization': 'Bearer $accessToken'},
  //     );

  //     debugPrint('📊 Response status: ${response.statusCode}');

  //     if (response.statusCode == 200) {
  //       final Map<String, dynamic> data = json.decode(response.body);
  //       final List<RelatedAnime> relatedAnimeList = [];
  //       final relatedAnimeData = data['related_anime'];

  //       debugPrint('📦 related_anime type: ${relatedAnimeData.runtimeType}');

  //       if (relatedAnimeData != null && relatedAnimeData is List) {
  //         debugPrint(
  //           '📊 Found ${relatedAnimeData.length} items in related_anime list',
  //         );

  //         for (int i = 0; i < relatedAnimeData.length; i++) {
  //           final item = relatedAnimeData[i];
  //           debugPrint('━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━');
  //           debugPrint('📌 Processing item #$i');

  //           if (item is Map<String, dynamic>) {
  //             final nodeData = item['node'] as Map<String, dynamic>;
  //             final relationTypeFormatted =
  //                 item['relation_type_formatted'] as String?;
  //             final relationTypeRaw = item['relation_type'] as String?;
  //             final relationType =
  //                 relationTypeFormatted ?? relationTypeRaw ?? 'Related';

  //             debugPrint('📌 Relation type: $relationType');
  //             debugPrint(
  //               '📌 Relation type (formatted): $relationTypeFormatted',
  //             );
  //             debugPrint('📌 Relation type (raw): $relationTypeRaw');
  //             debugPrint('📌 Node ID: ${nodeData['id']}');
  //             debugPrint('📌 Node Title: ${nodeData['title']}');

  //             // Log alternative titles if present
  //             if (nodeData.containsKey('alternative_titles')) {
  //               final altTitles =
  //                   nodeData['alternative_titles'] as Map<String, dynamic>?;
  //               debugPrint('📌 English title: ${altTitles?['en']}');
  //             }

  //             // Log the full item for One Piece to see everything
  //             if (animeId == 21) {
  //               debugPrint('📌 Full item data: $item');
  //             }

  //             // ONLY skip Adaptation and Source
  //             if (relationType == 'Adaptation' || relationType == 'Source') {
  //               debugPrint(
  //                 '⏭️ Skipping - relation type is Adaptation or Source',
  //               );
  //               continue;
  //             }

  //             // Skip if node has no valid ID
  //             if (nodeData['id'] == null) {
  //               debugPrint('⏭️ Skipping - no valid ID');
  //               continue;
  //             }

  //             final altTitles =
  //                 nodeData['alternative_titles'] as Map<String, dynamic>?;
  //             final englishTitle = altTitles?['en'] as String?;
  //             final title = nodeData['title'] as String? ?? 'Unknown';

  //             final relatedAnime = RelatedAnime(
  //               id: nodeData['id'] as int,
  //               title: title,
  //               englishTitle: englishTitle,
  //               relationType: relationType,
  //               imageUrl: null,
  //             );

  //             relatedAnimeList.add(relatedAnime);
  //             debugPrint('✅ ADDED: $title (${relatedAnime.relationType})');
  //             if (englishTitle != null) {
  //               debugPrint('   English: $englishTitle');
  //             }
  //           } else {
  //             debugPrint('⚠️ Item is not a Map: ${item.runtimeType}');
  //           }
  //         }
  //       } else {
  //         debugPrint('⚠️ related_anime is null or not a List');
  //         if (relatedAnimeData != null) {
  //           debugPrint('   Type: ${relatedAnimeData.runtimeType}');
  //         }
  //       }

  //       debugPrint('━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━');
  //       debugPrint('📊 TOTAL related anime found: ${relatedAnimeList.length}');

  //       // Log final list for One Piece
  //       if (animeId == 21) {
  //         debugPrint('📋 FINAL LIST FOR ONE PIECE ($animeId):');
  //         for (final ra in relatedAnimeList) {
  //           debugPrint('   - ${ra.title} (${ra.relationType})');
  //         }
  //       }

  //       return relatedAnimeList;
  //     } else {
  //       debugPrint('❌ Failed to fetch related anime: ${response.statusCode}');
  //       debugPrint('   Response body: ${response.body}');
  //       return [];
  //     }
  //   } catch (e) {
  //     debugPrint('❌ Error fetching related anime: $e');
  //     debugPrint('   Stack trace: ${StackTrace.current}');
  //     return [];
  //   }
  // }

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

              // Skip Adaptation and Source relations
              if (relationType == 'Adaptation' || relationType == 'Source') {
                continue;
              }

              // Skip if node has no valid ID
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
                  title: title,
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

  // Helper method to fetch English title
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
