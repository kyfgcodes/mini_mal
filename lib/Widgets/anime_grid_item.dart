import 'package:flutter/material.dart';
import 'package:mini_mal/models/anime.dart';

class AnimeGridItem extends StatelessWidget {
  const AnimeGridItem({
    super.key,
    required this.anime,
    this.onTap,
  });

  final Anime anime;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.sizeOf(context).width;
    // final screenHeight = MediaQuery.sizeOf(context).height;  // use only if needed
    final cardWidth = screenWidth * 0.97;
    final cardHeight = screenWidth * 0.55; // ≈200 on 360–400px phones
    final imageWidth = screenWidth * 0.37; // ≈170 on small phones
    final textPadding = screenWidth * 0.034; // ≈16
    final titleFontSize = screenWidth * 0.060; // ≈20
    final placeholderSize = screenWidth * 0.08; // ≈50

    return Center(
      child: SizedBox(
        width: cardWidth.clamp(280, 520),
        child: Card(
          elevation: 0,
          margin: EdgeInsets.zero,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          clipBehavior: Clip.hardEdge,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(12),
            splashColor: Colors.white.withValues(alpha: 0.45),
            highlightColor: Colors.white.withValues(alpha: 0.25),
            splashFactory: InkRipple.splashFactory,
            child: Ink(
              color: const Color.fromARGB(255, 115, 162, 185),
              child: SizedBox(
                height: cardHeight.clamp(160.0, 280.0),
                child: Row(
                  children: [
                    // Image first (now on the left)
                    SizedBox(
                      width: imageWidth.clamp(120.0, 240.0),
                      height: double.infinity,
                      child:
                          anime.mainPicture != null &&
                              anime.mainPicture!['large'] != null
                          ? Image.network(
                              anime.mainPicture!['large'] as String,
                              fit: BoxFit.cover,
                              loadingBuilder:
                                  (context, child, loadingProgress) {
                                    if (loadingProgress == null) return child;
                                    return Center(
                                      child: SizedBox(
                                        width: placeholderSize * 0.7,
                                        height: placeholderSize * 0.7,
                                        child:
                                            const CircularProgressIndicator(),
                                      ),
                                    );
                                  },
                              errorBuilder: (context, error, stackTrace) {
                                return Center(
                                  child: Icon(
                                    Icons.broken_image,
                                    color: Colors.white70,
                                    size: placeholderSize,
                                  ),
                                );
                              },
                            )
                          : Center(
                              child: Icon(
                                Icons.image_not_supported,
                                color: Colors.white70,
                                size: placeholderSize,
                              ),
                            ),
                    ),

                    // Text second (now on the right)
                    Expanded(
                      child: Padding(
                        padding: EdgeInsets.all(textPadding),
                        child: Text(
                          anime.title,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: titleFontSize.clamp(16.0, 26.0),
                            fontWeight: FontWeight.bold,
                          ),
                          maxLines: 7,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
