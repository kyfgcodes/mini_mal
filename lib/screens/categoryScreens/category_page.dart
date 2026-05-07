// lib/screens/categoryScreens/category_page.dart
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:mini_mal/Widgets/anime_grid_item.dart';
import 'package:mini_mal/models/anime.dart';
import 'package:mini_mal/providers/animeListProvider.dart';
import 'package:mini_mal/providers/page_storage_bucket.dart';
import 'package:mini_mal/screens/anime_details_screen.dart';
import 'package:mini_mal/screens/searchScreen.dart';
import 'package:mini_mal/screens/seasonalScreen.dart';
import 'package:mini_mal/screens/settingsScreen.dart';
import 'package:mini_mal/services/sub_dub_service.dart';
import 'package:mini_mal/utils/navigation_mixin.dart';
import 'package:provider/provider.dart';

class CategoryPage extends StatefulWidget {
  final String currentLabel;
  final String currentRoute;
  final List<Anime> Function(Animelistprovider) animeListGetter;
  final AnimeListStatus loadStatus;

  const CategoryPage({
    super.key,
    required this.currentLabel,
    required this.currentRoute,
    required this.animeListGetter,
    required this.loadStatus,
  });

  @override
  State<CategoryPage> createState() => _CategoryPageState();
}

class _CategoryPageState extends State<CategoryPage> with NavigationMixin {
  late ScrollController _tabScrollController;
  final storage = const FlutterSecureStorage();

  String? _username;
  bool _isLoadingUsername = false;
  String _defaultSortOption = 'Last Updated';
  bool _isInitialLoading = true;

  Future<void> _loadDefaultSortPreference() async {
    try {
      final savedSort = await storage.read(key: 'default_sort_option');
      debugPrint('📱 CategoryPage: Loading sort preference: $savedSort');
      if (savedSort != null && savedSort != _defaultSortOption && mounted) {
        setState(() {
          _defaultSortOption = savedSort;
        });
      }
    } catch (e) {
      debugPrint('Error loading sort preference: $e');
    }
  }

  List<Anime> _getSortedAnimeList(List<Anime> originalList) {
    final sortedList = List<Anime>.from(originalList);

    switch (_defaultSortOption) {
      case 'Title':
        sortedList.sort(
          (a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()),
        );
        break;

      case 'Release Date':
        sortedList.sort((a, b) {
          // Parse release dates (newest first)
          final dateA = a.start_date != null ? _parseDate(a.start_date!) : null;
          final dateB = b.start_date != null ? _parseDate(b.start_date!) : null;

          if (dateA != null && dateB != null) {
            return dateB.compareTo(dateA); // Newest first
          }
          if (dateA != null) return -1;
          if (dateB != null) return 1;
          return 0;
        });
        break;

      case 'Progress':
        sortedList.sort((a, b) {
          final progressA = a.numEpisodesWatched ?? 0;
          final totalA = a.numTotalEpisodes ?? 0;
          final percentA = totalA > 0 ? (progressA / totalA) : 0;

          final progressB = b.numEpisodesWatched ?? 0;
          final totalB = b.numTotalEpisodes ?? 0;
          final percentB = totalB > 0 ? (progressB / totalB) : 0;

          return percentB.compareTo(percentA);
        });
        break;

      case 'Score':
        sortedList.sort((a, b) {
          // User score only counts if > 0 (user actually rated it)
          // Otherwise fall back to global score
          final scoreA = (a.score != null && a.score! > 0)
              ? a.score!.toDouble()
              : (a.globalScore ?? 0.0);
          final scoreB = (b.score != null && b.score! > 0)
              ? b.score!.toDouble()
              : (b.globalScore ?? 0.0);
          return scoreB.compareTo(scoreA);
        });
        break;

      case 'Last Updated':
      default:
        // Sort by the actual last updated date (newest first)
        sortedList.sort((a, b) {
          final dateA = a.updatedAt;
          final dateB = b.updatedAt;

          // If both have dates, compare them
          if (dateA != null && dateB != null) {
            return dateB.compareTo(dateA); // Newest first
          }
          // If only A has a date, A comes first
          if (dateA != null) return -1;
          // If only B has a date, B comes first
          if (dateB != null) return 1;
          // If neither has a date, fall back to ID
          return b.id.compareTo(a.id);
        });
        break;
    }

    return sortedList;
  }

