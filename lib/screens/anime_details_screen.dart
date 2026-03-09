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

  String _getDisplayName(AnimeListStatus status) {
    return switch (status) {
      AnimeListStatus.watching => 'Watching',
      AnimeListStatus.plan_to_watch => 'Plan to Watch',
      AnimeListStatus.completed => 'Completed',
      AnimeListStatus.on_hold => 'On Hold',
      AnimeListStatus.dropped => 'Dropped',
    };
  }

  // Add this method in _AnimeDetailsScreenState
  Future<void> _showAddToListMenu(int episode) async {
    final provider = Provider.of<Animelistprovider>(context, listen: false);

    final selected = await showMenu<AnimeListStatus>(
      context: context,
      position: const RelativeRect.fromLTRB(
        100,
        100,
        0,
        0,
      ), // adjust position as needed
      items: [
        const PopupMenuItem(
          value: AnimeListStatus.watching,
          child: Text('Watching'),
        ),
        const PopupMenuItem(
          value: AnimeListStatus.plan_to_watch,
          child: Text('Plan to Watch'),
        ),
        const PopupMenuItem(
          value: AnimeListStatus.completed,
          child: Text('Completed'),
        ),
        const PopupMenuItem(
          value: AnimeListStatus.on_hold,
          child: Text('On Hold'),
        ),
        const PopupMenuItem(
          value: AnimeListStatus.dropped,
          child: Text('Dropped'),
        ),
      ],
    );

    if (selected == null) return;

    final confirmed = await showDialog<bool>(
      context: context,
      barrierDismissible: true,
      builder: (dialogContext) => AlertDialog(
        title: Text("Move to ${_getDisplayName(selected)}?"),
        content: Text(
          "Are you sure you want to move ${widget.anime.title} to ${_getDisplayName(selected)}?",
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text("No"),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text("Yes", style: TextStyle(color: Colors.green)),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    final success = await provider.addOrUpdateAnimeToList(
      widget.anime.id,
      selected,
      widget.anime,
      episode, // pass current anime snapshot
    );

    if (success) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${widget.anime.title} added to ${_getDisplayName(selected)}',
          ),
          backgroundColor: Colors.green,
        ),
      );
      setState(() {}); // refresh UI if needed (e.g. hide "Add" button)
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Failed to add to list'),
          backgroundColor: Colors.red,
        ),
      );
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
      );
      // if you show episodes directly from widget.anime → refresh UI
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
    return Consumer<Animelistprovider>(
      builder: (context, provider, child) {
        // This is the key line – always prefer the latest version from provider
        final displayAnime =
            provider.getAnimeById(widget.anime.id) ?? widget.anime;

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
                // Title
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                  child: Text(
                    displayAnime.title,
                    style: TextStyle(
                      fontSize: MediaQuery.sizeOf(context).width / 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                // Image + info row ────────────────────────────────────────────────
                SizedBox(
                  height: MediaQuery.sizeOf(context).height / 3,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Image with tappable score badge
                      Expanded(
                        child: Stack(
                          clipBehavior: Clip.hardEdge,
                          children: [
                            Padding(
                              padding: const EdgeInsets.all(6),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(10),
                                child: Image.network(
                                  displayAnime.mainPicture?['large']
                                          as String? ??
                                      '',
                                  fit: BoxFit.cover,
                                  width: double.infinity,
                                  height: double.infinity,
                                  errorBuilder: (context, error, stackTrace) =>
                                      const Icon(Icons.image_not_supported),
                                ),
                              ),
                            ),
                            Positioned(
                              top:
                                  6, // Changed from 8 to 6 to align with image padding
                              left:
                                  6, // Changed from 10 to 6 to align with image padding
                              child: Material(
                                color: Colors.transparent,
                                elevation: 2,
                                child: InkWell(
                                  borderRadius: const BorderRadius.only(
                                    topLeft: Radius.circular(
                                      10,
                                    ), // Changed from 15 to 10 to match image borderRadius
                                    bottomRight: Radius.circular(8),
                                  ),
                                  splashColor: Colors.white.withValues(
                                    alpha: 0.5,
                                  ),
                                  highlightColor: Colors.white.withValues(
                                    alpha: 0.3,
                                  ),
                                  onTap: () {
                                    debugPrint(displayAnime.displayListName);
                                    provider.scoreAnime(
                                      context,
                                      displayAnime.displayListName,
                                      widget.anime.score,
                                    );

                                    // Isolate score function and return to incrementepisode if currentList is not Completed
                                    // ← Change score logic here!!
                                    print(
                                      "Score tapped: ${displayAnime.score ?? '-'}",
                                    );
                                    // You can show dialog, update score via provider, etc.
                                  },
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 6,
                                    ),
                                    decoration: const BoxDecoration(
                                      color: Color.fromARGB(
                                        180,
                                        33,
                                        149,
                                        243,
                                      ),
                                      borderRadius: BorderRadius.only(
                                        topLeft: Radius.circular(
                                          10,
                                        ), // Changed from topRight to topLeft and from 12 to 10
                                        bottomRight: Radius.circular(8),
                                      ),
                                      boxShadow: [
                                        BoxShadow(
                                          color: Colors.black26,
                                          blurRadius: 4,
                                          offset: Offset(1, 2),
                                        ),
                                      ],
                                    ),
                                    child: Text(
                                      displayAnime.score != null &&
                                              displayAnime.score != 0
                                          ? "${displayAnime.score}"
                                          : "-",
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 20,
                                        fontStyle: FontStyle.italic,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      // Right column
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(12, 0, 16, 0),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // Status / Add button – now using fresh data
                              if (displayAnime.inList)
                                TextButton(
                                  onPressed: () {
                                    _showAddToListMenu(
                                      displayAnime.numEpisodesWatched!,
                                    );
                                  }, // can be used later for status change
                                  child: Text(
                                    displayAnime.displayListName,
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
                              else
                                ElevatedButton.icon(
                                  icon: const Icon(Icons.add),
                                  label: const Text('Add to List'),
                                  onPressed: () {
                                    _showAddToListMenu(0);
                                  },
                                ),

                              // Episode input
                              if (displayAnime.inList)
                                TextField(
                                  keyboardType: TextInputType.number,
                                  controller: controller,
                                  decoration: const InputDecoration(
                                    hintText: "Enter episode number",
                                  ),
                                  onSubmitted: (value) {
                                    setState(() {
                                      currentAnimeEpisode = value;
                                    });
                                    _incrementEpisodeAndPop(
                                      int.tryParse(value),
                                    );
                                    controller.clear();
                                  },
                                ),

                              // Score (placeholder)
                              Text(
                                "Score: 8.7",
                                style: TextStyle(
                                  fontSize:
                                      MediaQuery.sizeOf(context).width / 22,
                                ),
                              ),

                              // Episodes watched / total – already using Consumer, but can simplify
                              Text(
                                "${displayAnime.numEpisodesWatched ?? "?"} / ${displayAnime.numTotalEpisodes == null || displayAnime.numTotalEpisodes == 0 ? "?" : displayAnime.numTotalEpisodes}",
                                style: TextStyle(
                                  fontSize:
                                      MediaQuery.sizeOf(context).width / 22,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                // Characters button
                SizedBox(
                  height: MediaQuery.sizeOf(context).height / 20,
                  width: MediaQuery.sizeOf(context).width / 2,
                  child: ElevatedButton(
                    onPressed: _navigateToCharacters,
                    child: Row(
                      children: [
                        const Icon(Icons.person),
                        SizedBox(
                          width: MediaQuery.sizeOf(context).width / 40,
                        ),
                        const Text("View Characters"),
                      ],
                    ),
                  ),
                ),

                // Synopsis
                Padding(
                  padding: const EdgeInsets.all(8),
                  child: Text(
                    widget.synopsis,
                    style: TextStyle(
                      fontSize: MediaQuery.sizeOf(context).width / 26,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
