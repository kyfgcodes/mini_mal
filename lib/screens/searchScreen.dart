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

  Future<void> _refreshResults() async {
    if (_searchTitle.isEmpty) return;

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    final provider = Provider.of<Animelistprovider>(context, listen: false);
    final freshResults = await searchAnime(_searchTitle, provider);

    if (mounted) {
      setState(() {
        _results = freshResults;
        _isLoading = false;
      });
    }
  }

  /// Searches for anime using the MAL API and marks each result with inList flag
  /// based on whether the anime ID exists in any of the user's lists.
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

    try {
      final uri = Uri.https(
        'api.myanimelist.net',
        '/v2/anime',
        {
          'q': query.trim(),
          'limit': '100',
          'fields':
              'id,title,main_picture,num_episodes,alternative_titles,mean,rank,media_type,status, start_date, end_date,studios',
          'nsfw': 'true',
        },
      );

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

      for (final item in animeItems) {
        final node = item['node'] as Map<String, dynamic>;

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

        final animeId = node['id'] as int;
        final animeData = animeDataMap[animeId];
        final rawStatus = animeData?['status'] as String?;
        final episodesWatched = animeData?['episodesWatched'] as int? ?? 0;

        final studios = node['studios'] as List<dynamic>?;
        final mainStudio = studios != null && studios.isNotEmpty
            ? studios[0]['name'] as String
            : null;

        results.add(
          Anime(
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
          ),
        );
      }

      debugPrint('Search returned ${results.length} items');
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
                          hintText: 'Anime title...',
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

                          // Validate minimum length
                          if (query.length < 3) {
                            setState(() {
                              _errorMessage =
                                  "Search query must be at least 3 characters long";
                              _results = [];
                              _isLoading = false;
                            });
                            return;
                          }

                          if (query.isEmpty) return;

                          setState(() {
                            _searchTitle = query;
                            _isLoading = true;
                            _errorMessage = null;
                          });
                          _controller.clear();

                          final results = await searchAnime(query, provider);

                          if (mounted) {
                            setState(() {
                              _results = results;
                              _isLoading = false;
                            });
                          }

                          print('Keyboard submit → ${results.length} results');
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                  ],
                ),
              ],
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
                          "Search for your favorite anime",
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
                                              synopsis: synopsis,
                                              animeCategory:
                                                  anime.displayListName,
                                            ),
                                      ),
                                    );
                                  });
                                },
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
                                          style: const TextStyle(
                                            fontSize: 14,
                                            fontWeight: FontWeight.bold,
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
    _controller.dispose();
    super.dispose();
  }
}
