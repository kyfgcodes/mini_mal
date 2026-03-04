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

    return Center(
      child: SizedBox(
        // You might want to make this more responsive later (aspect ratio?)
        width: screenWidth / 1.2, // ← adjust this divisor to taste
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
                          width: screenWidth / 2.8, // ← tune this too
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
                          alignment: AlignmentGeometry.bottomLeft,
                          child: Container(
                            decoration: BoxDecoration(
                              color: const Color.fromARGB(180, 33, 149, 243),
                              borderRadius: BorderRadius.only(
                                topRight: Radius.circular(12),
                              ),
                            ),

                            alignment: AlignmentDirectional.center,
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
                            // Title – pinned to top
                            Text(
                              anime.title,
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: screenWidth / 21,
                                fontWeight: FontWeight.bold,
                                height:
                                    1.15, // ← helps with multi-line readability
                              ),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),

                            const SizedBox(height: 6),

                            //Thin separator line
                            const Divider(
                              color: Colors.white38,
                              thickness: 3,
                              height: 12,
                            ),

                            // Score line (you'll probably replace this later)
                            Expanded(
                              child: Align(
                                alignment: Alignment.bottomLeft,

                                child: Text(
                                  anime.currentList == "completed"
                                      ? "${anime.numTotalEpisodes ?? "?"} / ${anime.numTotalEpisodes ?? "?"}"
                                      : "${anime.numEpisodesWatched ?? 0} / ${anime.numTotalEpisodes == null || anime.numTotalEpisodes == 0 ? "?" : anime.numTotalEpisodes}",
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
}
