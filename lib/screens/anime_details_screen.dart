import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:mini_mal/models/anime.dart';
import 'package:mini_mal/models/character.dart';
import 'package:mini_mal/providers/animeListProvider.dart';
import 'package:mini_mal/screens/character_screen.dart';
import 'package:provider/provider.dart';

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
  late TextEditingController controller;
  String currentAnimeEpisode = '';

  @override
  void initState() {
    super.initState();
    controller = TextEditingController();
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  AnimeListStatus? _parseAnimeCategory(String category) {
    final lower = category.toLowerCase().trim();

    switch (lower) {
      case 'watching':
        return AnimeListStatus.watching;
      case 'plan to watch':
      case 'plantowatch':
      case 'plan_to_watch':
        return AnimeListStatus.plan_to_watch;
      case 'completed':
      case 'complete':
        return AnimeListStatus.completed;
      case 'on hold':
      case 'onhold':
        return AnimeListStatus.on_hold;
      case 'dropped':
        return AnimeListStatus.dropped;
      default:
        return null;
    }
  }

  Future<void> _incrementEpisodeAndPop(int? episodeNumber) async {
    final provider = Provider.of<Animelistprovider>(context, listen: false);
    final status = _parseAnimeCategory(widget.animeCategory);

    final success = await provider.incrementEpisodeForAnime(
      widget.anime.id,
      status!,
      int.tryParse(controller.text),
      context,
    );

    if (success) {
      // Quick visual feedback in details screen
      setState(
        () {},
      ); // if you show episodes directly from widget.anime → refresh UI
      // or better: show snackbar
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            "${widget.anime.title} episode updated!",
          ),
          backgroundColor: Colors.green.shade700,
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Failed to update episode"),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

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
    final inList = widget.anime.inList;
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
                          inList
                              ? TextButton(
                                  onPressed: () {},
                                  child: Text(
                                    widget.anime.displayListName,
                                    style: TextStyle(
                                      backgroundColor: const Color.fromARGB(
                                        141,
                                        68,
                                        137,
                                        255,
                                      ),
                                      color: Colors.black,
                                      fontSize:
                                          MediaQuery.sizeOf(context).width / 21,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                )
                              : TextButton(
                                  onPressed: () {},
                                  child: Text("Add to list"),
                                ),
                          TextField(
                            keyboardType: TextInputType.number,
                            controller: controller,
                            decoration: InputDecoration(
                              hintText: "Enter episode number",
                            ),
                            onSubmitted: (String value) {
                              setState(() {
                                currentAnimeEpisode = controller.text;
                              });

                              _incrementEpisodeAndPop(
                                int.tryParse(currentAnimeEpisode),
                              );
                              controller.clear();
                            },
                          ),
                          // TextButton(
                          //   onPressed: _incrementEpisodeAndPop,
                          //   child: Text("+ 1 episode"),
                          // ),

                          // Second text (middle)
                          Text(
                            "Score: 8.7", // ← replace with real value
                            style: TextStyle(
                              fontSize: MediaQuery.sizeOf(context).width / 22,
                            ),
                          ),

                          // Third text (bottom)
                          Consumer<Animelistprovider>(
                            builder: (context, value, child) {
                              final provider = Provider.of<Animelistprovider>(
                                context,
                                listen: false,
                              );
                              // Find the current version of this anime from the provider
                              final updatedAnime = provider.getAnimeById(
                                widget.anime.id,
                              );
                              return Text(
                                "${updatedAnime?.numEpisodesWatched ?? 0} / ${updatedAnime?.numTotalEpisodes ?? '?'}",
                                style: TextStyle(
                                  fontSize:
                                      MediaQuery.sizeOf(context).width / 22,
                                ),
                              );
                            },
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
