import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'package:mini_mal/models/anime.dart';
import 'package:mini_mal/screens/anime_details_screen.dart';
import 'package:mini_mal/providers/animeListProvider.dart';
import 'package:provider/provider.dart';
import 'package:mini_mal/utils/navigation_mixin.dart';

class StudioAnimeScreen extends StatefulWidget {
  final String studioName;
  final int? studioId;

  const StudioAnimeScreen({
    super.key,
    required this.studioName,
    this.studioId,
  });

  @override
  State<StudioAnimeScreen> createState() => _StudioAnimeScreenState();
}

class _StudioAnimeScreenState extends State<StudioAnimeScreen>
    with NavigationMixin {
  List<Anime> _animeList = [];
  bool _isLoading = true;
  String? _errorMessage;
  String? _debugInfo;
  bool _hasMore = true;
  bool _isLoadingMore = false;
  final ScrollController _scrollController = ScrollController();
  bool _isLoadingComplete = false;

  bool _isDisposed = false;
  Animelistprovider? _provider;

  static const Color darkBlue = Color(0xFF0469FC);

  // Dynamic categories based on available media types
  List<String> _categories = ['All'];
  String _selectedCategory = 'All';

  // Pagination
  int _currentPage = 1;
  int _totalPages = 1;
  final _perPage = 50;

  // AniList studio ID cache
  int? _studioId;

  // Safe setState helper
  void safeSetState(VoidCallback fn) {
    if (mounted && !_isDisposed) {
      setState(fn);
    }
  }

  // Deduplicate anime list by title
  List<Anime> _deduplicateAnimeList(List<Anime> list) {
    final seenTitles = <String>{};
    final result = <Anime>[];

    for (final anime in list) {
      final titleLower = anime.englishTitle.toLowerCase();
      if (!seenTitles.contains(titleLower)) {
        seenTitles.add(titleLower);
        result.add(anime);
      }
    }

    return result;
  }

  void _updateCategoriesFromAnimeList() {
    final Set<String> mediaTypes = {'All'};

    for (final anime in _animeList) {
      if (anime.mediaType != null && anime.mediaType!.isNotEmpty) {
        final formattedType = _formatMediaTypeForCategory(anime.mediaType!);
        mediaTypes.add(formattedType);
      }
    }

    List<String> newCategories = mediaTypes.toList();

    final List<String> priorityOrder = [
      'All',
      'TV',
      'TV Special',
      'Movie',
      'OVA',
      'ONA',
      'Special',
      'Music',
    ];

    newCategories.sort((a, b) {
      final indexA = priorityOrder.indexOf(a);
      final indexB = priorityOrder.indexOf(b);

      if (indexA != -1 && indexB != -1) return indexA.compareTo(indexB);
      if (indexA != -1) return -1;
      if (indexB != -1) return 1;
      return a.compareTo(b);
    });

    if (mounted && !_isDisposed) {
      safeSetState(() {
        _categories = newCategories;
        if (!_categories.contains(_selectedCategory) &&
            _categories.isNotEmpty) {
          _selectedCategory = _categories[0];
        }
      });
    }
  }

  String _formatMediaTypeForCategory(String mediaType) {
    switch (mediaType.toLowerCase()) {
      case 'tv':
        return 'TV';
      case 'tv_special':
        return 'TV Special';
      case 'movie':
        return 'Movie';
      case 'ova':
        return 'OVA';
      case 'ona':
        return 'ONA';
      case 'special':
        return 'Special';
      case 'music':
        return 'Music';
      default:
        final words = mediaType.replaceAll('_', ' ').split(' ');
        final formattedWords = words
            .map((word) {
              if (word.isEmpty) return word;
              return word[0].toUpperCase() + word.substring(1).toLowerCase();
            })
            .join(' ');
        return formattedWords;
    }
  }

  List<Anime> get _filteredAnimeList {
    if (_selectedCategory == 'All') {
      return _animeList;
    }
    return _animeList.where((anime) {
      final mediaType = anime.mediaType ?? '';
      final formattedMediaType = _formatMediaTypeForCategory(mediaType);
      return formattedMediaType == _selectedCategory;
    }).toList();
  }

  String _getCategoryDisplayText(String category) {
    if (!_isLoadingComplete) {
      return category;
    }

    final count = _getCategoryCount(category);
    return count > 0 ? '$category ($count)' : category;
  }

  int _getCategoryCount(String category) {
    if (category == 'All') {
      return _animeList.length;
    }
    return _animeList.where((anime) {
      final mediaType = anime.mediaType ?? '';
      final formattedMediaType = _formatMediaTypeForCategory(mediaType);
      return formattedMediaType == category;
    }).length;
  }

  Color _getListColor(String? status) {
    switch (status) {
      case 'watching':
        return darkBlue;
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
    _fetchStudioAnime();
    _scrollController.addListener(() {
      if (_scrollController.position.pixels >=
              _scrollController.position.maxScrollExtent - 200 &&
          !_isLoadingMore &&
          _hasMore) {
        _loadMore();
      }
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_isDisposed) {
        _provider = Provider.of<Animelistprovider>(context, listen: false);
        _provider!.addListener(_onProviderChanged);
      }
    });
  }

  @override
  void dispose() {
    _isDisposed = true;
    if (_provider != null) {
      _provider!.removeListener(_onProviderChanged);
      _provider = null;
    }
    _scrollController.dispose();
    super.dispose();
  }

  void _onProviderChanged() {
    if (_isDisposed || !mounted) return;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_isDisposed || !mounted) return;
      if (_provider == null) return;

      try {
        final updatedList = List<Anime>.from(_animeList);
        bool needsUpdate = false;

        for (int i = 0; i < updatedList.length; i++) {
          final anime = updatedList[i];

          // IMPORTANT: Use malId for lookup if available, otherwise fallback to id
          final int lookupId = anime.malId ?? anime.id;
          final existingAnime = _provider!.getAnimeById(lookupId);

          if (existingAnime == null && anime.inList) {
            // Anime was removed from list
            updatedList[i] = Anime(
              id: anime.id,
              englishTitle: anime.englishTitle,
              romajiTitle: anime.romajiTitle ?? '',
              mainPicture: anime.mainPicture,
              numEpisodesWatched: 0,
              numTotalEpisodes: anime.numTotalEpisodes,
              currentList: null,
              globalScore: anime.globalScore,
              mediaType: anime.mediaType,
              airingStatus: anime.airingStatus,
              start_date: anime.start_date,
              end_date: anime.end_date,
              rank: anime.rank,
              inList: false,
              studios: anime.studios,
              studio: anime.studio,
              genres: anime.genres,
              score: anime.score,
              source: anime.source,
              malId: anime.malId,
              members: anime.members,
            );
            needsUpdate = true;
            debugPrint('🗑️ Removed from list: ${anime.englishTitle}');
          } else if (existingAnime != null && !anime.inList) {
            // Anime was added to list
            updatedList[i] = Anime(
              id: anime.id,
              englishTitle: anime.englishTitle,
              romajiTitle: anime.romajiTitle ?? '',
              mainPicture: anime.mainPicture,
              numEpisodesWatched: existingAnime.numEpisodesWatched ?? 0,
              numTotalEpisodes: anime.numTotalEpisodes,
              currentList: existingAnime.currentList,
              globalScore: anime.globalScore,
              mediaType: anime.mediaType,
              airingStatus: anime.airingStatus,
              start_date: anime.start_date,
              end_date: anime.end_date,
              rank: anime.rank,
              inList: true,
              studios: anime.studios,
              studio: anime.studio,
              genres: anime.genres,
              score: existingAnime.score,
              source: anime.source,
              malId: anime.malId,
              members: anime.members,
            );
            needsUpdate = true;
            debugPrint(
              '✅ Added to list: ${anime.englishTitle} - ${existingAnime.currentList}',
            );
          } else if (existingAnime != null && anime.inList) {
            // Anime is in list - check for status or score changes
            bool statusChanged = existingAnime.currentList != anime.currentList;
            bool scoreChanged = existingAnime.score != anime.score;
            bool episodesChanged =
                existingAnime.numEpisodesWatched != anime.numEpisodesWatched;

            if (statusChanged || scoreChanged || episodesChanged) {
              updatedList[i] = Anime(
                id: anime.id,
                englishTitle: anime.englishTitle,
                romajiTitle: anime.romajiTitle ?? '',
                mainPicture: anime.mainPicture,
                numEpisodesWatched: existingAnime.numEpisodesWatched ?? 0,
                numTotalEpisodes: anime.numTotalEpisodes,
                currentList: existingAnime.currentList,
                globalScore: anime.globalScore,
                mediaType: anime.mediaType,
                airingStatus: anime.airingStatus,
                start_date: anime.start_date,
                end_date: anime.end_date,
                rank: anime.rank,
                inList: true,
                studios: anime.studios,
                studio: anime.studio,
                genres: anime.genres,
                score: existingAnime.score,
                source: anime.source,
                malId: anime.malId,
                members: anime.members,
              );
              needsUpdate = true;

              if (statusChanged) {
                debugPrint(
                  '🔄 Status changed: ${anime.englishTitle} - ${anime.currentList} -> ${existingAnime.currentList}',
                );
              }
              if (scoreChanged) {
                debugPrint(
                  '⭐ Score changed: ${anime.englishTitle} - ${anime.score} -> ${existingAnime.score}',
                );
              }
              if (episodesChanged) {
                debugPrint(
                  '📺 Episodes changed: ${anime.englishTitle} - ${anime.numEpisodesWatched} -> ${existingAnime.numEpisodesWatched}',
                );
              }
            }
          }
        }

        if (needsUpdate && mounted && !_isDisposed) {
          safeSetState(() {
            _animeList = updatedList;
          });
          _updateCategoriesFromAnimeList();

          // Log how many anime are in the user's list after update
          final inListCount = _animeList.where((a) => a.inList).length;
          debugPrint(
            '📊 After provider update: Total anime: ${_animeList.length}, In list: $inListCount',
          );
        }
      } catch (e) {
        debugPrint('Error updating studio screen from provider: $e');
      }
    });
  }

  bool _shouldFilterNSFW(Anime anime, bool showNSFW) {
    if (showNSFW) return false;

    final List<String> nsfwGenres = [
      'Hentai',
      'Ecchi',
      'Erotica',
      'Adult',
      'NSFW',
    ];

    final String titleLower = anime.englishTitle.toLowerCase();
    final List<String> nsfwTitleKeywords = [
      'hentai',
      'ecchi',
      'adult',
      '18+',
      'nsfw',
    ];

    for (final genre in anime.genres) {
      final genreName = genre['name']?.toString().toLowerCase() ?? '';
      if (nsfwGenres.any((g) => genreName.contains(g.toLowerCase()))) {
        return true;
      }
    }

    if (anime.mediaType?.toLowerCase() == 'hentai') {
      return true;
    }

    if (nsfwTitleKeywords.any((kw) => titleLower.contains(kw))) {
      return true;
    }

    return false;
  }

  Future<void> _fetchStudioAnime({bool isLoadMore = false}) async {
    debugPrint('🎬 _fetchStudioAnime called');
    debugPrint('📝 studioName: "${widget.studioName}"');
    debugPrint('📝 studioId: ${widget.studioId}');
    debugPrint('📝 isLoadMore: $isLoadMore');

    if (!mounted) return;

    final provider = Provider.of<Animelistprovider>(context, listen: false);
    final bool showNSFW = provider.showNSFW;

    safeSetState(() {
      _isLoading = true;
      _errorMessage = null;
      if (!isLoadMore) {
        _animeList = [];
        _currentPage = 1;
        _totalPages = 1;
      }
      _isLoadingComplete = false;
    });

    try {
      // Show loading snackbar when fetching starts (only for initial load, not load more)
      // Use WidgetsBinding to ensure the context is ready
      if (!isLoadMore) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Loading studio anime...'),
                duration: Duration(seconds: 1),
                backgroundColor: Color.fromARGB(255, 19, 62, 206),
              ),
            );
          }
        });
      }

      // STEP 1: Try to find the studio by the API name (which should be exact)
      if (_studioId == null) {
        debugPrint(
          '🔍 Searching for studio by API name: "${widget.studioName}"...',
        );

        const String studioQuery = '''
        query(\$search: String) {
          Studio(search: \$search) {
            id
            name
          }
        }
      ''';

        try {
          final studioResponse = await http.post(
            Uri.parse('https://graphql.anilist.co'),
            headers: {'Content-Type': 'application/json'},
            body: json.encode({
              'query': studioQuery,
              'variables': {'search': widget.studioName},
            }),
          );

          debugPrint('📥 Search response status: ${studioResponse.statusCode}');

          if (studioResponse.statusCode == 200) {
            final studioData = json.decode(studioResponse.body);

            if (studioData.containsKey('errors')) {
              debugPrint('❌ GraphQL errors: ${studioData['errors']}');
            } else {
              final studio = studioData['data']?['Studio'];
              if (studio != null) {
                final name = studio['name'] ?? 'Unknown';
                final id = studio['id'] as int?;
                debugPrint('✅ Found studio: "$name" (ID: $id)');
                _studioId = id;
              } else {
                debugPrint(
                  '❌ No studio found for exact name: "${widget.studioName}"',
                );
              }
            }
          } else {
            debugPrint('❌ API error: ${studioResponse.statusCode}');
          }
        } catch (e) {
          debugPrint('❌ Exception during search: $e');
        }

        // STEP 2: If exact name search failed, try the provided ID
        if (_studioId == null && widget.studioId != null) {
          debugPrint(
            '⚠️ Exact name search failed, using provided studio ID: ${widget.studioId}',
          );
          _studioId = widget.studioId;
        }

        if (_studioId == null) {
          debugPrint('❌ No studio found for "${widget.studioName}"');
          safeSetState(() {
            _errorMessage =
                "Studio '${widget.studioName}' not found. Please try again.";
            _isLoading = false;
            _isLoadingComplete = true;
          });
          return;
        }
      }

      // If we have a studio ID at this point, fetch the anime
      if (_studioId == null) {
        debugPrint('❌ No studio ID available');
        safeSetState(() {
          _errorMessage = 'No studio ID available.';
          _isLoading = false;
          _isLoadingComplete = true;
        });
        return;
      }

      debugPrint('🎬 Fetching anime for studio ID: $_studioId');

      // Fetch ALL anime from studio
      List<Anime> allAnime = [];
      int page = 1;
      int perPage = _perPage;
      bool hasNextPage = true;
      int totalFetched = 0;
      int totalAvailable = 0;

      while (hasNextPage && page <= 20) {
        final query = '''
query(\$studioId: Int!, \$page: Int, \$perPage: Int) {
  Studio(id: \$studioId) {
    name
    media(page: \$page, perPage: \$perPage, sort: START_DATE_DESC) {
      pageInfo {
        total
        currentPage
        lastPage
        hasNextPage
        perPage
      }
      nodes {
        id
        idMal
        title {
          english
          romaji
          native
        }
        coverImage {
          large
          medium
        }
        episodes
        averageScore
        format
        startDate {
          year
          month
          day
        }
        studios {
          nodes {
            id
            name
          }
        }
        status
        genres
        isAdult
        source
      }
    }
  }
}
''';

        final response = await http.post(
          Uri.parse('https://graphql.anilist.co'),
          headers: {'Content-Type': 'application/json'},
          body: json.encode({
            'query': query,
            'variables': {
              'studioId': _studioId,
              'page': page,
              'perPage': perPage,
            },
          }),
        );

        if (!mounted) return;

        if (response.statusCode == 200) {
          final data = json.decode(response.body);

          if (data.containsKey('errors')) {
            safeSetState(() {
              _errorMessage = 'AniList Error: ${data['errors'][0]['message']}';
              _isLoading = false;
              _isLoadingComplete = true;
            });
            return;
          }

          final studioData = data['data']['Studio'];
          if (studioData == null) {
            safeSetState(() {
              _errorMessage = 'Studio not found.';
              _isLoading = false;
              _isLoadingComplete = true;
            });
            return;
          }

          final media = studioData['media'];
          final pageInfo = media['pageInfo'];

          totalAvailable = pageInfo['total'] ?? 0;
          hasNextPage = pageInfo['hasNextPage'] ?? false;
          _totalPages = pageInfo['lastPage'] ?? 1;

          final nodes = media['nodes'] as List<dynamic>;

          if (nodes.isEmpty) {
            break;
          }

          for (final node in nodes) {
            final bool isAdult = node['isAdult'] ?? false;

            if (!showNSFW && isAdult) {
              continue;
            }

            // FILTER OUT UNKNOWN MEDIA TYPE
            final String? rawMediaType = node['format'] as String?;
            final String mediaType = _formatAniListMediaType(rawMediaType);
            if (mediaType == 'Unknown') {
              debugPrint(
                '⏭️ Skipping anime with Unknown media type: ${node['title']['english'] ?? node['title']['romaji']}',
              );
              continue;
            }

            final title = node['title'];
            String displayTitle =
                title['english'] ??
                title['romaji'] ??
                title['native'] ??
                'Unknown Title';

            final coverImage = node['coverImage'];
            Map<String, dynamic> mainPicture = {};
            if (coverImage != null) {
              mainPicture = {
                'large': coverImage['large'] ?? '',
                'medium': coverImage['medium'] ?? coverImage['large'] ?? '',
              };
            }

            final studios = node['studios']['nodes'] as List<dynamic>;
            String mainStudio = widget.studioName;
            if (studios.isNotEmpty) {
              mainStudio = studios[0]['name'] ?? widget.studioName;
            }

            // IMPORTANT: Check if this anime is in the user's list
            final malId = node['idMal'] as int?;
            final existingAnime = malId != null
                ? provider.getAnimeById(malId)
                : null;

            // Debug logging for list status
            if (existingAnime != null) {
              debugPrint(
                '📋 "${displayTitle}" is in list: ${existingAnime.currentList}',
              );
            }

            final genres = node['genres'] as List<dynamic>? ?? [];
            final genresList = genres.map((g) => {'name': g}).toList();

            String? airingStatus;
            final status = node['status'];
            if (status != null) {
              switch (status) {
                case 'FINISHED':
                  airingStatus = 'finished_airing';
                  break;
                case 'RELEASING':
                  airingStatus = 'currently_airing';
                  break;
                case 'NOT_YET_RELEASED':
                  airingStatus = 'not_yet_aired';
                  break;
                case 'CANCELLED':
                  airingStatus = 'cancelled';
                  break;
              }
            }

            String? startDate;
            final startDateObj = node['startDate'];
            if (startDateObj != null && startDateObj['year'] != null) {
              startDate =
                  '${startDateObj['year']}-${startDateObj['month'] ?? '01'}-${startDateObj['day'] ?? '01'}';
            }

            final source = node['source'] as String?;

            final anime = Anime(
              id: node['id'],
              englishTitle: displayTitle,
              romajiTitle: title['romaji'] ?? '',
              mainPicture: mainPicture,
              numEpisodesWatched: existingAnime?.numEpisodesWatched ?? 0,
              numTotalEpisodes: node['episodes'],
              currentList: existingAnime?.currentList,
              globalScore: node['averageScore'] != null
                  ? (node['averageScore'] as num).toDouble() / 10.0
                  : null,
              mediaType: mediaType,
              airingStatus: airingStatus,
              start_date: startDate,
              end_date: null,
              rank: null,
              inList: existingAnime != null,
              studio: mainStudio,
              genres: genresList,
              score: existingAnime?.score,
              source: source,
              malId: malId,
              members: null,
            );

            if (!_shouldFilterNSFW(anime, showNSFW)) {
              allAnime.add(anime);
            }
          }

          totalFetched += nodes.length;
          page++;
          debugPrint(
            '📊 Fetched page ${pageInfo['currentPage']}/${pageInfo['lastPage']} (${nodes.length} items, total: $totalFetched)',
          );

          if (hasNextPage) {
            await Future.delayed(const Duration(milliseconds: 200));
          }

          if (mounted) {
            _animeList = _deduplicateAnimeList(allAnime);
            safeSetState(() {
              _isLoading = false;
              _isLoadingMore = false;
              _debugInfo =
                  'Loading ${_animeList.length}/$totalAvailable anime...';
            });
            _updateCategoriesFromAnimeList();

            // Log how many anime are in the user's list
            final inListCount = _animeList.where((a) => a.inList).length;
            debugPrint(
              '📊 Total anime: ${_animeList.length}, In list: $inListCount',
            );
          }
        } else {
          safeSetState(() {
            _errorMessage = 'Failed to fetch studio anime. Please try again.';
            _isLoading = false;
            _isLoadingComplete = true;
          });
          return;
        }
      }

      // Final update after all pages are fetched
      if (mounted) {
        _animeList = _deduplicateAnimeList(allAnime);
        _hasMore = false;

        // Show completion snackbar - wrapped in addPostFrameCallback
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Loading completed'),
                duration: Duration(seconds: 1),
                backgroundColor: Colors.green,
              ),
            );
          }
        });

        safeSetState(() {
          _isLoading = false;
          _isLoadingMore = false;
          _isLoadingComplete = true;
          _debugInfo = 'Loaded ${_animeList.length} anime from AniList';
        });
        _updateCategoriesFromAnimeList();

        if (_animeList.isEmpty && mounted) {
          safeSetState(() {
            _errorMessage =
                'No anime found for "${widget.studioName}". Try another studio.';
          });
        }
      }
    } catch (e) {
      debugPrint('Error fetching studio anime: $e');
      safeSetState(() {
        _errorMessage = 'Error: ${e.toString()}';
        _isLoading = false;
        _isLoadingComplete = true;
        _isLoadingMore = false;
      });
    }
  }

  String _formatAniListMediaType(String? format) {
    switch (format?.toUpperCase()) {
      case 'TV':
        return 'TV';
      case 'TV_SHORT':
        return 'Short';
      case 'MOVIE':
        return 'Movie';
      case 'SPECIAL':
        return 'Special';
      case 'OVA':
        return 'OVA';
      case 'ONA':
        return 'ONA';
      case 'MUSIC':
        return 'Music';
      default:
        return format ?? 'Unknown';
    }
  }

  Future<void> _loadMore() async {
    if (!_hasMore || _isLoadingMore) return;

    safeSetState(() {
      _isLoadingMore = true;
    });

    await _fetchStudioAnime(isLoadMore: true);
  }

  Future<void> _navigateToAnimeDetails(Anime lightweightAnime) async {
    await navigateOnce(() async {
      final provider = Provider.of<Animelistprovider>(
        context,
        listen: false,
      );

      if (mounted) {
        showDialog(
          context: context,
          barrierDismissible: false,
          builder: (context) => const Center(
            child: CircularProgressIndicator(),
          ),
        );
      }

      // Determine which ID to use for MAL API calls
      int malId = lightweightAnime.malId ?? 0;

      // If no MAL ID is available, try to fetch it from Jikan by title
      if (malId == 0) {
        malId =
            await provider.fetchMALIdByName(lightweightAnime.englishTitle) ?? 0;
      }

      String? episodeLength;
      String synopsis = 'No synopsis available';
      List<RelatedAnime> relatedAnime = [];
      Anime? completeAnime;
      bool fetchFailed = false;

      try {
        if (malId > 0) {
          // Use the MAL ID to fetch details
          episodeLength = await provider.fetchEpisodeLengthJikan(malId);
          final fetchedSynopsis = await provider.fetchSynopsis(malId);
          if (fetchedSynopsis != null) {
            synopsis = fetchedSynopsis;
          }
          relatedAnime = await provider.fetchRelatedAnimeMAL(malId);
          final fetchedAnime = await provider.fetchSingleAnimeDetails(malId);
          if (fetchedAnime != null) {
            completeAnime = fetchedAnime;
          } else {
            fetchFailed = true;
            completeAnime = lightweightAnime;
          }
        } else {
          // No MAL ID found, use AniList data
          debugPrint('⚠️ No MAL ID found for ${lightweightAnime.englishTitle}');
          completeAnime = lightweightAnime;
        }
      } catch (e) {
        debugPrint('Error fetching anime details: $e');
        fetchFailed = true;
        completeAnime = lightweightAnime;
      }

      if (mounted && Navigator.canPop(context)) {
        Navigator.pop(context);
      }

      if (!mounted) return;

      final animeToUse = completeAnime!;

      final hasGenres = animeToUse.genres.isNotEmpty;
      final fallbackGenres = (!hasGenres && lightweightAnime.genres.isNotEmpty)
          ? lightweightAnime.genres
          : animeToUse.genres;

      final animeWithRelated = Anime(
        id: animeToUse.id,
        englishTitle: animeToUse.englishTitle,
        romajiTitle: animeToUse.romajiTitle,
        mainPicture: animeToUse.mainPicture,
        numEpisodesWatched: animeToUse.numEpisodesWatched ?? 0,
        numTotalEpisodes: animeToUse.numTotalEpisodes,
        currentList: animeToUse.currentList,
        globalScore: animeToUse.globalScore,
        mediaType: animeToUse.mediaType,
        airingStatus: animeToUse.airingStatus,
        start_date: animeToUse.start_date,
        end_date: animeToUse.end_date,
        rank: animeToUse.rank,
        inList: animeToUse.inList,
        studios: animeToUse.studios,
        studio: animeToUse.studio,
        score: animeToUse.score,
        relatedAnime: relatedAnime,
        genres: fallbackGenres,
        members: animeToUse.members,
        source: animeToUse.source,
        malId: animeToUse.malId,
      );

      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => AnimeDetailsScreen(
            anime: animeWithRelated,
            episodeLength: episodeLength,
            synopsis: synopsis,
            animeCategory: animeWithRelated.displayListName,
          ),
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final filteredList = _filteredAnimeList;

    return Scaffold(
      backgroundColor: const Color(0xFF0D1117),
      appBar: AppBar(
        iconTheme: const IconThemeData(
          color: Colors.white,
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              widget.studioName,
              style: TextStyle(
                color: Colors.white,
                fontStyle: FontStyle.italic,
                fontSize: MediaQuery.sizeOf(context).width / 18,
              ),
            ),
          ],
        ),
        backgroundColor: const Color.fromARGB(255, 0, 0, 0),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(45),
          child: Container(
            height: 45,
            margin: const EdgeInsets.only(bottom: 8),
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              itemCount: _categories.length,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              itemBuilder: (context, index) {
                final category = _categories[index];
                final isSelected = _selectedCategory == category;
                final displayText = _getCategoryDisplayText(category);

                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: FilterChip(
                    label: Text(
                      displayText,
                      style: TextStyle(
                        color: isSelected ? Colors.white : Colors.black87,
                        fontWeight: isSelected
                            ? FontWeight.bold
                            : FontWeight.normal,
                      ),
                    ),
                    selected: isSelected,
                    onSelected: (_) {
                      safeSetState(() {
                        _selectedCategory = category;
                      });
                    },
                    backgroundColor: Colors.grey.shade200,
                    selectedColor: darkBlue,
                    checkmarkColor: Colors.white,
                  ),
                );
              },
            ),
          ),
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _errorMessage != null
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.error_outline,
                    size: 64,
                    color: Colors.red,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    _errorMessage!,
                    style: const TextStyle(color: Colors.white),
                    textAlign: TextAlign.center,
                  ),
                  if (_debugInfo != null)
                    Padding(
                      padding: const EdgeInsets.all(8.0),
                      child: Text(
                        _debugInfo!,
                        style: const TextStyle(
                          color: Colors.white54,
                          fontSize: 10,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  const SizedBox(height: 16),
                  ElevatedButton(
                    onPressed: () {
                      safeSetState(() {
                        _studioId = null;
                        _isLoading = true;
                        _errorMessage = null;
                        _debugInfo = null;
                        _isLoadingComplete = false;
                        _currentPage = 1;
                      });
                      _fetchStudioAnime();
                    },
                    child: const Text('Retry'),
                  ),
                ],
              ),
            )
          : filteredList.isEmpty
          ? Center(
              child: Text(
                _selectedCategory == 'All'
                    ? "No anime found"
                    : "No $_selectedCategory anime found",
                style: const TextStyle(color: Colors.white),
              ),
            )
          : GridView.builder(
              controller: _scrollController,
              padding: const EdgeInsets.all(16),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                childAspectRatio: 0.65,
                crossAxisSpacing: 12,
                mainAxisSpacing: 16,
              ),
              itemCount: filteredList.length + (_isLoadingMore ? 1 : 0),
              itemBuilder: (context, index) {
                if (index == filteredList.length && _isLoadingMore) {
                  return const Center(
                    child: Padding(
                      padding: EdgeInsets.all(16.0),
                      child: CircularProgressIndicator(),
                    ),
                  );
                }

                final anime = filteredList[index];

                return GestureDetector(
                  onTap: () => _navigateToAnimeDetails(anime),
                  child: Card(
                    elevation: 4,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(13),
                    ),
                    clipBehavior: Clip.hardEdge,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          child:
                              anime.mainPicture['large'] != null &&
                                  (anime.mainPicture['large'] as String)
                                      .isNotEmpty
                              ? Image.network(
                                  anime.mainPicture['large'] as String,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, _, _) => Container(
                                    color: Colors.grey[800],
                                    child: const Icon(
                                      Icons.movie,
                                      size: 50,
                                      color: Colors.white54,
                                    ),
                                  ),
                                )
                              : Container(
                                  color: Colors.grey[800],
                                  child: const Icon(
                                    Icons.movie,
                                    size: 50,
                                    color: Colors.white54,
                                  ),
                                ),
                        ),
                        Padding(
                          padding: const EdgeInsets.all(8.0),
                          child: Text(
                            anime.englishTitle,
                            textAlign: TextAlign.center,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color: Color.fromARGB(255, 0, 0, 0),
                            ),
                          ),
                        ),
                        if (anime.inList)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 6),
                            child: Center(
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: _getListColor(anime.currentList),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Text(
                                  anime.displayListName,
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize:
                                        MediaQuery.sizeOf(context).width / 28,
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }
}
