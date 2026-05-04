import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final storage = const FlutterSecureStorage();
  String _currentSortOption = 'Last Updated';
  final List<String> _sortOptions = [
    'Title',
    'Progress',
    'Score',
    'Last Updated',
    'Release Date',
  ];

  @override
  void initState() {
    super.initState();
    _loadSortPreference();
  }

  Future<void> _loadSortPreference() async {
    try {
      final savedSort = await storage.read(key: 'default_sort_option');
      debugPrint('📖 SettingsScreen: Loaded sort preference: $savedSort');
      if (savedSort != null && mounted) {
        setState(() {
          _currentSortOption = savedSort;
        });
      }
    } catch (e) {
      debugPrint('Error loading preference: $e');
    }
  }

  Future<void> _saveSortPreference(String option) async {
    debugPrint('💾 SettingsScreen: Saving sort preference: $option');

    try {
      await storage.write(key: 'default_sort_option', value: option);

      final verify = await storage.read(key: 'default_sort_option');
      debugPrint('💾 SettingsScreen: Verification - saved value: $verify');

      if (mounted) {
        setState(() {
          _currentSortOption = option;
        });

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Sort order changed to: $option'),
            duration: const Duration(seconds: 2),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      debugPrint('Error saving preference: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Failed to save preference'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  void _showSortOptionsDialog() {
    String tempOption = _currentSortOption;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text(
                'Sort Anime Lists By',
                style: TextStyle(color: Colors.white),
              ),
              content: SizedBox(
                width: double.maxFinite,
                child: RadioGroup<String>(
                  groupValue: tempOption,
                  onChanged: (String? value) {
                    if (value != null) {
                      debugPrint('🔄 Radio selected: $value');
                      setDialogState(() {
                        tempOption = value;
                      });
                    }
                  },
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (final option in _sortOptions)
                        RadioListTile<String>(
                          value: option,
                          title: Text(
                            option,
                            style: const TextStyle(color: Colors.white),
                          ),
                          activeColor: Colors.blueAccent,
                          dense: true,
                        ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () {
                    debugPrint('❌ Cancel clicked - discarding changes');
                    Navigator.pop(dialogContext);
                  },
                  child: const Text(
                    'Cancel',
                    style: TextStyle(color: Colors.white70),
                  ),
                ),
                ElevatedButton(
                  onPressed: () async {
                    debugPrint('✅ Save clicked - saving: $tempOption');
                    await _saveSortPreference(tempOption);
                    if (mounted) {
                      Navigator.pop(dialogContext);
                    }
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.blueAccent,
                    foregroundColor: Colors.white,
                  ),
                  child: const Text('Save'),
                ),
              ],
              backgroundColor: const Color(0xFF1E1E1E),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Settings"),
        backgroundColor: const Color(0xFF0D1117),
        foregroundColor: Colors.white,
      ),
      backgroundColor: const Color(0xFF0D1117),
      body: ListView(
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Text(
              'Display Preferences',
              style: TextStyle(
                color: Colors.white70,
                fontSize: 14,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          Card(
            margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            color: const Color(0xFF1E1E1E),
            child: ListTile(
              leading: const Icon(Icons.sort, color: Colors.blueAccent),
              title: const Text(
                'Default Sort Order',
                style: TextStyle(color: Colors.white),
              ),
              subtitle: Text(
                _currentSortOption,
                style: const TextStyle(color: Colors.white54),
              ),
              trailing: const Icon(Icons.chevron_right, color: Colors.white54),
              onTap: _showSortOptionsDialog,
            ),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 24, 16, 8),
            child: Text(
              'General',
              style: TextStyle(
                color: Colors.white70,
                fontSize: 14,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          Card(
            margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            color: const Color(0xFF1E1E1E),
            child: ListTile(
              leading: const Icon(Icons.info_outline, color: Colors.blueAccent),
              title: const Text(
                'Version',
                style: TextStyle(color: Colors.white),
              ),
              subtitle: const Text(
                '1.0.0',
                style: TextStyle(color: Colors.white54),
              ),
              onTap: () {},
            ),
          ),
        ],
      ),
    );
  }
}
