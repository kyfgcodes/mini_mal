import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mini_mal/screens/voice_actor_screen.dart';
import '../models/character.dart';
import '../services/jikan_service.dart';

class CharacterDetailScreen extends StatefulWidget {
  final Character character;
  final String heroTag;

  const CharacterDetailScreen({
    super.key,
    required this.character,
    required this.heroTag,
  });

  @override
  State<CharacterDetailScreen> createState() => _CharacterDetailScreenState();
}

class _CharacterDetailScreenState extends State<CharacterDetailScreen> {
  final JikanService _jikanService = JikanService();
  late Future<void> _characterDetailsFuture;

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

  @override
  void initState() {
    super.initState();
    _characterDetailsFuture = _jikanService.fetchCharacterFullDetails(
      widget.character,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color.fromARGB(255, 53, 131, 177),
      appBar: AppBar(
        backgroundColor: const Color.fromARGB(255, 255, 255, 255),
        title: Text("Character Details"), // Remove title from app bar
      ),
      body: FutureBuilder(
        future: _characterDetailsFuture,
        builder: (context, snapshot) {
          final isLoading = snapshot.connectionState == ConnectionState.waiting;

          return SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Character Name above the image
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                  child: GestureDetector(
                    onTap: () {
                      Clipboard.setData(
                        ClipboardData(text: widget.character.name),
                      );
                      _showCopyConfirmation();
                    },
                    child: Text(
                      widget.character.name,
                      style: TextStyle(
                        fontSize: MediaQuery.sizeOf(context).width / 12,

                        color: const Color.fromARGB(255, 0, 0, 0),
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                  ),
                ),

                // Character Image + Age/Birthday/Height
                Padding(
                  padding: const EdgeInsets.all(10),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: MediaQuery.sizeOf(context).width / 1.5,
                        child: Hero(
                          tag: widget.heroTag,
                          child: widget.character.imageUrl != null
                              ? ClipRRect(
                                  borderRadius: BorderRadius.circular(10),
                                  child: Image.network(
                                    widget.character.imageUrl!,
                                    fit: BoxFit.cover,
                                    width: double.infinity,
                                    height:
                                        MediaQuery.sizeOf(context).height / 3,
                                    errorBuilder: (_, __, ___) => Container(
                                      height:
                                          MediaQuery.sizeOf(context).height / 3,
                                      color: Colors.grey[800],
                                      child: const Icon(
                                        Icons.person,
                                        size: 100,
                                        color: Colors.white54,
                                      ),
                                    ),
                                  ),
                                )
                              : Container(
                                  width: double.infinity,
                                  height: MediaQuery.sizeOf(context).height / 3,
                                  color: Colors.grey[800],
                                  child: const Icon(
                                    Icons.person,
                                    size: 100,
                                    color: Colors.white54,
                                  ),
                                ),
                        ),
                      ),
                    ],
                  ),
                ),

                if (isLoading)
                  const Padding(
                    padding: EdgeInsets.all(32.0),
                    child: Center(
                      child: Column(
                        children: [
                          CircularProgressIndicator(
                            color: Colors.white,
                          ),
                          const SizedBox(height: 16),
                          Text(
                            "Loading character details...",
                            style: TextStyle(
                              color: Color.fromARGB(255, 0, 0, 0),
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                else if (snapshot.hasError)
                  Padding(
                    padding: const EdgeInsets.all(32.0),
                    child: Center(
                      child: Column(
                        children: [
                          const Icon(
                            Icons.error_outline,
                            color: Colors.white,
                            size: 48,
                          ),
                          const SizedBox(height: 16),
                          Text(
                            "Error loading details: Please try again later",
                            style: const TextStyle(color: Colors.white),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 16),
                          ElevatedButton(
                            onPressed: () {
                              setState(() {
                                _characterDetailsFuture = _jikanService
                                    .fetchCharacterFullDetails(
                                      widget.character,
                                    );
                              });
                            },
                            child: const Text("Retry"),
                          ),
                        ],
                      ),
                    ),
                  )
                else
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Voice Actors Section
                      Padding(
                        padding: const EdgeInsets.fromLTRB(10, 20, 10, 10),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              "Voice Actors",
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                                color: Color.fromARGB(255, 0, 0, 0),
                              ),
                            ),
                            const SizedBox(height: 12),

                            // View Voice Actors Button
                            if (widget.character.voiceActors.isNotEmpty)
                              Center(
                                child: Align(
                                  alignment: Alignment.centerLeft,
                                  child: ElevatedButton.icon(
                                    onPressed: () {
                                      Navigator.pushReplacement(
                                        context,
                                        MaterialPageRoute(
                                          builder: (context) =>
                                              VoiceActorsScreen(
                                                voiceActors: widget
                                                    .character
                                                    .voiceActors,
                                                characterName:
                                                    widget.character.name,
                                              ),
                                        ),
                                      );
                                    },
                                    icon: const Icon(Icons.people),
                                    label: const Text("View Voice Actors"),
                                    style: ElevatedButton.styleFrom(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 20,
                                        vertical: 12,
                                      ),
                                    ),
                                  ),
                                ),
                              )
                            else
                              const Padding(
                                padding: EdgeInsets.symmetric(vertical: 8),
                                child: Text(
                                  "No voice actor information available",
                                  style: TextStyle(color: Colors.white70),
                                ),
                              ),
                          ],
                        ),
                      ),

                      // About Section
                      Padding(
                        padding: const EdgeInsets.fromLTRB(12, 8, 12, 30),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              "About",
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                                color: Color.fromARGB(255, 0, 0, 0),
                              ),
                            ),
                            const SizedBox(height: 10),
                            Text(
                              widget.character.about?.trim().isNotEmpty == true
                                  ? widget.character.about!
                                  : "No description available.",
                              style: const TextStyle(
                                fontSize: 16,
                                color: Color.fromARGB(255, 0, 0, 0),
                                height: 1.6,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}
