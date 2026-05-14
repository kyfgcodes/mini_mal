// lib/screens/studio_anime_screen.dart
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

  const StudioAnimeScreen({
    super.key,
    required this.studioName,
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
  int _currentPage = 1;
  bool _hasMore = true;
  bool _isLoadingMore = false;
  final ScrollController _scrollController = ScrollController();
  int? _producerId;
  int _totalResults = 0;
  bool _isLoadingComplete = false;

  bool _isDisposed = false;
  Animelistprovider? _provider;

  static const Color darkBlue = Color(0xFF0469FC);
  static const Color lightBlue = Color(0xFF00D6FF);

  // Dynamic categories based on available media types
  List<String> _categories = ['All'];
  String _selectedCategory = 'All';

  // Hardcoded studio IDs for problematic studios
  final Map<String, int> _hardcodedStudioIds = {
    'gainax': 6,
    'toei animation': 18,
    'toei': 18,
    'olm': 28,
    'oriental light and magic': 28,
    'lidenfilms': 839,
    'signal.md': 1278,
    'signal md': 1278,
    'signal-md': 1278,
    'aic': 48,
    'orange': 1109,
    'bones': 4,
    'bones film': 3045,
    'kyoto animation': 2,
    'kyoto animation co., ltd.': 2,
    'madhouse': 11,
    'madhouse inc.': 11,
    'studio ghibli': 21,
    'ghibli': 21,
    'ufotable': 43,
    'wit studio': 858,
    'wit': 858,
    'mappa': 569,
    'a-1 pictures': 56,
    'a1 pictures': 56,
    'cloverworks': 1835,
    'cloverworks inc.': 1835,
    'trigger': 803,
    'studio trigger': 803,
  };

  // Deduplicate anime list by title (keeps the first occurrence)
  List<Anime> _deduplicateAnimeList(List<Anime> list) {
    final seenTitles = <String>{};
    final result = <Anime>[];

    for (final anime in list) {
      final titleLower = anime.englishTitle.toLowerCase();
      if (!seenTitles.contains(titleLower)) {
        seenTitles.add(titleLower);
        result.add(anime);
      } else {
        debugPrint('Removing duplicate: ${anime.englishTitle}');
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

    if (mounted) {
      setState(() {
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
    _fetchStudioId();
    _scrollController.addListener(() {
      if (_scrollController.position.pixels >=
              _scrollController.position.maxScrollExtent - 200 &&
          !_isLoadingMore &&
          _hasMore &&
          _producerId != null) {
        _loadMore();
      }
    });

    // Add listener to update local list without API call
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_isDisposed) {
        // Store reference to provider, don't use Provider.of inside listener
        _provider = Provider.of<Animelistprovider>(context, listen: false);
        _provider!.addListener(_onProviderChanged);
      }
    });
  }

  @override
  void dispose() {
    _isDisposed = true;
    // Safely remove listener using stored provider reference
    if (_provider != null) {
      _provider!.removeListener(_onProviderChanged);
      _provider = null;
    }
    _scrollController.dispose();
    super.dispose();
  }

  void _onProviderChanged() {
    // Don't do anything if the screen is disposed or not mounted
    if (_isDisposed || !mounted) {
      debugPrint(
        '⚠️ Studio screen disposed or not mounted, skipping provider update',
      );
      return;
    }

    debugPrint('🔄 Provider changed - updating Studio screen');

    // Use WidgetsBinding to ensure setState happens after frame
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_isDisposed || !mounted) return;

      try {
        // Use the stored provider reference, DO NOT call Provider.of here
        if (_provider == null) {
          debugPrint('⚠️ Provider reference is null, skipping update');
          return;
        }

        // Create a copy of the anime list to avoid modifying during iteration
        final updatedList = List<Anime>.from(_animeList);
        bool needsUpdate = false;

        for (int i = 0; i < updatedList.length; i++) {
          final anime = updatedList[i];
          final existingAnime = _provider!.getAnimeById(anime.id);

          if (existingAnime == null && anime.inList) {
            // Anime was removed from list
            debugPrint('🗑️ Removing tag for: ${anime.englishTitle}');
            updatedList[i] = Anime(
              id: anime.id,
              englishTitle: anime.englishTitle,
              romajiTitle: anime.romajiTitle,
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
              studio: anime.studio,
              genres: anime.genres,
            );
            needsUpdate = true;
          } else if (existingAnime != null && !anime.inList) {
            // Anime was added to list
            debugPrint('✅ Adding tag for: ${anime.englishTitle}');
            updatedList[i] = Anime(
              id: anime.id,
              englishTitle: anime.englishTitle,
              romajiTitle: anime.romajiTitle,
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
              studio: anime.studio,
              genres: anime.genres,
              score: existingAnime.score,
            );
            needsUpdate = true;
          } else if (existingAnime != null &&
              anime.inList &&
              existingAnime.currentList != anime.currentList) {
            // Anime status changed
            debugPrint(
              '🔄 Updating status for: ${anime.englishTitle} from ${anime.currentList} to ${existingAnime.currentList}',
            );
            updatedList[i] = Anime(
              id: anime.id,
              englishTitle: anime.englishTitle,
              romajiTitle: anime.romajiTitle,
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
              studio: anime.studio,
              genres: anime.genres,
              score: existingAnime.score,
            );
            needsUpdate = true;
          } else if (existingAnime != null &&
              anime.inList &&
              existingAnime.score != anime.score) {
            // Anime score changed
            debugPrint(
              '🔄 Updating score for: ${anime.englishTitle} from ${anime.score} to ${existingAnime.score}',
            );
            updatedList[i] = Anime(
              id: anime.id,
              englishTitle: anime.englishTitle,
              romajiTitle: anime.romajiTitle,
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
              studio: anime.studio,
              genres: anime.genres,
              score: existingAnime.score,
            );
            needsUpdate = true;
          }
        }

        if (needsUpdate && mounted && !_isDisposed) {
          setState(() {
            _animeList = updatedList;
          });
          // Recalculate categories based on updated anime list
          _updateCategoriesFromAnimeList();
        }
      } catch (e) {
        debugPrint('Error updating studio screen from provider: $e');
      }
    });
  }

  Future<List<RelatedAnime>> _fetchRelatedAnime(int animeId) async {
    try {
      final provider = Provider.of<Animelistprovider>(context, listen: false);
      return await provider.fetchRelatedAnimeMAL(animeId);
    } catch (e) {
      debugPrint('Error fetching related anime for $animeId: $e');
      return [];
    }
  }

  Future<void> _fetchStudioId() async {
    try {
      setState(() {
        _debugInfo = 'Searching for studio: ${widget.studioName}';
        _isLoadingComplete = false;
      });

      String lowerStudioName = widget.studioName.toLowerCase().trim();

      if (_hardcodedStudioIds.containsKey(lowerStudioName)) {
        _producerId = _hardcodedStudioIds[lowerStudioName];
        debugPrint(
          'Using hardcoded studio ID for ${widget.studioName}: $_producerId',
        );
        setState(() {
          _debugInfo = 'Using hardcoded ID: $_producerId';
        });
        await _fetchStudioAnime();
        return;
      }

      String encodedStudio = Uri.encodeComponent(widget.studioName);
      final searchUrl = Uri.parse(
        'https://api.jikan.moe/v4/producers?q=$encodedStudio&limit=10',
      );

      debugPrint('Searching for studio: $searchUrl');
      setState(() {
        _debugInfo = 'Searching Jikan API: $searchUrl';
      });

      final response = await http.get(searchUrl);

      debugPrint('Search response status: ${response.statusCode}');
      setState(() {
        _debugInfo = 'Response status: ${response.statusCode}';
      });

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        final List<dynamic> producers = data['data'] ?? [];

        debugPrint('Found ${producers.length} potential matches');
        setState(() {
          _debugInfo = 'Found ${producers.length} potential matches';
        });

        if (producers.isNotEmpty) {
          for (final producer in producers) {
            final name = producer['name'] as String?;
            final id = producer['mal_id'] as int?;
            debugPrint('  - $name (ID: $id)');
          }

          int? bestMatchId;
          String? bestMatchName;

          for (final producer in producers) {
            final name = producer['name'] as String?;
            if (name != null &&
                name.toLowerCase() == widget.studioName.toLowerCase()) {
              bestMatchId = producer['mal_id'] as int?;
              bestMatchName = name;
              debugPrint(
                'Exact match found: $bestMatchName (ID: $bestMatchId)',
              );
              break;
            }
          }

          if (bestMatchId == null) {
            for (final producer in producers) {
              final name = producer['name'] as String?;
              if (name != null &&
                  name.toLowerCase().contains(
                    widget.studioName.toLowerCase(),
                  )) {
                bestMatchId = producer['mal_id'] as int?;
                bestMatchName = name;
                debugPrint(
                  'Partial match found: $bestMatchName (ID: $bestMatchId)',
                );
                break;
              }
            }
          }

          if (bestMatchId == null && producers.isNotEmpty) {
            bestMatchId = producers[0]['mal_id'] as int?;
            bestMatchName = producers[0]['name'] as String?;
            debugPrint('Using first result: $bestMatchName (ID: $bestMatchId)');
          }

          if (bestMatchId != null) {
            debugPrint('Selected studio: $bestMatchName (ID: $bestMatchId)');
            setState(() {
              _producerId = bestMatchId;
              _debugInfo = 'Selected: $bestMatchName (ID: $bestMatchId)';
            });
            await _fetchStudioAnime();
          } else {
            setState(() {
              _errorMessage = "Studio '${widget.studioName}' not found.";
              _debugInfo = 'No valid studio ID found';
              _isLoading = false;
              _isLoadingComplete = true;
            });
          }
        } else {
          setState(() {
            _errorMessage = "Studio '${widget.studioName}' not found.";
            _debugInfo = 'No producers found in API response';
            _isLoading = false;
            _isLoadingComplete = true;
          });
        }
      } else {
        debugPrint('HTTP Error: ${response.statusCode} - ${response.body}');
        setState(() {
          _errorMessage = "Failed to find studio. Please try again.";
          _debugInfo =
              'HTTP ${response.statusCode}: ${response.body.substring(0, 200)}';
          _isLoading = false;
          _isLoadingComplete = true;
        });
      }
    } catch (e) {
      debugPrint('Error finding studio: $e');
      setState(() {
        _errorMessage = "Error finding studio: ${e.toString()}";
        _debugInfo = 'Exception: $e';
        _isLoading = false;
        _isLoadingComplete = true;
      });
    }
  }

  bool _shouldFilterNSFW(Anime anime, bool showNSFW) {
    if (showNSFW) return false; // If NSFW is enabled, show everything

    // Common NSFW genre names to filter
    final List<String> nsfwGenres = [
      'Hentai',
      'Ecchi',
      'Erotica',
      'Adult',
      'NSFW',
      'Yuri',
      'Yaoi',
    ];

    // Check anime title for NSFW indicators (optional)
    final String titleLower = anime.englishTitle.toLowerCase();
    final List<String> nsfwTitleKeywords = [
      'hentai',
      'ecchi',
      'adult',
      '18+',
      'nsfw',
    ];

    // Check genres if available
    if (anime.genres != null && anime.genres!.isNotEmpty) {
      for (final genre in anime.genres!) {
        final genreName = genre['name']?.toString().toLowerCase() ?? '';
        if (nsfwGenres.any((g) => genreName.contains(g.toLowerCase()))) {
          debugPrint(
            '🔞 Filtering NSFW anime: ${anime.englishTitle} (Genre: $genreName)',
          );
          return true;
        }
      }
    }

    // Check media type (filter hentai)
    if (anime.mediaType?.toLowerCase() == 'hentai') {
      debugPrint('🔞 Filtering Hentai anime: ${anime.englishTitle}');
      return true;
    }

    // Optional: Check title for NSFW keywords
    if (nsfwTitleKeywords.any((kw) => titleLower.contains(kw))) {
      debugPrint('🔞 Filtering NSFW anime by title: ${anime.englishTitle}');
      return true;
    }

    return false;
  }

  Future<void> _fetchStudioAnime({bool isLoadMore = false}) async {
    if (_producerId == null) return;

    // Get NSFW preference from provider
    final provider = Provider.of<Animelistprovider>(context, listen: false);
    final bool showNSFW = provider.showNSFW;

    setState(() {
      _isLoading = true;
      _errorMessage = null;
      _currentPage = 1;
      _animeList = [];
      _totalResults = 0;
      _isLoadingComplete = false;
    });

    try {
      List<Anime> allAnime = [];
      Set<String> existingTitles = {};
      int page = 1;
      bool hasMore = true;
      bool firstPageLoaded = false;
      int totalJikanPages = 0;
      int maxJikanPages = 10;
      int nsfwFilteredCount = 0; // Track filtered count

      setState(() {
        _debugInfo =
            'Fetching from Jikan API... (NSFW: ${showNSFW ? "ON" : "OFF"} )';
      });

      // Fetch from Jikan with NSFW filtering
      while (hasMore && page <= maxJikanPages) {
        final url = Uri.parse(
          'https://api.jikan.moe/v4/anime?producer=${_producerId}&page=$page&limit=25&order_by=start_date&sort=desc',
        );

        debugPrint('Fetching page $page from Jikan: $url');

        if (!firstPageLoaded) {
          setState(() {
            _debugInfo =
                'Fetching Jikan page $page... (NSFW filter: ${showNSFW ? "OFF" : "ON"} )';
          });
        }

        final response = await http.get(url);

        if (response.statusCode == 200) {
          final data = json.decode(response.body);
          final List<dynamic> animeData = data['data'] ?? [];
          final pagination = data['pagination'];

          if (animeData.isEmpty) {
            debugPrint('Jikan page $page has no data, stopping');
            hasMore = false;
            break;
          }

          if (pagination != null) {
            hasMore = pagination['has_next_page'] == true;
            debugPrint('Jikan page $page: has_next_page = $hasMore');
          } else {
            hasMore = false;
          }

          final List<Anime> newAnimeList = [];

          for (final item in animeData) {
            final node = item as Map<String, dynamic>;
            final animeId = node['mal_id'] as int;

            final producers = node['producers'] as List<dynamic>?;
            String? mainStudio;
            if (producers != null && producers.isNotEmpty) {
              mainStudio = producers[0]['name'] as String?;
            }

            String title =
                node['title_english'] ?? node['title'] ?? 'Unknown Title';

            // Fetch genres for NSFW filtering
            List<dynamic> genres = node['genres'] ?? [];

            final existingAnime = provider.getAnimeById(animeId);

            Map<String, dynamic> mainPicture = {};
            final images = node['images'] as Map<String, dynamic>?;
            if (images != null) {
              final jpg = images['jpg'] as Map<String, dynamic>?;
              if (jpg != null) {
                mainPicture = {
                  'large': jpg['large_image_url'] ?? '',
                  'medium': jpg['large_image_url'] ?? '',
                };
              }
            }

            final anime = Anime(
              id: animeId,
              englishTitle: title,
              mainPicture: mainPicture,
              numEpisodesWatched: existingAnime?.numEpisodesWatched ?? 0,
              numTotalEpisodes: node['episodes'] as int?,
              currentList: existingAnime?.currentList,
              globalScore: node['score'] != null
                  ? (node['score'] as num).toDouble()
                  : null,
              mediaType: node['type'] as String?,
              airingStatus: null,
              start_date: null,
              end_date: null,
              rank: node['rank'] as int?,
              inList: existingAnime != null,
              studio: mainStudio ?? widget.studioName,
              genres: genres,
              score: existingAnime?.score,
            );

            // Apply NSFW filtering
            if (!_shouldFilterNSFW(anime, showNSFW)) {
              newAnimeList.add(anime);
            } else {
              nsfwFilteredCount++;
            }
          }

          allAnime.addAll(newAnimeList);
          totalJikanPages++;

          if (!firstPageLoaded) {
            firstPageLoaded = true;

            if (pagination != null &&
                pagination['items'] != null &&
                pagination['items']['total'] != null) {
              _totalResults = pagination['items']['total'] as int;
            } else {
              _totalResults = allAnime.length;
            }

            // Deduplicate Jikan results
            final beforeDedup = allAnime.length;
            allAnime = _deduplicateAnimeList(allAnime);
            if (beforeDedup > allAnime.length) {
              debugPrint(
                '🗑️ Jikan had ${beforeDedup - allAnime.length} internal duplicates removed',
              );
            }

            setState(() {
              _animeList = List.from(allAnime);
              _isLoading = false;
              _debugInfo = hasMore
                  ? 'Loading more from Jikan... (page $page of ?) (Filtered: $nsfwFilteredCount NSFW)'
                  : 'Loaded ${allAnime.length} anime from Jikan (Filtered: $nsfwFilteredCount NSFW)';
            });

            _updateCategoriesFromAnimeList();

            if (hasMore && mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    'Loaded ${allAnime.length} anime from Jikan${!showNSFW && nsfwFilteredCount > 0 ? " (${nsfwFilteredCount} NSFW filtered)" : ""}, loading more...',
                  ),
                  duration: const Duration(seconds: 1),
                ),
              );
            }
          } else {
            setState(() {
              _animeList = List.from(allAnime);
              _totalResults = allAnime.length;
              _debugInfo =
                  'Jikan page $page: ${allAnime.length} total (Filtered: $nsfwFilteredCount NSFW), hasMore: $hasMore';
            });
            _updateCategoriesFromAnimeList();
          }

          page++;

          if (hasMore) {
            await Future.delayed(const Duration(milliseconds: 150));
          }
        } else {
          debugPrint('Jikan HTTP Error: ${response.statusCode}');
          hasMore = false;
        }
      }

      debugPrint(
        'Jikan finished. Total pages fetched: $totalJikanPages, Total anime: ${allAnime.length}',
      );

      // Add all Jikan titles to existingTitles for cross-API dedup
      for (final anime in allAnime) {
        existingTitles.add(anime.englishTitle.toLowerCase());
      }

      // Fetch from AniList with native NSFW filtering
      setState(() {
        _debugInfo =
            'Jikan complete (${allAnime.length} anime). Fetching additional anime from AniList... (NSFW filter: ${showNSFW ? "OFF" : "ON"} )';
        _isLoadingMore = true;
      });

      final additionalAnime = await _fetchFromAniList(existingTitles, showNSFW);

      if (additionalAnime.isNotEmpty) {
        int newCount = 0;
        for (final anime in additionalAnime) {
          if (!existingTitles.contains(anime.englishTitle.toLowerCase())) {
            allAnime.add(anime);
            existingTitles.add(anime.englishTitle.toLowerCase());
            newCount++;
          } else {
            debugPrint(
              'Skipping duplicate from AniList: ${anime.englishTitle}',
            );
          }
        }

        // Final deduplication of the entire list
        final beforeFinalDedup = allAnime.length;
        allAnime = _deduplicateAnimeList(allAnime);
        final finalRemovedCount = beforeFinalDedup - allAnime.length;

        if (finalRemovedCount > 0) {
          debugPrint(
            '🗑️ Final deduplication removed $finalRemovedCount duplicates',
          );
        }

        setState(() {
          _animeList = List.from(allAnime);
          _totalResults = allAnime.length;
          _debugInfo =
              'Total: ${allAnime.length} anime (Jikan: ${allAnime.length - newCount}, AniList: $newCount)${!showNSFW ? " (NSFW filtered)" : ""}';
        });

        _updateCategoriesFromAnimeList();
      }

      // Final update
      if (mounted) {
        setState(() {
          _hasMore = false;
          _isLoadingComplete = true;
          _isLoading = false;
          _isLoadingMore = false;
        });

        String message = '✓ Loaded ${_animeList.length} total anime';
        if (!showNSFW && nsfwFilteredCount > 0) {
          message += ' (${nsfwFilteredCount} NSFW filtered)';
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(message),
            duration: const Duration(seconds: 2),
            backgroundColor: Colors.green,
          ),
        );
      }

      debugPrint('Finished fetching. Total unique anime: ${_animeList.length}');
    } catch (e) {
      debugPrint('Error: $e');
      if (mounted) {
        setState(() {
          _errorMessage = "Error: ${e.toString()}";
          _debugInfo = 'Exception: $e';
          _isLoading = false;
          _isLoadingComplete = true;
          _isLoadingMore = false;
        });
      }
    }
  }

  Future<void> _checkAniListTotal() async {
    try {
      final query = '''
    query(\$studioName: String) {
      Studio(search: \$studioName) {
        name
        media {
          pageInfo {
            total
          }
        }
      }
    }
    ''';

      final variables = {'studioName': widget.studioName};

      final response = await http.post(
        Uri.parse('https://graphql.anilist.co'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({'query': query, 'variables': variables}),
      );

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        final studio = data['data']['Studio'];
        if (studio != null) {
          final total = studio['media']['pageInfo']['total'];
          debugPrint('📊 AniList TOTAL for ${widget.studioName}: $total anime');
        } else {
          debugPrint('📊 Studio "${widget.studioName}" not found on AniList');
        }
      }
    } catch (e) {
      debugPrint('Error checking AniList total: $e');
    }
  }

  Future<List<Anime>> _fetchFromAniList(
    Set<String> existingTitles,
    bool showNSFW,
  ) async {
    List<Anime> anilistAnime = [];

    try {
      final query = '''
query(\$studioName: String, \$page: Int, \$perPage: Int) {
  Studio(search: \$studioName) {
    id
    name
    media(page: \$page, perPage: \$perPage, sort: POPULARITY_DESC) {
      nodes {
        id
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
      }
      pageInfo {
        hasNextPage
        currentPage
        lastPage
        total
      }
    }
  }
}
''';

      int currentPage = 1;
      int perPage = 25;
      bool hasNextPage = true;
      int totalFetched = 0;
      int maxPages = 20;
      int nsfwFilteredCount = 0;

      setState(() {
        _debugInfo =
            'Searching AniList for "${widget.studioName}"... (NSFW: ${showNSFW ? "ON" : "OFF"} )';
      });

      while (hasNextPage && currentPage <= maxPages) {
        final variables = {
          'studioName': widget.studioName,
          'page': currentPage,
          'perPage': perPage,
        };

        debugPrint(
          'Fetching AniList page $currentPage with ${perPage} items per page',
        );

        final response = await http.post(
          Uri.parse('https://graphql.anilist.co'),
          headers: {'Content-Type': 'application/json'},
          body: json.encode({'query': query, 'variables': variables}),
        );

        if (response.statusCode == 200) {
          final data = json.decode(response.body);

          if (data.containsKey('errors')) {
            debugPrint('AniList GraphQL errors: ${data['errors']}');
            break;
          }

          final studioData = data['data']['Studio'];

          if (studioData == null) {
            debugPrint('Studio "${widget.studioName}" not found in AniList');
            break;
          }

          debugPrint(
            'Found AniList studio: ${studioData['name']} (ID: ${studioData['id']})',
          );

          final media = studioData['media'];
          final nodes = media['nodes'] as List<dynamic>;
          final pageInfo = media['pageInfo'];

          hasNextPage = pageInfo['hasNextPage'] ?? false;
          final totalAvailable = pageInfo['total'] ?? 0;

          debugPrint(
            'AniList page $currentPage: Got ${nodes.length} items, Total available: $totalAvailable, Has next page: $hasNextPage',
          );

          if (nodes.isEmpty) {
            debugPrint('No more anime found in AniList');
            break;
          }

          final provider = Provider.of<Animelistprovider>(
            context,
            listen: false,
          );

          for (final node in nodes) {
            // Check the isAdult flag from AniList
            final bool isAdult = node['isAdult'] ?? false;

            // If NSFW is disabled and this is adult content, skip it
            if (!showNSFW && isAdult) {
              nsfwFilteredCount++;
              debugPrint(
                '🔞 Filtering AniList NSFW anime (isAdult=true): ${node['title']['english'] ?? node['title']['romaji']}',
              );
              continue;
            }

            final title = node['title'];
            String displayTitle =
                title['english'] ??
                title['romaji'] ??
                title['native'] ??
                'Unknown Title';

            // Skip duplicate by title
            if (existingTitles.contains(displayTitle.toLowerCase())) {
              debugPrint('Skipping duplicate from AniList: $displayTitle');
              continue;
            }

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

            final existingAnime = provider.getAnimeById(node['id']);

            // Get genres for additional filtering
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

            final anime = Anime(
              id: node['id'],
              englishTitle: displayTitle,
              mainPicture: mainPicture,
              numEpisodesWatched: existingAnime?.numEpisodesWatched ?? 0,
              numTotalEpisodes: node['episodes'],
              currentList: existingAnime?.currentList,
              globalScore: node['averageScore'] != null
                  ? (node['averageScore'] as num).toDouble() / 10.0
                  : null,
              mediaType: _formatAniListMediaType(node['format']),
              airingStatus: airingStatus,
              start_date: startDate,
              end_date: null,
              rank: null,
              inList: existingAnime != null,
              studio: mainStudio,
              genres: genresList,
              score: existingAnime?.score,
            );

            anilistAnime.add(anime);
          }

          totalFetched += nodes.length;
          currentPage++;

          if (mounted) {
            setState(() {
              _debugInfo =
                  'AniList: Loaded $totalFetched / $totalAvailable anime... (Filtered: $nsfwFilteredCount NSFW)';
            });
          }

          if (hasNextPage) {
            await Future.delayed(const Duration(milliseconds: 500));
          }
        } else {
          debugPrint('AniList HTTP Error: ${response.statusCode}');
          debugPrint('Response body: ${response.body}');
          break;
        }
      }

      debugPrint(
        'Fetched ${anilistAnime.length} total anime from AniList (Filtered: $nsfwFilteredCount NSFW)',
      );

      if (mounted && anilistAnime.isNotEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '✓ Loaded ${anilistAnime.length} additional anime from AniList${!showNSFW && nsfwFilteredCount > 0 ? " (${nsfwFilteredCount} NSFW filtered)" : ""}',
            ),
            duration: const Duration(seconds: 2),
            backgroundColor: Colors.blue,
          ),
        );
      }
    } catch (e) {
      debugPrint('Error fetching from AniList: $e');
    }

    return anilistAnime;
  }

  String _formatAniListMediaType(String? format) {
    switch (format?.toUpperCase()) {
      case 'TV':
        return 'TV';
      case 'TV_SHORT':
        return 'TV';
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

    _currentPage++;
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

      // Initialize variables with default values
      String? episodeLength;
      String synopsis = 'No synopsis available';
      List<RelatedAnime> relatedAnime = [];
      Anime? completeAnime;
      bool fetchFailed = false;

      try {
        // Check if anime is already in user's list with complete data
        final existingAnime = provider.getAnimeById(lightweightAnime.id);

        if (existingAnime != null && existingAnime.inList) {
          // Use the existing anime from provider (has correct episodes watched)
          completeAnime = existingAnime;
          episodeLength = await provider.fetchEpisodeLengthJikan(
            lightweightAnime.id,
          );
          final fetchedSynopsis = await provider.fetchSynopsis(
            lightweightAnime.id,
          );
          if (fetchedSynopsis != null) {
            synopsis = fetchedSynopsis;
          }
          relatedAnime = await provider.fetchRelatedAnimeMAL(
            lightweightAnime.id,
          );
        } else {
          // Fetch complete details for anime not in list
          episodeLength = await provider.fetchEpisodeLengthJikan(
            lightweightAnime.id,
          );
          final fetchedSynopsis = await provider.fetchSynopsis(
            lightweightAnime.id,
          );
          if (fetchedSynopsis != null) {
            synopsis = fetchedSynopsis;
          }
          relatedAnime = await provider.fetchRelatedAnimeMAL(
            lightweightAnime.id,
          );
          final fetchedAnime = await provider.fetchSingleAnimeDetails(
            lightweightAnime.id,
          );

          if (fetchedAnime != null) {
            completeAnime = fetchedAnime;
          } else {
            fetchFailed = true;
            completeAnime = lightweightAnime; // Fallback to lightweight anime
          }
        }
      } catch (e) {
        debugPrint('Error fetching anime details: $e');
        fetchFailed = true;
        completeAnime = lightweightAnime; // Fallback to lightweight anime
      }

      // Dismiss the loading dialog
      if (mounted && Navigator.canPop(context)) {
        Navigator.pop(context);
      }

      if (!mounted) return;

      // If fetch failed, show error message but still try to navigate with available data
      if (fetchFailed || completeAnime == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Some details for "${lightweightAnime.englishTitle}" could not be loaded, but basic info is available.',
              style: const TextStyle(color: Colors.white),
            ),
            backgroundColor: Colors.orange.shade700,
            duration: const Duration(seconds: 3),
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
        );

        // Use lightweight anime as fallback
        completeAnime = lightweightAnime;
      }

      // Ensure we have valid anime data
      final animeToUse = completeAnime ?? lightweightAnime;

      // Ensure genres are properly set
      final hasGenres = animeToUse.genres.isNotEmpty;
      final fallbackGenres = (!hasGenres && lightweightAnime.genres.isNotEmpty)
          ? lightweightAnime.genres
          : animeToUse.genres;

      final animeWithRelated = Anime(
        id: animeToUse.id,
        englishTitle: animeToUse.englishTitle,
        romajiTitle: animeToUse.romajiTitle,
        mainPicture: animeToUse.mainPicture,
        numEpisodesWatched: animeToUse.numEpisodesWatched,
        numTotalEpisodes: animeToUse.numTotalEpisodes,
        currentList: animeToUse.currentList,
        globalScore: animeToUse.globalScore,
        mediaType: animeToUse.mediaType,
        airingStatus: animeToUse.airingStatus,
        start_date: animeToUse.start_date,
        end_date: animeToUse.end_date,
        rank: animeToUse.rank,
        inList: animeToUse.inList,
        studio: animeToUse.studio,
        score: animeToUse.score,
        relatedAnime: relatedAnime,
        genres: fallbackGenres,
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
                      setState(() {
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
                      setState(() {
                        _producerId = null;
                        _isLoading = true;
                        _errorMessage = null;
                        _debugInfo = null;
                        _isLoadingComplete = false;
                      });
                      _fetchStudioId();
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
                    : "No ${_selectedCategory} anime found",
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
                              anime.mainPicture != null &&
                                  anime.mainPicture!['large'] != null &&
                                  (anime.mainPicture!['large'] as String)
                                      .isNotEmpty
                              ? Image.network(
                                  anime.mainPicture!['large'] as String,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, __, ___) => Container(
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
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 12,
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
