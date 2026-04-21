// lib/screens/anime_details_screen.dart
import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:mini_mal/models/anime.dart';
import 'package:mini_mal/models/character.dart';
import 'package:mini_mal/providers/animeListProvider.dart';
import 'package:mini_mal/screens/characters_screen.dart';
import 'package:mini_mal/screens/studio_screen.dart';
import 'package:mini_mal/services/jikan_service.dart';
import 'package:mini_mal/services/sub_dub_service.dart';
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
  late int currentWatchedEpisode;
  late Timer timer;

  final JikanService _jikanService = JikanService();

  // Add these variables
  bool _isLoadingDubStatus = true;
  bool _hasEnglishDub = false;

  @override
  void initState() {
    super.initState();
    controller = TextEditingController();
    currentWatchedEpisode = widget.anime.numEpisodesWatched ?? 0;
    _checkDubStatus(); // Fetch dub status when screen loads
  }

  Future<void> _checkDubStatus() async {
    final hasDub = await SubDubService.hasEnglishDub(widget.anime.id);
    if (mounted) {
      setState(() {
        _hasEnglishDub = hasDub;
        _isLoadingDubStatus = false;
      });
    }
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

  Future<void> _navigateToCharacters() async {
    final animeId = widget.anime.id;

    try {
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (_) => const Center(child: CircularProgressIndicator()),
      );

      final characters = await _jikanService.fetchAnimeCharacters(animeId);

      if (mounted && Navigator.canPop(context)) Navigator.pop(context);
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
      if (mounted && Navigator.canPop(context)) Navigator.pop(context);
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
                                  errorBuilder: (_, __, ___) =>
                                      const Icon(Icons.image_not_supported),
                                ),
                              ),
                            ),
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
                                  onTap: () async {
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
                                    ),
                                    child: Text(
                                      displayAnime.score != null &&
                                              displayAnime.score != 0
                                          ? "${displayAnime.score}"
                                          : "-",
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 20,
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
                          padding: const EdgeInsets.fromLTRB(10, 0, 16, 0),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // Add to List Button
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
                                      color: Colors.black,
                                      fontSize:
                                          MediaQuery.sizeOf(context).width / 22,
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

                              const SizedBox(height: 5),

                              if (displayAnime.inList)
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    // Row: TextField + Total Episodes (as normal text)
                                    Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.center,
                                      children: [
                                        // Reduced width textfield - changed from Expanded to SizedBox with fixed width
                                        SizedBox(
                                          width: 70,
                                          child: TextField(
                                            keyboardType: TextInputType.number,
                                            controller: controller,
                                            style: const TextStyle(
                                              fontSize: 20,
                                              fontWeight: FontWeight.bold,
                                            ),
                                            decoration: InputDecoration(
                                              hintText: currentWatchedEpisode
                                                  .toString(),
                                              contentPadding:
                                                  const EdgeInsets.symmetric(
                                                    vertical: 5,
                                                  ),
                                            ),
                                            onSubmitted: (value) {
                                              final ep = int.tryParse(value);
                                              if (ep != null) {
                                                setState(
                                                  () => currentWatchedEpisode =
                                                      ep,
                                                );
                                                _incrementEpisodeAndPop(ep);
                                              }
                                              controller.clear();
                                            },
                                          ),
                                        ),

                                        const SizedBox(width: 4),
                                        // Total episodes as normal text widget
                                        Text(
                                          "/ ${displayAnime.numTotalEpisodes == null || displayAnime.numTotalEpisodes == 0 ? "?" : displayAnime.numTotalEpisodes}",
                                          style: const TextStyle(
                                            fontSize: 20,
                                            fontWeight: FontWeight.bold,
                                            color: Colors.black87,
                                          ),
                                        ),
                                      ],
                                    ),

                                    const SizedBox(height: 12),

                                    // -1 and +1 buttons underneath
                                    Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.start,
                                      children: [
                                        SizedBox(
                                          width: 70,
                                          height: 45,
                                          child: GestureDetector(
                                            onTapDown: (details) {
                                              timer = Timer.periodic(
                                                const Duration(
                                                  milliseconds: 200,
                                                ),
                                                (t) {
                                                  setState(() {
                                                    if (currentWatchedEpisode >
                                                        0)
                                                      currentWatchedEpisode--;
                                                  });
                                                },
                                              );
                                            },
                                            onTapUp: (details) {
                                              setState(() {
                                                currentWatchedEpisode =
                                                    (currentWatchedEpisode - 1)
                                                        .clamp(0, 999);
                                              });
                                              _incrementEpisodeAndPop(
                                                currentWatchedEpisode,
                                              );
                                              timer.cancel();
                                            },
                                            onTapCancel: () => timer.cancel(),
                                            child: Container(
                                              decoration: BoxDecoration(
                                                color: Colors.blue,
                                                borderRadius:
                                                    BorderRadius.circular(10),
                                              ),
                                              child: const Center(
                                                child: Text(
                                                  '-1',
                                                  style: TextStyle(
                                                    fontSize: 18,
                                                    color: Colors.black,
                                                    fontWeight: FontWeight.bold,
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),

                                        const SizedBox(width: 15),

                                        SizedBox(
                                          width: 70,
                                          height: 45,
                                          child: GestureDetector(
                                            onTapDown: (details) {
                                              timer = Timer.periodic(
                                                const Duration(
                                                  milliseconds: 200,
                                                ),
                                                (t) {
                                                  setState(
                                                    () =>
                                                        currentWatchedEpisode++,
                                                  );
                                                },
                                              );
                                            },
                                            onTapUp: (details) {
                                              setState(
                                                () => currentWatchedEpisode++,
                                              );
                                              _incrementEpisodeAndPop(
                                                currentWatchedEpisode,
                                              );
                                              timer.cancel();
                                            },
                                            onTapCancel: () => timer.cancel(),
                                            child: Container(
                                              decoration: BoxDecoration(
                                                color: Colors.blue,
                                                borderRadius:
                                                    BorderRadius.circular(10),
                                              ),
                                              child: const Center(
                                                child: Text(
                                                  '+1',
                                                  style: TextStyle(
                                                    fontSize: 18,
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
                                  ],
                                ),

                              const SizedBox(height: 15),

                              Text(
                                "Score: ${displayAnime.globalScore}",
                                style: TextStyle(
                                  fontSize:
                                      MediaQuery.sizeOf(context).width / 22,
                                ),
                              ),

                              Row(
                                children: [
                                  Text(
                                    "Rank:",
                                    style: TextStyle(
                                      fontSize:
                                          MediaQuery.sizeOf(context).width / 22,
                                    ),
                                  ),
                                  TextButton(
                                    //Add a ranking page later
                                    onPressed: () {},
                                    child: Text(
                                      "# ${displayAnime.rank}",
                                      style: TextStyle(
                                        fontSize:
                                            MediaQuery.sizeOf(context).width /
                                            22,
                                      ),
                                    ),
                                  ),
                                ],
                              ),

                              TextButton(
                                onPressed: () {
                                  Navigator.of(context).push(
                                    MaterialPageRoute(
                                      builder: (ctx) => StudioPrinterPage(),
                                    ),
                                  );
                                },
                                child: const Text("Studio test"),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                // Characters Button + Sub/Dub Tag
                Padding(
                  padding: const EdgeInsets.only(left: 6, top: 20),
                  child: Row(
                    children: [
                      // Characters Button
                      SizedBox(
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

                      // Sub/Dub Tag with loading state
                      if (!_isLoadingDubStatus)
                        Container(
                          margin: const EdgeInsets.only(left: 12),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: _hasEnglishDub ? Colors.purple : Colors.blue,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            _hasEnglishDub ? "Sub + Dub" : "Sub",
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                            ),
                          ),
                        ),

                      // Loading indicator while checking
                      if (_isLoadingDubStatus)
                        Container(
                          margin: const EdgeInsets.only(left: 12),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.grey,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),

                // Synopsis
                Padding(
                  padding: const EdgeInsets.all(16),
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
