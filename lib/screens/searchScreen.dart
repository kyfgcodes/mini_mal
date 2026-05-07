import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:mini_mal/models/anime.dart';
import 'package:mini_mal/providers/animeListProvider.dart';
import 'package:mini_mal/screens/anime_details_screen.dart';
import 'package:mini_mal/utils/navigation_mixin.dart';
import 'package:provider/provider.dart';

class searchScreen extends StatefulWidget {
  const searchScreen({super.key});

  @override
  State<searchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<searchScreen> with NavigationMixin {
  final TextEditingController _controller = TextEditingController();
  String _searchTitle = '';
  List<Anime> _results = [];
  bool _isLoading = false;
  String? _errorMessage;
  bool _isRankSearch = false;
  bool _isDisposed = false;

  Color _getListColor(String? status) {
    switch (status) {
      case 'watching':
        return Colors.blue.shade700;
      case 'plan_to_watch':
        return Colors.purple.shade700;
      case 'completed':
        return Colors.green.shade700;
      case 'on_hold':
        return Colors.orange.shade700;
      case 'dropped':
        return Colors.red.shade700;
      default:
        return Colors.grey.shade700;
    }
  }

  @override
  void initState() {
    super.initState();
    _isDisposed = false;
    // Use a timer to add the listener after the frame is complete
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_isDisposed && mounted) {
        final provider = Provider.of<Animelistprovider>(context, listen: false);
        provider.addListener(_onProviderChanged);
      }
    });
  }

  void _onProviderChanged() {
    if (!_isDisposed && mounted) {
      setState(() {});
    }
  }

  Future<void> _refreshResults() async {
    if (_searchTitle.isEmpty) return;

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    final provider = Provider.of<Animelistprovider>(context, listen: false);

    if (_isRankSearch) {
      final int? rankNumber = int.tryParse(_searchTitle);
      if (rankNumber != null && rankNumber >= 1 && rankNumber <= 1000) {
        final freshResults = await searchByRank(rankNumber, provider);
        if (mounted) {
          setState(() {
            _results = freshResults;
            _isLoading = false;
          });
        }
      } else {
        setState(() {
          _isLoading = false;
        });
      }
    } else {
      final freshResults = await searchAnime(_searchTitle, provider);
      if (mounted) {
        setState(() {
          _results = freshResults;
          _isLoading = false;
        });
      }
    }
  }

  /// Search by rank - fetches ranking list with pagination (2 pages) and filters by rank range
  Future<List<Anime>> searchByRank(
    int targetRank,
    Animelistprovider provider,
  ) async {
    // Get NSFW preference from provider
    final bool showNSFW = provider.showNSFW;
    debugPrint(
      '🔞 Rank search NSFW filter: ${showNSFW ? "ENABLED" : "DISABLED"}',
    );

    // Validate rank range first
    if (targetRank < 1 || targetRank > 1000) {
      debugPrint('Rank search failed: Rank must be between 1 and 1000');
      if (mounted) {
        setState(() {
          _errorMessage = "Please search a rank between 1 - 1000";
        });
      }
      return [];
    }

    final String? accessToken = await const FlutterSecureStorage().read(
      key: 'access_token',
    );
    if (accessToken == null || accessToken.isEmpty) {
      debugPrint('No access token found for rank search');
      return [];
    }

    try {
      // Show ranks from targetRank to targetRank+100
      final int maxRank = targetRank + 100;
      List<Anime> allRankedResults = [];
      int currentOffset = 0;
      const int limit = 500;
      bool hasMore = true;
      int pageCount = 0;
      const int maxPages = 2; // Fetch 2 pages (1000 ranks total)

      while (hasMore && pageCount < maxPages) {
        pageCount++;

        final uri = Uri.https(
          'api.myanimelist.net',
          '/v2/anime/ranking',
          {
            'ranking_type': 'all',
            'limit': limit.toString(),
            'offset': currentOffset.toString(),
            'fields':
                'id,title,main_picture,num_episodes,alternative_titles,mean,rank,media_type,status,start_date,end_date,studios',
            'nsfw': showNSFW ? 'true' : 'false',
          },
        );

        final response = await http.get(
          uri,
          headers: {'Authorization': 'Bearer $accessToken'},
        );

        if (response.statusCode != 200) {
          debugPrint(
            'Rank search failed on page $pageCount → ${response.statusCode}',
          );
          break;
        }

        final data = json.decode(response.body);
        final List<dynamic> rankingItems = data['data'] ?? [];
        final paging = data['paging'];

        if (rankingItems.isEmpty) {
          hasMore = false;
          break;
        }

        bool foundTargetRank = false;

        for (final item in rankingItems) {
          final node = item['node'] as Map<String, dynamic>;
          final rank = node['rank'] as int?;

          // Only include anime with rank in our range
          if (rank != null && rank >= targetRank && rank <= maxRank) {
            foundTargetRank = true;

            final dynamic meanValue = node['mean'];
            final double? globalScore = meanValue != null
                ? (meanValue is int
                      ? meanValue.toDouble()
                      : meanValue as double)
                : null;

            final mediaType = node['media_type'];
            final startDate = node['start_date'] as String?;
            final endDate = node['end_date'] as String?;
            final airingStatus = node['status'] as String?;

            String displayTitle = node['title'] as String? ?? 'Unknown Title';
            final alt = node['alternative_titles'] as Map<String, dynamic>?;
            if (alt != null) {
              final en = alt['en'] as String?;
              if (en != null && en.isNotEmpty) displayTitle = en;
            }

            final animeId = node['id'] as int;

            // Check if anime is in user's list
            bool inList = false;
            String? currentList;
            int episodesWatched = 0;

            // Check all provider lists
            for (final a in provider.watching) {
              if (a.id == animeId) {
                inList = true;
                currentList = 'watching';
                episodesWatched = a.numEpisodesWatched ?? 0;
                break;
              }
            }
            if (!inList) {
              for (final a in provider.planToWatch) {
                if (a.id == animeId) {
                  inList = true;
                  currentList = 'plan_to_watch';
                  episodesWatched = a.numEpisodesWatched ?? 0;
                  break;
                }
              }
            }
            if (!inList) {
              for (final a in provider.completed) {
                if (a.id == animeId) {
                  inList = true;
                  currentList = 'completed';
                  episodesWatched = a.numEpisodesWatched ?? 0;
                  break;
                }
              }
            }
            if (!inList) {
              for (final a in provider.onHold) {
                if (a.id == animeId) {
                  inList = true;
                  currentList = 'on_hold';
                  episodesWatched = a.numEpisodesWatched ?? 0;
                  break;
                }
              }
            }
            if (!inList) {
              for (final a in provider.dropped) {
                if (a.id == animeId) {
                  inList = true;
                  currentList = 'dropped';
                  episodesWatched = a.numEpisodesWatched ?? 0;
                  break;
                }
              }
            }

            final studios = node['studios'] as List<dynamic>?;
            final mainStudio = studios != null && studios.isNotEmpty
                ? studios[0]['name'] as String
                : null;

            allRankedResults.add(
              Anime(
                id: animeId,
                title: displayTitle,
                mainPicture:
                    node['main_picture'] as Map<String, dynamic>? ?? {},
                numEpisodesWatched: episodesWatched,
                numTotalEpisodes: node['num_episodes'] as int?,
                currentList: currentList,
                globalScore: globalScore,
                mediaType: mediaType,
                airingStatus: airingStatus,
                start_date: startDate,
                end_date: endDate,
                rank: rank,
                inList: inList,
                studio: mainStudio,
              ),
            );
          }
        }

        // If we found the target rank and have enough results, we can stop
        if (foundTargetRank && allRankedResults.length >= 50) {
          hasMore = false;
          break;
        }

        // Check if there's a next page
        if (paging != null && paging['next'] != null) {
          currentOffset += limit;
        } else {
          hasMore = false;
        }

        // Add a small delay to avoid rate limiting
        if (hasMore) {
          await Future.delayed(const Duration(milliseconds: 100));
        }
      }

      // Sort by rank
      allRankedResults.sort(
        (a, b) => (a.rank ?? 9999).compareTo(b.rank ?? 9999),
      );

      // Show message if no results found
      if (allRankedResults.isEmpty && mounted) {
        setState(() {
          _errorMessage =
              "No anime found with rank $targetRank. Please try a different rank.";
        });
      } else if (allRankedResults.isNotEmpty && mounted) {
        // Show a message if the target rank wasn't found exactly
        final lowestRank = allRankedResults.first.rank;
        if (lowestRank != targetRank) {
          setState(() {
            _errorMessage =
                "Note: Rank $targetRank doesn't exist. Showing ranks starting from $lowestRank.";
          });
          // Clear error after 3 seconds
          Future.delayed(const Duration(seconds: 3), () {
            if (mounted && _errorMessage != null) {
              setState(() {
                _errorMessage = null;
              });
            }
          });
        }
      }

      debugPrint(
        'Rank search returned ${allRankedResults.length} items for ranks $targetRank-$maxRank (fetched $pageCount pages)',
      );
      return allRankedResults;
    } catch (e) {
      debugPrint('Rank search error: $e');
      return [];
    }
  }

  /// Searches for anime using the MAL API and marks each result with inList flag
  /// based on whether the anime ID exists in any of the user's lists.
  /// Prioritizes exact title matches at the top and shows English titles when available.
  Future<List<Anime>> searchAnime(
    String query,
    Animelistprovider provider,
  ) async {
    if (query.trim().isEmpty) return [];

    final String? accessToken = await const FlutterSecureStorage().read(
      key: 'access_token',
    );
    if (accessToken == null || accessToken.isEmpty) {
      debugPrint('No access token found for search');
      return [];
    }

    // Get NSFW preference from provider
    final bool showNSFW = provider.showNSFW;
    debugPrint(
      '🔞 NSFW filter is set to: ${showNSFW ? "ENABLED (showing NSFW)" : "DISABLED (hiding NSFW)"}',
    );

    try {
      final uri = Uri.https(
        'api.myanimelist.net',
        '/v2/anime',
        {
          'q': query.trim(),
          'limit': '100',
          'fields':
              'id,title,main_picture,num_episodes,alternative_titles,mean,rank,media_type,status,start_date,end_date,studios,genres,nsfw',
          'nsfw': showNSFW ? 'true' : 'false',
        },
      );

      debugPrint('🔞 Search URL with NSFW parameter: $uri');

      final response = await http.get(
        uri,
        headers: {'Authorization': 'Bearer $accessToken'},
      );

      if (response.statusCode != 200) {
        debugPrint('Search failed → ${response.statusCode} - ${response.body}');
        return [];
      }

      final data = json.decode(response.body);
      final List<dynamic> animeItems = data['data'] ?? [];

      debugPrint('📊 Search returned ${animeItems.length} raw results');

      // Log how many NSFW items were found vs filtered
      int nsfwCount = 0;
      for (final item in animeItems) {
        final node = item['node'] as Map<String, dynamic>;
        final isNsfw = node['nsfw'] == true;
        if (isNsfw) {
          nsfwCount++;
          debugPrint('  🔞 NSFW item found: ${node['title']}');
        }
      }

      debugPrint(
        '📊 Contains $nsfwCount NSFW items out of ${animeItems.length} total',
      );

      if (animeItems.isEmpty) return [];

      // ───────────────────────────────────────────────
      // Build a map: animeId → {status, episodesWatched}
      // ───────────────────────────────────────────────
      final Map<int, Map<String, dynamic>> animeDataMap = {};

      void addToListData(List<Anime> list, String status) {
        for (final a in list) {
          animeDataMap[a.id] = {
            'status': status,
            'episodesWatched': a.numEpisodesWatched,
          };
        }
      }

      addToListData(provider.watching, 'watching');
      addToListData(provider.planToWatch, 'plan_to_watch');
      addToListData(provider.completed, 'completed');
      addToListData(provider.onHold, 'on_hold');
      addToListData(provider.dropped, 'dropped');

      // ───────────────────────────────────────────────

      final List<Anime> results = [];
      List<Anime> exactMatches = [];
      List<Anime> startsWithMatches = [];
      List<Anime> containsMatches = [];

      final searchQuery = query.trim().toLowerCase();

      for (final item in animeItems) {
        final node = item['node'] as Map<String, dynamic>;

        // Check if this is NSFW and we're filtering it out
        final isNsfw = node['nsfw'] == true;
        if (isNsfw && !showNSFW) {
          debugPrint('  🚫 Filtering out NSFW item: ${node['title']}');
          continue; // Skip NSFW items when filter is disabled
        }

        final dynamic meanValue = node['mean'];
        final double? globalScore = meanValue != null
            ? (meanValue is int ? meanValue.toDouble() : meanValue as double)
            : null;

        final mediaType = node['media_type'];
        final startDate = node['start_date'] as String?;
        final endDate = node['end_date'] as String?;
        final rank = node['rank'] as int?;
        final airingStatus = node['status'] as String?;

        // Get titles - prioritize English title for display
        final alt = node['alternative_titles'] as Map<String, dynamic>?;
        final englishTitle = alt != null ? alt['en'] as String? : null;

        // Use English title if available, otherwise use main title
        String displayTitle = (englishTitle != null && englishTitle.isNotEmpty)
            ? englishTitle
            : (node['title'] as String? ?? 'Unknown Title');

        // For matching, use all title variations
        final List<String> titleVariations = [displayTitle.toLowerCase()];
        titleVariations.add((node['title'] as String? ?? '').toLowerCase());

        if (englishTitle != null && englishTitle.isNotEmpty) {
          titleVariations.add(englishTitle.toLowerCase());
        }

        final animeId = node['id'] as int;
        final animeData = animeDataMap[animeId];
        final rawStatus = animeData?['status'] as String?;
        final episodesWatched = animeData?['episodesWatched'] as int? ?? 0;

        final studios = node['studios'] as List<dynamic>?;
        final mainStudio = studios != null && studios.isNotEmpty
            ? studios[0]['name'] as String
            : null;

        // Extract genres
        final genres = node['genres'] as List<dynamic>?;
        List<String> genreNames = [];
        if (genres != null) {
          genreNames = genres.map((g) => g['name'] as String).toList();
        }

        final anime = Anime(
          id: animeId,
          title: displayTitle,
          mainPicture: node['main_picture'] as Map<String, dynamic>? ?? {},
          numEpisodesWatched: episodesWatched,
          numTotalEpisodes: node['num_episodes'] as int?,
          currentList: rawStatus,
          globalScore: globalScore,
          mediaType: mediaType,
          airingStatus: airingStatus,
          start_date: startDate,
          end_date: endDate,
          rank: rank,
          inList: rawStatus != null,
          studio: mainStudio,
          genres: genreNames,
        );

        // Check for exact match (case-insensitive)
        bool isExactMatch = false;
        for (final title in titleVariations) {
          if (title == searchQuery) {
            isExactMatch = true;
            break;
          }
        }

        if (isExactMatch) {
          exactMatches.add(anime);
        }
        // Check if title starts with search query
        else if (titleVariations.any(
          (title) => title.startsWith(searchQuery),
        )) {
          startsWithMatches.add(anime);
        }
        // Check if title contains search query
        else if (titleVariations.any((title) => title.contains(searchQuery))) {
          containsMatches.add(anime);
        } else {
          containsMatches.add(anime);
        }
      }

      // Combine results: exact matches first, then starts with, then contains
      results.addAll(exactMatches);
      results.addAll(startsWithMatches);
      results.addAll(containsMatches);

      debugPrint(
        '📊 Search returned ${results.length} items after filtering (Exact: ${exactMatches.length}, StartsWith: ${startsWithMatches.length}, Contains: ${containsMatches.length})',
      );
      debugPrint(
        '🔞 NSFW filter ${showNSFW ? "ENABLED" : "DISABLED"} - ${showNSFW ? "Showing NSFW" : "NSFW hidden"}',
      );

      return results;
    } catch (e) {
      debugPrint('Search error: $e');
      return [];
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        leading: Builder(
          builder: (context) => IconButton(
            icon: const Icon(Icons.arrow_back),
            color: Colors.white,
            onPressed: () {
              Navigator.maybePop(context);
            },
          ),
        ),
        title: const Text(
          "Search for Anime",
          style: TextStyle(color: Colors.white),
        ),
        backgroundColor: const Color.fromARGB(255, 2, 34, 26),
      ),
      body: Column(
        children: [
          // Search bar row (stays at the top)
          Padding(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              children: [
                Row(
                  children: [
                    const Icon(Icons.search, size: 28),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextField(
                        controller: _controller,
                        decoration: InputDecoration(
                          hintText: 'Title or rank number (1-1000)',
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 12,
                          ),
                          errorText: _errorMessage,
                        ),
                        textInputAction: TextInputAction.search,
                        onChanged: (value) {
                          // Clear error when user starts typing
                          if (_errorMessage != null) {
                            setState(() {
                              _errorMessage = null;
                            });
                          }
                        },
                        onSubmitted: (value) async {
                          final provider = Provider.of<Animelistprovider>(
                            context,
                            listen: false,
                          );

                          final query = value.trim();

                          if (query.isEmpty) return;

                          // Check if query is a number (rank search)
                          final int? rankNumber = int.tryParse(query);

                          if (rankNumber != null) {
                            // This is a number, so it's a rank search
                            // Validate rank range (1-1000)
                            if (rankNumber < 1 || rankNumber > 1000) {
                              setState(() {
                                _errorMessage =
                                    "Please search a rank between 1 - 1000";
                                _results = [];
                                _isLoading = false;
                                _isRankSearch = false;
                              });
                              return;
                            }

                            // Valid rank number
                            setState(() {
                              _searchTitle = query;
                              _isLoading = true;
                              _errorMessage = null;
                              _isRankSearch = true;
                            });
                            _controller.clear();

                            final results = await searchByRank(
                              rankNumber,
                              provider,
                            );

                            if (mounted) {
                              setState(() {
                                _results = results;
                                _isLoading = false;
                              });
                            }
                            print(
                              'Rank search → ${results.length} results for rank $rankNumber',
                            );
                          } else {
                            // Not a number, so it's a text search
                            // Validate minimum length
                            if (query.length < 3) {
                              setState(() {
                                _errorMessage =
                                    "Search query must be at least 3 characters long";
                                _results = [];
                                _isLoading = false;
                                _isRankSearch = false;
                              });
                              return;
                            }

                            setState(() {
                              _searchTitle = query;
                              _isLoading = true;
                              _errorMessage = null;
                              _isRankSearch = false;
                            });
                            _controller.clear();

                            final results = await searchAnime(query, provider);

                            if (mounted) {
                              setState(() {
                                _results = results;
                                _isLoading = false;
                              });
                            }
                            print('Text search → ${results.length} results');
                          }
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                  ],
                ),
              ],
            ),
          ),

          // Search info bar
          if (_results.isNotEmpty && !_isLoading)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.blue.shade100,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  _isRankSearch && _results.isNotEmpty
                      ? "Showing ranks ${_results.first.rank} - ${_results.last.rank}"
                      : "Search results for: $_searchTitle",
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    color: Colors.blue.shade900,
                  ),
                ),
              ),
            ),

          // Main content area with RefreshIndicator
          Expanded(
            child: RefreshIndicator(
              onRefresh: _refreshResults,
              child: _isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : _results.isEmpty
                  ? const Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.movie_filter_outlined,
                          size: 80,
                          color: Colors.grey,
                        ),
                        SizedBox(height: 16),
                        Text(
                          "Search for your favorite anime\nor enter a rank number (1-1000)",
                          style: TextStyle(
                            fontSize: 18,
                            color: Colors.grey,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    )
                  : Column(
                      children: [
                        Padding(
                          padding: const EdgeInsets.all(8.0),
                          child: Text(
                            "Pull down to update list status",
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.grey[600],
                            ),
                          ),
                        ),
                        Expanded(
                          child: GridView.builder(
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: const EdgeInsets.all(16),
                            gridDelegate:
                                const SliverGridDelegateWithFixedCrossAxisCount(
                                  crossAxisCount: 2,
                                  childAspectRatio: 0.62,
                                  crossAxisSpacing: 16,
                                  mainAxisSpacing: 16,
                                ),
                            itemCount: _results.length,
                            itemBuilder: (context, index) {
                              final anime = _results[index];

                              return GestureDetector(
                                onTap: () async {
                                  await navigateOnce(() async {
                                    final provider =
                                        Provider.of<Animelistprovider>(
                                          context,
                                          listen: false,
                                        );

                                    final episodeLength = await provider
                                        .fetchEpisodeLengthJikan(anime.id);
                                    final synopsis =
                                        await provider.fetchSynopsis(
                                          anime.id,
                                        ) ??
                                        'No synopsis available';

                                    if (!context.mounted) return;

                                    Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (context) =>
                                            AnimeDetailsScreen(
                                              anime: anime,
                                              episodeLength: episodeLength,
                                              synopsis: synopsis,
                                              animeCategory:
                                                  anime.displayListName,
                                            ),
                                      ),
                                    );
                                  });
                                },
                                child: InkWell(
                                  onTap: () async {
                                    await navigateOnce(() async {
                                      final provider =
                                          Provider.of<Animelistprovider>(
                                            context,
                                            listen: false,
                                          );

                                      final episodeLength = await provider
                                          .fetchEpisodeLengthJikan(anime.id);
                                      final synopsis =
                                          await provider.fetchSynopsis(
                                            anime.id,
                                          ) ??
                                          'No synopsis available';
                                      final completeAnime = await provider
                                          .fetchSingleAnimeDetails(anime.id);

                                      if (!context.mounted) return;

                                      Navigator.push(
                                        context,
                                        MaterialPageRoute(
                                          builder: (context) =>
                                              AnimeDetailsScreen(
                                                anime: completeAnime!,
                                                episodeLength: episodeLength,
                                                synopsis: synopsis,
                                                animeCategory:
                                                    anime.displayListName,
                                              ),
                                        ),
                                      );
                                    });
                                  },
                                  borderRadius: BorderRadius.circular(12),
                                  splashColor: const Color.fromARGB(
                                    255,
                                    49,
                                    158,
                                    248,
                                  ),
                                  highlightColor: Colors.white.withValues(
                                    alpha: 0.1,
                                  ),
                                  child: Card(
                                    elevation: 4,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    clipBehavior: Clip.antiAlias,
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        // Image takes most of the space
                                        Expanded(
                                          child:
                                              anime.mainPicture.isNotEmpty &&
                                                  anime.mainPicture['medium'] !=
                                                      null
                                              ? Image.network(
                                                  anime.mainPicture['medium']
                                                      as String,
                                                  fit: BoxFit.cover,
                                                  errorBuilder:
                                                      (
                                                        context,
                                                        error,
                                                        stackTrace,
                                                      ) => const Icon(
                                                        Icons.broken_image,
                                                        size: 60,
                                                        color: Colors.grey,
                                                      ),
                                                )
                                              : const Icon(
                                                  Icons.image_not_supported,
                                                  size: 60,
                                                  color: Colors.grey,
                                                ),
                                        ),

                                        // Title below the image
                                        Padding(
                                          padding: const EdgeInsets.all(8.0),
                                          child: Text(
                                            anime.title,
                                            textAlign: TextAlign.center,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize:
                                                  MediaQuery.sizeOf(
                                                    context,
                                                  ).width /
                                                  27,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ),

                                        // Show rank if available
                                        if (anime.rank != null)
                                          Padding(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 8,
                                            ),
                                            child: Text(
                                              "Rank: #${anime.rank}",
                                              textAlign: TextAlign.center,
                                              style: TextStyle(
                                                fontSize:
                                                    MediaQuery.sizeOf(
                                                      context,
                                                    ).width /
                                                    30,
                                                color: Colors.grey,
                                              ),
                                            ),
                                          ),

                                        // Optional: small badge if in user's list
                                        if (anime.inList)
                                          Padding(
                                            padding: const EdgeInsets.only(
                                              bottom: 6,
                                            ),
                                            child: Center(
                                              child: Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 10,
                                                      vertical: 4,
                                                    ),
                                                decoration: BoxDecoration(
                                                  color: _getListColor(
                                                    anime.currentList,
                                                  ),
                                                  borderRadius:
                                                      BorderRadius.circular(12),
                                                ),
                                                child: Text(
                                                  anime.displayListName,
                                                  style: TextStyle(
                                                    color: Colors.white,
                                                    fontSize:
                                                        MediaQuery.sizeOf(
                                                          context,
                                                        ).width /
                                                        30,
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      ],
                    ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _isDisposed = true;
    _controller.dispose();
    super.dispose();
  }
}
