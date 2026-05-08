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
import 'package:mini_mal/screens/searchScreen.dart';

import 'package:mini_mal/screens/studio_screen.dart';
import 'package:mini_mal/services/jikan_service.dart';
import 'package:mini_mal/services/sub_dub_service.dart';
import 'package:provider/provider.dart';
import 'package:mini_mal/utils/navigation_mixin.dart';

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

  bool _isLoadingDubStatus = true;
  bool _hasEnglishDub = false;

  // For lazy loading missing data
  bool _isLoadingMissingData = false;
  String? _loadedSynopsis;
  String? _loadedEpisodeLength;
  Anime? _completeAnime; // Store complete anime with romaji/english titles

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
    _scrollController.addListener(_onScroll);

    // Load missing data after the first frame
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadMissingData();
    });
  }

  Future<void> _loadMissingData() async {
    // If we need to load missing data (synopsis placeholder or missing episode length)
    if (widget.synopsis == 'Loading synopsis...' ||
        widget.episodeLength == null) {
      if (mounted) {
        setState(() {
          _isLoadingMissingData = true;
        });
      }

      final provider = Provider.of<Animelistprovider>(context, listen: false);

      // Fetch complete anime details (this includes romajiTitle, englishTitle, etc.)
      final completeAnime = await provider.fetchSingleAnimeDetails(
        widget.anime.id,
      );

      String? synopsis = widget.synopsis;
      if (synopsis == 'Loading synopsis...') {
        final fetchedSynopsis = await provider.fetchSynopsis(widget.anime.id);
        if (fetchedSynopsis != null && fetchedSynopsis.isNotEmpty) {
          synopsis = fetchedSynopsis;
        }
      }

      String? episodeLength = widget.episodeLength;
      if (episodeLength == null) {
        episodeLength = await provider.fetchEpisodeLengthJikan(widget.anime.id);
      }

      if (mounted) {
        setState(() {
          _loadedSynopsis = synopsis;
          _loadedEpisodeLength = episodeLength;
          _completeAnime = completeAnime;
          _isLoadingMissingData = false;
        });
      }
    }
  }

  void _onScroll() {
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

    final provider = Provider.of<Animelistprovider>(context, listen: false);

    if (widget.anime.relatedAnime != null &&
        widget.anime.relatedAnime!.isNotEmpty) {
      setState(() {
        _lazyRelatedAnime = widget.anime.relatedAnime;
        _isLoadingRelated = false;
        _hasLoadedRelated = true;
      });
      return;
    }

    final related = await provider.fetchRelatedAnimeMAL(widget.anime.id);

    if (mounted) {
      setState(() {
        _lazyRelatedAnime = related;
        _isLoadingRelated = false;
        _hasLoadedRelated = true;
      });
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
            elevation: 0,
          ),
          body: GestureDetector(
            onTap: () => Navigator.pop(context),
            child: Center(
              child: InteractiveViewer(
                minScale: 0.5,
                maxScale: 4.0,
                child: Image.network(
                  imageUrl,
                  fit: BoxFit.contain,
                  loadingBuilder: (context, child, loadingProgress) {
                    if (loadingProgress == null) return child;
                    return Center(
                      child: CircularProgressIndicator(
                        value: loadingProgress.expectedTotalBytes != null
                            ? loadingProgress.cumulativeBytesLoaded /
                                  loadingProgress.expectedTotalBytes!
                            : null,
                      ),
                    );
                  },
                  errorBuilder: (context, error, stackTrace) {
                    return const Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.error_outline,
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
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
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

  void _showNoJapaneseTitleMessage() {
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
                'No Japanese Title',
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
    Future.delayed(const Duration(milliseconds: 1500), () {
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

  Future<bool> _checkStudioHasAnime() async {
    final String studioName = widget.anime.studio ?? '';
    if (studioName.isEmpty) return false;

    try {
      String lowerStudioName = studioName.toLowerCase().trim();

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

  Future<void> _navigateToStudio() async {
    final String? studioName = widget.anime.studio;
    if (studioName == null || studioName.isEmpty) {
      _showStudioErrorMessage(
        'No studio information available for this anime.',
      );
      return;
    }

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(child: CircularProgressIndicator()),
    );

    try {
      final bool hasAnime = await _checkStudioHasAnime();
      if (mounted) Navigator.pop(context);

      if (hasAnime && mounted) {
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (ctx) => StudioAnimeScreen(studioName: studioName),
          ),
        );
      } else if (mounted) {
        _showStudioErrorMessage(
          '"$studioName" doesn\'t have any anime listed or is not recognized as a studio.',
        );
      }
    } catch (e) {
      if (mounted) Navigator.pop(context);
      if (mounted) {
        _showStudioErrorMessage('Unable to check studio availability.');
      }
    }
  }

  void _showStudioErrorMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message, style: const TextStyle(fontSize: 14)),
        backgroundColor: Colors.red,
        duration: const Duration(seconds: 4),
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

  void _navigateToGenreSearch(String genre) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => searchScreen(initialSearchQuery: genre),
      ),
    );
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
      if (totalEpisodes != null && totalEpisodes > 0)
        episodesToUse = totalEpisodes;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      barrierDismissible: true,
      builder: (dialogContext) => AlertDialog(
        title: Padding(
          padding: const EdgeInsets.fromLTRB(0, 0, 0, 10),
          child: Text(
            "Move to ${_getDisplayName(selected)}?",
            style: TextStyle(
              fontSize: MediaQuery.sizeOf(context).width / 15,
            ),
          ),
        ),
        content: Text(
          "Are you sure you want to move ${widget.anime.title} to ${_getDisplayName(selected)}?",
          style: TextStyle(
            fontSize: MediaQuery.sizeOf(context).width / 22,
          ),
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
      episodesToUse,
      context,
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

    if (selected == AnimeListStatus.completed && episodesToUse != episode) {
      setState(() => currentWatchedEpisode = episodesToUse);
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
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Error loading characters: $e')));
      }
    }
  }

  Map<String, List<RelatedAnime>> _groupRelatedAnimeByType(
    List<RelatedAnime> related,
  ) {
    final Map<String, List<RelatedAnime>> grouped = {};
    for (final item in related) {
      if (!grouped.containsKey(item.relationType))
        grouped[item.relationType] = [];
      grouped[item.relationType]!.add(item);
    }
    return grouped;
  }

  Future<void> _navigateToRelatedAnime(int animeId, String title) async {
    final provider = Provider.of<Animelistprovider>(context, listen: false);
    final existingAnime = provider.getAnimeById(animeId);

    if (existingAnime != null) {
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

  @override
  Widget build(BuildContext context) {
    return Consumer<Animelistprovider>(
      builder: (context, provider, child) {
        // Get the up-to-date list status from provider
        final upToDateAnime = provider.getAnimeById(widget.anime.id);

        // If we have fetched complete anime details, use that for title data
        final detailedAnime = _completeAnime ?? widget.anime;

        // Merge: Use provider data for list status, but use detailedAnime for title info
        final displayAnime = upToDateAnime != null
            ? Anime(
                id: detailedAnime.id,
                title: detailedAnime.title,
                romajiTitle: detailedAnime.romajiTitle,
                englishTitle: detailedAnime.englishTitle,
                mainPicture: detailedAnime.mainPicture,
                numTotalEpisodes: detailedAnime.numTotalEpisodes,
                globalScore: detailedAnime.globalScore,
                mediaType: detailedAnime.mediaType,
                airingStatus: detailedAnime.airingStatus,
                start_date: detailedAnime.start_date,
                end_date: detailedAnime.end_date,
                rank: detailedAnime.rank,
                studio: detailedAnime.studio,
                genres: detailedAnime.genres,
                relatedAnime: detailedAnime.relatedAnime,
                score: detailedAnime.score,
                inList: upToDateAnime.inList,
                currentList: upToDateAnime.currentList,
                numEpisodesWatched: upToDateAnime.numEpisodesWatched,
              )
            : detailedAnime;

        // Use loaded data or fall back to widget data
        final synopsisToShow = _loadedSynopsis ?? widget.synopsis;
        final episodeLengthToShow =
            _loadedEpisodeLength ?? widget.episodeLength;

        final isLoading =
            _isLoadingMissingData && synopsisToShow == 'Loading synopsis...';

        // Title display logic
        final originalTitle = displayAnime.title;
        final englishTitle = displayAnime.englishTitle ?? originalTitle;
        final hasEnglishTitle =
            displayAnime.englishTitle != null &&
            displayAnime.englishTitle!.isNotEmpty;
        final mainDisplayTitle = hasEnglishTitle ? englishTitle : originalTitle;

        final englishInOriginal = originalTitle.toLowerCase().contains(
          englishTitle.toLowerCase(),
        );
        final hasDifferentTitle =
            hasEnglishTitle &&
            originalTitle != englishTitle &&
            !englishInOriginal;
        return Scaffold(
          backgroundColor: const Color.fromARGB(255, 155, 209, 240),
          appBar: AppBar(
            backgroundColor: const Color.fromARGB(255, 155, 209, 240),
            title: const Text("Anime Details"),
          ),
          body: isLoading
              ? const Center(child: CircularProgressIndicator())
              : SingleChildScrollView(
                  controller: _scrollController,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Title
                      Padding(
                        padding: const EdgeInsets.fromLTRB(6, 12, 16, 8),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Flexible(
                              child: GestureDetector(
                                onTap: () {
                                  Clipboard.setData(
                                    ClipboardData(text: mainDisplayTitle),
                                  );
                                  _showCopyConfirmation();
                                },
                                child: Text(
                                  mainDisplayTitle,
                                  style: TextStyle(
                                    fontSize:
                                        MediaQuery.sizeOf(context).width / 18,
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
                            const SizedBox(width: 8),
                            if (hasDifferentTitle)
                              GestureDetector(
                                onTap: () {
                                  _showRomajiTitleDialog(originalTitle);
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
                                  GestureDetector(
                                    onTap: () {
                                      final imageUrl =
                                          displayAnime.mainPicture?['large']
                                              as String?;
                                      if (imageUrl != null &&
                                          imageUrl.isNotEmpty) {
                                        _showFullScreenImage(imageUrl);
                                      }
                                    },
                                    child: Padding(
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
                                              const Icon(
                                                Icons.image_not_supported,
                                              ),
                                        ),
                                      ),
                                    ),
                                  ),
                                  Positioned(
                                    top: 6,
                                    left: 6,
                                    child: Material(
                                      color: Colors.transparent,
                                      elevation: 2,
                                      child: Builder(
                                        builder: (context) {
                                          return InkWell(
                                            borderRadius:
                                                const BorderRadius.only(
                                                  topLeft: Radius.circular(10),
                                                  bottomRight: Radius.circular(
                                                    8,
                                                  ),
                                                ),
                                            onTap: () async {
                                              final currentAnime =
                                                  provider.getAnimeById(
                                                    widget.anime.id,
                                                  ) ??
                                                  widget.anime;
                                              final status =
                                                  _parseAnimeCategory(
                                                    currentAnime.currentList!,
                                                  );
                                              if (status == null) return;

                                              final RenderBox button =
                                                  context.findRenderObject()
                                                      as RenderBox;
                                              final Offset offset = button
                                                  .localToGlobal(Offset.zero);
                                              final Size size = button.size;

                                              final selectedScore = await showMenu<int>(
                                                context: context,
                                                position: RelativeRect.fromLTRB(
                                                  offset.dx,
                                                  offset.dy + size.height,
                                                  offset.dx + size.width,
                                                  offset.dy + size.height + 200,
                                                ),
                                                items: [
                                                  const PopupMenuItem(
                                                    value: 0,
                                                    child: Text(
                                                      '- / No Score',
                                                      style: TextStyle(
                                                        color: Colors.white,
                                                      ),
                                                    ),
                                                  ),
                                                  ...List.generate(10, (i) {
                                                    final scoreValue = 10 - i;
                                                    final Map<int, String>
                                                    scoreLabels = {
                                                      10: 'Masterpiece',
                                                      9: 'Fantastic',
                                                      8: 'Very Good',
                                                      7: 'Good',
                                                      6: 'Okay',
                                                      5: 'Meh',
                                                      4: 'Bad',
                                                      3: 'Very Bad',
                                                      2: 'Terrible',
                                                      1: 'Dreadful',
                                                    };
                                                    return PopupMenuItem(
                                                      value: scoreValue,
                                                      child: Row(
                                                        children: [
                                                          SizedBox(
                                                            width: 20,
                                                            child: Text(
                                                              '$scoreValue',
                                                              style: const TextStyle(
                                                                color: Colors
                                                                    .white,
                                                                fontWeight:
                                                                    FontWeight
                                                                        .bold,
                                                              ),
                                                            ),
                                                          ),
                                                          Text(
                                                            '/ ${scoreLabels[scoreValue]}',
                                                            style:
                                                                const TextStyle(
                                                                  color: Colors
                                                                      .white70,
                                                                ),
                                                          ),
                                                          const Spacer(),
                                                        ],
                                                      ),
                                                    );
                                                  }),
                                                ],
                                                elevation: 8,
                                                shape: RoundedRectangleBorder(
                                                  borderRadius:
                                                      BorderRadius.circular(
                                                        12,
                                                      ),
                                                ),
                                                color: const Color(0xFF1E1E1E),
                                              );

                                              if (selectedScore != null) {
                                                final success = await provider
                                                    .updateAnimeScore(
                                                      widget.anime.id,
                                                      selectedScore,
                                                      status,
                                                      currentAnime,
                                                    );
                                                if (success && mounted) {
                                                  ScaffoldMessenger.of(
                                                    context,
                                                  ).showSnackBar(
                                                    SnackBar(
                                                      backgroundColor:
                                                          Colors.green,
                                                      content: Text(
                                                        selectedScore == 0
                                                            ? "Score removed"
                                                            : "${currentAnime.title} scored $selectedScore ★",
                                                      ),
                                                      duration: const Duration(
                                                        seconds: 1,
                                                      ),
                                                    ),
                                                  );
                                                }
                                              }
                                            },
                                            child: Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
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
                                                  topLeft: Radius.circular(10),
                                                  bottomRight: Radius.circular(
                                                    8,
                                                  ),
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
                                          );
                                        },
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Expanded(
                              child: Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  10,
                                  0,
                                  16,
                                  0,
                                ),
                                child: Column(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    if (displayAnime.inList)
                                      Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          ElevatedButton(
                                            style: ElevatedButton.styleFrom(
                                              backgroundColor: Colors.blue,
                                              elevation: 5,
                                              shape: RoundedRectangleBorder(
                                                borderRadius:
                                                    BorderRadius.circular(
                                                      8,
                                                    ),
                                              ),
                                            ),
                                            onPressed: () => _showAddToListMenu(
                                              displayAnime.numEpisodesWatched ??
                                                  0,
                                            ),
                                            child: Text(
                                              displayAnime.displayListName,
                                              style: TextStyle(
                                                color: Colors.black,
                                                fontSize:
                                                    MediaQuery.sizeOf(
                                                      context,
                                                    ).width /
                                                    22,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(height: 10),
                                          Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Row(
                                                children: [
                                                  SizedBox(
                                                    width: 70,
                                                    child: TextField(
                                                      keyboardType:
                                                          TextInputType.number,
                                                      controller: controller,
                                                      style: const TextStyle(
                                                        fontSize: 20,
                                                        fontWeight:
                                                            FontWeight.bold,
                                                      ),
                                                      decoration: InputDecoration(
                                                        hintText:
                                                            currentWatchedEpisode
                                                                .toString(),
                                                        contentPadding:
                                                            const EdgeInsets.symmetric(
                                                              vertical: 5,
                                                            ),
                                                      ),
                                                      inputFormatters: [
                                                        FilteringTextInputFormatter
                                                            .digitsOnly,
                                                        LengthLimitingTextInputFormatter(
                                                          5,
                                                        ),
                                                      ],
                                                      onChanged: (value) {
                                                        if (value.isNotEmpty) {
                                                          int? inputValue =
                                                              int.tryParse(
                                                                value,
                                                              );
                                                          if (inputValue !=
                                                              null) {
                                                            final totalEpisodes =
                                                                displayAnime
                                                                    .numTotalEpisodes;
                                                            if (totalEpisodes !=
                                                                    null &&
                                                                totalEpisodes >
                                                                    0) {
                                                              if (inputValue <
                                                                  0)
                                                                inputValue = 0;
                                                              if (inputValue >
                                                                  totalEpisodes)
                                                                inputValue =
                                                                    totalEpisodes;
                                                            } else {
                                                              if (inputValue <
                                                                  0)
                                                                inputValue = 0;
                                                            }
                                                            if (inputValue
                                                                    .toString() !=
                                                                value) {
                                                              controller.text =
                                                                  inputValue
                                                                      .toString();
                                                              controller
                                                                      .selection =
                                                                  TextSelection.fromPosition(
                                                                    TextPosition(
                                                                      offset: controller
                                                                          .text
                                                                          .length,
                                                                    ),
                                                                  );
                                                            }
                                                          }
                                                        }
                                                      },
                                                      onSubmitted: (value) {
                                                        final ep = int.tryParse(
                                                          value,
                                                        );
                                                        if (ep != null) {
                                                          final totalEpisodes =
                                                              displayAnime
                                                                  .numTotalEpisodes;
                                                          int finalEpisode = ep;
                                                          if (totalEpisodes !=
                                                                  null &&
                                                              totalEpisodes >
                                                                  0) {
                                                            if (finalEpisode <
                                                                0)
                                                              finalEpisode = 0;
                                                            if (finalEpisode >
                                                                totalEpisodes)
                                                              finalEpisode =
                                                                  totalEpisodes;
                                                          } else {
                                                            if (finalEpisode <
                                                                0)
                                                              finalEpisode = 0;
                                                          }
                                                          setState(() {
                                                            currentWatchedEpisode =
                                                                finalEpisode;
                                                          });
                                                          _incrementEpisodeAndPop(
                                                            finalEpisode,
                                                          );
                                                        }
                                                        controller.clear();
                                                        setState(() {});
                                                      },
                                                    ),
                                                  ),
                                                  const SizedBox(width: 4),
                                                  Text(
                                                    "/ ${displayAnime.numTotalEpisodes == null || displayAnime.numTotalEpisodes == 0 ? "?" : displayAnime.numTotalEpisodes}",
                                                    style: const TextStyle(
                                                      fontSize: 20,
                                                      fontWeight:
                                                          FontWeight.bold,
                                                      color: Colors.black87,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                              const SizedBox(height: 5),
                                              Row(
                                                children: [
                                                  SizedBox(
                                                    width: 70,
                                                    height: 45,
                                                    child: GestureDetector(
                                                      onTapDown: (_) => timer =
                                                          Timer.periodic(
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
                                                            currentWatchedEpisode -
                                                            1;
                                                        if (newValue < 0)
                                                          newValue = 0;
                                                        setState(() {
                                                          currentWatchedEpisode =
                                                              newValue;
                                                        });
                                                        _incrementEpisodeAndPop(
                                                          currentWatchedEpisode,
                                                        );
                                                        timer.cancel();
                                                      },
                                                      onTapCancel: () =>
                                                          timer.cancel(),
                                                      child: Container(
                                                        decoration: BoxDecoration(
                                                          color: Colors.blue,
                                                          borderRadius:
                                                              BorderRadius.circular(
                                                                10,
                                                              ),
                                                        ),
                                                        child: const Center(
                                                          child: Text(
                                                            '-1',
                                                            style: TextStyle(
                                                              fontSize: 18,
                                                              color:
                                                                  Colors.black,
                                                              fontWeight:
                                                                  FontWeight
                                                                      .bold,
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
                                                      onTapDown: (_) => timer = Timer.periodic(
                                                        const Duration(
                                                          milliseconds: 200,
                                                        ),
                                                        (t) => setState(() {
                                                          final totalEpisodes =
                                                              displayAnime
                                                                  .numTotalEpisodes;
                                                          if (totalEpisodes !=
                                                                  null &&
                                                              totalEpisodes >
                                                                  0) {
                                                            if (currentWatchedEpisode <
                                                                totalEpisodes) {
                                                              currentWatchedEpisode++;
                                                            }
                                                          } else {
                                                            currentWatchedEpisode++;
                                                          }
                                                        }),
                                                      ),
                                                      onTapUp: (_) {
                                                        int newValue =
                                                            currentWatchedEpisode +
                                                            1;
                                                        final totalEpisodes =
                                                            displayAnime
                                                                .numTotalEpisodes;
                                                        if (totalEpisodes !=
                                                                null &&
                                                            totalEpisodes > 0 &&
                                                            newValue >
                                                                totalEpisodes) {
                                                          newValue =
                                                              totalEpisodes;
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
                                                      onTapCancel: () =>
                                                          timer.cancel(),
                                                      child: Container(
                                                        decoration: BoxDecoration(
                                                          color: Colors.blue,
                                                          borderRadius:
                                                              BorderRadius.circular(
                                                                10,
                                                              ),
                                                        ),
                                                        child: const Center(
                                                          child: Text(
                                                            '+1',
                                                            style: TextStyle(
                                                              fontSize: 18,
                                                              color:
                                                                  Colors.black,
                                                              fontWeight:
                                                                  FontWeight
                                                                      .bold,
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
                                        ],
                                      )
                                    else
                                      ElevatedButton.icon(
                                        icon: const Icon(Icons.add),
                                        label: const Text('Add to List'),
                                        onPressed: () => _showAddToListMenu(0),
                                      ),

                                    const SizedBox(height: 10),

                                    if (!displayAnime.inList)
                                      Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              const Text(
                                                "Episodes: ",
                                                style: TextStyle(
                                                  fontSize: 16,
                                                  fontWeight: FontWeight.w500,
                                                ),
                                              ),
                                              Text(
                                                displayAnime.numTotalEpisodes !=
                                                            null &&
                                                        displayAnime
                                                                .numTotalEpisodes! >
                                                            0
                                                    ? displayAnime
                                                          .numTotalEpisodes
                                                          .toString()
                                                    : "?",
                                                style: const TextStyle(
                                                  fontSize: 16,
                                                  fontWeight: FontWeight.bold,
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 2),
                                        ],
                                      ),

                                    Text(
                                      displayAnime.globalScore != null
                                          ? "Score: ${displayAnime.globalScore}"
                                          : "Score: N/A",
                                      style: TextStyle(
                                        fontSize:
                                            MediaQuery.sizeOf(context).width /
                                            22,
                                      ),
                                    ),
                                    GestureDetector(
                                      onTap: _navigateToStudio,
                                      child: Text(
                                        displayAnime.studio != null
                                            ? displayAnime.studio!
                                            : "N/A",
                                        style: TextStyle(
                                          fontSize:
                                              MediaQuery.sizeOf(context).width /
                                              22,
                                          color: const Color.fromARGB(
                                            255,
                                            103,
                                            80,
                                            164,
                                          ),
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
                                                MediaQuery.sizeOf(
                                                  context,
                                                ).width /
                                                22,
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
                        padding: EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 2,
                        ),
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
                        child: Divider(color: Colors.black, thickness: 1),
                      ),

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
                        child: episodeLengthToShow != null
                            ? Text(
                                episodeLengthToShow,
                                style: TextStyle(
                                  fontSize:
                                      MediaQuery.sizeOf(context).width / 24,
                                ),
                              )
                            : const SizedBox.shrink(),
                      ),

                      // Characters Button + Sub/Dub Tag Row
                      Padding(
                        padding: const EdgeInsets.only(left: 6, top: 20),
                        child: Row(
                          children: [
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
                            if (!_isLoadingDubStatus)
                              Container(
                                margin: const EdgeInsets.only(left: 12),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 8,
                                ),
                                decoration: BoxDecoration(
                                  color: _hasEnglishDub
                                      ? Colors.purple
                                      : Colors.blue,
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

                      // GENRES SECTION
                      if (displayAnime.genres.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 12,
                          ),
                          child: Column(
                            children: [
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 12,
                                runSpacing: 12,
                                children: displayAnime.genres.map((genre) {
                                  final genreName = genre is String
                                      ? genre
                                      : (genre as Map<String, dynamic>)['name']
                                                as String? ??
                                            genre.toString();
                                  return Card(
                                    elevation: 6,
                                    shadowColor: Colors.black.withValues(
                                      alpha: 0.3,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    color: Colors.white,
                                    child: InkWell(
                                      onTap: () =>
                                          _navigateToGenreSearch(genreName),
                                      borderRadius: BorderRadius.circular(12),
                                      splashColor: const Color.fromARGB(
                                        255,
                                        49,
                                        158,
                                        248,
                                      ),
                                      highlightColor: Colors.white.withValues(
                                        alpha: 0.1,
                                      ),
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 14,
                                          vertical: 6,
                                        ),
                                        child: Text(
                                          genreName,
                                          style: TextStyle(
                                            color: Colors.black,
                                            fontWeight: FontWeight.bold,
                                            fontSize:
                                                MediaQuery.sizeOf(
                                                  context,
                                                ).width /
                                                26,
                                          ),
                                        ),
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
                          synopsisToShow,
                          style: TextStyle(
                            fontSize: MediaQuery.sizeOf(context).width / 26,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),

                      // Related Anime Section
                      if (_lazyRelatedAnime != null &&
                          _lazyRelatedAnime!.isNotEmpty)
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
                                  fontSize:
                                      MediaQuery.sizeOf(context).width / 20,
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
                                            MediaQuery.sizeOf(context).width /
                                            24,
                                        fontWeight: FontWeight.w600,
                                        color: Colors.black,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: entry.value.map(
                                        (related) {
                                          final displayTitle =
                                              (related.englishTitle != null &&
                                                  related
                                                      .englishTitle!
                                                      .isNotEmpty)
                                              ? related.englishTitle!
                                              : related.title;

                                          return Padding(
                                            padding: const EdgeInsets.only(
                                              bottom: 6,
                                            ),
                                            child: Material(
                                              color: Colors.transparent,
                                              child: InkWell(
                                                onTap: () =>
                                                    _navigateToRelatedAnime(
                                                      related.id,
                                                      displayTitle,
                                                    ),
                                                borderRadius:
                                                    BorderRadius.circular(
                                                      15,
                                                    ),
                                                splashColor: Colors.blue
                                                    .withValues(
                                                      alpha: 0.3,
                                                    ),
                                                highlightColor: Colors.blue
                                                    .withValues(alpha: 0.1),
                                                child: Padding(
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                        horizontal: 4,
                                                        vertical: 4,
                                                      ),
                                                  child: Text(
                                                    displayTitle,
                                                    style: TextStyle(
                                                      color:
                                                          const Color.fromARGB(
                                                            255,
                                                            89,
                                                            33,
                                                            243,
                                                          ),
                                                      fontWeight:
                                                          FontWeight.w500,
                                                      fontStyle:
                                                          FontStyle.italic,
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
