import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:mini_mal/providers/animeListProvider.dart';
import 'package:mini_mal/screens/log_in_screen.dart';
import 'package:webview_flutter/webview_flutter.dart';

class StartScreen extends StatefulWidget {
  const StartScreen({super.key});

  @override
  State<StartScreen> createState() => _StartScreenState();
}

class _StartScreenState extends State<StartScreen> {
  bool _isChecking = true;
  bool _isRedirecting = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final provider = Provider.of<Animelistprovider>(context, listen: false);
      provider.resetTokenInvalidFlag();
    });
    _checkLoginStatus();
  }

  Future<void> _checkLoginStatus() async {
    if (_isRedirecting) return;

    final provider = Provider.of<Animelistprovider>(context, listen: false);

    // Check if already logged in
    final loggedIn = await provider.isLoggedIn();

    if (loggedIn) {
      // NEW: Proactively check if token needs refresh
      await provider.refreshAccessToken();
      final needsRefresh = await provider.isTokenAboutToExpire();

      if (needsRefresh) {
        debugPrint('🔄 Token needs proactive refresh on app start');
        await provider.refreshAccessToken();
      }

      // Load lists (same as before)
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
        // Error handling...
      }
    } else {
      setState(() => _isChecking = false);
    }
  }

  // void _showSessionExpiredDialog() {
  //   showDialog(
  //     context: context,
  //     barrierDismissible: false,
  //     builder: (dialogContext) => AlertDialog(
  //       title: const Text('Session Expired'),
  //       content: const Text(
  //         'Your login session has expired. Please log in again to continue using the app.',
  //       ),
  //       actions: [
  //         TextButton(
  //           onPressed: () {
  //             Navigator.pop(dialogContext);
  //             logIn();
  //           },
  //           child: const Text('Log In'),
  //         ),
  //       ],
  //     ),
  //   );
  // }

  void logIn() async {
    await WebViewCookieManager().clearCookies();

    // Clear any existing tokens before login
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
    return Scaffold(
      appBar: AppBar(
        title: const Text("Mini Mal"),
      ),
      body: _isChecking
          ? const Center(child: CircularProgressIndicator())
          : Center(
              child: TextButton(
                onPressed: logIn,
                style: TextButton.styleFrom(
                  textStyle: const TextStyle(fontSize: 25),
                ),
                child: const Text("Log In"),
              ),
            ),
    );
  }
}
