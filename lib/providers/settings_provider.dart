// lib/providers/settings_provider.dart

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class SettingsProvider extends ChangeNotifier {
  final FlutterSecureStorage _storage = const FlutterSecureStorage();

  bool _showNSFW = false;

  bool get showNSFW => _showNSFW;

  SettingsProvider() {
    _loadNSFWPreference();
  }

  Future<void> _loadNSFWPreference() async {
    try {
      final savedNSFW = await _storage.read(key: 'show_nsfw');
      _showNSFW = savedNSFW == 'true';
      notifyListeners();
    } catch (e) {
      debugPrint('Error loading NSFW preference: $e');
    }
  }

  Future<void> toggleNSFW(bool value) async {
    try {
      await _storage.write(key: 'show_nsfw', value: value.toString());
      _showNSFW = value;
      notifyListeners();
    } catch (e) {
      debugPrint('Error saving NSFW preference: $e');
    }
  }
}
