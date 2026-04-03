// lib/screens/character_detail_screen.dart
import 'package:flutter/material.dart';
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

  @override
  void initState() {
    super.initState();
    // Store the future in initState to avoid calling it multiple times
    _characterDetailsFuture = _jikanService.fetchCharacterFullDetails(
      widget.character,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color.fromARGB(255, 53, 131, 177),
      appBar: AppBar(title: Text(widget.character.name)),
      body: FutureBuilder(
        future: _characterDetailsFuture,
        builder: (context, snapshot) {
          // Check if data is still loading
          final isLoading = snapshot.connectionState == ConnectionState.waiting;

          return SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Character Image + Age/Birthday/Height (always visible for smooth Hero)
                Padding(
                  padding: const EdgeInsets.all(10),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: MediaQuery.sizeOf(context).width / 1.7,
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
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const SizedBox(height: 8),
                            _buildInfoText(
                              "Age",
                              widget.character.age ?? "Unknown",
                            ),
                            _buildInfoText(
                              "Birthday",
                              widget.character.birthday ?? "Unknown",
                            ),
                            _buildInfoText(
                              "Height",
                              widget.character.height ?? "Unknown",
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                // Show loading indicator or actual content
                if (isLoading)
                  const Padding(
                    padding: EdgeInsets.all(32.0),
                    child: Center(
                      child: Column(
                        children: [
                          CircularProgressIndicator(
                            color: Colors.white,
                          ),
                          SizedBox(height: 16),
                          Text(
                            "Loading character details...",
                            style: TextStyle(color: Colors.white),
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
                            "Error loading details: ${snapshot.error}",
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
                  // Successfully loaded - show all the additional content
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
                                color: Colors.white,
                              ),
                            ),
                            const SizedBox(height: 12),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                              children: [
                                // Japanese VA
                                if (widget.character.japaneseVoiceActor != null)
                                  _buildVoiceActorCard(
                                    name: widget.character.japaneseVoiceActor!,
                                    imageUrl: widget
                                        .character
                                        .japaneseVoiceActorImage,
                                    language: "Japanese",
                                  ),
                                // English VA
                                if (widget.character.englishVoiceActor != null)
                                  _buildVoiceActorCard(
                                    name: widget.character.englishVoiceActor!,
                                    imageUrl:
                                        widget.character.englishVoiceActorImage,
                                    language: "English",
                                  ),
                              ],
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
                                color: Colors.white,
                              ),
                            ),
                            const SizedBox(height: 10),
                            Text(
                              widget.character.about?.trim().isNotEmpty == true
                                  ? widget.character.about!
                                  : "No description available.",
                              style: const TextStyle(
                                fontSize: 16,
                                color: Colors.white,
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

  Widget _buildInfoText(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        "$label: $value",
        style: const TextStyle(
          fontSize: 17,
          color: Colors.white,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }

  Widget _buildVoiceActorCard({
    required String name,
    String? imageUrl,
    required String language,
  }) {
    return Expanded(
      child: Column(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: imageUrl != null
                ? Image.network(
                    imageUrl,
                    width: 100,
                    height: 100,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => Container(
                      width: 100,
                      height: 100,
                      color: Colors.grey[700],
                      child: const Icon(
                        Icons.person,
                        size: 40,
                        color: Colors.white54,
                      ),
                    ),
                  )
                : Container(
                    width: 100,
                    height: 100,
                    color: Colors.grey[700],
                    child: const Icon(
                      Icons.person,
                      size: 40,
                      color: Colors.white54,
                    ),
                  ),
          ),
          const SizedBox(height: 8),
          Text(
            name,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          Text(
            language,
            style: const TextStyle(
              fontSize: 12,
              color: Color.fromARGB(255, 255, 255, 255),
            ),
          ),
        ],
      ),
    );
  }
}
