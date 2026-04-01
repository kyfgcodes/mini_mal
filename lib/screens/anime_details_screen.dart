import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:mini_mal/models/anime.dart';
import 'package:mini_mal/models/character.dart';
import 'package:mini_mal/providers/animeListProvider.dart';
import 'package:mini_mal/screens/character_screen.dart';
import 'package:mini_mal/screens/longpress_button.dart';
import 'package:mini_mal/screens/studio_screen.dart';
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
  late int currentWatchedEpisode;
  late Timer timer;

  @override
  void initState() {
    super.initState();
    controller = TextEditingController();
    currentWatchedEpisode = widget.anime.numEpisodesWatched ?? 0;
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

  Future<void> _showAddToListMenu(int episode) async {
    final provider = Provider.of<Animelistprovider>(context, listen: false);

    final selected = await showMenu<AnimeListStatus>(
      context: context,
      position: const RelativeRect.fromLTRB(100, 100, 0, 0),
      items: const [
        PopupMenuItem(value: AnimeListStatus.watching, child: Text('Watching')),
        PopupMenuItem(
          value: AnimeListStatus.plan_to_watch,
          child: Text('Plan to Watch'),
        ),
        PopupMenuItem(
          value: AnimeListStatus.completed,
          child: Text('Completed'),
        ),
        PopupMenuItem(value: AnimeListStatus.on_hold, child: Text('On Hold')),
        PopupMenuItem(value: AnimeListStatus.dropped, child: Text('Dropped')),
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
      episode,
    );

    if (success && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${widget.anime.title} added to ${_getDisplayName(selected)}',
          ),
          backgroundColor: Colors.green,
        ),
      );
      setState(() {});
    } else if (mounted) {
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

    final currentAnime = provider.getAnimeById(widget.anime.id) ?? widget.anime;
    final status = _parseAnimeCategory(currentAnime.currentList!);

    if (status == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Could not determine current status")),
        );
      }
      return;
    }

    final success = await provider.incrementEpisodeForAnime(
      widget.anime.id,
      status,
      episodeNumber,
      context,
    );

    if (success && mounted) {
      setState(() {});
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text("${widget.anime.title} episode updated!"),
          backgroundColor: Colors.green.shade700,
        ),
      );
    } else if (mounted) {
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
    final animeId = widget.anime.id;

    try {
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (_) => const Center(child: CircularProgressIndicator()),
      );

      final characters = await _fetchCharacters(animeId);

      if (mounted && Navigator.canPop(context)) {
        Navigator.pop(context);
      }

      if (!mounted) return;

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

                // Image + Info Row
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
                            // Score Badge
                            Positioned(
                              top: 6,
                              left: 6,
                              child: Material(
                                color: Colors.transparent,
                                elevation: 2,
                                child: InkWell(
                                  borderRadius: const BorderRadius.only(
                                    topLeft: Radius.circular(10),
                                    bottomRight: Radius.circular(8),
                                  ),
                                  splashColor: Colors.white.withValues(
                                    alpha: 0.5,
                                  ),
                                  highlightColor: Colors.white.withValues(
                                    alpha: 0.3,
                                  ),
                                  onTap: () async {
                                    final provider =
                                        Provider.of<Animelistprovider>(
                                          context,
                                          listen: false,
                                        );
                                    final currentAnime =
                                        provider.getAnimeById(
                                          widget.anime.id,
                                        ) ??
                                        widget.anime;
                                    final status = _parseAnimeCategory(
                                      currentAnime.currentList!,
                                    );
                                    if (status == null) return;

                                    final newScore = await provider.scoreAnime(
                                      context,
                                      status,
                                      currentAnime,
                                      forceShowPicker: true,
                                    );

                                    if (mounted) {
                                      ScaffoldMessenger.of(
                                        context,
                                      ).showSnackBar(
                                        SnackBar(
                                          content: Text(
                                            newScore != null
                                                ? 'Score updated'
                                                : "Cancelled",
                                          ),
                                        ),
                                      );
                                    }
                                  },
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 6,
                                    ),
                                    decoration: const BoxDecoration(
                                      color: Color.fromARGB(180, 33, 149, 243),
                                      borderRadius: BorderRadius.only(
                                        topLeft: Radius.circular(10),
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

                      // Right Column
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(12, 0, 16, 0),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // Status / Add button
                              if (displayAnime.inList)
                                ElevatedButton(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: Colors.blue,
                                    elevation: 5,
                                  ),
                                  onPressed: () => _showAddToListMenu(
                                    displayAnime.numEpisodesWatched ?? 0,
                                  ),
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
                                  onPressed: () => _showAddToListMenu(0),
                                ),
                              const SizedBox(
                                height: 15,
                              ),
                              // Episode input with square button
                              if (displayAnime.inList)
                                Row(
                                  children: [
                                    // -1 Button
                                    SizedBox(
                                      width: 55,
                                      height: 48,
                                      child: GestureDetector(
                                        onTapDown: (TapDownDetails details) {
                                          print('down');
                                          timer = Timer.periodic(
                                            Duration(milliseconds: 300),
                                            (t) {
                                              setState(() {
                                                // Prevent going below 0
                                                if (currentWatchedEpisode > 0) {
                                                  currentWatchedEpisode--;
                                                }
                                              });
                                              print(
                                                'Episode ${currentWatchedEpisode}',
                                              );
                                            },
                                          );
                                        },
                                        onTapUp: (TapUpDetails details) {
                                          setState(() {
                                            currentWatchedEpisode--;
                                          });

                                          final episodeToSave =
                                              currentWatchedEpisode < 0
                                              ? 0
                                              : currentWatchedEpisode;

                                          _incrementEpisodeAndPop(
                                            episodeToSave,
                                          );

                                          print(
                                            'Up Episode ${currentWatchedEpisode}',
                                          );
                                          timer.cancel();
                                        },
                                        onTapCancel: () {
                                          print('cancel');
                                          timer.cancel();
                                        },
                                        child: Container(
                                          decoration: BoxDecoration(
                                            color: Colors.blue,
                                            borderRadius: BorderRadius.circular(
                                              8,
                                            ),
                                          ),
                                          child: Center(
                                            child: Text(
                                              '- 1',
                                              style: TextStyle(
                                                fontSize:
                                                    MediaQuery.sizeOf(
                                                      context,
                                                    ).width /
                                                    22,
                                                color: Colors.black,
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: TextField(
                                        keyboardType: TextInputType.number,
                                        controller: controller,

                                        decoration: InputDecoration(
                                          hintText: currentWatchedEpisode < 0
                                              ? "0"
                                              : "$currentWatchedEpisode",
                                          hintStyle: const TextStyle(
                                            color: Colors.grey,
                                            fontSize: 16,
                                          ),
                                          border: OutlineInputBorder(
                                            borderRadius: BorderRadius.circular(
                                              8,
                                            ),
                                            borderSide: const BorderSide(
                                              color: Colors.blue,
                                            ),
                                          ),
                                          enabledBorder: OutlineInputBorder(
                                            borderRadius: BorderRadius.circular(
                                              8,
                                            ),
                                            borderSide: const BorderSide(
                                              color: Colors.blue,
                                            ),
                                          ),
                                          focusedBorder: OutlineInputBorder(
                                            borderRadius: BorderRadius.circular(
                                              8,
                                            ),
                                            borderSide: const BorderSide(
                                              color: Colors.blue,
                                              width: 2,
                                            ),
                                          ),
                                          contentPadding:
                                              const EdgeInsets.symmetric(
                                                vertical: 12,
                                              ),
                                        ),
                                        onSubmitted: (value) {
                                          final ep = int.tryParse(value);
                                          if (ep != null) {
                                            _incrementEpisodeAndPop(ep);
                                          }
                                          setState(() {
                                            currentWatchedEpisode = ep!;
                                          });
                                          controller.clear();
                                        },
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    // +1 Button - GestureDetector with same style as -1 button
                                    SizedBox(
                                      width: 55,
                                      height: 48,
                                      child: GestureDetector(
                                        onTapDown: (TapDownDetails details) {
                                          print('down');
                                          timer = Timer.periodic(
                                            Duration(milliseconds: 300),
                                            (t) {
                                              setState(() {
                                                currentWatchedEpisode++;
                                              });
                                              print(
                                                'Episode ${currentWatchedEpisode}',
                                              );
                                            },
                                          );
                                        },
                                        // onTap: () {
                                        //   setState(() {
                                        //     currentWatchedEpisode++;
                                        //   });
                                        //   _incrementEpisodeAndPop(
                                        //     currentWatchedEpisode,
                                        //   );
                                        // },
                                        onTapUp: (TapUpDetails details) {
                                          setState(() {
                                            currentWatchedEpisode++;
                                          });
                                          _incrementEpisodeAndPop(
                                            currentWatchedEpisode,
                                          );
                                          print(
                                            'Up Episode ${currentWatchedEpisode}',
                                          );
                                          timer.cancel();
                                        },
                                        onTapCancel: () {
                                          print('cancel');
                                          timer.cancel();
                                        },
                                        child: Container(
                                          decoration: BoxDecoration(
                                            color: Colors.blue,
                                            borderRadius: BorderRadius.circular(
                                              8,
                                            ),
                                          ),
                                          child: Center(
                                            child: Text(
                                              '+ 1',
                                              style: TextStyle(
                                                fontSize:
                                                    MediaQuery.sizeOf(
                                                      context,
                                                    ).width /
                                                    22,
                                                color: Colors.black,
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),

                              // Score placeholder
                              Text(
                                "Score: 8.7",
                                style: TextStyle(
                                  fontSize:
                                      MediaQuery.sizeOf(context).width / 22,
                                ),
                              ),

                              TextButton(
                                onPressed: () {
                                  Navigator.of(context).push(
                                    MaterialPageRoute(
                                      builder: (ctx) => StudioScreen(),
                                    ),
                                  );
                                },
                                child: Text("Studio test"),
                              ),

                              // Episodes watched / total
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

                // Characters Button
                Padding(
                  padding: const EdgeInsets.only(left: 6),
                  child: SizedBox(
                    height: MediaQuery.sizeOf(context).height / 20,
                    width: MediaQuery.sizeOf(context).width / 2,
                    child: ElevatedButton(
                      onPressed: _navigateToCharacters,
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.person),
                          SizedBox(width: 8),
                          Text("View Characters"),
                        ],
                      ),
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
