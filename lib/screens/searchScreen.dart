import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:mini_mal/models/anime.dart';
import 'package:mini_mal/providers/animeListProvider.dart';
import 'package:provider/provider.dart';

class searchScreen extends StatefulWidget {
  const searchScreen({super.key});

  @override
  State<searchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<searchScreen> {
  final TextEditingController _controller = TextEditingController();
  String _searchTitle = '';
  List<Anime> _results = [];
  bool _isLoading = false;

  void _performSearch() {
    setState(() {
      _searchTitle = _controller.text.trim();
    });

    // Optional: print for debugging
    print('Searching for: $_searchTitle');

    // Clear the input field
    _controller.clear();

    // Here you would normally call your API search function
    // e.g. _searchAnime(_searchTitle);
  }

  /// Searches for anime using the MAL API and marks each result with inList flag
  /// based on whether the anime ID exists in any of the user's lists.
  Future<List<Anime>> searchAnime(
    String query,
    Animelistprovider provider,
  ) async {
    if (query.trim().isEmpty) {
      return [];
    }
    final FlutterSecureStorage _storage = const FlutterSecureStorage();

    final String? accessToken = await _storage.read(key: 'access_token');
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
          'fields': 'id,title,main_picture,num_episodes,alternative_titles',
          'nsfw': 'true',
        },
      );

      debugPrint('MAL search request: $uri');

      final response = await http.get(
        uri,
        headers: {
          'Authorization': 'Bearer $accessToken',
        },
      );

      if (response.statusCode != 200) {
        debugPrint(
          'Search failed → ${response.statusCode} - ${response.body}',
        );
        return [];
      }

      final Map<String, dynamic> data = json.decode(response.body);
      final List<dynamic> animeItems = data['data'] ?? [];

      if (animeItems.isEmpty) {
        debugPrint('No results found for query: "$query"');
        return [];
      }

      // Collect all anime IDs the user already has in their lists (fast lookup)
      final Set<int> userAnimeIds = {
        ...provider.watching.map((a) => a.id),
        ...provider.planToWatch.map((a) => a.id),
        ...provider.completed.map((a) => a.id),
        ...provider.onHold.map((a) => a.id),
        ...provider.dropped.map((a) => a.id),
      };

      final List<Anime> results = [];

      for (final item in animeItems) {
        final node = item['node'] as Map<String, dynamic>;

        String displayTitle = node['title'] as String? ?? 'Unknown Title';

        // Prefer English title if available (same logic as your list fetching)
        final altTitles = node['alternative_titles'] as Map<String, dynamic>?;
        if (altTitles != null) {
          final en = altTitles['en'] as String?;
          if (en != null && en.isNotEmpty) {
            displayTitle = en;
          }
        }

        final animeId = node['id'] as int;

        results.add(
          Anime(
            id: animeId,
            title: displayTitle,
            mainPicture: node['main_picture'] as Map<String, dynamic>? ?? {},
            numTotalEpisodes: node['num_episodes'] as int?,
            inList: userAnimeIds.contains(animeId), // ← this is the key part
          ),
        );
      }

      debugPrint('Search returned ${results.length} items');
      return results;
    } catch (e, stack) {
      debugPrint('Search error: $e');
      debugPrint('Stack: $stack');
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
            child: Row(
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
                    ),
                    textInputAction: TextInputAction.search,
                    onSubmitted: (value) async {
                      final provider = Provider.of<Animelistprovider>(
                        context,
                        listen: false,
                      );

                      final query = value.trim();
                      if (query.isEmpty) return;

                      setState(() {
                        _searchTitle = query;
                      });
                      _controller.clear();

                      final results = await searchAnime(query, provider);

                      if (mounted) {
                        setState(() {
                          _results = results;
                          _isLoading = false;
                        });
                      }

                      // Use results...
                      print('Keyboard submit → ${results.length} results');
                    },
                  ),
                ),
                const SizedBox(width: 12),
              ],
            ),
          ),

          // Main content area – centered result or placeholder
          Expanded(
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
                : GridView.builder(
                    padding: const EdgeInsets.all(16),
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 2, // 2 columns – adjust as needed
                          childAspectRatio:
                              0.62, // taller cards (good for poster + title)
                          crossAxisSpacing: 16,
                          mainAxisSpacing: 16,
                        ),
                    itemCount: _results.length,
                    itemBuilder: (context, index) {
                      final anime = _results[index];

                      return GestureDetector(
                        // ← makes the whole card clickable
                        onTap: () {
                          // TODO: Navigate to details screen
                          // Example:
                          // Navigator.push(
                          //   context,
                          //   MaterialPageRoute(
                          //     builder: (context) => AnimeDetailsScreen(
                          //       anime: anime,
                          //       animeCategory: anime.inList ? 'In List' : 'Not in List',
                          //       synopsis: 'Loading synopsis...', // fetch later if needed
                          //     ),
                          //   ),
                          // );

                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('Tapped: ${anime.title}')),
                          );
                        },
                        child: Card(
                          elevation: 4,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              // Image takes most of the space
                              Expanded(
                                child:
                                    anime.mainPicture.isNotEmpty &&
                                        anime.mainPicture['medium'] != null
                                    ? Image.network(
                                        anime.mainPicture['medium'] as String,
                                        fit: BoxFit.cover,
                                        errorBuilder:
                                            (context, error, stackTrace) =>
                                                const Icon(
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
                                  padding: const EdgeInsets.only(bottom: 6),
                                  child: Center(
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 4,
                                      ),
                                      decoration: BoxDecoration(
                                        color: Colors.green.shade700,
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      child: const Text(
                                        'In My List',
                                        style: TextStyle(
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
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }
}
