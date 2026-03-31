// lib/screens/characters_screen.dart
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../models/character.dart';

class StudioScreen extends StatefulWidget {
  const StudioScreen({
    super.key,
    this.animeTitle = "MAPPA Anime Characters", // fallback title
  });

  final String animeTitle;

  @override
  State<StudioScreen> createState() => _StudioScreenState();
}

class _StudioScreenState extends State<StudioScreen> {
  List<Character> _characters = [];
  bool _isLoading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _fetchMappaCharacters();
  }

  Future<void> _fetchMappaCharacters() async {
    const mappaStudioId = 111; // MAPPA Studio ID on Jikan

    try {
      // Fetch anime produced by MAPPA, sorted by popularity (most popular first)
      final url = Uri.parse(
        'https://api.jikan.moe/v4/producers/165/anime?page=1',
      );

      final response = await http.get(url);

      if (response.statusCode != 200) {
        throw Exception('Failed to load MAPPA anime: ${response.statusCode}');
      }

      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final List<dynamic> animeList = data['data'] ?? [];

      if (animeList.isEmpty) {
        setState(() {
          _error = "No anime found for MAPPA";
          _isLoading = false;
        });
        return;
      }

      // Take the first (most popular) anime for now
      final firstAnime = animeList.first as Map<String, dynamic>;
      final int animeId = firstAnime['mal_id'] as int;

      // Now fetch characters for that anime
      final charUrl = Uri.parse(
        'https://api.jikan.moe/v4/anime/$animeId/characters',
      );

      final charResponse = await http.get(charUrl);

      if (charResponse.statusCode != 200) {
        throw Exception('Failed to load characters');
      }

      final charData = jsonDecode(charResponse.body) as Map<String, dynamic>;
      final List<dynamic> charList = charData['data'] ?? [];

      final List<Character> loadedCharacters = charList
          .map((item) => Character.fromJson(item as Map<String, dynamic>))
          .toList();

      if (mounted) {
        setState(() {
          _characters = loadedCharacters;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = "Error: ${e.toString()}";
          _isLoading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0F0F1A),
      appBar: AppBar(
        title: Text(widget.animeTitle),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  _error!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.red, fontSize: 16),
                ),
              ),
            )
          : _characters.isEmpty
          ? const Center(
              child: Text(
                "No characters found",
                style: TextStyle(fontSize: 18, color: Colors.white70),
              ),
            )
          : GridView.builder(
              padding: const EdgeInsets.all(16),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                childAspectRatio: 0.65,
                crossAxisSpacing: 12,
                mainAxisSpacing: 16,
              ),
              itemCount: _characters.length,
              itemBuilder: (context, index) {
                final char = _characters[index];
                return Card(
                  elevation: 4,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  clipBehavior: Clip.hardEdge,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: char.imageUrl != null
                            ? Image.network(
                                char.imageUrl!,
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
                      Padding(
                        padding: const EdgeInsets.all(8.0),
                        child: Column(
                          children: [
                            Text(
                              char.name,
                              textAlign: TextAlign.center,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                              ),
                            ),
                            const SizedBox(height: 4),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
    );
  }
}
