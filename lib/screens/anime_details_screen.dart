// lib/screens/anime_details_screen.dart
// ignore_for_file: use_build_context_synchronously

import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:mini_mal/models/anime.dart';

import 'package:mini_mal/providers/animeListProvider.dart';
// import 'package:mini_mal/screens/characters_screen.dart';
import 'package:mini_mal/screens/searchScreen.dart';
import 'package:mini_mal/screens/studio_screen.dart';
import 'package:mini_mal/screens/webview_screen.dart';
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

  Future<int?> _findStudioIdByName(String studioName) async {
    debugPrint('🔍 Searching for studio ID for: "$studioName"');

    try {
      final String query = '''
      query (\$search: String) {
        studios(search: \$search) {
          edges {
            node {
              id
              name
            }
          }
        }
      }
    ''';

      final response = await http.post(
        Uri.parse('https://graphql.anilist.co'),
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
        body: json.encode({
          'query': query,
          'variables': {
            'search': studioName,
          },
        }),
      );

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        final studios = data['data']?['studios']?['edges'] as List? ?? [];

        debugPrint('🔎 Found ${studios.length} studio results');

        // Log all found studios for debugging
        for (final studioEdge in studios) {
          final node = studioEdge['node'];
          final name = node?['name'] ?? 'Unknown';
          final id = node?['id'] ?? 'Unknown';
          debugPrint('📋 Found: "$name" (ID: $id)');
        }

        // Try to find exact match first
        for (final studioEdge in studios) {
          final node = studioEdge['node'];
          final name = node?['name'] as String? ?? '';

          // Case-insensitive exact match
          if (name.toLowerCase() == studioName.toLowerCase()) {
            final id = node?['id'] as int?;
            debugPrint('✅ Exact match found: "$name" (ID: $id)');
            return id;
          }
        }

        // If no exact match, try partial match
        for (final studioEdge in studios) {
          final node = studioEdge['node'];
          final name = node?['name'] as String? ?? '';

          // Check if the search term is contained in the studio name
          if (name.toLowerCase().contains(studioName.toLowerCase()) ||
              studioName.toLowerCase().contains(name.toLowerCase())) {
            final id = node?['id'] as int?;
            debugPrint('✅ Partial match found: "$name" (ID: $id)');
            return id;
          }
        }

        // If we have results but no match, return the first result
        if (studios.isNotEmpty) {
          final firstStudio = studios[0]['node'];
          final id = firstStudio?['id'] as int?;
          final name = firstStudio?['name'] ?? 'Unknown';
          debugPrint(
            'ℹ️ No match found, returning first result: "$name" (ID: $id)',
          );
          return id;
        }

        debugPrint('❌ No studios found for "$studioName"');
        return null;
      } else {
        debugPrint('❌ API error: ${response.statusCode} - ${response.body}');
        return null;
      }
    } catch (e) {
      debugPrint('❌ Error searching for studio: $e');
      return null;
    }
  }

  Future<Map<String, dynamic>> _checkStudioHasAnimeWithName(
    String studioName,
  ) async {
    debugPrint('🔍 _checkStudioHasAnimeWithName called with: "$studioName"');

    if (studioName.isEmpty) {
      debugPrint('❌ Studio name is empty');
      return {'hasAnime': false, 'studioId': null};
    }

    try {
      String lowerStudioName = studioName.toLowerCase().trim();
      debugPrint('📝 Normalized studio name: "$lowerStudioName"');

      // STEP 1: ALWAYS search AniList by name first
      debugPrint('🔍 STEP 1: Searching AniList by name for "$studioName"...');

      // Try multiple variations of the name
      final variations = [
        studioName,
        studioName.toLowerCase(),
        studioName.toUpperCase(),
        studioName.replaceAll(' ', ''),
        studioName.replaceAll(' ', '').toLowerCase(),
        studioName.replaceAll(' ', '').toUpperCase(),
        studioName.replaceAll('.', ''),
        studioName.replaceAll(' ', '').replaceAll('.', ''),
      ];

      // Remove duplicates
      final uniqueVariations = variations.toSet().toList();
      debugPrint('📝 Search variations: $uniqueVariations');

      int? foundStudioId;
      String? foundStudioName;

      for (final variation in uniqueVariations) {
        debugPrint('🔍 Trying variation: "$variation"');

        const String searchQuery = '''
        query(\$search: String) {
          Studio(search: \$search) {
            id
            name
          }
        }
      ''';

        try {
          final searchResponse = await http.post(
            Uri.parse('https://graphql.anilist.co'),
            headers: {
              'Content-Type': 'application/json',
              'Accept': 'application/json',
            },
            body: json.encode({
              'query': searchQuery,
              'variables': {
                'search': variation,
              },
            }),
          );

          debugPrint('📥 Search response status: ${searchResponse.statusCode}');

          if (searchResponse.statusCode == 200) {
            final searchData = json.decode(searchResponse.body);

            if (searchData.containsKey('errors')) {
              debugPrint('❌ GraphQL errors: ${searchData['errors']}');
              continue;
            }

            final studio = searchData['data']?['Studio'];

            if (studio != null) {
              final name = studio['name'] ?? 'Unknown';
              final id = studio['id'] as int?;
              debugPrint('📋 Found: "$name" (ID: $id)');

              // Check if this matches our search
              final normalizedSearch = studioName
                  .toLowerCase()
                  .replaceAll(' ', '')
                  .replaceAll('.', '');
              final normalizedName = name
                  .toLowerCase()
                  .replaceAll(' ', '')
                  .replaceAll('.', '');

              // Try different matching strategies
              if (normalizedName == normalizedSearch ||
                  name.toLowerCase() == studioName.toLowerCase() ||
                  name.toLowerCase().contains(studioName.toLowerCase()) ||
                  studioName.toLowerCase().contains(name.toLowerCase()) ||
                  name.toLowerCase().contains(
                    studioName.toLowerCase().replaceAll(' ', ''),
                  ) ||
                  studioName
                      .toLowerCase()
                      .replaceAll(' ', '')
                      .contains(name.toLowerCase())) {
                foundStudioId = id;
                foundStudioName = name;
                debugPrint('✅ MATCH FOUND via search: "$name" (ID: $id)');
                break;
              }

              // Store as fallback if no exact match
              if (foundStudioId == null) {
                foundStudioId = id;
                foundStudioName = name;
                debugPrint(
                  'ℹ️ Storing as potential fallback: "$name" (ID: $id)',
                );
              }
            } else {
              debugPrint('❌ No studio found for variation: "$variation"');
            }
          } else if (searchResponse.statusCode == 404) {
            debugPrint('⚠️ Studio not found (404) for variation: "$variation"');
          } else {
            debugPrint('❌ API error: ${searchResponse.statusCode}');
            if (searchResponse.body.isNotEmpty) {
              debugPrint('📄 Response body: ${searchResponse.body}');
            }
          }
        } catch (e) {
          debugPrint('❌ Exception during search: $e');
        }
      }

      // If we found a studio via search, verify it has anime
      if (foundStudioId != null) {
        debugPrint(
          '✅ STEP 1 SUCCESS: Found studio via search: "$foundStudioName" (ID: $foundStudioId)',
        );

        // Verify the studio has anime
        const String verifyQuery = '''
        query (\$studioId: Int) {
          Studio(id: \$studioId) {
            id
            name
            media {
              nodes {
                id
                title {
                  romaji
                }
              }
            }
          }
        }
      ''';

        debugPrint('📤 Verifying studio has anime with ID: $foundStudioId');

        final verifyResponse = await http.post(
          Uri.parse('https://graphql.anilist.co'),
          headers: {
            'Content-Type': 'application/json',
            'Accept': 'application/json',
          },
          body: json.encode({
            'query': verifyQuery,
            'variables': {
              'studioId': foundStudioId,
            },
          }),
        );

        debugPrint('📥 Verify response status: ${verifyResponse.statusCode}');

        if (verifyResponse.statusCode == 200) {
          final verifyData = json.decode(verifyResponse.body);
          final studio = verifyData['data']?['Studio'];

          if (studio != null) {
            final studioNameFromApi = studio['name'] ?? 'Unknown';
            final mediaNodes = studio['media']?['nodes'] as List? ?? [];
            final mediaCount = mediaNodes.length;

            debugPrint('🏢 Studio name from API: "$studioNameFromApi"');
            debugPrint('🎬 Number of anime found: $mediaCount');

            if (mediaNodes.isNotEmpty) {
              final sampleTitles = mediaNodes
                  .take(3)
                  .map((node) {
                    final title = node['title']?['romaji'] ?? 'Untitled';
                    return '"$title"';
                  })
                  .join(', ');
              debugPrint('📺 Sample anime: $sampleTitles');
            }

            return {
              'hasAnime': mediaNodes.isNotEmpty,
              'studioId': foundStudioId,
            };
          }
        }

        return {'hasAnime': false, 'studioId': foundStudioId};
      }

      // STEP 2: If search found nothing, try hardcoded IDs as fallback
      debugPrint('⚠️ STEP 1 FAILED: No studio found via search');
      debugPrint('🔍 STEP 2: Trying hardcoded IDs as fallback...');

      final Map<String, int> hardcodedStudioIds = {
        'gainax': 113,
        'toei animation': 345,
        'toei': 345,
        'kyoto animation': 2,
        'kyoto animation (kyoani)': 2,
        'bones': 4,
        'madhouse': 11,
        'studio ghibli': 21,
        'ghibli': 21,
        'ufotable': 43,
        'wit studio': 858,
        'mappa': 1123,
        'a-1 pictures': 56,
        'cloverworks': 1993,
        'trigger': 1258,
        'production i.g': 10,
        'production ig': 10,
        'sunrise': 14,
        'bandai namco pictures': 1258,
        'j.c.staff': 7,
        'j.c staff': 7,
        'shaft': 44,
        'david production': 1128,
        'david productions': 1128,
        'p.a. works': 132,
        'pa works': 132,
        'studio deen': 29,
        'deen': 29,
        'feel': 280,
        'feel inc': 280,
        'silver link': 346,
        'silverlink': 346,
        'diomedéa': 445,
        'diomedea': 445,
        'go hands': 465,
        'go-hand\'s': 465,
        'brain\'s base': 58,
        'brains base': 58,
        'tms entertainment': 16,
        'tms': 16,
        'nippon animation': 26,
        'nippon': 26,
        'eiken': 24,
        'tat': 24,
        'shin-ei animation': 39,
        'shin-ei': 39,
        'asahi production': 27,
        'asahi': 27,
        'telecom animation film': 23,
        'telecom': 23,
        'trans arts': 59,
        'olive': 59,
        'studio pierrot': 55,
        'pierrot': 55,
        'studio comet': 57,
        'comet': 57,
        'studio 4°c': 22,
        'studio 4c': 22,
        '4°c': 22,
        '4c': 22,
        'sanzigen': 450,
        'orange': 1109,
        '3hz': 1080,
        'project no.9': 468,
        'project no 9': 468,
        'lidenfilms': 839,
        'liden films': 839,
        'signal.md': 1278,
        'signal md': 1278,
        'gokumi': 273,
        'studio gokumi': 273,
        'engi': 1190,
        'zero-g': 1181,
        'zero g': 1181,
        'eight bit': 900,
        '8bit': 900,
        'satelight': 49,
        'satelight inc': 49,
        'xebec': 46,
        'studiokokoro': 776,
        'studio kokoro': 776,
        'manglobe': 38,
        'artland': 51,
        'bee media': 52,
        'bug films': 1052,
        'bugfilm': 1052,
        'bunny walker': 469,
        'bunnywalker': 469,
        'c2c': 548,
        'connect': 165,
        'creators in pack': 340,
        'creatorsinpack': 340,
        'doga kobo': 50,
        'dogakobo': 50,
        'encourage films': 855,
        'encouragefilms': 855,
        'flavorsoft': 141,
        'hoods entertainment': 318,
        'hoods': 318,
        'imagin': 279,
        'imagin inc': 279,
        'kadokawa': 67,
        'kadokawa animation': 67,
        'khara': 847,
        'kinema citrus': 282,
        'kinemacitrus': 282,
        'kyotoma': 841,
        'lay-duce': 807,
        'layduce': 807,
        'millepensee': 1036,
        'millepensee studio': 1036,
        'mit studio': 681,
        'mit': 681,
        'mushi production': 17,
        'mushi': 17,
        'navel': 110,
        'nexus': 1038,
        'nomad': 74,
        'oh production': 63,
        'ohpro': 63,
        'okuruto noboru': 1195,
        'okuruto': 1195,
        'passione': 645,
        'pictures': 645,
        'studio nine': 1112,
        'studiobind': 1352,
        'studio bind': 1352,
        'studio colorido': 1119,
        'colorido': 1119,
        'studio hokiboshi': 142,
        'hokiboshi': 142,
        'studio live': 139,
        'live': 139,
        'studio numata': 1217,
        'numata': 1217,
        'studio pastel': 1323,
        'pastel': 1323,
        'studio ponoc': 1135,
        'ponoc': 1135,
        'teevee': 1053,
        'teevee studio': 1053,
        'tezuka productions': 356,
        'tezuka': 356,
        'tyo animations': 118,
        'tyo': 118,
        'ubg': 1060,
        'v-sign': 1205,
        'vsign': 1205,
        'wao world': 292,
        'wao': 292,
        'whitedox': 802,
        'white fox': 802,
        'whitefox': 802,
        'yumeta company': 91,
        'yumeta': 91,
        'zetta': 718,
      };

      if (hardcodedStudioIds.containsKey(lowerStudioName)) {
        final int hardcodedId = hardcodedStudioIds[lowerStudioName]!;
        debugPrint(
          '📋 Found hardcoded ID: $hardcodedId for "$lowerStudioName"',
        );

        // Verify the hardcoded studio has anime
        const String verifyQuery = '''
        query (\$studioId: Int) {
          Studio(id: \$studioId) {
            id
            name
            media {
              nodes {
                id
                title {
                  romaji
                }
              }
            }
          }
        }
      ''';

        debugPrint('📤 Verifying hardcoded studio ID: $hardcodedId');

        final verifyResponse = await http.post(
          Uri.parse('https://graphql.anilist.co'),
          headers: {
            'Content-Type': 'application/json',
            'Accept': 'application/json',
          },
          body: json.encode({
            'query': verifyQuery,
            'variables': {
              'studioId': hardcodedId,
            },
          }),
        );

        debugPrint('📥 Verify response status: ${verifyResponse.statusCode}');

        if (verifyResponse.statusCode == 200) {
          final verifyData = json.decode(verifyResponse.body);
          final studio = verifyData['data']?['Studio'];

          if (studio != null) {
            final studioNameFromApi = studio['name'] ?? 'Unknown';
            final mediaNodes = studio['media']?['nodes'] as List? ?? [];
            final mediaCount = mediaNodes.length;

            debugPrint(
              '🏢 Studio name from API (hardcoded): "$studioNameFromApi"',
            );
            debugPrint('🎬 Number of anime found: $mediaCount');

            return {
              'hasAnime': mediaNodes.isNotEmpty,
              'studioId': hardcodedId,
            };
          }
        }

        debugPrint(
          '⚠️ Hardcoded studio verification failed, but returning ID anyway',
        );
        return {'hasAnime': false, 'studioId': hardcodedId};
      }

      // No studio found anywhere
      debugPrint(
        '❌ No studio found for "$studioName" in search or hardcoded list',
      );
      return {'hasAnime': false, 'studioId': null};
    } catch (e, stackTrace) {
      debugPrint('❌ Error checking studio with AniList: $e');
      debugPrint('📚 Stack trace: $stackTrace');
      return {'hasAnime': false, 'studioId': null};
    }
  }

  Future<void> _navigateToStudio({String? studioName}) async {
    debugPrint('🎯 _navigateToStudio called with: "$studioName"');

    // Use the provided studioName parameter, or fall back to widget.anime.studio
    final String? targetStudio = studioName ?? widget.anime.studio;

    if (targetStudio == null || targetStudio.isEmpty) {
      debugPrint('❌ No studio information available');
      _showStudioErrorMessage(
        'No studio information available for this anime.',
      );
      return;
    }

    debugPrint('📌 Target studio: "$targetStudio"');

    // Show loading indicator
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(child: CircularProgressIndicator()),
    );

    bool hasAnime = false;
    bool apiFailed = false;
    int? studioId;

    try {
      debugPrint('⏳ Checking if studio has anime...');
      final result = await _checkStudioHasAnimeWithName(targetStudio);
      hasAnime = result['hasAnime'] ?? false;
      studioId = result['studioId'];
      debugPrint('✅ Studio check result: $hasAnime, Studio ID: $studioId');
    } catch (e, stackTrace) {
      debugPrint('❌ Studio check failed: $e');
      debugPrint('📚 Stack trace: $stackTrace');
      apiFailed = true;
    }

    // Dismiss loading dialog
    if (mounted && Navigator.canPop(context)) {
      debugPrint('🔄 Dismissing loading dialog');
      Navigator.pop(context);
    }

    if (!mounted) {
      debugPrint('⚠️ Widget not mounted after API call');
      return;
    }

    // Navigate if the studio has anime OR if the API failed (but show a warning)
    if (hasAnime || apiFailed) {
      if (apiFailed) {
        debugPrint('⚠️ API failed, proceeding with warning');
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
      } else {
        debugPrint('✅ Studio has anime, navigating to StudioAnimeScreen');
      }

      // Pass BOTH the name and ID to the studio screen
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (ctx) => StudioAnimeScreen(
            studioName: targetStudio,
            studioId: studioId, // Pass the ID
          ),
        ),
      );
    } else {
      debugPrint('❌ Studio has no anime or API error, showing error message');
      _showStudioErrorMessage(
        'No anime found for this studio or the API is having issues.',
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
    final animeTitle = widget.anime.englishTitle;

    try {
      // Navigate directly to MAL character page using WebView
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => WebViewScreen(
            url: 'https://myanimelist.net/anime/$animeId/_/characters',
            title: '$animeTitle - Characters',
          ),
        ),
      );
    } catch (e) {
      debugPrint('Error navigating to characters: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not open character page.'),
            backgroundColor: Colors.red,
            duration: Duration(seconds: 2),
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
                              // Show total episodes
                              Padding(
                                padding: const EdgeInsets.only(bottom: 0),
                                child: Text(
                                  displayAnime.numTotalEpisodes != null &&
                                          displayAnime.numTotalEpisodes! > 0
                                      ? "Episodes: ${displayAnime.numTotalEpisodes}"
                                      : "Episodes: -",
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
                                                        28,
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
                      SizedBox(width: MediaQuery.sizeOf(context).width / 55),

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

                Row(
                  children: [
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
                    SizedBox(width: MediaQuery.sizeOf(context).width / 30),

                    if (displayAnime.members != null &&
                        displayAnime.members! > 0)
                      Text(
                        "Members: ${_formatNumberWithCommas(displayAnime.members!)}",
                        style: TextStyle(
                          fontSize: MediaQuery.sizeOf(context).width / 26,
                        ),
                      ),
                  ],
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
                          // if (!_isLoadingDubStatus)
                          //   Container(
                          //     margin: const EdgeInsets.only(left: 20),
                          //     padding: const EdgeInsets.symmetric(
                          //       horizontal: 14,
                          //       vertical: 10,
                          //     ),
                          //     decoration: BoxDecoration(
                          //       color: _hasEnglishDub
                          //           ? Colors.purple
                          //           : Colors.blue,
                          //       borderRadius: BorderRadius.circular(8),
                          //     ),
                          //     child: Text(
                          //       _hasEnglishDub ? "Sub & Dub" : "Sub",
                          //       style: TextStyle(
                          //         color: Colors.white,
                          //         fontWeight: FontWeight.bold,
                          //         fontSize:
                          //             MediaQuery.sizeOf(context).width / 25,
                          //       ),
                          //     ),
                          //   ),
                          // if (_isLoadingDubStatus)
                          //   Container(
                          //     margin: const EdgeInsets.only(left: 12),
                          //     padding: const EdgeInsets.symmetric(
                          //       horizontal: 12,
                          //       vertical: 8,
                          //     ),
                          //     decoration: BoxDecoration(
                          //       color: Colors.grey,
                          //       borderRadius: BorderRadius.circular(8),
                          //     ),
                          //     child: const SizedBox(
                          //       width: 20,
                          //       height: 20,
                          //       child: CircularProgressIndicator(
                          //         strokeWidth: 2,
                          //         color: Colors.white,
                          //       ),
                          //     ),
                          //   ),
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
