import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:mini_mal/models/anime.dart';
import 'package:mini_mal/screens/anime_details_screen.dart';
import 'package:mini_mal/providers/animeListProvider.dart';
import 'package:provider/provider.dart';
import 'package:mini_mal/utils/navigation_mixin.dart';

class SeasonalScreen extends StatefulWidget {
  const SeasonalScreen({super.key});

  @override
  State<SeasonalScreen> createState() => _SeasonalScreenState();
}

class _SeasonalScreenState extends State<SeasonalScreen> with NavigationMixin {
  List<Anime> _animeList = [];
  bool _isLoading = true;
  bool _isLoadingMore = false;
  String? _errorMessage;
  final ScrollController _scrollController = ScrollController();
  static const Color darkBlue = Color(0xFF0469FC);
  static const Color lightBlue = Color(0xFF00D6FF);

  // Pagination variables
  String? _nextPageUrl;
  bool _hasMorePages = true;

  // Filter variables
  int _selectedYear = DateTime.now().year;
  String _selectedSeason = 'winter';

  // Dynamic categories based on available media types
  List<String> _categories = ['TV'];
  String _selectedCategory = 'TV';

  // Sort options
  String _sortBy = 'popularity';
  final List<String> _sortOptions = ['popularity', 'score', 'title'];

  // Available years from 1962 to current year + 1 (reversed so newest shows first)
  List<int> get _availableYears {
    final List<int> years = [];
    for (int i = DateTime.now().year + 1; i >= 1962; i--) {
      years.add(i);
    }
    return years;
  }

  // Available seasons
  final List<String> _seasons = ['winter', 'spring', 'summer', 'fall'];

  List<Anime> get _filteredAnimeList {
    final filtered = _animeList.where((anime) {
      final mediaType = anime.mediaType ?? '';
      final formattedMediaType = _formatMediaTypeForCategory(mediaType);
      return formattedMediaType == _selectedCategory;
    }).toList();

    return filtered;
  }

  int _getCategoryCount(String category) {
    return _animeList.where((anime) {
      final mediaType = anime.mediaType ?? '';
      final formattedMediaType = _formatMediaTypeForCategory(mediaType);
      return formattedMediaType == category;
    }).length;
  }

