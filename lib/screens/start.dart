// ignore_for_file: use_build_context_synchronously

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

class _StartScreenState extends State<StartScreen> {
  bool _isChecking = true;
  bool _isRedirecting = false;

  static const Color darkBlue = Color(0xFF0469FC);
  static const Color lightBlue = Color(0xFF00D6FF);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final provider = Provider.of<Animelistprovider>(context, listen: false);
      provider.resetTokenInvalidFlag();
      if (mounted) setState(() {});
    });
    _checkLoginStatus();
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
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (ctx) => const logInScreen(),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          // Center content
          Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Spacer(),
                if (_isChecking)
                  const Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CircularProgressIndicator(color: Colors.white),
                      SizedBox(height: 16),
                      Text("Loading...", style: TextStyle(color: Colors.white)),
                    ],
                  )
                else
                  const SizedBox(),
              ],
            ),
          ),

          // Login Button
          Positioned(
            top: MediaQuery.of(context).size.height * 0.75,
            left: 0,
            right: 0,
            child: Center(
              child: _isChecking
                  ? const SizedBox()
                  : Material(
                      color: Colors.transparent,
                      child: InkWell(
                        onTap: logIn,
                        borderRadius: BorderRadius.circular(10),
                        splashColor: lightBlue.withValues(alpha: 0.6),
                        highlightColor: lightBlue.withValues(alpha: 0.4),
                        child: Ink(
                          decoration: BoxDecoration(
                            color: darkBlue,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 18,
                            vertical: 8,
                          ),
                          child: Text(
                            "Log In",
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: MediaQuery.sizeOf(context).width / 16,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ),
            ),
          ),

          // Logo - Moved slightly to the right
          Positioned(
            top: MediaQuery.of(context).size.height * 0.05,
            left: 35,
            right: 0,
            child: Center(
              child: Padding(
                padding: const EdgeInsets.only(
                  right: 20,
                ), // ← Adjust this value
                child: Image.asset(
                  'assets/images/MINIMAL.png',
                  width: 200,
                  height: 250,
                  errorBuilder: (context, error, stackTrace) {
                    return Container(
                      width: 150,
                      height: 150,
                      color: Colors.grey[800],
                      child: const Icon(
                        Icons.image_not_supported,
                        color: Colors.white54,
                        size: 50,
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
