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
  final String? initialSearchQuery;

  const searchScreen({
    super.key,
    this.initialSearchQuery,
  });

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
  bool _isGenreSearch = false;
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

    // If there's an initial search query, perform the search
    if (widget.initialSearchQuery != null &&
        widget.initialSearchQuery!.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _performGenreSearch(widget.initialSearchQuery!);
      });
    }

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
    } else if (_isGenreSearch) {
      final freshResults = await searchByGenre(_searchTitle, provider);
      if (mounted) {
        setState(() {
          _results = freshResults;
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

  void _performGenreSearch(String genre) async {
    final provider = Provider.of<Animelistprovider>(context, listen: false);

    setState(() {
      _searchTitle = genre;
      _isLoading = true;
      _errorMessage = null;
      _isRankSearch = false;
      _isGenreSearch = true;
    });

    // Clear the controller
    _controller.clear();

    final results = await searchByGenre(genre, provider);

    if (mounted) {
      setState(() {
        _results = results;
        _isLoading = false;
      });
    }
    print('Genre search → ${results.length} results for genre "$genre"');
  }

  /// Search by genre - detects if the query matches a genre name
  Future<List<Anime>> searchByGenre(
    String genreName,
    Animelistprovider provider,
  ) async {
    final String? accessToken = await const FlutterSecureStorage().read(
      key: 'access_token',
    );
    if (accessToken == null || accessToken.isEmpty) {
      debugPrint('No access token found for genre search');
      return [];
    }

    final bool showNSFW = provider.showNSFW;
    debugPrint(
      '🔞 Genre search NSFW filter: ${showNSFW ? "ENABLED" : "DISABLED"}',
    );

    try {
      List<Anime> allGenreResults = [];
      int currentOffset = 0;
      const int limit = 500;
      bool hasMore = true;
      int pageCount = 0;
      const int maxPages = 2; // Fetch up to 1000 items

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
                'id,title,main_picture,num_episodes,alternative_titles,mean,rank,media_type,status,start_date,end_date,studios,genres,nsfw',
            'nsfw': showNSFW ? 'true' : 'false',
          },
        );

        final response = await http.get(
          uri,
          headers: {'Authorization': 'Bearer $accessToken'},
        );

        if (response.statusCode != 200) {
          debugPrint(
            'Genre search failed on page $pageCount → ${response.statusCode}',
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

        for (final item in rankingItems) {
          final node = item['node'] as Map<String, dynamic>;

          // Check NSFW filter
          final isNsfw = node['nsfw'] == true;
          if (isNsfw && !showNSFW) continue;

          // Check if anime has the target genre
          final genres = node['genres'] as List<dynamic>?;
          bool hasGenre = false;

          if (genres != null) {
            for (final genre in genres) {
              final genreMap = genre as Map<String, dynamic>;
              final genreNode = genreMap['node'] as Map<String, dynamic>?;
              final genreNameFromApi =
                  genreNode?['name'] as String? ?? genreMap['name'] as String?;

              if (genreNameFromApi != null &&
                  genreNameFromApi.toLowerCase() == genreName.toLowerCase()) {
                hasGenre = true;
                break;
              }
            }
          }

          if (!hasGenre) continue;

          final animeId = node['id'] as int;
          final dynamic meanValue = node['mean'];
          final double? globalScore = meanValue != null
              ? (meanValue is int ? meanValue.toDouble() : meanValue as double)
              : null;

          final mediaType = node['media_type'];
          final startDate = node['start_date'] as String?;
          final endDate = node['end_date'] as String?;
          final rank = node['rank'] as int?;
          final airingStatus = node['status'] as String?;

          String displayTitle = node['title'] as String? ?? 'Unknown Title';
          final alt = node['alternative_titles'] as Map<String, dynamic>?;
          if (alt != null) {
            final en = alt['en'] as String?;
            if (en != null && en.isNotEmpty) displayTitle = en;
          }

          // Check if anime is in user's list
          bool inList = false;
          String? currentList;
          int episodesWatched = 0;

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

          final genreNames =
              genres
                  ?.map((g) {
                    final gMap = g as Map<String, dynamic>;
                    final genreNode = gMap['node'] as Map<String, dynamic>?;
                    return genreNode?['name'] as String? ??
                        gMap['name'] as String?;
                  })
                  .whereType<String>()
                  .toList() ??
              [];

          allGenreResults.add(
            Anime(
              id: animeId,
              title: displayTitle,
              mainPicture: node['main_picture'] as Map<String, dynamic>? ?? {},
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
              genres: genreNames,
            ),
          );
        }

        // Check if there's a next page
        if (paging != null && paging['next'] != null) {
          currentOffset += limit;
        } else {
          hasMore = false;
        }

        if (hasMore) {
          await Future.delayed(const Duration(milliseconds: 100));
        }
      }

      // Sort by score (highest first)
      allGenreResults.sort((a, b) {
        final scoreA = a.globalScore ?? 0;
        final scoreB = b.globalScore ?? 0;
        return scoreB.compareTo(scoreA);
      });

      debugPrint(
        'Genre search returned ${allGenreResults.length} items for genre "$genreName" (fetched $pageCount pages)',
      );

      if (allGenreResults.isEmpty && mounted) {
        setState(() {
          _errorMessage =
              "No anime found for genre '$genreName'. Please try a different genre.";
        });
      }

      return allGenreResults;
    } catch (e) {
      debugPrint('Genre search error: $e');
      return [];
    }
  }

  /// Search by rank - fetches ranking list with pagination (2 pages) and filters by rank range
  Future<List<Anime>> searchByRank(
    int targetRank,
    Animelistprovider provider,
  ) async {
    final bool showNSFW = provider.showNSFW;
    debugPrint(
      '🔞 Rank search NSFW filter: ${showNSFW ? "ENABLED" : "DISABLED"}',
    );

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
      final int maxRank = targetRank + 100;
      List<Anime> allRankedResults = [];
      int currentOffset = 0;
      const int limit = 500;
      bool hasMore = true;
      int pageCount = 0;
      const int maxPages = 2;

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
                'id,title,main_picture,num_episodes,alternative_titles,mean,rank,media_type,status,start_date,end_date,studios,genres,nsfw',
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

          if (rank != null && rank >= targetRank && rank <= maxRank) {
            foundTargetRank = true;

            final isNsfw = node['nsfw'] == true;
            if (isNsfw && !showNSFW) continue;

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

            bool inList = false;
            String? currentList;
            int episodesWatched = 0;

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

            final genres = node['genres'] as List<dynamic>?;
            final genreNames =
                genres
                    ?.map((g) {
                      final gMap = g as Map<String, dynamic>;
                      final genreNode = gMap['node'] as Map<String, dynamic>?;
                      return genreNode?['name'] as String? ??
                          gMap['name'] as String?;
                    })
                    .whereType<String>()
                    .toList() ??
                [];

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
                genres: genreNames,
              ),
            );
          }
        }

        if (foundTargetRank && allRankedResults.length >= 50) {
          hasMore = false;
          break;
        }

        if (paging != null && paging['next'] != null) {
          currentOffset += limit;
        } else {
          hasMore = false;
        }

        if (hasMore) {
          await Future.delayed(const Duration(milliseconds: 100));
        }
      }

      allRankedResults.sort(
        (a, b) => (a.rank ?? 9999).compareTo(b.rank ?? 9999),
      );

      if (allRankedResults.isEmpty && mounted) {
        setState(() {
          _errorMessage =
              "No anime found with rank $targetRank. Please try a different rank.";
        });
      }

      debugPrint(
        'Rank search returned ${allRankedResults.length} items for ranks $targetRank-$maxRank',
      );
      return allRankedResults;
    } catch (e) {
      debugPrint('Rank search error: $e');
      return [];
    }
  }

  /// Checks if a query is likely a genre
  bool _isGenreQuery(String query) {
    // Common anime genres (case-insensitive)
    final Set<String> commonGenres = {
      'action',
      'adventure',
      'comedy',
      'drama',
      'fantasy',
      'horror',
      'mystery',
      'romance',
      'sci-fi',
      'slice of life',
      'sports',
      'thriller',
      'psychological',
      'supernatural',
      'mecha',
      'ecchi',
      'harem',
      'isekai',
      'magic',
      'martial arts',
      'historical',
      'music',
      'parody',
      'police',
      'samurai',
      'school',
      'shoujo',
      'shounen',
      'space',
      'vampire',
      'yaoi',
      'yuri',
      'gore',
      'demons',
      'cyberpunk',
      'post-apocalyptic',
      'time travel',
      'game',
      'military',
    };

    final lowerQuery = query.toLowerCase().trim();
    return commonGenres.contains(lowerQuery);
  }

  /// Searches for anime using the MAL API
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

    final bool showNSFW = provider.showNSFW;
    debugPrint(
      '🔞 NSFW filter is set to: ${showNSFW ? "ENABLED" : "DISABLED"}',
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

      if (animeItems.isEmpty) return [];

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

      final List<Anime> results = [];
      List<Anime> exactMatches = [];
      List<Anime> startsWithMatches = [];
      List<Anime> containsMatches = [];

      final searchQuery = query.trim().toLowerCase();

      for (final item in animeItems) {
        final node = item['node'] as Map<String, dynamic>;

        final isNsfw = node['nsfw'] == true;
        if (isNsfw && !showNSFW) {
          debugPrint('  🚫 Filtering out NSFW item: ${node['title']}');
          continue;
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

        final alt = node['alternative_titles'] as Map<String, dynamic>?;
        final englishTitle = alt != null ? alt['en'] as String? : null;

        String displayTitle = (englishTitle != null && englishTitle.isNotEmpty)
            ? englishTitle
            : (node['title'] as String? ?? 'Unknown Title');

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

        final genres = node['genres'] as List<dynamic>?;
        List<String> genreNames = [];
        if (genres != null) {
          genreNames = genres
              .map((g) {
                final gMap = g as Map<String, dynamic>;
                final genreNode = gMap['node'] as Map<String, dynamic>?;
                return genreNode?['name'] as String? ?? gMap['name'] as String?;
              })
              .whereType<String>()
              .toList();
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

        bool isExactMatch = false;
        for (final title in titleVariations) {
          if (title == searchQuery) {
            isExactMatch = true;
            break;
          }
        }

        if (isExactMatch) {
          exactMatches.add(anime);
        } else if (titleVariations.any(
          (title) => title.startsWith(searchQuery),
        )) {
          startsWithMatches.add(anime);
        } else {
          containsMatches.add(anime);
        }
      }

      results.addAll(exactMatches);
      results.addAll(startsWithMatches);
      results.addAll(containsMatches);

      debugPrint('📊 Search returned ${results.length} items after filtering');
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
          // Search bar row
          Padding(
            padding: const EdgeInsets.all(16.0),
            child: Row(
              children: [
                const Icon(Icons.search, size: 28),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: _controller,
                    decoration: InputDecoration(
                      hintText:
                          'Title, rank (1-1000), or genre (e.g., "action", "romance")',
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

                      // Check if it's a rank number
                      final int? rankNumber = int.tryParse(query);

                      if (rankNumber != null) {
                        // Rank search
                        if (rankNumber < 1 || rankNumber > 1000) {
                          setState(() {
                            _errorMessage =
                                "Please search a rank between 1 - 1000";
                            _results = [];
                            _isLoading = false;
                            _isRankSearch = false;
                            _isGenreSearch = false;
                          });
                          return;
                        }

                        setState(() {
                          _searchTitle = query;
                          _isLoading = true;
                          _errorMessage = null;
                          _isRankSearch = true;
                          _isGenreSearch = false;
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
                      }
                      // Check if it's a genre
                      else if (_isGenreQuery(query)) {
                        setState(() {
                          _searchTitle = query;
                          _isLoading = true;
                          _errorMessage = null;
                          _isRankSearch = false;
                          _isGenreSearch = true;
                        });
                        _controller.clear();

                        final results = await searchByGenre(query, provider);

                        if (mounted) {
                          setState(() {
                            _results = results;
                            _isLoading = false;
                          });
                        }
                        print(
                          'Genre search → ${results.length} results for genre "$query"',
                        );
                      } else {
                        // Text search (minimum 3 characters)
                        if (query.length < 3) {
                          setState(() {
                            _errorMessage =
                                "Search query must be at least 3 characters long";
                            _results = [];
                            _isLoading = false;
                            _isRankSearch = false;
                            _isGenreSearch = false;
                          });
                          return;
                        }

                        setState(() {
                          _searchTitle = query;
                          _isLoading = true;
                          _errorMessage = null;
                          _isRankSearch = false;
                          _isGenreSearch = false;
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
                      : _isGenreSearch
                      ? "Top rated ${_searchTitle.toUpperCase()} anime (${_results.length} results)"
                      : "Search results for: $_searchTitle",
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    color: Colors.blue.shade900,
                  ),
                ),
              ),
            ),

          // Main content area
          Expanded(
            child: RefreshIndicator(
              onRefresh: _refreshResults,
              child: _isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : _results.isEmpty
                  ? const Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.movie_filter_outlined,
                            size: 80,
                            color: Colors.grey,
                          ),
                          SizedBox(height: 16),
                          Text(
                            "Search for anime by:\n• Title (e.g., 'Attack on Titan')\n• Rank 1-1000 (e.g., '5')\n• Genre (e.g., 'action', 'romance', 'sci-fi')",
                            style: TextStyle(
                              fontSize: 16,
                              color: Colors.grey,
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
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
