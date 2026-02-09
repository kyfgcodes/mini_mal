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
    return Center(
      child: SizedBox(
        width: MediaQuery.sizeOf(context).width / 1.2,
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
                height: MediaQuery.sizeOf(context).height / 4,
                child: Row(
                  children: [
                    // Image first (now on the left)
                    SizedBox(
                      width: MediaQuery.sizeOf(context).width / 2.6,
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
                                        width: 10,
                                        height: 10,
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
                                    size: 10,
                                  ),
                                );
                              },
                            )
                          : Center(
                              child: Icon(
                                Icons.image_not_supported,
                                color: Colors.white70,
                                size: 10,
                              ),
                            ),
                    ),
                    //
                    // Text second (now on the right)
                    Expanded(
                      child: Padding(
                        padding: EdgeInsets.all(8),
                        child: Text(
                          anime.title,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: MediaQuery.sizeOf(context).width / 15.5,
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
