// lib/screens/webview_screen.dart
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

class WebViewScreen extends StatefulWidget {
  final String url;
  final String title;

  const WebViewScreen({
    super.key,
    required this.url,
    required this.title,
  });

  @override
  State<WebViewScreen> createState() => _WebViewScreenState();
}

class _WebViewScreenState extends State<WebViewScreen> {
  late final WebViewController _controller;
  bool _isLoading = true;
  bool _hasError = false;
  bool _isFirstLoad = true;
  Timer? _loadingTimer;

  @override
  void initState() {
    super.initState();

    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(const Color(0x00000000))
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageStarted: (String url) {
            if (_isFirstLoad || !url.contains('myanimelist.net')) {
              setState(() {
                _isLoading = true;
                _hasError = false;
              });
            }
            _loadingTimer?.cancel();
            _loadingTimer = Timer(const Duration(seconds: 2), () {
              if (mounted && _isLoading) {
                debugPrint(
                  '⏰ Loading timeout - forcing loading indicator to hide',
                );
                setState(() {
                  _isLoading = false;
                });
              }
            });
          },
          onPageFinished: (String url) {
            _isFirstLoad = false;
            setState(() {
              _isLoading = false;
            });
            _loadingTimer?.cancel();
          },
          onWebResourceError: (WebResourceError error) {
            debugPrint(
              'WebView error: ${error.description} (code=${error.errorCode})',
            );

            final isMainFrame = error.isForMainFrame ?? false;
            if (!isMainFrame) {
              return;
            }

            setState(() {
              _isLoading = false;
              _hasError = true;
            });
            _loadingTimer?.cancel();
          },
          onNavigationRequest: (NavigationRequest request) {
            return NavigationDecision.navigate;
          },
        ),
      )
      ..loadRequest(Uri.parse(widget.url));

    _loadingTimer = Timer(const Duration(seconds: 2), () {
      if (mounted && _isLoading) {
        debugPrint('⏰ Loading timeout - forcing loading indicator to hide');
        setState(() {
          _isLoading = false;
        });
      }
    });
  }

  @override
  void dispose() {
    _loadingTimer?.cancel();
    super.dispose();
  }

  /// Handle the system back gesture/button:
  /// - If the WebView can go back in its history, do that.
  /// - Otherwise, let the route pop (return to the details screen).
  Future<void> _handleBack() async {
    if (await _controller.canGoBack()) {
      await _controller.goBack();
    } else if (mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      // We must intercept the back gesture so we can check the WebView history.
      canPop: false,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;
        await _handleBack();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            widget.title,
            style: const TextStyle(color: Colors.white),
          ),
          backgroundColor: const Color(0xFF0D1117),
          foregroundColor: Colors.white,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            // Make the AppBar back button also respect WebView history.
            onPressed: _handleBack,
          ),
          actions: [
            IconButton(
              icon: const Icon(Icons.refresh),
              onPressed: () {
                setState(() {
                  _isLoading = true;
                  _hasError = false;
                });
                _controller.reload();
                _loadingTimer?.cancel();
                _loadingTimer = Timer(const Duration(seconds: 5), () {
                  if (mounted && _isLoading) {
                    setState(() {
                      _isLoading = false;
                    });
                  }
                });
              },
            ),
            IconButton(
              icon: const Icon(Icons.open_in_browser),
              onPressed: () async {
                try {
                  await launchUrl(Uri.parse(widget.url));
                } catch (e) {
                  debugPrint('Failed to open in browser: $e');
                }
              },
            ),
          ],
        ),
        body: Stack(
          children: [
            WebViewWidget(controller: _controller),
            if (_isLoading) const Center(child: CircularProgressIndicator()),
            if (_hasError)
              Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.error_outline,
                      size: 64,
                      color: Colors.red,
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'Failed to load page',
                      style: TextStyle(color: Colors.white),
                    ),
                    const SizedBox(height: 16),
                    ElevatedButton(
                      onPressed: () {
                        setState(() {
                          _isLoading = true;
                          _hasError = false;
                        });
                        _controller.reload();
                      },
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
