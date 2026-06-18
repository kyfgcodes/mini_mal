// lib/screens/anime_details_screen.dart
// ignore_for_file: use_build_context_synchronously

import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:mini_mal/models/anime.dart';

import 'package:mini_mal/providers/animeListProvider.dart';
import 'package:mini_mal/screens/characters_screen.dart';
import 'package:mini_mal/screens/searchScreen.dart';
import 'package:mini_mal/screens/studio_screen.dart';
import 'package:mini_mal/services/jikan_service.dart';
import 'package:mini_mal/services/sub_dub_service.dart';
import 'package:provider/provider.dart';

import 'package:intl/intl.dart';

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

  static const Color darkBlue = Color(0xFF0469FC);
  // static const Color lightBlue = Color(0xFF00D6FF);
  // static const Color modernGrey = Color(0xFF1E1E1E);

  final JikanService _jikanService = JikanService();

  // Add these variables
  bool _isLoadingDubStatus = true;
  bool _hasEnglishDub = false;

  // Lazy loading related anime variables
  List<RelatedAnime>? _lazyRelatedAnime;
  bool _isLoadingRelated = false;
  bool _hasLoadedRelated = false;
  final ScrollController _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    controller = TextEditingController();
    currentWatchedEpisode = widget.anime.numEpisodesWatched ?? 0;
    _checkDubStatus();

    // Load related anime immediately instead of waiting for scroll
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadRelatedAnime();
    });

    // Keep scroll listener for additional loading if needed, but not required
    _scrollController.addListener(_onScroll);
  }

  void _onScroll() {
    // Check if user has scrolled near the bottom
    if (!_hasLoadedRelated &&
        !_isLoadingRelated &&
        _scrollController.hasClients &&
        _scrollController.position.pixels >=
            _scrollController.position.maxScrollExtent - 500) {
      _loadRelatedAnime();
    }
  }

  Future<void> _loadRelatedAnime() async {
    if (_hasLoadedRelated || _isLoadingRelated) return;

    setState(() {
      _isLoadingRelated = true;
    });

    // The widget.anime already has relatedAnime from the API!
    // Check if it's already loaded
    if (widget.anime.relatedAnime != null &&
        widget.anime.relatedAnime!.isNotEmpty) {
      debugPrint(
        '✅ Using existing related anime data: ${widget.anime.relatedAnime!.length} items',
      );
      setState(() {
        _lazyRelatedAnime = widget.anime.relatedAnime;
        _isLoadingRelated = false;
        _hasLoadedRelated = true;
      });
      return;
    }

    // If not, fetch from API (fallback)
    debugPrint('🔄 Fetching related anime from API');
    final provider = Provider.of<Animelistprovider>(context, listen: false);
    final related = await provider.fetchRelatedAnimeMAL(widget.anime.id);

    if (mounted) {
      setState(() {
        _lazyRelatedAnime = related;
        _isLoadingRelated = false;
        _hasLoadedRelated = true;
      });
    }
  }

  String _formatSource(String? source) {
    if (source == null || source.isEmpty) return "N/A";

    switch (source.toLowerCase()) {
      case 'original':
        return 'Original';
      case 'manga':
        return 'Manga';
      case 'light_novel':
        return 'Light Novel';
      case 'novel':
        return 'Novel';
      case 'visual_novel':
        return 'Visual Novel';
      case '4_koma_manga':
        return '4-Koma Manga';
      case 'web_manga':
        return 'Web Manga';
      case 'web_novel':
        return 'Web Novel';
      case 'mixed_media':
        return 'Mixed Media';
      case 'game':
        return 'Game';
      case 'card_game':
        return 'Card Game';
      case 'book':
        return 'Book';
      case 'picture_book':
        return 'Picture Book';
      case 'radio':
        return 'Radio';
      case 'music':
        return 'Music';
      case 'other':
        return 'Other';
      default:
        // Capitalize first letter
        return source[0].toUpperCase() + source.substring(1);
    }
  }

  Future<void> _deleteAnime() async {
    final provider = Provider.of<Animelistprovider>(context, listen: false);

    // Find the status by checking all lists
    AnimeListStatus? status;

    if (provider.watching.any((a) => a.id == widget.anime.id)) {
      status = AnimeListStatus.watching;
    } else if (provider.planToWatch.any((a) => a.id == widget.anime.id)) {
      status = AnimeListStatus.plan_to_watch;
    } else if (provider.completed.any((a) => a.id == widget.anime.id)) {
      status = AnimeListStatus.completed;
    } else if (provider.onHold.any((a) => a.id == widget.anime.id)) {
      status = AnimeListStatus.on_hold;
    } else if (provider.dropped.any((a) => a.id == widget.anime.id)) {
      status = AnimeListStatus.dropped;
    }

    if (status == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Could not determine anime status"),
            backgroundColor: Colors.red,
          ),
        );
      }
      return;
    }

    // Show confirmation dialog
    final confirmed = await showDialog<bool>(
      context: context,
      barrierDismissible: true,
      builder: (dialogContext) => AlertDialog(
        title: const Text("Delete Anime?"),
        content: Text(
          "Are you sure you want to delete\n${widget.anime.englishTitle}\nfrom your ${_getDisplayName(status!)} list?",
          textAlign: TextAlign.center,
        ),
        actionsAlignment: MainAxisAlignment.spaceEvenly,
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text(
              "Cancel",
              style: TextStyle(color: Colors.grey),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text(
              "Delete",
              style: TextStyle(color: Colors.redAccent),
            ),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    // Show loading indicator
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(child: CircularProgressIndicator()),
    );

    // Delete the anime using provider's removeAnime method
    await provider.removeAnime(widget.anime, status);

    // Dismiss loading dialog
    if (mounted && Navigator.canPop(context)) {
      Navigator.pop(context);
    }

    if (mounted) {
      debugPrint('🗑️ Deleting anime with status: ${_getDisplayName(status)}');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text("${widget.anime.englishTitle} removed from your list"),
          backgroundColor: Colors.green,
          duration: const Duration(seconds: 1),
        ),
      );
      // Go back to previous screen
      Navigator.pop(context);
    }
  }

  // Add this helper method to the _AnimeDetailsScreenState class
  String _formatNumberWithCommas(int number) {
    final numberFormat = NumberFormat('#,###');
    return numberFormat.format(number);
  }

  String _formatMediaType(String? mediaType) {
    if (mediaType == null || mediaType.isEmpty) return "Unknown";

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

  void _showRomajiTitleDialog(String romajiTitle) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Romaji Title'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              romajiTitle,
              style: const TextStyle(fontSize: 16),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: () {
                Clipboard.setData(ClipboardData(text: romajiTitle));
                Navigator.pop(context);
                _showCopyConfirmation();
              },
              icon: const Icon(Icons.copy),
              label: const Text('Copy to Clipboard'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Future<bool> _checkStudioHasAnimeWithName(String studioName) async {
    if (studioName.isEmpty) return false;

    try {
      String lowerStudioName = studioName.toLowerCase().trim();

      final Map<String, int> hardcodedStudioIds = {
        'gainax': 6,
        'toei animation': 18,
        'toei': 18,
        'actas': 60,
        'bandai namco pictures': 1258,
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

      if (hardcodedStudioIds.containsKey(lowerStudioName)) {
        studioId = hardcodedStudioIds[lowerStudioName];
      } else {
        String encodedStudio = Uri.encodeComponent(studioName);
        final searchUrl = Uri.parse(
          'https://api.jikan.moe/v4/producers?q=$encodedStudio&limit=5',
        );
        final response = await http.get(searchUrl);
        if (response.statusCode == 200) {
          final data = json.decode(response.body);
          final List<dynamic> producers = data['data'] ?? [];
          if (producers.isNotEmpty) {
            studioId = producers[0]['mal_id'] as int?;
          }
        }
      }

      if (studioId != null) {
        final animeCheckUrl = Uri.parse(
          'https://api.jikan.moe/v4/anime?producer=$studioId&limit=1',
        );
        final animeResponse = await http.get(animeCheckUrl);
        if (animeResponse.statusCode == 200) {
          final animeData = json.decode(animeResponse.body);
          final List<dynamic> animeList = animeData['data'] ?? [];
          return animeList.isNotEmpty;
        }
      }
      return false;
    } catch (e) {
      debugPrint('Error checking studio: $e');
      return false;
    }
  }

  Future<void> _navigateToStudio({String? studioName}) async {
    // Use the provided studioName parameter, or fall back to widget.anime.studio
    final String? targetStudio = studioName ?? widget.anime.studio;

    if (targetStudio == null || targetStudio.isEmpty) {
      _showStudioErrorMessage(
        'No studio information available for this anime.',
      );
      return;
    }

    // Show loading indicator
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(child: CircularProgressIndicator()),
    );

    bool hasAnime = false;
    bool apiFailed = false;

    try {
      final bool result = await _checkStudioHasAnimeWithName(targetStudio);
      hasAnime = result;
    } catch (e) {
      debugPrint('⚠️ Studio check failed: $e');
      apiFailed = true;
    }

    // Dismiss loading dialog
    if (mounted && Navigator.canPop(context)) {
      Navigator.pop(context);
    }

    if (!mounted) return;

    // Navigate if the studio has anime OR if the API failed (but show a warning)
    if (hasAnime || apiFailed) {
      if (apiFailed) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              '⚠️ Studio check failed. Some info may be incomplete.',
              style: TextStyle(fontSize: 14),
            ),
            backgroundColor: Colors.orange,
            duration: Duration(seconds: 2),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }

      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (ctx) => StudioAnimeScreen(studioName: targetStudio),
        ),
      );
    } else {
      _showStudioErrorMessage(
        'The API is currently down or having issues, try again later',
      );
    }
  }

  void _showStudioErrorMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message, style: const TextStyle(fontSize: 14)),
        backgroundColor: Colors.red,
        duration: const Duration(seconds: 2),
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.all(16),
      ),
    );
  }

  String _formatAiringStatus(String? status) {
    if (status == null || status.isEmpty) return "Not Yet Aired";
    final words = status.replaceAll('_', ' ').split(' ');
    final formattedWords = words
        .map((word) => word[0].toUpperCase() + word.substring(1))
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
      if (dateString.contains('T')) dateString = dateString.split('T')[0];
      final parts = dateString.split('-');

      if (parts.length >= 3) {
        final year = parts[0];
        final month = int.parse(parts[1]);
        final day = int.parse(parts[2]);
        return "${months[month - 1]} $day, $year";
      } else if (parts.length == 2) {
        final year = parts[0];
        final month = int.parse(parts[1]);
        return "${months[month - 1]} $year";
      } else if (parts.length == 1) {
        return parts[0];
      }
      return date;
    } catch (e) {
      return date;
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
    _scrollController.dispose();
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

    int episodesToUse = episode;
    if (selected == AnimeListStatus.completed) {
      final totalEpisodes = widget.anime.numTotalEpisodes;
      if (totalEpisodes != null && totalEpisodes > 0) {
        episodesToUse = totalEpisodes;
      }
    }

    // REMOVED: The confirmation dialog that asked "Are you sure you want to move X to Y?"
    // Now it just immediately adds/updates the anime to the selected list

    final success = await provider.addOrUpdateAnimeToList(
      widget.anime.id,
      selected,
      widget.anime,
      episodesToUse,
      context,
    );
    if (!success && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Failed to add to list. Try again later'),
          backgroundColor: Colors.red,
          duration: Duration(seconds: 1),
        ),
      );
      return;
    }

    if (selected == AnimeListStatus.completed && episodesToUse != episode) {
      setState(() => currentWatchedEpisode = episodesToUse);
    }

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${widget.anime.englishTitle} added to ${_getDisplayName(selected)}',
          ),
          backgroundColor: Colors.green,
          duration: Duration(seconds: 1),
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

    // Validate and clamp episode number
    final totalEpisodes = currentAnime.numTotalEpisodes;
    int finalEpisode = episodeNumber ?? currentWatchedEpisode;

    if (totalEpisodes != null && totalEpisodes > 0) {
      if (finalEpisode > totalEpisodes) {
        finalEpisode = totalEpisodes;
        setState(() {
          currentWatchedEpisode = totalEpisodes;
        });
      } else if (finalEpisode < 0) {
        finalEpisode = 0;
        setState(() {
          currentWatchedEpisode = 0;
        });
      }
    } else if (finalEpisode < 0) {
      finalEpisode = 0;
      setState(() {
        currentWatchedEpisode = 0;
      });
    }

    // Show loading dialog with transparent background
    showDialog(
      context: context,
      barrierDismissible: false,
      barrierColor: Colors.transparent, // Makes the background not darken
      builder: (_) => const Center(
        child: Material(
          color: Colors.transparent,
          child: Card(
            color: Color(0xFF1E1E1E),
            elevation: 8,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.all(Radius.circular(16)),
            ),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: 24, vertical: 16),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: 24,
                    height: 24,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.5,
                      color: Colors.blueAccent,
                    ),
                  ),
                  SizedBox(width: 16),
                  Text(
                    'Updating...',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    final success = await provider.incrementEpisodeForAnime(
      widget.anime.id,
      status,
      finalEpisode,
      context,
    );

    // Dismiss loading dialog
    if (mounted && Navigator.canPop(context)) {
      Navigator.pop(context);
    }

    if (success && mounted) {
      setState(() {});
      // No success snackbar - just update the UI silently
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
            animeTitle: widget.anime.englishTitle,
          ),
        ),
      );
    } catch (e) {
      if (mounted && Navigator.canPop(context)) Navigator.pop(context);
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(
          SnackBar(
            content: Text(
              'Character data is unavailable. Please try again later.',
            ),
          ),
        );
      }
    }
  }

  Map<String, List<RelatedAnime>> _groupRelatedAnimeByType(
    List<RelatedAnime> related,
  ) {
    final Map<String, List<RelatedAnime>> grouped = {};
    for (final item in related) {
      if (!grouped.containsKey(item.relationType)) {
        grouped[item.relationType] = [];
      }
      grouped[item.relationType]!.add(item);
    }
    return grouped;
  }

  Future<void> _navigateToRelatedAnime(int animeId, String title) async {
    final provider = Provider.of<Animelistprovider>(context, listen: false);

    // Try to get existing anime from provider (this has the correct episode count)
    final existingAnime = provider.getAnimeById(animeId);

    if (existingAnime != null) {
      // We already have the anime in our lists - navigate immediately
      // Fetch synopsis and episode length in the background
      final episodeLength = await provider.fetchEpisodeLengthJikan(animeId);
      final synopsis =
          await provider.fetchSynopsis(animeId) ?? 'No synopsis available';

      if (mounted) {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => AnimeDetailsScreen(
              anime: existingAnime,
              episodeLength: episodeLength,
              synopsis: synopsis,
              animeCategory: existingAnime.currentList ?? 'Unknown',
            ),
          ),
        );
      }
    } else {
      // Anime not in user's lists - fetch basic details first
      final completeAnime = await provider.fetchSingleAnimeDetails(animeId);
      final episodeLength = await provider.fetchEpisodeLengthJikan(animeId);
      final synopsis =
          await provider.fetchSynopsis(animeId) ?? 'No synopsis available';

      if (mounted && completeAnime != null) {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => AnimeDetailsScreen(
              anime: completeAnime,
              episodeLength: episodeLength,
              synopsis: synopsis,
              animeCategory: completeAnime.currentList ?? 'Unknown',
            ),
          ),
        );
      }
    }
  }

  void _showFullScreenImage(String imageUrl) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => Scaffold(
          backgroundColor: Colors.black,
          appBar: AppBar(
            backgroundColor: Colors.black,
            iconTheme: const IconThemeData(color: Colors.white),
            title: const Text(
              'Image Preview',
              style: TextStyle(color: Colors.white),
            ),
            elevation: 0,
          ),
          body: LayoutBuilder(
            builder: (context, constraints) {
              return InteractiveViewer(
                minScale: 0.5,
                maxScale: 4.0,
                child: SizedBox(
                  width: constraints.maxWidth,
                  height: constraints.maxHeight,
                  child: Image.network(
                    imageUrl,
                    fit: BoxFit.contain,
                    loadingBuilder: (context, child, loadingProgress) {
                      if (loadingProgress == null) return child;
                      return Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const CircularProgressIndicator(),
                            const SizedBox(height: 16),
                            Text(
                              'Loading... ${((loadingProgress.cumulativeBytesLoaded / (loadingProgress.expectedTotalBytes ?? 1)) * 100).toStringAsFixed(0)}%',
                              style: const TextStyle(color: Colors.white54),
                            ),
                          ],
                        ),
                      );
                    },
                    errorBuilder: (context, error, stackTrace) => const Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.broken_image,
                            size: 64,
                            color: Colors.white54,
                          ),
                          SizedBox(height: 16),
                          Text(
                            'Failed to load image',
                            style: TextStyle(color: Colors.white54),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<Animelistprovider>(
      builder: (context, provider, child) {
        final displayAnime =
            provider.getAnimeById(widget.anime.id) ?? widget.anime;

        return Scaffold(
          backgroundColor: const Color.fromARGB(255, 94, 180, 230),

          appBar: AppBar(
            backgroundColor: const Color.fromARGB(255, 94, 180, 230),
            title: const Text("Anime Details"),
            actions: [
              // Only show the delete button if the anime is in a list
              if (displayAnime.inList)
                PopupMenuButton<String>(
                  icon: const Icon(Icons.more_vert, color: Colors.black87),
                  onSelected: (value) async {
                    if (value == 'delete') {
                      await _deleteAnime();
                    }
                  },
                  itemBuilder: (context) => [
                    const PopupMenuItem<String>(
                      value: 'delete',
                      child: Row(
                        children: [
                          Icon(
                            Icons.delete_outline,
                            color: Colors.redAccent,
                            size: 20,
                          ),
                          SizedBox(width: 12),
                          Text(
                            'Delete from list',
                            style: TextStyle(color: Colors.redAccent),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
            ],
          ),

          body: SingleChildScrollView(
            controller: _scrollController,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Title with copy on tap and long-press to show Romaji title
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 12, 16, 8),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Flexible(
                        child: GestureDetector(
                          onTap: () {
                            Clipboard.setData(
                              ClipboardData(text: displayAnime.englishTitle),
                            );
                            _showCopyConfirmation();
                          },
                          child: Text(
                            displayAnime.englishTitle,
                            style: TextStyle(
                              fontSize: MediaQuery.sizeOf(context).width / 18,
                              fontStyle: FontStyle.italic,
                              shadows: const [
                                Shadow(
                                  color: Colors.black12,
                                  blurRadius: 2,
                                  offset: Offset(0, 1),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      // Only show the romaji dropdown arrow if:
                      // 1. There IS a romaji title, AND
                      // 2. The romaji title is different from the English title
                      if (displayAnime.romajiTitle != null &&
                          displayAnime.romajiTitle!.isNotEmpty &&
                          displayAnime.romajiTitle!.toLowerCase() !=
                              displayAnime.englishTitle.toLowerCase())
                        const SizedBox(width: 8),
                      if (displayAnime.romajiTitle != null &&
                          displayAnime.romajiTitle!.isNotEmpty &&
                          displayAnime.romajiTitle!.toLowerCase() !=
                              displayAnime.englishTitle.toLowerCase())
                        GestureDetector(
                          onTap: () {
                            final originalTitle = displayAnime.romajiTitle;
                            if (originalTitle != null &&
                                originalTitle.isNotEmpty) {
                              _showRomajiTitleDialog(originalTitle);
                            } else {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('No Romaji title available'),
                                  duration: Duration(seconds: 2),
                                ),
                              );
                            }
                          },
                          child: Icon(
                            Icons.arrow_drop_down_rounded,
                            size: MediaQuery.sizeOf(context).width / 11,
                            color: const Color.fromARGB(255, 0, 0, 0),
                          ),
                        ),
                    ],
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
                          children: [
                            Padding(
                              padding: const EdgeInsets.all(6),
                              child: GestureDetector(
                                onTap: () {
                                  final imageUrl =
                                      displayAnime.mainPicture['large']
                                          as String?;
                                  if (imageUrl != null && imageUrl.isNotEmpty) {
                                    _showFullScreenImage(imageUrl);
                                  }
                                },
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(10),
                                  child: Image.network(
                                    displayAnime.mainPicture['large']
                                            as String? ??
                                        '',
                                    fit: BoxFit.cover,
                                    width: double.infinity,
                                    height: double.infinity,
                                    errorBuilder: (_, _, _) =>
                                        const Icon(Icons.image_not_supported),
                                  ),
                                ),
                              ),
                            ),
                            // Score button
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

                                    final oldScore = currentAnime.score;
                                    final RenderBox button =
                                        context.findRenderObject() as RenderBox;

                                    final success = await provider
                                        .updateAnimeScore(
                                          widget.anime.id,
                                          -1,
                                          status,
                                          currentAnime,
                                          context,
                                          buttonRenderBox: button,
                                        );

                                    if (success && mounted) {
                                      setState(() {});
                                      final updatedAnime =
                                          provider.getAnimeById(
                                            widget.anime.id,
                                          ) ??
                                          currentAnime;
                                      final newScore = updatedAnime.score;

                                      String message;
                                      Color backgroundColor;

                                      if (newScore == null || newScore == 0) {
                                        message = "Score removed";
                                        backgroundColor = Colors.orange;
                                      } else if (oldScore == null ||
                                          oldScore == 0) {
                                        message = "Score set to $newScore ★";
                                        backgroundColor = Colors.green;
                                      } else {
                                        message = "Score updated!";
                                        backgroundColor = Colors.green;
                                      }

                                      ScaffoldMessenger.of(
                                        context,
                                      ).showSnackBar(
                                        SnackBar(
                                          content: Text(message),
                                          duration: const Duration(seconds: 2),
                                          backgroundColor: backgroundColor,
                                        ),
                                      );
                                    }
                                  },
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 6,
                                    ),
                                    decoration: BoxDecoration(
                                      color: const Color.fromARGB(
                                        134,
                                        4,
                                        103,
                                        252,
                                      ),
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
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(10, 0, 16, 0),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // Button section
                              if (displayAnime.inList)
                                ElevatedButton(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: darkBlue,
                                    elevation: 5,
                                    minimumSize: const Size(100, 45),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 16,
                                      vertical: 8,
                                    ),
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
                                    ),
                                  ),
                                )
                              else
                                Column(
                                  children: [
                                    ElevatedButton.icon(
                                      icon: const Icon(Icons.add, size: 20),
                                      label: Text(
                                        'Add to List',
                                        style: TextStyle(
                                          fontSize:
                                              MediaQuery.sizeOf(context).width /
                                              24,
                                        ),
                                      ),
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: Colors.white,
                                        elevation: 5,
                                        minimumSize: const Size(100, 45),
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                            15,
                                          ),
                                        ),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 16,
                                          vertical: 8,
                                        ),
                                      ),
                                      onPressed: () => _showAddToListMenu(0),
                                    ),
                                  ],
                                ),
                              const SizedBox(height: 5),
                              if (displayAnime.inList)
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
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
                                              final totalEpisodes =
                                                  displayAnime.numTotalEpisodes;
                                              int? ep = int.tryParse(value);

                                              if (ep != null) {
                                                // Validate and clamp episode number
                                                if (totalEpisodes != null &&
                                                    totalEpisodes > 0) {
                                                  if (ep > totalEpisodes) {
                                                    ep = totalEpisodes;
                                                  } else if (ep < 0) {
                                                    ep = 0;
                                                  }
                                                } else if (ep < 0) {
                                                  ep = 0;
                                                }

                                                setState(() {
                                                  currentWatchedEpisode = ep!;
                                                });
                                                _incrementEpisodeAndPop(ep);
                                              }
                                              controller.clear();
                                            },
                                          ),
                                        ),
                                        const SizedBox(width: 4),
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
                                    const SizedBox(height: 8),
                                    Row(
                                      children: [
                                        SizedBox(
                                          width: 60,
                                          height: 40,
                                          child: GestureDetector(
                                            onTapDown: (_) =>
                                                timer = Timer.periodic(
                                                  const Duration(
                                                    milliseconds: 200,
                                                  ),
                                                  (t) => setState(() {
                                                    if (currentWatchedEpisode >
                                                        0) {
                                                      currentWatchedEpisode--;
                                                    }
                                                  }),
                                                ),
                                            onTapUp: (_) {
                                              int newValue =
                                                  currentWatchedEpisode - 1;

                                              if (newValue < 0) {
                                                newValue = 0;
                                              }

                                              setState(() {
                                                currentWatchedEpisode =
                                                    newValue;
                                              });
                                              _incrementEpisodeAndPop(
                                                currentWatchedEpisode,
                                              );
                                              timer.cancel();
                                            },
                                            onTapCancel: () => timer.cancel(),
                                            child: Container(
                                              decoration: BoxDecoration(
                                                color: darkBlue,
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
                                          width: 60,
                                          height: 40,
                                          child: GestureDetector(
                                            onTapDown: (_) =>
                                                timer = Timer.periodic(
                                                  const Duration(
                                                    milliseconds: 200,
                                                  ),
                                                  (t) => setState(
                                                    () =>
                                                        currentWatchedEpisode++,
                                                  ),
                                                ),
                                            onTapUp: (_) {
                                              int newValue =
                                                  currentWatchedEpisode + 1;
                                              final totalEpisodes =
                                                  displayAnime.numTotalEpisodes;

                                              if (totalEpisodes != null &&
                                                  totalEpisodes > 0 &&
                                                  newValue > totalEpisodes) {
                                                newValue = totalEpisodes;
                                              }

                                              setState(() {
                                                currentWatchedEpisode =
                                                    newValue;
                                              });
                                              _incrementEpisodeAndPop(
                                                currentWatchedEpisode,
                                              );
                                              timer.cancel();
                                            },
                                            onTapCancel: () => timer.cancel(),
                                            child: Container(
                                              decoration: BoxDecoration(
                                                color: darkBlue,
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
                              const SizedBox(height: 8),
                              // Show total episodes only when anime is NOT in any list
                              if (!displayAnime.inList &&
                                  displayAnime.numTotalEpisodes != null &&
                                  displayAnime.numTotalEpisodes! > 0)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 2),
                                  child: Text(
                                    "Episodes: ${displayAnime.numTotalEpisodes}",
                                    style: TextStyle(
                                      fontSize:
                                          MediaQuery.sizeOf(context).width / 26,
                                      color: const Color.fromARGB(255, 0, 0, 0),
                                    ),
                                  ),
                                ),
                              Text(
                                displayAnime.globalScore != null
                                    ? "Score: ${displayAnime.globalScore}"
                                    : "Score: N/A",
                                style: TextStyle(
                                  fontSize:
                                      MediaQuery.sizeOf(context).width / 26,
                                ),
                              ),
                              // Studios Section
                              // Studios Section
                              if (displayAnime.studios != null &&
                                  displayAnime.studios!.isNotEmpty)
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    ConstrainedBox(
                                      constraints: BoxConstraints(
                                        maxHeight:
                                            MediaQuery.sizeOf(context).height /
                                            15, // Limit height to show ~3-4 studios
                                      ),
                                      child: SingleChildScrollView(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: displayAnime.studios!.map((
                                            studioName,
                                          ) {
                                            return Padding(
                                              padding: const EdgeInsets.only(
                                                bottom: 2,
                                              ),
                                              child: GestureDetector(
                                                onTap: () => _navigateToStudio(
                                                  studioName: studioName,
                                                ),
                                                child: Text(
                                                  studioName,
                                                  style: TextStyle(
                                                    fontStyle: FontStyle.italic,
                                                    fontWeight: FontWeight.bold,
                                                    fontSize:
                                                        MediaQuery.sizeOf(
                                                          context,
                                                        ).width /
                                                        26,
                                                    color: const Color.fromARGB(
                                                      255,
                                                      103,
                                                      80,
                                                      164,
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            );
                                          }).toList(),
                                        ),
                                      ),
                                    ),
                                  ],
                                )
                              else
                                Text(
                                  "Studio: N/A",
                                  style: TextStyle(
                                    fontStyle: FontStyle.italic,
                                    fontSize:
                                        MediaQuery.sizeOf(context).width / 26,
                                    color: Colors.purple,
                                  ),
                                ),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  displayAnime.rank != null
                                      ? Text(
                                          "Rank: #${displayAnime.rank}",
                                          style: TextStyle(
                                            fontSize:
                                                MediaQuery.sizeOf(
                                                  context,
                                                ).width /
                                                26,
                                          ),
                                        )
                                      : Text(
                                          "Rank: N/A",
                                          style: TextStyle(
                                            fontSize:
                                                MediaQuery.sizeOf(
                                                  context,
                                                ).width /
                                                26,
                                          ),
                                        ),
                                  if (displayAnime.members != null &&
                                      displayAnime.members! > 0)
                                    Text(
                                      "Members: ${_formatNumberWithCommas(displayAnime.members!)}",
                                      style: TextStyle(
                                        fontSize:
                                            MediaQuery.sizeOf(context).width /
                                            26,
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
                          fontSize: MediaQuery.sizeOf(context).width / 28,
                        ),
                      ),
                      SizedBox(width: MediaQuery.sizeOf(context).width / 12),
                      Text(
                        _formatAiringStatus(displayAnime.airingStatus),
                        style: TextStyle(
                          fontSize: MediaQuery.sizeOf(context).width / 28,
                        ),
                      ),
                    ],
                  ),
                ),

                Container(
                  padding: EdgeInsets.fromLTRB(10, 0, 0, 0),
                  width: MediaQuery.sizeOf(context).width / 2,
                  child: Divider(color: Colors.black, thickness: 1),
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
                  child: Row(
                    children: [
                      Text(
                        'Source:',
                        style: TextStyle(
                          fontSize: MediaQuery.sizeOf(context).width / 24,
                        ),
                      ),
                      SizedBox(width: MediaQuery.sizeOf(context).width / 28),

                      Text(
                        displayAnime.source != null &&
                                displayAnime.source!.isNotEmpty
                            ? _formatSource(displayAnime.source)
                            : "N/A",
                        style: TextStyle(
                          fontSize: MediaQuery.sizeOf(context).width / 24,
                        ),
                      ),
                    ],
                  ),
                ),

                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 4,
                  ),
                  child: Text(
                    widget.episodeLength != null
                        ? widget.episodeLength!
                        : "? min. per ep.",
                    style: TextStyle(
                      fontSize: MediaQuery.sizeOf(context).width / 24,
                    ),
                  ),
                ),

                // Characters Button + Sub/Dub Tag Row
                Padding(
                  padding: const EdgeInsets.only(left: 6, top: 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          SizedBox(
                            height: MediaQuery.sizeOf(context).height / 20,
                            width: MediaQuery.sizeOf(context).width / 2,
                            child: ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                elevation: 5,
                                backgroundColor:
                                    Colors.white, // Your button color
                                foregroundColor: Colors.purple,
                                splashFactory: InkRipple.splashFactory,
                              ),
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
                          if (!_isLoadingDubStatus)
                            Container(
                              margin: const EdgeInsets.only(left: 20),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 10,
                              ),
                              decoration: BoxDecoration(
                                color: _hasEnglishDub
                                    ? Colors.purple
                                    : Colors.blue,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                _hasEnglishDub ? "Sub & Dub" : "Sub",
                                style: TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                  fontSize:
                                      MediaQuery.sizeOf(context).width / 25,
                                ),
                              ),
                            ),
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
                    ],
                  ),
                ),
                // GENRES SECTION
                if (displayAnime.genreNames.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 12,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SizedBox(height: 4),
                        Wrap(
                          spacing: 10,
                          runSpacing: 10,
                          children: displayAnime.genreNames
                              .map(
                                (genreName) => Material(
                                  elevation: 8,
                                  borderRadius: BorderRadius.circular(5),
                                  color: Colors.white,
                                  child: InkWell(
                                    onTap: () {
                                      Navigator.push(
                                        context,
                                        MaterialPageRoute(
                                          builder: (context) => searchScreen(
                                            initialSearchQuery: genreName,
                                          ),
                                        ),
                                      );
                                    },
                                    borderRadius: BorderRadius.circular(12),
                                    splashColor: Colors.blue.withValues(
                                      alpha: 0.3,
                                    ),
                                    highlightColor: Colors.blue.withValues(
                                      alpha: 0.1,
                                    ),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 4,
                                      ),
                                      child: Text(
                                        genreName,
                                        style: TextStyle(
                                          color: Colors.black,
                                          fontWeight: FontWeight.bold,
                                          fontSize:
                                              MediaQuery.sizeOf(context).width /
                                              24,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              )
                              .toList(),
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

                // RELATED ANIME SECTION
                if (_lazyRelatedAnime != null && _lazyRelatedAnime!.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 12,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Related Anime',
                          style: TextStyle(
                            fontSize: MediaQuery.sizeOf(context).width / 20,
                            fontWeight: FontWeight.bold,
                            color: Colors.black87,
                          ),
                        ),
                        const SizedBox(height: 8),
                        ..._groupRelatedAnimeByType(
                          _lazyRelatedAnime!,
                        ).entries.map(
                          (entry) => Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                entry.key,
                                style: TextStyle(
                                  fontSize:
                                      MediaQuery.sizeOf(context).width / 24,
                                  fontWeight: FontWeight.w600,
                                  color: Colors.black,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: entry.value.map(
                                  (related) {
                                    final displayTitle =
                                        (related.englishTitle != null &&
                                            related.englishTitle!.isNotEmpty)
                                        ? related.englishTitle!
                                        : related.romajiTitle;

                                    return Padding(
                                      padding: const EdgeInsets.only(bottom: 6),
                                      child: Material(
                                        color: Colors.transparent,
                                        child: InkWell(
                                          onTap: () => _navigateToRelatedAnime(
                                            related.id,
                                            displayTitle,
                                          ),
                                          borderRadius: BorderRadius.circular(
                                            15,
                                          ),
                                          splashColor: Colors.blue.withValues(
                                            alpha: 0.3,
                                          ),
                                          highlightColor: Colors.blue
                                              .withValues(alpha: 0.1),
                                          child: Padding(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 4,
                                              vertical: 4,
                                            ),
                                            child: Text(
                                              displayTitle,
                                              style: TextStyle(
                                                color: const Color.fromARGB(
                                                  255,
                                                  89,
                                                  33,
                                                  243,
                                                ),
                                                fontWeight: FontWeight.w500,
                                                fontStyle: FontStyle.italic,
                                                fontSize:
                                                    MediaQuery.sizeOf(
                                                      context,
                                                    ).width /
                                                    24,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    );
                                  },
                                ).toList(),
                              ),
                              const SizedBox(height: 12),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),

                // Loading indicator for related anime
                if (_isLoadingRelated)
                  const Padding(
                    padding: EdgeInsets.all(16),
                    child: Center(
                      child: SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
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