  DateTime? _parseDate(String dateString) {
    try {
      // Handle format like "2024-01-15"
      if (dateString.contains('-')) {
        final parts = dateString.split('-');
        if (parts.length >= 3) {
          return DateTime(
            int.parse(parts[0]),
            int.parse(parts[1]),
            int.parse(parts[2]),
          );
        } else if (parts.length == 2) {
          return DateTime(int.parse(parts[0]), int.parse(parts[1]));
        } else if (parts.length == 1) {
          return DateTime(int.parse(parts[0]));
        }
      }
      return null;
    } catch (e) {
      return null;
    }
  }

  Future<String?> fetchUsername() async {
    try {
      const storage = FlutterSecureStorage();
      final accessToken = await storage.read(key: 'access_token');

      if (accessToken == null) {
        print("No access token found");
        return null;
      }

      final response = await http.get(
        Uri.parse('https://api.myanimelist.net/v2/users/@me'),
        headers: {'Authorization': 'Bearer $accessToken'},
      );

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        final username = data['name'] as String?;
        print("✅ Username fetched: $username");
        return username;
      } else {
        print("Failed to fetch username: ${response.statusCode}");
        return null;
      }
    } catch (e) {
      print("Error fetching username: $e");
      return null;
    }
  }

  Future<void> loadUsername() async {
    if (!mounted) return;

    setState(() {
      _isLoadingUsername = true;
    });

    final username = await fetchUsername();

    if (mounted) {
      setState(() {
        _username = username;
        _isLoadingUsername = false;
      });
    }
  }

  Future<bool> showLogoutConfirmation(BuildContext context) async {
    return await showDialog<bool>(
          context: context,
          barrierDismissible: true,
          builder: (context) => AlertDialog(
            title: const Text('Log Out'),
            content: const Text('Are you sure you want to log out?'),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: const Text('Cancel'),
              ),
              TextButton(
                onPressed: () => Navigator.of(context).pop(true),
                child: const Text(
                  'Log Out',
                  style: TextStyle(color: Colors.red),
                ),
              ),
            ],
          ),
        ) ??
        false;
  }

  @override
  void initState() {
    super.initState();
    _loadDefaultSortPreference();
    _tabScrollController = ScrollController();
    loadUsername();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      final provider = Provider.of<Animelistprovider>(context, listen: false);
      if (widget.animeListGetter(provider).isEmpty) {
        provider.getList(widget.loadStatus).then((_) {
          if (mounted) {
            setState(() {
              _isInitialLoading = false;
            });
          }
        });
      } else {
        setState(() {
          _isInitialLoading = false;
        });
      }

      final currentIndex = categories.indexWhere(
        (cat) => cat['route'] == widget.currentRoute,
      );
      if (currentIndex > 0 && _tabScrollController.hasClients) {
        final targetOffset =
            currentIndex * MediaQuery.sizeOf(context).width / 1.9 -
            MediaQuery.sizeOf(context).width / 3.5;
        _tabScrollController.jumpTo(
          targetOffset.clamp(
            0.0,
            _tabScrollController.position.maxScrollExtent,
          ),
        );
      }
    });
  }

  final List<Map<String, String>> categories = [
    {'label': 'Watching', 'route': '/watching'},
    {'label': 'Plan to Watch', 'route': '/plantowatch'},
    {'label': 'Completed', 'route': '/completed'},
    {'label': 'On Hold', 'route': '/onhold'},
    {'label': 'Dropped', 'route': '/dropped'},
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        leading: Builder(
          builder: (context) => IconButton(
            icon: const Icon(Icons.menu),
            color: Colors.white,
            onPressed: () {
              Scaffold.of(context).openDrawer();
            },
          ),
        ),
        backgroundColor: const Color(0xFF0D1117),
        title: SizedBox(
          height: 60,
          child: Consumer<Animelistprovider>(
            builder: (context, provider, child) {
              return ListView.builder(
                controller: _tabScrollController,
                key: PageStorageKey<String>(
                  'category_tabs_${widget.currentRoute}',
                ),
                scrollDirection: Axis.horizontal,
                itemCount: categories.length,
                itemBuilder: (context, index) {
                  final cat = categories[index];
                  final isCurrent = cat['route'] == widget.currentRoute;

                  final int count = switch (cat['route']!) {
                    '/watching' => provider.watching.length,
                    '/plantowatch' => provider.planToWatch.length,
                    '/completed' => provider.completed.length,
                    '/onhold' => provider.onHold.length,
                    '/dropped' => provider.dropped.length,
                    _ => 0,
                  };

                  final labelText = count > 0
                      ? '${cat['label']} ($count)'
                      : '${cat['label']!} (0)';

                  return Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    child: TextButton(
                      onPressed: () {
                        if (!isCurrent) {
                          Navigator.pushReplacementNamed(
                            context,
                            cat['route']!,
                          );
                        }
                      },
                      style: TextButton.styleFrom(
                        backgroundColor: isCurrent ? Colors.blueAccent : null,
                        foregroundColor: isCurrent
                            ? Colors.white
                            : Colors.white70,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 8,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(20),
                        ),
                      ),
                      child: Text(
                        labelText,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: isCurrent
                              ? FontWeight.bold
                              : FontWeight.normal,
                        ),
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ),
        elevation: 0,
      ),
      backgroundColor: const Color(0xFF0D1117),

      drawer: Drawer(
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
        width: MediaQuery.sizeOf(context).width / 1.8,
        backgroundColor: const Color.fromARGB(255, 2, 34, 26),
        child: ListView(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 40, 16, 20),
              child: _isLoadingUsername
                  ? const Row(
                      children: [
                        SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        ),
                        SizedBox(width: 12),
                        Text(
                          "Loading...",
                          style: TextStyle(color: Colors.white70),
                        ),
                      ],
                    )
                  : Text(
                      _username ?? "MyAnimeList User",
                      style: const TextStyle(
                        fontSize: 25,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
            ),
            ListTile(
              leading: const Icon(Icons.arrow_forward, color: Colors.white),
              title: Text(
                "Switch to Manga",
                style: TextStyle(
                  color: Colors.white,
                  fontSize: MediaQuery.sizeOf(context).width / 28,
                ),
              ),
              onTap: () {},
            ),
            ListTile(
              leading: const Icon(Icons.calendar_today, color: Colors.white),
              title: const Text(
                "Seasonal",
                style: TextStyle(color: Colors.white),
              ),
              onTap: () {
                Navigator.pop(context);
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (ctx) => const SeasonalScreen()),
                );
              },
            ),
            ListTile(
              leading: const Icon(Icons.search, color: Colors.white),
              title: const Text(
                "Search",
                style: TextStyle(color: Colors.white),
              ),
              onTap: () {
                Navigator.pop(context);
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (ctx) => searchScreen()),
                );
              },
            ),
            ListTile(
              leading: const Icon(Icons.settings, color: Colors.white),
              title: const Text(
                "Settings",
                style: TextStyle(color: Colors.white),
              ),
              onTap: () async {
                Navigator.pop(context);
                await Navigator.push(
                  context,
                  MaterialPageRoute(builder: (ctx) => const SettingsScreen()),
                );
                await _loadDefaultSortPreference();
                if (mounted) {
                  setState(() {});
                }
              },
            ),
            ListTile(
              leading: const Icon(Icons.logout, color: Colors.white),
              title: const Text(
                "Log Out",
                style: TextStyle(color: Colors.white),
              ),
              onTap: () async {
                final confirmed = await showLogoutConfirmation(context);
                if (confirmed) {
                  final provider = Provider.of<Animelistprovider>(
                    context,
                    listen: false,
                  );
                  await provider.logout();
                  if (context.mounted) {
                    Navigator.pushNamedAndRemoveUntil(
                      context,
                      '/start',
                      (route) => false,
                    );
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Logged out successfully')),
                    );
                  }
                }
              },
            ),
          ],
        ),
      ),

      body: PageStorage(
        bucket: categoryPageBucket,
        child: Consumer<Animelistprovider>(
          builder: (context, provider, child) {
            final rawAnimeList = widget.animeListGetter(provider);
            final animeList = _getSortedAnimeList(rawAnimeList);

            // Show loading indicator only during initial load
            if (_isInitialLoading) {
              return const Center(child: CircularProgressIndicator());
            }

            // Wrap everything in RefreshIndicator to allow refresh even when empty
            return RefreshIndicator(
              onRefresh: () async {
                try {
                  SubDubService.clearCache();
                  print("🧹 Dub cache cleared on refresh");
                  await provider.getList(widget.loadStatus);
                  await _loadDefaultSortPreference();
                } catch (e) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text("Refresh failed: ${e.toString()}"),
                        backgroundColor: Colors.redAccent,
                      ),
                    );
                  }
                }
              },
              color: Colors.blueAccent,
              backgroundColor: const Color(0xFF161B22),
              child: animeList.isEmpty
                  ? ListView(
                      key: PageStorageKey<String>(
                        'category_content_${widget.currentRoute}',
                      ),
                      physics: const AlwaysScrollableScrollPhysics(),
                      children: const [
                        SizedBox(height: 200),
                        Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.movie_filter_outlined,
                                size: 80,
                                color: Colors.grey,
                              ),
                              SizedBox(height: 16),
                              Text(
                                "List is empty",
                                style: TextStyle(
                                  fontSize: 18,
                                  color: Colors.grey,
                                ),
                                textAlign: TextAlign.center,
                              ),
                            ],
                          ),
                        ),
                      ],
                    )
                  : ListView(
                      key: PageStorageKey<String>(
                        'category_content_${widget.currentRoute}',
                      ),
                      padding: const EdgeInsets.all(24),
                      physics: const AlwaysScrollableScrollPhysics(),
                      children: animeList.map((anime) {
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 20),
                          child: Dismissible(
                            key: ValueKey(anime.id),
                            direction: DismissDirection.endToStart,
                            onDismissed: (direction) async {
                              final provider = Provider.of<Animelistprovider>(
                                context,
                                listen: false,
                              );
                              await provider.removeAnime(
                                anime,
                                widget.loadStatus,
                              );
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      "${anime.title} removed from ${widget.currentLabel}",
                                    ),
                                    duration: const Duration(seconds: 3),
                                  ),
                                );
                              }
                            },
                            background: ClipRRect(
                              borderRadius: BorderRadius.circular(14),
                              child: Container(
                                color: Colors.redAccent,
                                alignment: Alignment.centerRight,
                                padding: const EdgeInsets.only(right: 24),
                                child: const Icon(
                                  Icons.delete,
                                  color: Colors.white,
                                  size: 32,
                                ),
                              ),
                            ),
                            confirmDismiss: (direction) async {
                              if (direction == DismissDirection.endToStart) {
                                final bool? confirmed = await showDialog<bool>(
                                  context: context,
                                  barrierDismissible: true,
                                  builder: (BuildContext dialogContext) {
                                    return AlertDialog(
                                      title: const Text("Remove Anime?"),
                                      content: Text(
                                        "Are you sure you want to remove\n${anime.title}\nfrom ${widget.currentLabel}?",
                                        textAlign: TextAlign.center,
                                      ),
                                      actionsAlignment:
                                          MainAxisAlignment.spaceEvenly,
                                      actions: [
                                        TextButton(
                                          onPressed: () => Navigator.of(
                                            dialogContext,
                                          ).pop(false),
                                          child: const Text(
                                            "Cancel",
                                            style: TextStyle(
                                              color: Colors.grey,
                                            ),
                                          ),
                                        ),
                                        TextButton(
                                          onPressed: () => Navigator.of(
                                            dialogContext,
                                          ).pop(true),
                                          child: const Text(
                                            "Remove",
                                            style: TextStyle(
                                              color: Colors.redAccent,
                                            ),
                                          ),
                                        ),
                                      ],
                                    );
                                  },
                                );
                                return confirmed == true;
                              }
                              return false;
                            },
                            child: AnimeGridItem(
                              anime: anime,
                              onTap: () async {
                                await navigateOnce(() async {
                                  // Show loading indicator
                                  if (!context.mounted) return;

                                  // Show a dialog or snackbar to indicate loading
                                  final scaffoldMessenger =
                                      ScaffoldMessenger.of(context);
                                  scaffoldMessenger.showSnackBar(
                                    const SnackBar(
                                      content: Text('Loading anime details...'),
                                      duration: Duration(seconds: 1),
                                    ),
                                  );

                                  // Fetch complete anime details with synopsis and episode length
                                  final completeAnime = await provider
                                      .fetchSingleAnimeDetails(anime.id);

                                  if (!context.mounted) return;

                                  if (completeAnime == null) {
                                    // Show error if fetch failed
                                    scaffoldMessenger.showSnackBar(
                                      const SnackBar(
                                        content: Text(
                                          'Failed to load anime details',
                                        ),
                                        backgroundColor: Colors.redAccent,
                                      ),
                                    );
                                    return;
                                  }

                                  // Fetch synopsis (still needed for the details screen)
                                  final synopsis = await provider.fetchSynopsis(
                                    anime.id,
                                  );

                                  // Fetch episode length
                                  final episodeLength = await provider
                                      .fetchEpisodeLengthJikan(anime.id);

                                  if (!context.mounted) return;

                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (context) => AnimeDetailsScreen(
                                        anime: completeAnime,
                                        synopsis:
                                            synopsis ??
                                            'No synopsis available.',
                                        episodeLength: episodeLength,
                                        animeCategory: widget.currentLabel,
                                      ),
                                    ),
                                  );
                                });
                              },
                            ),
                          ),
                        );
                      }).toList(),
                    ),
            );
          },
        ),
      ),
    );
  }
}
