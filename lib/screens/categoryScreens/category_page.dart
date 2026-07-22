// lib/screens/categoryScreens/category_page.dart
// ignore_for_file: use_build_context_synchronously

import 'dart:convert';
import 'dart:math';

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
// import 'package:mini_mal/services/sub_dub_service.dart';
import 'package:mini_mal/utils/navigation_mixin.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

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
  final Random _random = Random();

  Color darkBlue = Color(0xFF0469FC);
  Color lightBlue = Color(0xFF00D6FF);

  String? _username;
  bool _isLoadingUsername = false;
  String _defaultSortOption = 'Last Updated';
  bool _reverseSort = false;
  bool _isInitialLoading = true;
  bool _isRandomizing = false;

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

  Future<void> _loadReverseSortPreference() async {
    try {
      final savedReverse = await storage.read(key: 'reverse_sort');
      debugPrint(
        '📱 CategoryPage: Loading reverse sort preference: $savedReverse',
      );
      if (mounted) {
        setState(() {
          _reverseSort = savedReverse == 'true';
        });
      }
    } catch (e) {
      debugPrint('Error loading reverse sort preference: $e');
    }
  }

  void _shareProfile() async {
    if (_username == null || _username!.isEmpty) return;

    final profileUrl = 'https://myanimelist.net/animelist/$_username';
    final shareText = 'Check out my anime list on MyAnimeList: $profileUrl';

    try {
      await SharePlus.instance.share(
        ShareParams(
          text: shareText,
          subject: 'My Anime List Profile',
        ),
      );
    } catch (e) {
      debugPrint('Error sharing profile: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Failed to share profile'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _pickRandomAnime(Animelistprovider provider) async {
    // Build the pool based on rules
    final List<Anime> pool = [];

    // Always add Plan to Watch
    pool.addAll(provider.planToWatch);

    // Add Watching only if it has more than 10 items
    if (provider.watching.length > 10) {
      pool.addAll(provider.watching);
    }

    final totalCount = pool.length;

    // Check if we have any items at all
    if (totalCount == 0) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('No anime in Plan to Watch list. Add some first!'),
            backgroundColor: Colors.orange,
            duration: Duration(seconds: 2),
          ),
        );
      }
      return;
    }

    // Show loading indicator
    setState(() {
      _isRandomizing = true;
    });

    // Pick a random index
    final randomIndex = _random.nextInt(totalCount);
    final selectedAnime = pool[randomIndex];

    // Fetch full details for the selected anime
    final episodeLength = await provider.fetchEpisodeLengthJikan(
      selectedAnime.id,
    );
    final synopsis =
        await provider.fetchSynopsis(selectedAnime.id) ??
        'No synopsis available';

    // Close the drawer
    if (mounted) {
      Navigator.pop(context);
    }

    setState(() {
      _isRandomizing = false;
    });

    if (!mounted) return;

    // Navigate to anime details
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => AnimeDetailsScreen(
          anime: selectedAnime,
          synopsis: synopsis,
          episodeLength: episodeLength,
          animeCategory: selectedAnime.displayListName,
        ),
      ),
    );
  }

  List<Anime> _getSortedAnimeList(List<Anime> originalList) {
    final sortedList = List<Anime>.from(originalList);

    switch (_defaultSortOption) {
      case 'Title':
        sortedList.sort(
          (a, b) => a.englishTitle.toLowerCase().compareTo(
            b.englishTitle.toLowerCase(),
          ),
        );
        break;

      case 'Release Date':
        sortedList.sort((a, b) {
          final dateA = a.start_date != null ? _parseDate(a.start_date!) : null;
          final dateB = b.start_date != null ? _parseDate(b.start_date!) : null;

          if (dateA != null && dateB != null) {
            return dateB.compareTo(dateA);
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
        sortedList.sort((a, b) {
          final dateA = a.updatedAt;
          final dateB = b.updatedAt;

          if (dateA != null && dateB != null) {
            return dateB.compareTo(dateA);
          }
          if (dateA != null) return -1;
          if (dateB != null) return 1;
          return b.id.compareTo(a.id);
        });
        break;
    }

    // Apply reverse if needed
    if (_reverseSort) {
      return sortedList.reversed.toList();
    }
    return sortedList;
  }

  DateTime? _parseDate(String dateString) {
    try {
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
        return null;
      }

      final response = await http.get(
        Uri.parse('https://api.myanimelist.net/v2/users/@me'),
        headers: {'Authorization': 'Bearer $accessToken'},
      );

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        final username = data['name'] as String?;

        return username;
      } else {
        return null;
      }
    } catch (e) {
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
    _loadReverseSortPreference();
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
        backgroundColor: const Color.fromARGB(255, 0, 0, 0),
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
                        backgroundColor: isCurrent ? darkBlue : null,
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
      backgroundColor: const Color.fromARGB(255, 0, 0, 0),

      drawer: Drawer(
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
        width: MediaQuery.sizeOf(context).width / 1.8,
        backgroundColor: const Color.fromARGB(255, 0, 0, 0),
        child: Consumer<Animelistprovider>(
          builder: (context, provider, child) {
            final int totalCount =
                provider.planToWatch.length +
                (provider.watching.length > 10 ? provider.watching.length : 0);

            return ListView(
              children: [
                Container(
                  decoration: BoxDecoration(
                    color: darkBlue,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 40, 16, 20),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(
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
                                  style: TextStyle(
                                    fontSize:
                                        MediaQuery.sizeOf(context).width / 21,
                                    fontWeight: FontWeight.bold,
                                    fontStyle: FontStyle.italic,
                                    color: Colors.white,
                                  ),
                                ),
                        ),
                        IconButton(
                          icon: Icon(
                            Icons.share,
                            color: Colors.white,
                            size: MediaQuery.sizeOf(context).width / 16,
                          ),
                          onPressed:
                              (_username != null && _username!.isNotEmpty)
                              ? () => _shareProfile()
                              : null,
                          tooltip: 'Share profile',
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 10),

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
                  leading: const Icon(
                    Icons.calendar_today,
                    color: Colors.white,
                  ),
                  title: const Text(
                    "Seasonal",
                    style: TextStyle(color: Colors.white),
                  ),
                  onTap: () {
                    Navigator.pop(context);
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (ctx) => const SeasonalScreen(),
                      ),
                    );
                  },
                ),

                // Random Button
                ListTile(
                  leading: Icon(
                    Icons.shuffle,
                    color: totalCount > 0 ? Colors.blueAccent : Colors.grey,
                  ),
                  title: Text(
                    "Random",
                    style: TextStyle(
                      color: totalCount > 0 ? Colors.white : Colors.grey,
                    ),
                  ),

                  onTap: totalCount > 0 && !_isRandomizing
                      ? () => _pickRandomAnime(provider)
                      : null,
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
                      MaterialPageRoute(
                        builder: (ctx) => const SettingsScreen(),
                      ),
                    );
                    await _loadDefaultSortPreference();
                    await _loadReverseSortPreference();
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
                          const SnackBar(
                            content: Text('Logged out successfully'),
                            duration: Duration(seconds: 2),
                          ),
                        );
                      }
                    }
                  },
                ),
              ],
            );
          },
        ),
      ),

      body: PageStorage(
        bucket: categoryPageBucket,
        child: Consumer<Animelistprovider>(
          builder: (context, provider, child) {
            final rawAnimeList = widget.animeListGetter(provider);
            final animeList = _getSortedAnimeList(rawAnimeList);

            if (_isInitialLoading) {
              return const Center(child: CircularProgressIndicator());
            }

            return RefreshIndicator(
              onRefresh: () async {
                try {
                  // SubDubService.clearCache();

                  await provider.getList(widget.loadStatus);
                  await _loadDefaultSortPreference();
                  await _loadReverseSortPreference();
                } catch (e) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text("Refresh failed. Try again later"),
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
                              // if (context.mounted) {
                              //   ScaffoldMessenger.of(context).showSnackBar(
                              //     SnackBar(
                              //       content: Text(
                              //         "${anime.englishTitle} removed from ${widget.currentLabel}",
                              //       ),
                              //       duration: const Duration(seconds: 3),
                              //     ),
                              //   );
                              // }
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
                                        "Are you sure you want to remove\n${anime.englishTitle}\nfrom ${widget.currentLabel}?",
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
                                  if (!context.mounted) return;
                                  final episodeLength = await provider
                                      .fetchEpisodeLengthJikan(anime.id);
                                  final synopsis = await provider.fetchSynopsis(
                                    anime.id,
                                  );
                                  if (!context.mounted) return;

                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (context) => AnimeDetailsScreen(
                                        anime: anime,
                                        synopsis: synopsis!,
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
