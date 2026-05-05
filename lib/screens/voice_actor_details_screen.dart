// lib/screens/voice_actor_anime_screen.dart

import 'package:flutter/material.dart';
import 'package:mini_mal/models/anime.dart';
import 'package:mini_mal/models/voice_actor.dart';
import 'package:mini_mal/providers/animeListProvider.dart';
import 'package:mini_mal/screens/anime_details_screen.dart';
import 'package:mini_mal/services/jikan_service.dart';
import 'package:provider/provider.dart';

class VoiceActorAnimeScreen extends StatefulWidget {
  final String voiceActorName;

  const VoiceActorAnimeScreen({
    super.key,
    required this.voiceActorName,
  });

  @override
  State<VoiceActorAnimeScreen> createState() => _VoiceActorAnimeScreenState();
}

class _VoiceActorAnimeScreenState extends State<VoiceActorAnimeScreen> {
  final JikanService _jikanService = JikanService();

  VoiceActorBasicInfo? _voiceActorInfo;

  // Use a Map to store by ID - automatically prevents duplicates
  final Map<int, VoiceActorAnime> _animeMap = {};

  bool _isLoadingBasicInfo = true;
  bool _isLoadingAnime = false;
  bool _hasMoreAnime = true;
  int _currentPage = 1;
  String? _errorMessage;
  bool _isNavigating = false;

  final ScrollController _scrollController = ScrollController();

  // Getter to convert Map to List for display
  List<VoiceActorAnime> get _animeList => _animeMap.values.toList();

  @override
  void initState() {
    super.initState();
    _loadBasicInfo();

    _scrollController.addListener(() {
      if (_scrollController.position.pixels >=
              _scrollController.position.maxScrollExtent - 200 &&
          !_isLoadingAnime &&
          _hasMoreAnime) {
        _loadMoreAnime();
      }
    });
  }

  Future<void> _loadBasicInfo() async {
    try {
      final info = await _jikanService.fetchVoiceActorBasicInfo(
        widget.voiceActorName,
      );
      setState(() {
        _voiceActorInfo = info;
        _isLoadingBasicInfo = false;
      });
      await _loadMoreAnime();
    } catch (e) {
      setState(() {
        _errorMessage = 'Failed to load voice actor info: $e';
        _isLoadingBasicInfo = false;
      });
    }
  }

  Future<void> _loadMoreAnime() async {
    if (_voiceActorInfo == null || _isLoadingAnime || !_hasMoreAnime) return;

    setState(() {
      _isLoadingAnime = true;
    });

    try {
      final newAnime = await _jikanService.fetchVoiceActorAnimePaginated(
        _voiceActorInfo!.id,
        page: _currentPage,
        limit: 20,
      );

      setState(() {
        if (newAnime.isEmpty) {
          _hasMoreAnime = false;
        } else {
          int addedCount = 0;

          // Add each anime to the map - duplicates will automatically be overwritten
          for (var anime in newAnime) {
            if (!_animeMap.containsKey(anime.id)) {
              addedCount++;
            }
            _animeMap[anime.id] = anime;
          }

          _currentPage++;
          _hasMoreAnime = newAnime.length == 20;

          debugPrint(
            'Added $addedCount new unique anime (total: ${_animeMap.length})',
          );
          if (newAnime.length - addedCount > 0) {
            debugPrint('Skipped ${newAnime.length - addedCount} duplicates');
          }
        }
        _isLoadingAnime = false;
      });
    } catch (e) {
      setState(() {
        _errorMessage = 'Failed to load anime: $e';
        _isLoadingAnime = false;
      });
    }
  }

