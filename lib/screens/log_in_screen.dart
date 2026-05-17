import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:mini_mal/Widgets/code_challenge.dart';
import 'package:mini_mal/providers/animeListProvider.dart';
import 'package:mini_mal/screens/categoryScreens/category_page.dart';
import 'package:mini_mal/screens/categoryScreens/planToWatchScreen.dart';

import 'package:mini_mal/screens/home_screen.dart';
import 'package:mini_mal/screens/categoryScreens/watchingScreen.dart';
import 'package:provider/provider.dart';
import 'package:webview_flutter/webview_flutter.dart';

class logInScreen extends StatefulWidget {
  const logInScreen({super.key});

  @override
  State<logInScreen> createState() => _logInScreenState();
}

class _logInScreenState extends State<logInScreen> {
  late final WebViewController _controller;
  bool _isLoading = false; // Add loading state
  String _loadingMessage = "Logging in..."; // Optional: customizable message

  // IMPORTANT: For 'plain' method, challenge MUST equal verifier
  final String _verifier = generatePkcePair()["code_verifier"]!;

  Future<void> _fetchAndSetUsername(
    String accessToken,
    Animelistprovider provider,
  ) async {
    try {
      final response = await http.get(
        Uri.parse('https://api.myanimelist.net/v2/users/@me'),
        headers: {'Authorization': 'Bearer $accessToken'},
      );

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        final username = data['name'] as String?;

        if (username != null) {
          provider.setUsername(username);
          print("✅ Username fetched: $username");
        }
      } else {
        print("Failed to fetch username: ${response.statusCode}");
      }
    } catch (e) {
      print("Error fetching username: $e");
    }
  }

  // Constants - Double check these in your MAL Dashboard
  final String _clientId = "d0bc225b046cdf15a2fb29f7d36c513c";
  final String _redirectUri =
      'http://localhost/oauth'; // MUST match MAL dashboard exactly
  final String _state = "45";

  @override
  void initState() {
    super.initState();

    // Build URI using Uri object to handle encoding automatically
    final Uri authUri = Uri.parse("https://myanimelist.net/v1/oauth2/authorize")
        .replace(
          queryParameters: {
            'response_type': 'code',
            'client_id': _clientId,
            'state': _state,
            'code_challenge': _verifier, // Using plain: challenge = verifier
            'code_challenge_method': 'plain',
            'redirect_uri': _redirectUri,
          },
        );

    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: (NavigationRequest request) {
            // Intercept the final redirect
            if (request.url.startsWith(_redirectUri)) {
              final uri = Uri.parse(request.url);
              final code = uri.queryParameters["code"];

              if (code != null) {
                // Show loading indicator when token exchange starts
                setState(() {
                  _isLoading = true;
                  _loadingMessage = "Authenticating...";
                });

                const storage = FlutterSecureStorage();

                Future<void> exchangeCodeForToken(String authCode) async {
                  const String url = "https://myanimelist.net/v1/oauth2/token";

                  try {
                    final response = await http.post(
                      Uri.parse(url),
                      headers: {
                        "ContentType": "application/x-www-form-urlencoded",
                      },
                      body: {
                        "client_id": "d0bc225b046cdf15a2fb29f7d36c513c",
                        "code": code,
                        "code_verifier": _verifier,
                        "grant_type": "authorization_code",
                        "redirect_uri": "http://localhost/oauth",
                      },
                    );

                    if (response.statusCode == 200) {
                      final Map<String, dynamic> data = json.decode(
                        response.body,
                      );

                      final accessToken = data['access_token'];
                      final refreshToken = data['refresh_token'];
                      final expiresIn = data['expires_in'];

                      const storage = FlutterSecureStorage();
                      final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;

                      await storage.write(
                        key: 'access_token',
                        value: accessToken,
                      );
                      await storage.write(
                        key: 'refresh_token',
                        value: refreshToken,
                      );
                      await storage.write(
                        key: 'expires_in',
                        value: expiresIn.toString(),
                      );
                      await storage.write(
                        key: 'token_timestamp',
                        value: now.toString(),
                      );

                      print("Token exchange successful!");

                      // Fetch username here

                      final provider = context.read<Animelistprovider>();
                      await _fetchAndSetUsername(accessToken, provider);

                      // Load anime lists
                      setState(() {
                        _loadingMessage = "Loading your anime lists...";
                      });

                      await Future.wait([
                        if (provider.watching.isEmpty)
                          provider.getList(AnimeListStatus.watching),
                        if (provider.planToWatch.isEmpty)
                          provider.getList(AnimeListStatus.plan_to_watch),
                        if (provider.completed.isEmpty)
                          provider.getList(AnimeListStatus.completed),
                        if (provider.onHold.isEmpty)
                          provider.getList(AnimeListStatus.on_hold),
                        if (provider.dropped.isEmpty)
                          provider.getList(AnimeListStatus.dropped),
                      ]);

                      if (!context.mounted) return;

                      // Navigate away (loading will be hidden as widget unmounts)
                      Navigator.of(context).pushReplacement(
                        MaterialPageRoute(
                          builder: (ctx) => CategoryPage(
                            currentLabel: 'Watching',
                            currentRoute: '/watching',
                            animeListGetter: (p) => p.watching,
                            loadStatus: AnimeListStatus.watching,
                          ),
                        ),
                      );
                    } else {
                      // Hide loading on error
                      if (mounted) {
                        setState(() {
                          _isLoading = false;
                        });
                      }
                      print("Error: ${response.statusCode} - ${response.body}");
                      print(response.body);

                      // Show error dialog
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text("Login failed. Please try again."),
                            backgroundColor: Colors.red,
                          ),
                        );
                      }
                    }
                  } catch (e) {
                    // Hide loading on exception
                    if (mounted) {
                      setState(() {
                        _isLoading = false;
                      });
                    }
                    print("Exception during token exchange: ${e}");

                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text("Error: ${e.toString()}"),
                          backgroundColor: Colors.red,
                        ),
                      );
                    }
                  }
                }

                exchangeCodeForToken(code);
              }
              return NavigationDecision.prevent;
            }
            return NavigationDecision.navigate;
          },
          onWebResourceError: (error) {
            debugPrint("WebView Error: ${error.description}");
          },
        ),
      )
      ..loadRequest(authUri);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          // WebView - visible when not loading
          if (!_isLoading) WebViewWidget(controller: _controller),

          // Loading overlay - shown during token exchange
          if (_isLoading)
            Container(
              color: Colors.black,
              child: Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    // Loading spinner
                    const CircularProgressIndicator(
                      valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                      strokeWidth: 4,
                    ),
                    const SizedBox(height: 24),

                    // Loading message
                    Text(
                      _loadingMessage,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Optional: Add a cancel button
                    TextButton(
                      onPressed: () {
                        setState(() {
                          _isLoading = false;
                        });
                        // Optionally reload WebView or show error
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text("Login cancelled"),
                            duration: Duration(seconds: 2),
                          ),
                        );
                      },
                      child: const Text(
                        "Cancel",
                        style: TextStyle(color: Colors.white70),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
