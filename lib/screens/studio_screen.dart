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

  // Category selection
  String _selectedCategory = 'All';
  final List<String> _categories = [
    'All',
    'TV',
    'Movie',
    'OVA',
    'ONA',
    'Special',
    'Music',
  ];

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

  // Get filtered anime list based on selected category
  List<Anime> get _filteredAnimeList {
    if (_selectedCategory == 'All') {
      return _animeList;
    }
    return _animeList.where((anime) {
      final mediaType = anime.mediaType ?? '';
      return mediaType == _selectedCategory;
    }).toList();
  }

  // Get count for each category
  int _getCategoryCount(String category) {
    if (category == 'All') {
      return _animeList.length;
    }
    return _animeList.where((anime) => anime.mediaType == category).length;
  }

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
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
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
      });

      String lowerStudioName = widget.studioName.toLowerCase().trim();

      // Check if we have a hardcoded ID for this studio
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

      // If not hardcoded, search via Jikan API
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
          // Log all found producers for debugging
          for (final producer in producers) {
            final name = producer['name'] as String?;
            final id = producer['mal_id'] as int?;
            debugPrint('  - $name (ID: $id)');
          }

          int? bestMatchId;
          String? bestMatchName;

          // First try exact match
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

          // If no exact match, try partial match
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

          // If still no match, take the first result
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
            });
          }
        } else {
          setState(() {
            _errorMessage = "Studio '${widget.studioName}' not found.";
            _debugInfo = 'No producers found in API response';
            _isLoading = false;
          });
        }
      } else {
        debugPrint('HTTP Error: ${response.statusCode} - ${response.body}');
        setState(() {
          _errorMessage = "Failed to find studio. Please try again.";
          _debugInfo =
              'HTTP ${response.statusCode}: ${response.body.substring(0, 200)}';
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint('Error finding studio: $e');
      setState(() {
        _errorMessage = "Error finding studio: ${e.toString()}";
        _debugInfo = 'Exception: $e';
        _isLoading = false;
      });
    }
  }

  // lib/screens/studio_anime_screen.dart

  // Replace the existing _fetchStudioAnime method with this:

  Future<void> _fetchStudioAnime({bool isLoadMore = false}) async {
    if (_producerId == null) return;

    setState(() {
      _isLoading = true;
      _errorMessage = null;
      _currentPage = 1;
      _animeList = [];
      _totalResults = 0;
    });

    try {
      List<Anime> allAnime = [];
      int page = 1;
      bool hasMore = true;
      bool firstPageLoaded = false;

      setState(() {
        _debugInfo = 'Fetching page 1...';
      });

      while (hasMore && page <= 10) {
        // Limit to 10 pages max (250 anime)
        final url = Uri.parse(
          'https://api.jikan.moe/v4/anime?producer=${_producerId}&page=$page&limit=25&order_by=start_date&sort=desc',
        );

        debugPrint('Fetching page $page from Jikan: $url');

        if (!firstPageLoaded) {
          setState(() {
            _debugInfo = 'Fetching page $page...';
          });
        }

        final response = await http.get(url);

        if (response.statusCode == 200) {
          final data = json.decode(response.body);
          final List<dynamic> animeData = data['data'] ?? [];
          final pagination = data['pagination'];

          if (animeData.isEmpty) {
            hasMore = false;
            break;
          }

          // Check if there are more pages
          if (pagination != null) {
            hasMore = pagination['has_next_page'] == true;
          } else {
            hasMore = false;
          }

          final Set<int> existingIds = allAnime.map((a) => a.id).toSet();
          int duplicatesSkipped = 0;
          final List<Anime> newAnimeList = [];

          for (final item in animeData) {
            final node = item as Map<String, dynamic>;
            final animeId = node['mal_id'] as int;

            // Check for duplicate
            if (existingIds.contains(animeId)) {
              duplicatesSkipped++;
              continue;
            }

            existingIds.add(animeId);

            // Get the main studio name
            final producers = node['producers'] as List<dynamic>?;
            String? mainStudio;
            if (producers != null && producers.isNotEmpty) {
              mainStudio = producers[0]['name'] as String?;
            }

            // Get title (prefer English title)
            String title =
                node['title_english'] ?? node['title'] ?? 'Unknown Title';

            // Check if anime is in user's list
            final provider = Provider.of<Animelistprovider>(
              context,
              listen: false,
            );
            final existingAnime = provider.getAnimeById(animeId);

            // Safely get image URL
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

            // Create lightweight anime object
            newAnimeList.add(
              Anime(
                id: animeId,
                title: title,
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
              ),
            );
          }

          allAnime.addAll(newAnimeList);

          // AFTER FIRST PAGE: Update UI immediately with current results
          if (!firstPageLoaded) {
            firstPageLoaded = true;

            // Update total results estimate
            if (pagination != null &&
                pagination['items'] != null &&
                pagination['items']['total'] != null) {
              _totalResults = pagination['items']['total'] as int;
            } else {
              _totalResults = allAnime.length;
            }

            // Display first page immediately
            setState(() {
              _animeList = List.from(allAnime);
              _isLoading = false; // Hide main loading indicator
              _debugInfo = hasMore
                  ? 'Loading more pages...'
                  : 'Loaded ${allAnime.length} anime';
            });

            // If there are more pages, show a snackbar or indicator
            if (hasMore && mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text('Loaded page 1. Loading remaining pages...'),
                  duration: const Duration(seconds: 2),
                ),
              );
            }
          } else {
            // FOR SUBSEQUENT PAGES: Update UI with new results (incremental update)
            setState(() {
              _animeList = List.from(allAnime);
              _totalResults = allAnime.length;
              _debugInfo = 'Loaded page $page... (${allAnime.length} total)';
            });

            debugPrint(
              'Page $page: Added ${newAnimeList.length} new anime (total: ${allAnime.length})',
            );
          }

          page++;

          // Add a small delay to avoid rate limiting, but only if there are more pages
          if (hasMore) {
            await Future.delayed(const Duration(milliseconds: 150));
          }
        } else {
          debugPrint('HTTP Error: ${response.statusCode} - ${response.body}');
          hasMore = false;
        }
      }

      // Final update
      _totalResults = allAnime.length;

      if (mounted) {
        setState(() {
          _animeList = allAnime;
          _hasMore = false;
          _debugInfo = 'Loaded ${_animeList.length} anime';
        });

        // Show completion message
      }

      debugPrint(
        'Finished fetching all pages. Total unique anime: ${_animeList.length}',
      );
    } catch (e) {
      debugPrint('Error: $e');
      if (mounted) {
        setState(() {
          _errorMessage = "Error: ${e.toString()}";
          _debugInfo = 'Exception: $e';
          _isLoading = false;
        });
      }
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

      final completeAnime = await provider.fetchSingleAnimeDetails(
        lightweightAnime.id,
      );

      final relatedAnime = await _fetchRelatedAnime(lightweightAnime.id);

      if (mounted && Navigator.canPop(context)) {
        Navigator.pop(context);
      }

      if (!mounted) return;

      final animeToUse = completeAnime ?? lightweightAnime;

      // Create a new anime object with related anime data
      final animeWithRelated = Anime(
        id: animeToUse.id,
        title: animeToUse.title,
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
        relatedAnime: relatedAnime, // Add related anime here
      );

      final episodeLength = await provider.fetchEpisodeLengthJikan(
        lightweightAnime.id,
      );
      final synopsis =
          await provider.fetchSynopsis(lightweightAnime.id) ??
          'No synopsis available';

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
        title: Text(
          _totalResults > 0 ? widget.studioName : widget.studioName,
          style: TextStyle(
            color: Colors.white,
            fontStyle: FontStyle.italic,
            fontSize: MediaQuery.sizeOf(context).width / 18,
          ),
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
                final count = _getCategoryCount(category);

                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: FilterChip(
                    label: Text(
                      count > 0 ? '$category ($count)' : category,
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
                    selectedColor: Colors.blueAccent,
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
                            anime.title,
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
