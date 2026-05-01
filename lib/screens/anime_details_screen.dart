// lib/screens/anime_details_screen.dart
import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
    this.episodeLength,
  });

  final Anime anime;
  final String animeCategory;
  final String synopsis;
  final String? episodeLength;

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

  String _formatMediaType(String? mediaType) {
    if (mediaType == null || mediaType.isEmpty) return "Unknown";

    // Handle special cases
    switch (mediaType.toLowerCase()) {
      case 'tv_special':
        return 'TV Special';
      case 'tv':
        return 'TV';
      case 'ova':
        return 'OVA';
      case 'ona':
        return 'ONA';
      case 'movie':
        return 'Movie';
      case 'special':
        return 'Special';
      case 'music':
        return 'Music';
      default:
        // For any other format, replace underscores with spaces and capitalize each word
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

  void _showCopyConfirmation() {
    final overlay = Overlay.of(context);
    final overlayEntry = OverlayEntry(
      builder: (context) => Positioned(
        top: MediaQuery.of(context).size.height / 2.5,
        left: 0,
        right: 0,
        child: Material(
          color: Colors.transparent,
          child: Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.black87,
                borderRadius: BorderRadius.circular(30),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.2),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: const Text(
                'Copied to clipboard!',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 14,
                ),
              ),
            ),
          ),
        ),
      ),
    );

    overlay.insert(overlayEntry);

    Future.delayed(const Duration(milliseconds: 1000), () {
      overlayEntry.remove();
    });
  }

  // Add this method to check if studio has anime
  Future<bool> _checkStudioHasAnime() async {
    final String studioName = widget.anime.studio ?? '';
    if (studioName.isEmpty) return false;

    try {
      String lowerStudioName = studioName.toLowerCase().trim();

      // Hardcoded studio IDs that we know work
      final Map<String, int> hardcodedStudioIds = {
        'gainax': 6,
        'toei animation': 18,
        'toei': 18,
        'olm': 28,
        'oriental light and magic': 28,
        'lidenfilms': 839,
        'signal.md': 1278,
        'aic': 48,
        'orange': 1109,
        'bones': 4,
        'kyoto animation': 2,
        'madhouse': 11,
        'studio ghibli': 21,
        'ghibli': 21,
        'ufotable': 43,
        'wit studio': 858,
        'mappa': 1123,
        'a-1 pictures': 56,
        'cloverworks': 1993,
        'trigger': 1258,
      };

      int? studioId;

      // Check hardcoded IDs first
      if (hardcodedStudioIds.containsKey(lowerStudioName)) {
        studioId = hardcodedStudioIds[lowerStudioName];
        debugPrint('Found studio ID from hardcoded list: $studioId');
      } else {
        // Try Jikan API to find studio ID
        String encodedStudio = Uri.encodeComponent(studioName);
        final searchUrl = Uri.parse(
          'https://api.jikan.moe/v4/producers?q=$encodedStudio&limit=5',
        );

        debugPrint('Searching for studio ID: $searchUrl');

        final response = await http.get(searchUrl);

        if (response.statusCode == 200) {
          final data = json.decode(response.body);
          final List<dynamic> producers = data['data'] ?? [];

          if (producers.isNotEmpty) {
            studioId = producers[0]['mal_id'] as int?;
            debugPrint('Found studio ID from Jikan: $studioId');
          }
        }
      }

      // If we found a studio ID, check if it actually HAS any anime
      if (studioId != null) {
        debugPrint('Checking if studio $studioId has any anime...');

        // Check if studio has any anime (get just 1 item to test)
        final animeCheckUrl = Uri.parse(
          'https://api.jikan.moe/v4/anime?producer=$studioId&limit=1',
        );

        final animeResponse = await http.get(animeCheckUrl);

        if (animeResponse.statusCode == 200) {
          final animeData = json.decode(animeResponse.body);
          final List<dynamic> animeList = animeData['data'] ?? [];

          if (animeList.isNotEmpty) {
            debugPrint('Studio HAS anime! Found ${animeList.length}+ items');
            return true;
          } else {
            debugPrint('Studio has NO anime');
            return false;
          }
        } else {
          debugPrint(
            'Failed to check anime for studio: ${animeResponse.statusCode}',
          );
          return false;
        }
      }

      debugPrint('Studio ID not found for: $studioName');
      return false;
    } catch (e) {
      debugPrint('Error checking studio: $e');
      return false;
    }
  }

  // Modified studio tap handler
  // Add this method to check if studio has any anime

  // Modified studio tap handler - stays on details screen if no anime found
  Future<void> _navigateToStudio() async {
    final String? studioName = widget.anime.studio;
    if (studioName == null || studioName.isEmpty) {
      _showStudioErrorMessage(
        'No studio information available for this anime.',
      );
      return;
    }

    // Show loading indicator while checking
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(),
          ],
        ),
      ),
    );

    try {
      final bool hasAnime = await _checkStudioHasAnime();

      if (mounted) {
        Navigator.pop(context); // Close loading dialog
      }

      if (hasAnime) {
        // Studio has anime, navigate
        debugPrint('Studio has anime, navigating to studio screen');
        if (mounted) {
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (ctx) => StudioAnimeScreen(
                studioName: studioName,
              ),
            ),
          );
        }
      } else {
        // Studio doesn't have anime - stay on details screen and show error
        debugPrint('Studio has NO anime, showing error message and staying');
        _showStudioErrorMessage(
          '"$studioName" doesn\'t have any anime listed or is not recognized as a studio or the API service is experiencing issues',
        );
      }
    } catch (e) {
      debugPrint('Error in _navigateToStudio: $e');
      if (mounted) {
        Navigator.pop(context); // Close loading dialog
        _showStudioErrorMessage(
          'Unable to check studio availability. Please check your connection and try again.',
        );
      }
    }
  }

  // Show error message without navigating
  void _showStudioErrorMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          message,
          style: const TextStyle(fontSize: 14),
        ),
        backgroundColor: Colors.red,
        duration: const Duration(seconds: 4),
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.all(16),
      ),
    );
  }

  // String _formatDuration(String? duration) {
  //   if (duration == null || duration.isEmpty) return '';

  //   // Clean up the duration string
  //   if (duration.contains('per ep')) {
  //     return duration.replaceAll('per ep', '');
  //   }
  //   return duration;
  // }

  String _formatAiringStatus(String? status) {
    if (status == null || status.isEmpty) return "Not Yet Aired";

    final words = status.replaceAll('_', ' ').split(' ');

    final formattedWords = words
        .map((word) {
          if (word.isEmpty) return word;
          return word[0].toUpperCase() + word.substring(1);
        })
        .join(' ');

    return formattedWords;
  }

  String _formatDate(String? date) {
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    if (date == null || date.isEmpty) return "?";

    try {
      String dateString = date;
      if (dateString.contains('T')) {
        dateString = dateString.split('T')[0];
      }

      final parts = dateString.split('-');

      // Handle different date formats
      if (parts.length >= 3) {
        // Full date: YYYY-MM-DD
        final year = parts[0];
        final month = int.parse(parts[1]);
        final day = int.parse(parts[2]);

        final monthName = months[month - 1];
        return "$monthName $day, $year";
      } else if (parts.length == 2) {
        // Year and month only: YYYY-MM
        final year = parts[0];
        final month = int.parse(parts[1]);

        final monthName = months[month - 1];
        return "$monthName $year";
      } else if (parts.length == 1) {
        // Year only: YYYY
        return parts[0];
      }

      return date;
    } catch (e) {
      return date; // Return the original string if parsing fails
    }
  }

  String _getDisplayDate(Anime anime) {
    if (anime.airingStatus == 'currently_airing') {
      return "${_formatDate(anime.start_date)} - ?";
    } else if (anime.airingStatus == 'finished_airing') {
      return "${_formatDate(anime.start_date)} - ${_formatDate(anime.end_date)}";
    } else if (anime.airingStatus == 'not_yet_aired') {
      return "${_formatDate(anime.start_date)} - ?";
    }
    return "?";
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

    // Determine the episode count to use
    int episodesToUse = episode;

    // If moving to completed, use total episodes if available
    if (selected == AnimeListStatus.completed) {
      final totalEpisodes = widget.anime.numTotalEpisodes;
      if (totalEpisodes != null && totalEpisodes > 0) {
        episodesToUse = totalEpisodes;
      }
      // If total episodes is unknown (null or 0), keep the current episode value
    }

    final confirmed = await showDialog<bool>(
      context: context,
      barrierDismissible: true,
      builder: (dialogContext) => AlertDialog(
        title: Text("Move to ${_getDisplayName(selected)}?"),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              "Are you sure you want to move ${widget.anime.title} to ${_getDisplayName(selected)}?",
            ),
          ],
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

    // First, add/update the anime to the selected list
    final success = await provider.addOrUpdateAnimeToList(
      widget.anime.id,
      selected,
      widget.anime,
      episodesToUse,
    );

    if (!success && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Failed to add to list'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    // If moving to completed, ask if they want to score it
    if (selected == AnimeListStatus.completed) {
      final shouldScore = await showDialog<bool>(
        context: context,
        barrierDismissible: true,
        builder: (dialogContext) => AlertDialog(
          title: const Text("Rate this Anime?"),
          content: Text(
            "Would you like to rate ${widget.anime.title}?",
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text("No"),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text("Yes", style: TextStyle(color: Colors.blue)),
            ),
          ],
        ),
      );

      if (shouldScore == true && mounted) {
        // Get the updated anime from provider
        final updatedAnime =
            provider.getAnimeById(widget.anime.id) ?? widget.anime;
        final status = _parseAnimeCategory(updatedAnime.currentList!);

        if (status != null) {
          // Open the score picker
          await provider.scoreAnime(
            context,
            status,
            updatedAnime,
            forceShowPicker: true,
          );
        }
      }
    }

    // Update local state if needed
    if (selected == AnimeListStatus.completed && episodesToUse != episode) {
      setState(() {
        currentWatchedEpisode = episodesToUse;
      });
    }

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${widget.anime.title} added to ${_getDisplayName(selected)}',
          ),
          backgroundColor: Colors.green,
        ),
      );
      setState(() {});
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
                  child: GestureDetector(
                    onTap: () {
                      Clipboard.setData(
                        ClipboardData(text: displayAnime.title),
                      );
                      _showCopyConfirmation();
                    },
                    child: Text(
                      displayAnime.title,
                      style: TextStyle(
                        fontSize: MediaQuery.sizeOf(context).width / 18,
                        fontStyle: FontStyle.italic,
                      ),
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

                                    const SizedBox(height: 5),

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

                              const SizedBox(height: 10),

                              Text(
                                displayAnime.globalScore != null
                                    ? "Score: ${displayAnime.globalScore}"
                                    : "Score: N/A",
                                style: TextStyle(
                                  fontSize:
                                      MediaQuery.sizeOf(context).width / 22,
                                ),
                              ),

                              GestureDetector(
                                onTap: _navigateToStudio,
                                child: Text(
                                  displayAnime.studio != null
                                      ? "${displayAnime.studio}"
                                      : "N/A",
                                  style: TextStyle(
                                    fontSize:
                                        MediaQuery.sizeOf(context).width / 22,
                                    color: Color.fromARGB(255, 103, 80, 164),
                                  ),
                                ),
                              ),

                              Row(
                                children: [
                                  Text(
                                    displayAnime.rank != null
                                        ? "Rank: # ${displayAnime.rank}"
                                        : "Rank: N/A",
                                    style: TextStyle(
                                      fontSize:
                                          MediaQuery.sizeOf(context).width / 22,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                // Media Type + Airing Status Row
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                  child: Row(
                    children: [
                      Text(
                        displayAnime.mediaType != null
                            ? _formatMediaType(displayAnime.mediaType)
                            : "N/A",
                        style: TextStyle(
                          fontSize: MediaQuery.sizeOf(context).width / 25,
                        ),
                      ),

                      SizedBox(
                        width: MediaQuery.sizeOf(context).width / 10,
                      ),

                      Text(
                        _formatAiringStatus(displayAnime.airingStatus),
                        style: TextStyle(
                          fontSize: MediaQuery.sizeOf(context).width / 25,
                        ),
                      ),
                    ],
                  ),
                ),

                Container(
                  padding: EdgeInsets.fromLTRB(10, 0, 0, 0),
                  width: MediaQuery.sizeOf(context).width / 2,
                  child: Divider(
                    color: Colors.black,
                    thickness: 1,
                  ),
                ),

                // Airing Dates
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 4,
                  ),
                  child: Text(
                    _getDisplayDate(displayAnime),
                    style: TextStyle(
                      fontSize: MediaQuery.sizeOf(context).width / 24,
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 4,
                  ),
                  child: Text(
                    widget.episodeLength != null
                        ? "${widget.episodeLength}"
                        : "? min. per ep.",
                    style: TextStyle(
                      fontSize: MediaQuery.sizeOf(context).width / 24,
                    ),
                  ),
                ),

                // Characters Button + Sub/Dub Tag Row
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

                // ==========================================
                // GENRES SECTION
                // ==========================================
                if (displayAnime.genreNames.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 12,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: displayAnime.genreNames.map((genreName) {
                            return Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: const Color.fromARGB(255, 255, 255, 255),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                genreName,
                                style: const TextStyle(
                                  color: Color.fromARGB(255, 0, 0, 0),
                                  fontWeight: FontWeight.bold,
                                  fontSize: 12,
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                      ],
                    ),
                  ),

                // Synopsis
                Padding(
                  padding: const EdgeInsets.all(10),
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