  void _updateCategoriesFromAnimeList() {
    final Set<String> mediaTypes = {};

    for (final anime in _animeList) {
      if (anime.mediaType != null && anime.mediaType!.isNotEmpty) {
        final formattedType = _formatMediaTypeForCategory(anime.mediaType!);
        mediaTypes.add(formattedType);
      }
    }

    List<String> newCategories = mediaTypes.toList();

    // Priority order for common categories
    final List<String> priorityOrder = [
      'TV',
      'TV Special',
      'Movie',
      'OVA',
      'ONA',
      'Special',
      'Music',
    ];

    // Sort by priority order first, then alphabetically for the rest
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

  String _getCurrentSeason() {
    final now = DateTime.now();
    if (now.month >= 1 && now.month <= 3) return 'winter';
    if (now.month >= 4 && now.month <= 6) return 'spring';
    if (now.month >= 7 && now.month <= 9) return 'summer';
    return 'fall';
  }

  String _getSeasonDisplayName(String season) {
    switch (season) {
      case 'winter':
        return 'Winter';
      case 'spring':
        return 'Spring';
      case 'summer':
        return 'Summer';
      case 'fall':
        return 'Fall';
      default:
        return season;
    }
  }

  void _sortAnimeList() {
    final sortedList = List<Anime>.from(_animeList);

    switch (_sortBy) {
      case 'popularity':
        // Sort by members (most members first = most popular)
        sortedList.sort((a, b) {
          final membersA = a.members ?? 0;
          final membersB = b.members ?? 0;
          return membersB.compareTo(membersA); // Descending order
        });
        break;
      case 'score':
        sortedList.sort((a, b) {
          final scoreA = a.globalScore ?? 0;
          final scoreB = b.globalScore ?? 0;
          return scoreB.compareTo(scoreA);
        });
        break;
      case 'title':
        sortedList.sort(
          (a, b) => a.englishTitle.toLowerCase().compareTo(
            b.englishTitle.toLowerCase(),
          ),
        );
        break;
    }

    if (mounted) {
      setState(() {
        _animeList = sortedList;
      });
    }
  }

  void _showSortOptionsDialog() {
    String tempSort = _sortBy;

    showDialog(
      context: context,
      barrierDismissible: true,
      builder: (BuildContext dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text(
                'Sort Seasonal Anime By',
                style: TextStyle(color: Colors.white),
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  RadioListTile<String>(
                    value: 'popularity',
                    groupValue: tempSort,
                    title: const Text(
                      'Popularity (Members)',
                      style: TextStyle(color: Colors.white),
                    ),
                    activeColor: Colors.blueAccent,
                    onChanged: (String? value) {
                      if (value != null) {
                        setDialogState(() {
                          tempSort = value;
                        });
                      }
                    },
                  ),
                  RadioListTile<String>(
                    value: 'score',
                    groupValue: tempSort,
                    title: const Text(
                      'Score',
                      style: TextStyle(color: Colors.white),
                    ),
                    activeColor: darkBlue,
                    onChanged: (String? value) {
                      if (value != null) {
                        setDialogState(() {
                          tempSort = value;
                        });
                      }
                    },
                  ),
                  RadioListTile<String>(
                    value: 'title',
                    groupValue: tempSort,
                    title: const Text(
                      'Title',
                      style: TextStyle(color: Colors.white),
                    ),
                    activeColor: darkBlue,
                    onChanged: (String? value) {
                      if (value != null) {
                        setDialogState(() {
                          tempSort = value;
                        });
                      }
                    },
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () {
                    Navigator.pop(dialogContext);
                  },
                  child: const Text(
                    'Cancel',
                    style: TextStyle(color: Colors.white70),
                  ),
                ),
                ElevatedButton(
                  onPressed: () {
                    setState(() {
                      _sortBy = tempSort;
                    });
                    _sortAnimeList();
                    Navigator.pop(dialogContext);
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: darkBlue,
                    foregroundColor: Colors.white,
                  ),
                  child: const Text('Apply'),
                ),
              ],
              backgroundColor: const Color.fromARGB(255, 0, 0, 0),
            );
          },
        );
      },
    );
  }

  void _showFilterDialog() {
    int tempYear = _selectedYear;
    String tempSeason = _selectedSeason;

    showDialog(
      context: context,
      barrierDismissible: true,
      builder: (BuildContext dialogContext) {
        final yearScrollController = ScrollController();

        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text(
                'Filter Seasonal Anime',
                style: TextStyle(color: Colors.white),
              ),
              content: SizedBox(
                width: double.maxFinite,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Year',
                        style: TextStyle(
                          color: Colors.white70,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 12),

                      // Horizontal Year Scroller
                      SizedBox(
                        height: 50,
                        child: ListView.builder(
                          scrollDirection: Axis.horizontal,
                          shrinkWrap: true,
                          controller: yearScrollController,
                          itemCount: _availableYears.length,
                          itemBuilder: (context, index) {
                            final year = _availableYears[index];
                            final isSelected = year == tempYear;

                            return GestureDetector(
                              onTap: () {
                                setDialogState(() {
                                  tempYear = year;
                                });
                              },
                              child: Container(
                                margin: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                ),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 20,
                                  vertical: 12,
                                ),
                                decoration: BoxDecoration(
                                  color: isSelected
                                      ? Colors.blueAccent
                                      : Colors.grey[800],
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Text(
                                  year.toString(),
                                  style: TextStyle(
                                    color: isSelected
                                        ? Colors.white
                                        : Colors.white70,
                                    fontWeight: isSelected
                                        ? FontWeight.bold
                                        : FontWeight.normal,
                                    fontSize: 16,
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),

                      const SizedBox(height: 24),

                      const Text(
                        'Season',
                        style: TextStyle(
                          color: Colors.white70,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 12),

                      // 2x2 Season Grid
                      GridView.count(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        crossAxisCount: 2,
                        mainAxisSpacing: 5,
                        crossAxisSpacing: 5,
                        childAspectRatio: 2.2,
                        children: _seasons.map((season) {
                          final isSelected = tempSeason == season;
                          final displayName = _getSeasonDisplayName(season);

                          return GestureDetector(
                            onTap: () {
                              setDialogState(() {
                                tempSeason = season;
                              });
                            },
                            child: Container(
                              decoration: BoxDecoration(
                                color: isSelected
                                    ? Colors.blueAccent
                                    : Colors.grey[800],
                                borderRadius: BorderRadius.circular(5),
                              ),
                              alignment: Alignment.center,
                              child: Text(
                                displayName,
                                style: TextStyle(
                                  color: isSelected
                                      ? Colors.white
                                      : Colors.white70,
                                  fontWeight: isSelected
                                      ? FontWeight.bold
                                      : FontWeight.w500,
                                  fontSize: 16,
                                ),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text(
                    'Cancel',
                    style: TextStyle(color: Colors.white70),
                  ),
                ),
                ElevatedButton(
                  onPressed: () {
                    if (mounted) {
                      setState(() {
                        _selectedYear = tempYear;
                        _selectedSeason = tempSeason;
                      });
                    }
                    Navigator.pop(dialogContext);
                    _resetAndFetchSeasonalAnime();
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.blueAccent,
                    foregroundColor: Colors.white,
                  ),
                  child: const Text('Apply'),
                ),
              ],
              backgroundColor: const Color(0xFF1E1E1E),
            );
          },
        );
      },
    );
  }

  void _setupScrollListener() {
    _scrollController.addListener(() {
      if (_scrollController.position.pixels >=
              _scrollController.position.maxScrollExtent - 200 &&
          !_isLoadingMore &&
          _hasMorePages &&
          !_isLoading) {
        _loadMoreSeasonalAnime();
      }
    });
  }

  Future<void> _resetAndFetchSeasonalAnime() async {
    _nextPageUrl = null;
    _hasMorePages = true;
    await _fetchSeasonalAnime(resetList: true);
  }

  Future<void> _fetchSeasonalAnime({bool resetList = true}) async {
    if (mounted) {
      setState(() {
        if (resetList) {
          _isLoading = true;
          _animeList = [];
        }
        _errorMessage = null;
      });
    }

    try {
      final String? accessToken = await const FlutterSecureStorage().read(
        key: 'access_token',
      );
      if (accessToken == null || accessToken.isEmpty) {
        if (mounted) {
          setState(() {
            _errorMessage = 'Please log in to view seasonal anime';
            _isLoading = false;
          });
        }
        return;
      }

      final provider = Provider.of<Animelistprovider>(context, listen: false);
      final bool showNSFW = provider.showNSFW;

      Uri url;
      if (!resetList && _nextPageUrl != null) {
        url = Uri.parse(_nextPageUrl!);
      } else {
        url = Uri.https(
          'api.myanimelist.net',
          '/v2/anime/season/$_selectedYear/$_selectedSeason',
          {
            'limit': '500',
            'fields':
                'id,title,main_picture,num_episodes,alternative_titles,mean,rank,media_type,status,start_date,end_date,studios,genres,nsfw,num_list_users',
            'nsfw': showNSFW ? 'true' : 'false',
          },
        );
      }

      debugPrint('Fetching seasonal anime: $url');

      final response = await http.get(
        url,
        headers: {'Authorization': 'Bearer $accessToken'},
      );

      if (!mounted) return;

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        final List<dynamic> animeData = data['data'] ?? [];

        final pagination = data['pagination'] as Map<String, dynamic>?;
        final nextPage = pagination?['next'] as String?;

        if (mounted) {
          setState(() {
            _nextPageUrl = nextPage;
            _hasMorePages = nextPage != null && nextPage.isNotEmpty;
          });
        }

        final List<Anime> newAnimeList = [];

        for (final item in animeData) {
          final node = item['node'] as Map<String, dynamic>;

          final isNsfw = node['nsfw'] == true;
          if (isNsfw && !showNSFW) continue;

          final animeId = node['id'] as int;

          final dynamic meanValue = node['mean'];
          final double? globalScore = meanValue != null
              ? (meanValue is int ? meanValue.toDouble() : meanValue as double)
              : null;

          final rawMediaType = node['media_type'] as String?;
          final startDate = node['start_date'] as String?;
          final endDate = node['end_date'] as String?;
          final rank = node['rank'] as int?;
          final airingStatus = node['status'] as String?;
          final members = node['num_list_users'] as int?;

          final alt = node['alternative_titles'] as Map<String, dynamic>?;
          final englishTitle = alt != null ? alt['en'] as String? : null;
          String displayTitle =
              (englishTitle != null && englishTitle.isNotEmpty)
              ? englishTitle
              : (node['title'] as String? ?? 'Unknown Title');

          final existingAnime = provider.getAnimeById(animeId);
          debugPrint(
            '🔄 Anime: $displayTitle, existingAnime: ${existingAnime != null}, inList: ${existingAnime != null}',
          );

          Map<String, dynamic> mainPicture = {};
          final mainPic = node['main_picture'] as Map<String, dynamic>?;
          if (mainPic != null) {
            mainPicture = {
              'large': mainPic['large'] ?? '',
              'medium': mainPic['medium'] ?? '',
            };
          }

          final studios = node['studios'] as List<dynamic>?;
          final mainStudio = studios != null && studios.isNotEmpty
              ? studios[0]['name'] as String
              : null;

          final genres = node['genres'] as List<dynamic>?;
          List<Map<String, dynamic>> genreMaps = [];
          if (genres != null) {
            for (final genre in genres) {
              if (genre is Map<String, dynamic>) {
                genreMaps.add(genre);
              }
            }
          }

          newAnimeList.add(
            Anime(
              id: animeId,
              englishTitle: displayTitle,
              mainPicture: mainPicture,
              numEpisodesWatched: existingAnime?.numEpisodesWatched ?? 0,
              numTotalEpisodes: node['episodes'] as int?,
              currentList: existingAnime?.currentList,
              globalScore: globalScore,
              mediaType: rawMediaType,
              airingStatus: airingStatus,
              start_date: startDate,
              end_date: endDate,
              rank: rank,
              inList: existingAnime != null,
              studio: mainStudio,
              genres: genreMaps,
              members: members,
            ),
          );
        }

        if (mounted) {
          setState(() {
            if (resetList) {
              _animeList = newAnimeList;
            } else {
              _animeList.addAll(newAnimeList);
            }
            _isLoading = false;
            _isLoadingMore = false;
          });
        }

        _updateCategoriesFromAnimeList();
        _sortAnimeList();

        debugPrint('Loaded ${_animeList.length} seasonal anime total');

        if (resetList && _hasMorePages && mounted) {
          await _loadMoreSeasonalAnime();
        }
      } else if (response.statusCode == 404) {
        if (mounted) {
          setState(() {
            _errorMessage = 'No seasonal anime found';
            _isLoading = false;
            _isLoadingMore = false;
          });
        }
      } else {
        if (mounted) {
          setState(() {
            _errorMessage =
                "Failed to fetch seasonal anime. HTTP ${response.statusCode}";
            _isLoading = false;
            _isLoadingMore = false;
          });
        }
      }
    } catch (e) {
      debugPrint('Error: $e');
      if (mounted) {
        setState(() {
          _errorMessage = "Error: ${e.toString()}";
          _isLoading = false;
          _isLoadingMore = false;
        });
      }
    }
  }

  // Refresh function for pull-to-refresh
  Future<void> _refreshSeasonalAnime() async {
    await _resetAndFetchSeasonalAnime();
  }

  Future<void> _loadMoreSeasonalAnime() async {
    if (_isLoadingMore || !_hasMorePages || _isLoading) return;

    if (mounted) {
      setState(() {
        _isLoadingMore = true;
      });
    }

    await _fetchSeasonalAnime(resetList: false);
  }

  @override
  void initState() {
    super.initState();
    _selectedSeason = _getCurrentSeason();
    _resetAndFetchSeasonalAnime();
    _setupScrollListener();

    // Add listener to update local list without API call
    // Add listener to update local list without API call
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final provider = Provider.of<Animelistprovider>(context, listen: false);
      provider.addListener(() {
        debugPrint('🔄 Provider changed - updating Seasonal screen');
        if (mounted) {
          setState(() {
            for (int i = 0; i < _animeList.length; i++) {
              final anime = _animeList[i];
              final existingAnime = provider.getAnimeById(anime.id);
              debugPrint(
                '📊 Anime: ${anime.englishTitle}, existingAnime: ${existingAnime != null}, current inList: ${anime.inList}',
              );

              if (existingAnime == null && anime.inList) {
                // Anime was removed from list
                debugPrint('🗑️ Removing tag for: ${anime.englishTitle}');
                _animeList[i] = Anime(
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
                  studios: anime.studios,
                  studio: anime.studio,
                  genres: anime.genres,
                  members: anime.members,
                );
              } else if (existingAnime != null && !anime.inList) {
                // Anime was added to list
                debugPrint('✅ Adding tag for: ${anime.englishTitle}');
                _animeList[i] = Anime(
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
                  studios: anime.studios,
                  studio: anime.studio,
                  genres: anime.genres,
                  members: anime.members,
                );
              } else if (existingAnime != null &&
                  anime.inList &&
                  existingAnime.currentList != anime.currentList) {
                // Anime status changed (e.g., from Plan to Watch to Watching)
                debugPrint(
                  '🔄 Updating status for: ${anime.englishTitle} from ${anime.currentList} to ${existingAnime.currentList}',
                );
                _animeList[i] = Anime(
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
                  studios: anime.studios,
                  studio: anime.studio,
                  genres: anime.genres,
                  members: anime.members,
                );
              }
            }
          });
        }
      });
    });
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _navigateToAnimeDetails(Anime lightweightAnime) async {
    await navigateOnce(() async {
      final provider = Provider.of<Animelistprovider>(
        context,
        listen: false,
      );

      // Show loading indicator
      if (mounted) {
        showDialog(
          context: context,
          barrierDismissible: false,
          builder: (context) => const Center(
            child: CircularProgressIndicator(),
          ),
        );
      }

      // Check if anime is already in user's list with complete data
      final existingAnime = provider.getAnimeById(lightweightAnime.id);

      String? episodeLength;
      String synopsis;
      List<RelatedAnime> relatedAnime;
      Anime finalAnime;

      if (existingAnime != null && existingAnime.inList) {
        // Use the existing anime from provider (has correct episodes watched)
        finalAnime = existingAnime;
        episodeLength = await provider.fetchEpisodeLengthJikan(
          lightweightAnime.id,
        );
        synopsis =
            await provider.fetchSynopsis(lightweightAnime.id) ??
            'No synopsis available';
        relatedAnime = await provider.fetchRelatedAnimeMAL(lightweightAnime.id);
      } else {
        // Fetch complete details for anime not in list
        episodeLength = await provider.fetchEpisodeLengthJikan(
          lightweightAnime.id,
        );
        synopsis =
            await provider.fetchSynopsis(lightweightAnime.id) ??
            'No synopsis available';
        relatedAnime = await provider.fetchRelatedAnimeMAL(lightweightAnime.id);
        final completeAnime = await provider.fetchSingleAnimeDetails(
          lightweightAnime.id,
        );
        finalAnime = completeAnime ?? lightweightAnime;
      }

      // Dismiss loading dialog
      if (mounted && Navigator.canPop(context)) {
        Navigator.pop(context);
      }

      if (!mounted) return;

      // Ensure genres are properly set
      final hasGenres = finalAnime.genres.isNotEmpty;
      final fallbackGenres = (!hasGenres && lightweightAnime.genres.isNotEmpty)
          ? lightweightAnime.genres
          : finalAnime.genres;

      final animeWithRelated = Anime(
        id: finalAnime.id,
        englishTitle: finalAnime.englishTitle,
        romajiTitle: finalAnime.romajiTitle,
        mainPicture: finalAnime.mainPicture,
        numEpisodesWatched: finalAnime.numEpisodesWatched,
        numTotalEpisodes: finalAnime.numTotalEpisodes,
        currentList: finalAnime.currentList,
        globalScore: finalAnime.globalScore,
        mediaType: finalAnime.mediaType,
        airingStatus: finalAnime.airingStatus,
        start_date: finalAnime.start_date,
        end_date: finalAnime.end_date,
        rank: finalAnime.rank,
        inList: finalAnime.inList,
        studios: finalAnime.studios,
        studio: finalAnime.studio,
        score: finalAnime.score,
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
    debugPrint(
      '🏗️ Seasonal screen building, _animeList length: ${_animeList.length}',
    );
    final filteredList = _filteredAnimeList;
    final seasonDisplay = _getSeasonDisplayName(_selectedSeason);
    final showLoadingMore = _isLoadingMore && !_isLoading;

    return Scaffold(
      backgroundColor: const Color(0xFF0D1117),
      appBar: AppBar(
        iconTheme: const IconThemeData(color: Colors.white),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          '$seasonDisplay $_selectedYear',
          style: TextStyle(
            color: Colors.white,
            fontStyle: FontStyle.italic,
            fontSize: MediaQuery.sizeOf(context).width / 18,
          ),
        ),
        backgroundColor: const Color.fromARGB(255, 0, 0, 0),
        actions: [
          IconButton(
            icon: const Icon(Icons.filter_alt, color: Colors.white),
            onPressed: _showFilterDialog,
            tooltip: 'Filter by year and season',
          ),
          IconButton(
            icon: const Icon(Icons.sort, color: Colors.white),
            onPressed: _showSortOptionsDialog,
            tooltip: 'Sort by',
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _refreshSeasonalAnime,
        color: Colors.blueAccent,
        backgroundColor: const Color(0xFF161B22),
        child: _isLoading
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
                    const SizedBox(height: 16),
                    ElevatedButton(
                      onPressed: _resetAndFetchSeasonalAnime,
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              )
            : Column(
                children: [
                  if (_categories.isNotEmpty)
                    Container(
                      height: 50,
                      margin: const EdgeInsets.only(top: 8),
                      child: ListView.builder(
                        scrollDirection: Axis.horizontal,
                        itemCount: _categories.length,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        itemBuilder: (context, index) {
                          final category = _categories[index];
                          final isSelected = _selectedCategory == category;
                          final count = _getCategoryCount(category);

                          return Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            child: FilterChip(
                              label: Text(
                                count > 0 ? '$category ($count)' : category,
                                style: TextStyle(
                                  color: isSelected
                                      ? Colors.white
                                      : Colors.white70,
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
                              backgroundColor: const Color(0xFF1A1A1A),
                              selectedColor: darkBlue,
                              elevation: 0,
                              pressElevation: 0,
                              side: BorderSide.none,
                            ),
                          );
                        },
                      ),
                    ),
                  Expanded(
                    child: filteredList.isEmpty
                        ? Center(
                            child: Text(
                              "No $_selectedCategory anime found for $seasonDisplay $_selectedYear",
                              style: const TextStyle(color: Colors.white),
                            ),
                          )
                        : NotificationListener<ScrollNotification>(
                            onNotification: (scrollInfo) {
                              if (!_isLoadingMore &&
                                  _hasMorePages &&
                                  scrollInfo.metrics.pixels >=
                                      scrollInfo.metrics.maxScrollExtent -
                                          200) {
                                _loadMoreSeasonalAnime();
                              }
                              return false;
                            },
                            child: GridView.builder(
                              controller: _scrollController,
                              padding: const EdgeInsets.all(16),
                              physics: const AlwaysScrollableScrollPhysics(),
                              gridDelegate:
                                  const SliverGridDelegateWithFixedCrossAxisCount(
                                    crossAxisCount: 2,
                                    childAspectRatio: 0.65,
                                    crossAxisSpacing: 12,
                                    mainAxisSpacing: 16,
                                  ),
                              itemCount: showLoadingMore
                                  ? filteredList.length + 1
                                  : filteredList.length,
                              itemBuilder: (context, index) {
                                if (index == filteredList.length &&
                                    showLoadingMore) {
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
                                  child: InkWell(
                                    onTap: () => _navigateToAnimeDetails(anime),
                                    borderRadius: BorderRadius.circular(12),
                                    splashColor: lightBlue,
                                    highlightColor: Colors.white.withValues(
                                      alpha: 0.1,
                                    ),
                                    child: Card(
                                      elevation: 4,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(13),
                                      ),
                                      clipBehavior: Clip.hardEdge,
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.stretch,
                                        children: [
                                          Expanded(
                                            child:
                                                anime.mainPicture != null &&
                                                    anime.mainPicture!['large'] !=
                                                        null
                                                ? Image.network(
                                                    anime.mainPicture!['large']
                                                        as String,
                                                    fit: BoxFit.cover,
                                                    errorBuilder:
                                                        (
                                                          _,
                                                          __,
                                                          ___,
                                                        ) => Container(
                                                          color:
                                                              Colors.grey[800],
                                                          child: const Icon(
                                                            Icons.movie,
                                                            size: 50,
                                                            color:
                                                                Colors.white54,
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
                                                color: Colors.black,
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
                                                        BorderRadius.circular(
                                                          12,
                                                        ),
                                                  ),
                                                  child: Text(
                                                    anime.displayListName,
                                                    style: const TextStyle(
                                                      color: Colors.white,
                                                      fontSize: 14,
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
                  ),
                ],
              ),
      ),
    );
  }
}
