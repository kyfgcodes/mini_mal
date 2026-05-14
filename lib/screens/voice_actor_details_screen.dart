// lib/screens/voice_actor_anime_screen.dart

import 'package:flutter/material.dart';
import 'package:mini_mal/models/anime.dart';
import 'package:mini_mal/models/voice_actor.dart';
import 'package:mini_mal/providers/animeListProvider.dart';
import 'package:mini_mal/screens/anime_details_screen.dart';
import 'package:mini_mal/services/voice_actor_service.dart';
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
  final VoiceActorService _voiceActorService = VoiceActorService();

  VoiceActorBasicInfo? _voiceActorInfo;
  List<VoiceActorAnime> _animeList = [];
  bool _isLoading = true;
  bool _isLoadingAnime = true;
  String? _errorMessage;
  bool _isNavigating = false;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      // Search for voice actor
      final info = await _voiceActorService.searchVoiceActor(
        widget.voiceActorName,
      );

      if (info == null) {
        setState(() {
          _errorMessage = 'Voice actor not found';
          _isLoading = false;
        });
        return;
      }

      setState(() {
        _voiceActorInfo = info;
        _isLoading = false;
        _isLoadingAnime = true;
      });

      // Get anime list
      final anime = await _voiceActorService.getVoiceActorAnime(
        widget.voiceActorName,
      );

      setState(() {
        _animeList = anime;
        _isLoadingAnime = false;
      });
    } catch (e) {
      setState(() {
        _errorMessage = 'Error: ${e.toString()}';
        _isLoading = false;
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

      await Navigator.pushReplacement(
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
    if (_isLoading) {
      return const Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 16),
            Text(
              "Searching for voice actor...",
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
                  _isLoading = true;
                  _loadData();
                });
              },
              child: const Text("Retry"),
            ),
          ],
        ),
      );
    }

    return CustomScrollView(
      slivers: [
        // Voice Actor Header
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.all(12.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 20),
                // Image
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
                // Name
                Text(
                  _voiceActorInfo?.name ?? widget.voiceActorName,
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 12),
                // About section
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

        // Anime Section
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
                  "(${_animeList.length})",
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
        if (_isLoadingAnime)
          const SliverToBoxAdapter(
            child: Center(
              child: Padding(
                padding: EdgeInsets.all(32.0),
                child: CircularProgressIndicator(),
              ),
            ),
          )
        else if (_animeList.isEmpty)
          const SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.all(32.0),
              child: Center(
                child: Text(
                  "No anime found for this voice actor.\nThis may be due to API limitations.",
                  style: TextStyle(color: Colors.white70, fontSize: 16),
                  textAlign: TextAlign.center,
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
                          if (anime.role != null && anime.role!.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: Text(
                                anime.role,
                                textAlign: TextAlign.center,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Color.fromARGB(207, 0, 0, 0),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  );
                },
                childCount: _animeList.length,
              ),
            ),
          ),
      ],
    );
  }
}
