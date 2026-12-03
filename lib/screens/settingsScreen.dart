// ignore_for_file: use_build_context_synchronously, file_names

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:mini_mal/providers/animeListProvider.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final storage = const FlutterSecureStorage();
  String _currentSortOption = 'Last Updated';
  bool _showNSFW = false;

  bool _reverseSort = false;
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
    _loadNSFWPreference();
    _loadReverseSortPreference();
  }

  Future<void> _loadReverseSortPreference() async {
    try {
      final savedReverse = await storage.read(key: 'reverse_sort');
      debugPrint(
        '📖 SettingsScreen: Loaded reverse sort preference: $savedReverse',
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

  Future<void> _saveReverseSortPreference(bool value) async {
    debugPrint('💾 SettingsScreen: Saving reverse sort preference: $value');

    setState(() {
      _reverseSort = value;
    });

    try {
      await storage.write(key: 'reverse_sort', value: value.toString());

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(value ? 'Sort order reversed' : 'Sort order normal'),
            duration: const Duration(seconds: 1),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      debugPrint('Error saving reverse sort preference: $e');
      setState(() {
        _reverseSort = !value;
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Failed to save preference'),
            backgroundColor: Colors.red,
            duration: Duration(seconds: 1),
          ),
        );
      }
    }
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

  Future<void> _loadNSFWPreference() async {
    try {
      final savedNSFW = await storage.read(key: 'show_nsfw');
      debugPrint('📖 SettingsScreen: Loaded NSFW preference: $savedNSFW');
      if (mounted) {
        setState(() {
          _showNSFW = savedNSFW == 'true';
        });
      }
    } catch (e) {
      debugPrint('Error loading NSFW preference: $e');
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

        // ScaffoldMessenger.of(context).showSnackBar(
        //   SnackBar(
        //     content: Text('Sort order changed to: $option'),
        //     duration: const Duration(seconds: 1),
        //     backgroundColor: Colors.green,
        //   ),
        // );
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

  Future<void> _saveNSFWPreference(bool value) async {
    debugPrint('💾 SettingsScreen: Saving NSFW preference: $value');

    // Update UI immediately for smooth feedback
    setState(() {
      _showNSFW = value;
    });

    // Show immediate feedback
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          value ? 'NSFW content enabled' : 'NSFW content disabled',
        ),
        duration: const Duration(seconds: 1),
        backgroundColor: Colors.green,
      ),
    );

    // Save in background without blocking UI
    try {
      // Save to secure storage
      await storage.write(key: 'show_nsfw', value: value.toString());

      // Update the provider (this will refresh lists in background)
      final provider = Provider.of<Animelistprovider>(context, listen: false);
      await provider.updateNSFWPreference(value);
    } catch (e) {
      debugPrint('Error saving NSFW preference: $e');
      // Revert if save failed?
      setState(() {
        _showNSFW = !value;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Failed to save preference'),
          backgroundColor: Colors.red,
          duration: Duration(seconds: 2),
        ),
      );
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
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    RadioGroup<String>(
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
                              // Remove groupValue and onChanged from RadioListTile
                              // They are now handled by RadioGroup
                            ),
                        ],
                      ),
                    ),
                  ],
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

  Future<void> _openKoFiLink() async {
    // Your Ko-fi link
    final Uri url = Uri.parse('https://ko-fi.com/kycodes');

    debugPrint('🔗 Attempting to open URL: $url');
    debugPrint('🔗 canLaunchUrl result: ${await canLaunchUrl(url)}');

    try {
      if (await canLaunchUrl(url)) {
        debugPrint('✅ URL can be launched, attempting to open...');
        final result = await launchUrl(
          url,
          mode: LaunchMode.externalApplication,
        );
        debugPrint('✅ Launch result: $result');

        if (!result && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Could not open the link'),
              backgroundColor: Colors.red,
            ),
          );
        }
      } else {
        debugPrint('❌ Cannot launch URL');
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Cannot open links on this device'),
              backgroundColor: Colors.red,
            ),
          );
        }
      }
    } catch (e) {
      debugPrint('❌ Error launching URL: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('There was an error. Please try again later.'),
            backgroundColor: Colors.red,
            duration: const Duration(seconds: 3),
          ),
        );
      }
    }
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
          Card(
            margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            color: const Color(0xFF1E1E1E),
            child: SwitchListTile(
              secondary: const Icon(
                Icons.warning_amber_rounded,
                color: Colors.redAccent,
              ),
              title: const Text(
                'Show NSFW Content',
                style: TextStyle(color: Colors.white),
              ),
              subtitle: const Text(
                'Enable to see adult/restricted content',
                style: TextStyle(color: Colors.white54),
              ),
              value: _showNSFW,
              onChanged: (bool value) {
                _saveNSFWPreference(value);
              },
              activeThumbColor: Colors.redAccent,
            ),
          ),
          Card(
            margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            color: const Color(0xFF1E1E1E),
            child: SwitchListTile(
              secondary: const Icon(
                Icons.swap_vert,
                color: Colors.blueAccent,
              ),
              title: const Text(
                'Reverse Sort Order',
                style: TextStyle(color: Colors.white),
              ),
              subtitle: Text(
                _reverseSort ? 'Ascending' : 'Descending',
                style: const TextStyle(color: Colors.white54),
              ),
              value: _reverseSort,
              onChanged: (bool value) {
                _saveReverseSortPreference(value);
              },
              activeThumbColor: Colors.blueAccent,
            ),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 24, 16, 8),
            child: Text(
              'Support',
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
            child: InkWell(
              onTap: _openKoFiLink,
              borderRadius: BorderRadius.circular(12),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                child: Row(
                  children: [
                    // Official Ko-fi logo as an image
                    Image.asset(
                      'assets/images/kofi_symbol.png',
                      width: 32,
                      height: 32,
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Support Me',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 16,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Icon(
                      Icons.open_in_browser,
                      color: Colors.white54,
                      size: 20,
                    ),
                  ],
                ),
              ),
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
            child: const ListTile(
              leading: Icon(Icons.info_outline, color: Colors.blueAccent),
              title: Text(
                'Version',
                style: TextStyle(color: Colors.white),
              ),
              subtitle: Text(
                '1.3.2',
                style: TextStyle(color: Colors.white54),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
