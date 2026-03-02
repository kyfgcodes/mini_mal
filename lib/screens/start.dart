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
  bool _isChecking = true; // show loading while we check token

  @override
  void initState() {
    super.initState();
    _checkLoginStatus();
  }

  Future<void> _checkLoginStatus() async {
    final provider = Provider.of<Animelistprovider>(context, listen: false);

    // Check if already logged in
    final loggedIn = await provider.isLoggedIn();

    if (loggedIn) {
      // Pre-load lists (only if empty to avoid unnecessary calls)
      await Future.wait([
        if (provider.watching.isEmpty)
          provider.getList(AnimeListStatus.watching),
        if (provider.planToWatch.isEmpty)
          provider.getList(AnimeListStatus.plan_to_watch),
        if (provider.completed.isEmpty)
          provider.getList(AnimeListStatus.completed),
        if (provider.onHold.isEmpty) provider.getList(AnimeListStatus.on_hold),
        if (provider.dropped.isEmpty) provider.getList(AnimeListStatus.dropped),
      ]);

      if (mounted) {
        // Redirect to watching screen (or change to your preferred starting route)
        Navigator.pushReplacementNamed(context, '/watching');
      }
    } else {
      // No token → show login button
      if (mounted) {
        setState(() {
          _isChecking = false;
        });
      }
    }
  }

  void logIn() async {
    await WebViewCookieManager().clearCookies();

    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (ctx) => const logInScreen(),
      ),
    );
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
