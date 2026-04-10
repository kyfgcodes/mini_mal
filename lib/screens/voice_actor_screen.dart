// lib/screens/voice_actors_screen.dart
import 'package:flutter/material.dart';
import 'package:mini_mal/screens/voice_actor_details_screen.dart';
import '../models/character.dart';
import '../services/jikan_service.dart';

class VoiceActorsScreen extends StatelessWidget {
  final List<VoiceActor> voiceActors;
  final String characterName;
  final JikanService _jikanService = JikanService();

  VoiceActorsScreen({
    super.key,
    required this.voiceActors,
    required this.characterName,
  });

  Future<void> _navigateToVoiceActorAnime(
    BuildContext context,
    VoiceActor voiceActor,
  ) async {
    try {
      // Show loading dialog
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (_) => const Center(child: CircularProgressIndicator()),
      );

      // Close loading dialog
      if (context.mounted) Navigator.pop(context);

      // Navigate to anime list screen
      if (context.mounted) {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            builder: (context) => VoiceActorAnimeScreen(
              voiceActorName: voiceActor.name,
            ),
          ),
        );
      }
    } catch (e) {
      // Close loading dialog if open
      if (context.mounted) Navigator.pop(context);

      // Show error message
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error loading anime for ${voiceActor.name}: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color.fromARGB(255, 2, 2, 2),
      appBar: AppBar(
        title: Text('$characterName - Voice Actors'),
      ),
      body: voiceActors.isEmpty
          ? const Center(
              child: Text(
                "No voice actor information available",
                style: TextStyle(color: Colors.white, fontSize: 16),
              ),
            )
          : Padding(
              padding: const EdgeInsets.all(16),
              child: GridView.builder(
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  childAspectRatio: 0.65,
                  crossAxisSpacing: 12,
                  mainAxisSpacing: 16,
                ),
                itemCount: voiceActors.length,
                itemBuilder: (context, index) {
                  final va = voiceActors[index];
                  final heroTag = 'voiceactor-${va.name}-$index';

                  return InkWell(
                    onTap: () => _navigateToVoiceActorAnime(context, va),
                    borderRadius: BorderRadius.circular(12),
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
                            child: Hero(
                              tag: heroTag,
                              child: va.imageUrl != null
                                  ? Image.network(
                                      va.imageUrl!,
                                      fit: BoxFit.cover,
                                      errorBuilder: (_, __, ___) => Container(
                                        color: Colors.grey[800],
                                        child: const Icon(
                                          Icons.person,
                                          size: 50,
                                          color: Colors.white54,
                                        ),
                                      ),
                                    )
                                  : Container(
                                      color: Colors.grey[800],
                                      child: const Icon(
                                        Icons.person,
                                        size: 50,
                                        color: Colors.white54,
                                      ),
                                    ),
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.all(8.0),
                            child: Column(
                              children: [
                                Text(
                                  va.name,
                                  textAlign: TextAlign.center,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 14,
                                    color: Color.fromARGB(255, 0, 0, 0),
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  va.language,
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: Color.fromARGB(255, 0, 0, 0),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
    );
  }
}
