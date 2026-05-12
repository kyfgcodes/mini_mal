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
    const Color darkBlue = Color(0xFF0469FC);
    const Color lightBlue = Color(0xFF00D6FF);

    return Center(
      child: SizedBox(
        width: screenWidth / 1,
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
              color: const Color.fromARGB(255, 27, 125, 174),
              child: SizedBox(
                height: MediaQuery.sizeOf(context).height / 5.6,
                child: Row(
                  children: [
                    // Left: poster
                    Stack(
                      children: [
                        SizedBox(
                          width: screenWidth / 2.8,
                          height: double.infinity,
                          child:
                              anime.mainPicture != null &&
                                  anime.mainPicture!['large'] != null
                              ? Image.network(
                                  anime.mainPicture!['large'] as String,
                                  fit: BoxFit.cover,
                                  loadingBuilder:
                                      (context, child, loadingProgress) {
                                        if (loadingProgress == null)
                                          return child;
                                        return const Center(
                                          child: SizedBox(
                                            width: 24,
                                            height: 24,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                            ),
                                          ),
                                        );
                                      },
                                  errorBuilder: (context, error, stackTrace) {
                                    return const Center(
                                      child: Icon(
                                        Icons.broken_image,
                                        color: Colors.white70,
                                      ),
                                    );
                                  },
                                )
                              : const Center(
                                  child: Icon(
                                    Icons.image_not_supported,
                                    color: Colors.white70,
                                  ),
                                ),
                        ),
                        Align(
                          alignment: Alignment.bottomLeft,
                          child: Container(
                            decoration: BoxDecoration(
                              color: const Color.fromARGB(197, 4, 103, 252),
                              borderRadius: const BorderRadius.only(
                                topRight: Radius.circular(12),
                              ),
                            ),
                            alignment: Alignment.center,
                            height: MediaQuery.sizeOf(context).height / 32,
                            width: MediaQuery.sizeOf(context).width / 10,
                            padding: const EdgeInsets.only(left: 0),
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                anime.score != null && anime.score != 0
                                    ? "${anime.score}"
                                    : "-",
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize:
                                      MediaQuery.sizeOf(context).width / 20,
                                  fontStyle: FontStyle.italic,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),

                    // Right: texts
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // Title – pinned to top with null safety
                            Text(
                              anime.englishTitle ?? 'Unknown Title',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: screenWidth / 21,
                                fontWeight: FontWeight.bold,
                                height: 1.15,
                              ),
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 6),
                            // Thin separator line
                            const Divider(
                              color: Colors.white38,
                              thickness: 3,
                              height: 12,
                            ),
                            Expanded(
                              child: Align(
                                alignment: Alignment.bottomLeft,
                                child: Text(
                                  _getEpisodeText(),
                                  style: const TextStyle(
                                    color: Color.fromARGB(255, 255, 255, 255),
                                    fontSize: 35,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ),
                          ],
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

  String _getEpisodeText() {
    final watched = anime.numEpisodesWatched ?? 0;
    final total = anime.numTotalEpisodes;

    // If total episodes is unknown or 0, show watched / ?
    if (total == null || total == 0) {
      return "$watched / ?";
    }

    // For all lists (including completed), show actual watched / total
    return "$watched / $total";
  }
}
