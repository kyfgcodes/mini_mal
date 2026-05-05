import 'dart:math';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:mini_mal/providers/animeListProvider.dart';
import 'package:mini_mal/screens/log_in_screen.dart';
import 'package:webview_flutter/webview_flutter.dart';

class StartScreen extends StatefulWidget {
  final dynamic screenWidth;

  const StartScreen({super.key, required this.screenWidth});

  @override
  State<StartScreen> createState() => _StartScreenState();
}

class _StartScreenState extends State<StartScreen>
    with SingleTickerProviderStateMixin {
  bool _isChecking = true;
  bool _isRedirecting = false;
  late ScrollController _scrollController;
  late AnimationController _animationController;
  late List<FloatingImage> _floatingImages;
  double _lastScrollOffset = 0;
  final Random _random = Random();

  // Master list of all available image URLs
  final List<String> _allImageUrls = [
    'https://myanimelist.net/images/anime/1011/120243l.jpg',
    'https://myanimelist.net/images/anime/1141/142503l.jpg',
    'https://myanimelist.net/images/anime/1277/142022l.jpg',
    'https://myanimelist.net/images/anime/1015/138006l.jpg',
    'https://myanimelist.net/images/anime/5/54235l.jpg',
    'https://myanimelist.net/images/anime/10/47347l.jpg',
    'https://myanimelist.net/images/anime/1448/118899l.jpg',
    'https://myanimelist.net/images/anime/7/72533l.jpg',
    'https://myanimelist.net/images/anime/11/75274l.jpg',
    'https://myanimelist.net/images/anime/5/69957l.jpg',
    'https://myanimelist.net/images/anime/9/77484l.jpg',
    'https://myanimelist.net/images/anime/9/77484l.jpg',
    'https://myanimelist.net/images/anime/3/14547l.jpg',
    'https://myanimelist.net/images/anime/4/19644l.jpg',
    'https://myanimelist.net/images/anime/1208/94745l.jpg',
    'https://myanimelist.net/images/anime/1612/93576l.jpg',
  ];

  @override
  void initState() {
    super.initState();
    _initializeFloatingImages();
    _setupScrollAnimation();
    _startAnimation();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      final provider = Provider.of<Animelistprovider>(context, listen: false);
      provider.resetTokenInvalidFlag();
      if (mounted) setState(() {});
    });
    _checkLoginStatus();
  }

  void _setupScrollAnimation() {
    _scrollController = ScrollController();
    _animationController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 500),
    );

    _animationController.addListener(() {
      if (_scrollController.hasClients &&
          !_scrollController.position.isScrollingNotifier.value) {
        final totalHeight = _floatingImages.length * 500.0;
        final maxScroll = totalHeight - MediaQuery.of(context).size.height;
        final targetScroll = _animationController.value * maxScroll;

        _scrollController.jumpTo(targetScroll);

        if (_animationController.value >= 0.99 &&
            _lastScrollOffset > targetScroll) {
          _scrollController.jumpTo(0);
          _animationController.value = 0;
        }
        _lastScrollOffset = targetScroll;
      }
    });
  }

  void _startAnimation() {
    _animationController.repeat();
  }

  void _initializeFloatingImages() {
    const double imageHeight = 500.0;
    _floatingImages = [];

    // Pick 8 random URLs from the master list
    List<String> selectedUrls = _getRandomUrls(5);

    // If we have less than 8 URLs, use what we have and repeat them
    if (selectedUrls.length < 5) {
      // Fill the rest by repeating existing URLs
      while (selectedUrls.length < 5) {
        selectedUrls.addAll(selectedUrls);
      }
      selectedUrls = selectedUrls.take(5).toList();
    }

    // Create 10 copies of the 8 images for smooth scrolling
    for (int copy = 0; copy < 10; copy++) {
      for (int i = 0; i < selectedUrls.length; i++) {
        _floatingImages.add(
          FloatingImage(
            id: i + (copy * 100),
            imageHeight: imageHeight,
            imageUrl: selectedUrls[i],
          ),
        );
      }
    }
  }

  List<String> _getRandomUrls(int count) {
    if (_allImageUrls.isEmpty) return [];
    if (_allImageUrls.length <= count) {
      // If we don't have enough URLs, return all and shuffle them
      final shuffled = List<String>.from(_allImageUrls);
      shuffled.shuffle(_random);
      return shuffled;
    }

    // Pick random unique URLs
    final shuffled = List<String>.from(_allImageUrls);
    shuffled.shuffle(_random);
    return shuffled.take(count).toList();
  }

  // Method to refresh images (call this if needed, e.g., on screen reappear)
  void refreshImages() {
    _initializeFloatingImages();
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _animationController.dispose();
    super.dispose();
  }

  Future<void> _checkLoginStatus() async {
    if (_isRedirecting) return;

    final provider = Provider.of<Animelistprovider>(context, listen: false);
    final loggedIn = await provider.isLoggedIn();

    if (loggedIn) {
      await provider.refreshAccessToken();
      final needsRefresh = await provider.isTokenAboutToExpire();

      if (needsRefresh) {
        debugPrint('🔄 Token needs proactive refresh on app start');
        await provider.refreshAccessToken();
      }

      try {
        await Future.wait([
          provider.getList(AnimeListStatus.watching),
          provider.getList(AnimeListStatus.plan_to_watch),
          provider.getList(AnimeListStatus.completed),
          provider.getList(AnimeListStatus.on_hold),
          provider.getList(AnimeListStatus.dropped),
        ]);

        if (mounted && !_isRedirecting) {
          _isRedirecting = true;
          Navigator.pushReplacementNamed(context, '/watching');
        }
      } catch (e) {
        debugPrint('Error: $e');
      }
    } else {
      if (mounted) setState(() => _isChecking = false);
    }
  }

  void logIn() async {
    await WebViewCookieManager().clearCookies();

    final provider = Provider.of<Animelistprovider>(context, listen: false);
    await provider.logout();

    if (mounted) {
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (ctx) => const logInScreen(),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;
    final screenHeight = MediaQuery.of(context).size.height;

    return Scaffold(
      appBar: AppBar(
        title: const Text("Mini Mal"),
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),
      extendBodyBehindAppBar: true,
      body: Stack(
        children: [
          // Dark background (fallback if images fail to load)
          Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color(0xFF0D1117),
                  Color(0xFF1a1a2e),
                  Color(0xFF16213e),
                ],
              ),
            ),
          ),

          // Scrolling images with error handling
          SizedBox(
            height: screenHeight,
            child: ListView.builder(
              controller: _scrollController,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: _floatingImages.length,
              cacheExtent: screenHeight * 2,
              addRepaintBoundaries: true,
              addAutomaticKeepAlives: true,
              itemBuilder: (context, index) {
                final image = _floatingImages[index];
                return Container(
                  width: screenWidth,
                  height: image.imageHeight,
                  color: Colors.grey[900],
                  child: Image.network(
                    image.imageUrl,
                    fit: BoxFit.cover,
                    errorBuilder: (context, error, stackTrace) {
                      return Container(
                        color: Colors.grey[850],
                        child: const Center(
                          child: Icon(
                            Icons.image_not_supported,
                            color: Colors.white54,
                            size: 40,
                          ),
                        ),
                      );
                    },
                    loadingBuilder: (context, child, loadingProgress) {
                      if (loadingProgress == null) return child;
                      return Container(
                        color: Colors.grey[900],
                        child: const Center(
                          child: SizedBox(
                            width: 30,
                            height: 30,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white54,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                );
              },
            ),
          ),

          // Overlay gradient for readability
          Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Colors.black.withAlpha(77),
                  Colors.transparent,
                  Colors.black.withAlpha(128),
                ],
              ),
            ),
          ),

          // Login button
          Positioned(
            left: 0,
            right: 0,
            bottom: screenHeight * 0.25,
            child: Center(
              child: _isChecking
                  ? const Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CircularProgressIndicator(
                          color: Colors.white,
                        ),
                        SizedBox(height: 16),
                        Text(
                          "Loading...",
                          style: TextStyle(color: Colors.white),
                        ),
                      ],
                    )
                  : ElevatedButton(
                      onPressed: logIn,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.black.withAlpha(190),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 48,
                          vertical: 24,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                        side: BorderSide(
                          color: Colors.blueAccent.withAlpha(128),
                          width: 1,
                        ),
                        textStyle: const TextStyle(fontSize: 25),
                        elevation: 0,
                      ),
                      child: const Text("Log In"),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

class FloatingImage {
  final int id;
  final double imageHeight;
  final String imageUrl;

  FloatingImage({
    required this.id,
    required this.imageHeight,
    required this.imageUrl,
  });
}
