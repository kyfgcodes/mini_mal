// lib/screens/characters_screen.dart
import 'package:flutter/material.dart';
import 'package:mini_mal/screens/character_details_screen.dart';
import '../models/character.dart';

class CharactersScreen extends StatelessWidget {
  final List<Character> characters;
  final String animeTitle;

  const CharactersScreen({
    super.key,
    required this.characters,
    required this.animeTitle,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color.fromARGB(255, 2, 2, 2),
      appBar: AppBar(
        title: Text('$animeTitle - Characters'),
      ),
      body: GridView.builder(
        padding: const EdgeInsets.all(16),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          childAspectRatio: 0.65,
          crossAxisSpacing: 12,
          mainAxisSpacing: 16,
        ),
        itemCount: characters.length,
        itemBuilder: (context, index) {
          final char = characters[index];

          // Create a unique tag for each character
          final heroTag = 'character-${char.name}-${index}';

          return InkWell(
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => CharacterDetailScreen(
                    character: char,
                    heroTag: heroTag, // Pass the tag
                  ),
                ),
              );
            },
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
            ),
          );
        },
      ),
    );
  }
}