  Future<void> _navigateToAnimeDetails(VoiceActorAnime anime) async {
    if (_isNavigating) return;

    setState(() {
      _isNavigating = true;
    });

    try {
      final provider = Provider.of<Animelistprovider>(context, listen: false);

      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (_) => const Center(child: CircularProgressIndicator()),
      );

      final completeAnime = await provider.fetchSingleAnimeDetails(anime.id);

      if (context.mounted) Navigator.pop(context);

      if (completeAnime == null) {
        throw Exception('Failed to load anime details');
      }
      final episodeLength = await provider.fetchEpisodeLengthJikan(anime.id);
      final synopsis =
          await provider.fetchSynopsis(anime.id) ?? 'No synopsis available';

      if (!context.mounted) return;

      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => AnimeDetailsScreen(
            anime: completeAnime,
            episodeLength: episodeLength,
            synopsis: synopsis,
            animeCategory: completeAnime.currentList ?? 'Not in list',
          ),
        ),
      );
    } catch (e) {
      if (context.mounted) Navigator.pop(context);

      debugPrint('Error navigating to anime details: $e');
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error loading anime details: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isNavigating = false;
        });
      }
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color.fromARGB(255, 2, 2, 2),
      appBar: AppBar(
        title: Text(_voiceActorInfo?.name ?? widget.voiceActorName),
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_isLoadingBasicInfo) {
      return const Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 16),
            Text(
              "Loading voice actor info...",
              style: TextStyle(color: Colors.white),
            ),
          ],
        ),
      );
    }

    if (_errorMessage != null) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.error, color: Colors.red, size: 48),
            const SizedBox(height: 16),
            Text(
              _errorMessage!,
              style: const TextStyle(color: Colors.white),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: () {
                setState(() {
                  _errorMessage = null;
                  _isLoadingBasicInfo = true;
                  _loadBasicInfo();
                });
              },
              child: const Text("Retry"),
            ),
          ],
        ),
      );
    }

    return CustomScrollView(
      controller: _scrollController,
      slivers: [
        // Voice Actor Header with About section
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.all(12.0),
            child: Container(
              width: double.infinity,
              color: const Color.fromARGB(255, 2, 2, 2),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: 20),
                  // Voice Actor Image
                  Align(
                    alignment: Alignment.centerLeft,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: _voiceActorInfo?.imageUrl != null
                          ? Image.network(
                              _voiceActorInfo!.imageUrl!,
                              width: MediaQuery.sizeOf(context).width / 2,
                              height: MediaQuery.sizeOf(context).height / 3,
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) => Container(
                                width: MediaQuery.sizeOf(context).width / 2,
                                height: MediaQuery.sizeOf(context).height / 3,
                                color: Colors.grey[800],
                                child: const Icon(
                                  Icons.person,
                                  size: 80,
                                  color: Colors.white54,
                                ),
                              ),
                            )
                          : Container(
                              width: MediaQuery.sizeOf(context).width / 2,
                              height: MediaQuery.sizeOf(context).height / 3,
                              color: Colors.grey[800],
                              child: const Icon(
                                Icons.person,
                                size: 80,
                                color: Colors.white54,
                              ),
                            ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  // Voice Actor Name
                  Text(
                    _voiceActorInfo?.name ?? widget.voiceActorName,
                    style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 12),
                  // About Section
                  if (_voiceActorInfo?.about != null &&
                      _voiceActorInfo!.about!.isNotEmpty) ...[
                    const Text(
                      "About",
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _voiceActorInfo!.about!,
                      style: const TextStyle(
                        fontSize: 14,
                        color: Colors.white70,
                        height: 1.5,
                      ),
                    ),
                  ],
                  const SizedBox(height: 20),
                ],
              ),
            ),
          ),
        ),

        // Anime Section Heading with unique count
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: Row(
              children: [
                const Text(
                  "Anime",
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  "(${_animeMap.length})",
                  style: const TextStyle(
                    fontSize: 16,
                    color: Colors.grey,
                  ),
                ),
              ],
            ),
          ),
        ),

        // Anime Grid
        if (_animeMap.isEmpty && !_isLoadingAnime)
          const SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.all(32.0),
              child: Center(
                child: Text(
                  "No anime works found for this voice actor",
                  style: TextStyle(color: Colors.white, fontSize: 16),
                ),
              ),
            ),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.all(16),
            sliver: SliverGrid(
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                childAspectRatio: 0.65,
                crossAxisSpacing: 12,
                mainAxisSpacing: 16,
              ),
              delegate: SliverChildBuilderDelegate(
                (context, index) {
                  if (index == _animeList.length && _isLoadingAnime) {
                    return const Center(
                      child: Padding(
                        padding: EdgeInsets.all(16.0),
                        child: CircularProgressIndicator(),
                      ),
                    );
                  }

                  if (index >= _animeList.length)
                    return const SizedBox.shrink();

                  final anime = _animeList[index];

                  return GestureDetector(
                    onTap: _isNavigating
                        ? null
                        : () => _navigateToAnimeDetails(anime),
                    child: Card(
                      elevation: 4,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      clipBehavior: Clip.hardEdge,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(
                            child: anime.imageUrl != null
                                ? Image.network(
                                    anime.imageUrl!,
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, __, ___) => Container(
                                      color: Colors.grey[800],
                                      child: const Icon(
                                        Icons.movie,
                                        size: 50,
                                        color: Colors.white54,
                                      ),
                                    ),
                                  )
                                : Container(
                                    color: Colors.grey[800],
                                    child: const Icon(
                                      Icons.movie,
                                      size: 50,
                                      color: Colors.white54,
                                    ),
                                  ),
                          ),
                          Padding(
                            padding: const EdgeInsets.all(8.0),
                            child: Text(
                              anime.title,
                              textAlign: TextAlign.center,
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                                color: Color.fromARGB(255, 0, 0, 0),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
                childCount: _animeList.length + (_isLoadingAnime ? 1 : 0),
              ),
            ),
          ),
      ],
    );
  }
}
