import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:mini_mal/models/anime.dart';
import 'package:mini_mal/models/character.dart';
import 'package:mini_mal/screens/character_screen.dart';

class AnimeDetailsScreen extends StatefulWidget {
  const AnimeDetailsScreen({
    super.key,
    required this.anime,
    required this.animeCategory,
    required this.synopsis,
  });

  final Anime anime;
  final String animeCategory;
  final String synopsis;

  @override
  State<AnimeDetailsScreen> createState() => _AnimeDetailsScreenState();
}

class _AnimeDetailsScreenState extends State<AnimeDetailsScreen> {
  Future<List<Character>> _fetchCharacters(int animeId) async {
    final url = Uri.parse('https://api.jikan.moe/v4/anime/$animeId/characters');

    final response = await http.get(url);

    if (response.statusCode == 200) {
      final jsonData = jsonDecode(response.body) as Map<String, dynamic>;
      final List<dynamic> dataList = jsonData['data'] as List<dynamic>;

      return dataList
          .map((item) => Character.fromJson(item as Map<String, dynamic>))
          .toList();
    } else {
      throw Exception('Failed to load characters (${response.statusCode})');
    }
  }

  Future<void> _navigateToCharacters() async {
    final animeId = widget.anime.id; // adjust to your real field

    try {
      // Show overlay loading while fetching (optional but nice UX)
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (_) => const Center(child: CircularProgressIndicator()),
      );

      final characters = await _fetchCharacters(animeId);

      // Close loading dialog
      if (mounted && Navigator.canPop(context)) {
        Navigator.pop(context);
      }

      if (!mounted) return;

      // Now navigate with already loaded data
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => CharactersScreen(
            characters: characters,
            animeTitle: widget.anime.title,
          ),
        ),
      );
    } catch (e) {
      // Close loading if open
      if (mounted && Navigator.canPop(context)) {
        Navigator.pop(context);
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error loading characters: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color.fromARGB(255, 155, 209, 240),
      appBar: AppBar(
        backgroundColor: const Color.fromARGB(255, 155, 209, 240),
        title: const Text("Anime Details"),
      ),
      body: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Title at the top
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Text(
                widget.anime.title,
                style: TextStyle(
                  fontSize: MediaQuery.sizeOf(context).width / 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),

            // Image + right-side info
            SizedBox(
              height: MediaQuery.sizeOf(context).height / 3, // fixed height
              child: Row(
                crossAxisAlignment: CrossAxisAlignment
                    .stretch, // makes children fill the height
                children: [
                  // Left: Image
                  Padding(
                    padding: const EdgeInsets.all(6),
                    child: ClipRRect(
                      borderRadius: BorderRadiusGeometry.circular(10),
                      child: Image.network(
                        widget.anime.mainPicture?['large'] as String? ?? '',
                        fit: BoxFit.cover,
                        errorBuilder: (context, error, stackTrace) =>
                            const Icon(Icons.image_not_supported),
                      ),
                    ),
                  ),

                  // Right: 3 text fields, stretched vertically
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(12, 0, 16, 0),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment
                            .spaceBetween, // spreads text evenly
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // First text (top)
                          TextButton(
                            onPressed: () {},
                            child: Text(
                              widget.animeCategory,
                              style: TextStyle(
                                backgroundColor: const Color.fromARGB(
                                  141,
                                  68,
                                  137,
                                  255,
                                ),
                                color: Colors.black,
                                fontSize: MediaQuery.sizeOf(context).width / 20,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),

                          // Second text (middle)
                          Text(
                            "Score: 8.7", // ← replace with real value
                            style: TextStyle(
                              fontSize: MediaQuery.sizeOf(context).width / 22,
                            ),
                          ),

                          // Third text (bottom)
                          Text(
                            "${widget.anime.numEpisodesWatched} / ${widget.anime.numTotalEpisodes}", // ← replace with real value
                            style: TextStyle(
                              fontSize: MediaQuery.sizeOf(context).width / 22,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(6.0),
              child: SizedBox(
                height: MediaQuery.sizeOf(context).height / 20,
                width: MediaQuery.sizeOf(context).width / 2,
                child: ElevatedButton(
                  style: ButtonStyle(),
                  onPressed: _navigateToCharacters,
                  child: Row(
                    children: [
                      Icon(Icons.person),
                      SizedBox(
                        width: MediaQuery.sizeOf(context).width / 12,
                      ),
                      Text("Characters"),
                    ],
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsetsGeometry.all(8),
              child: Text(
                widget.synopsis,
                style: TextStyle(
                  fontSize: MediaQuery.sizeOf(context).width / 26,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),

            // You can continue with synopsis, etc. below
            // Padding(
            //   padding: const EdgeInsets.all(16),
            //   child: Text(widget.synopsis),
            // ),
          ],
        ),
      ),
    );
  }
}
