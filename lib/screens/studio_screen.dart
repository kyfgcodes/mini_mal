import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';

void main() {
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Jikan Studio Printer',
      theme: ThemeData.dark(),
      home: const StudioPrinterPage(),
      debugShowCheckedModeBanner: false,
    );
  }
}

class StudioPrinterPage extends StatefulWidget {
  const StudioPrinterPage({super.key});

  @override
  State<StudioPrinterPage> createState() => _StudioPrinterPageState();
}

class _StudioPrinterPageState extends State<StudioPrinterPage> {
  final TextEditingController _idController = TextEditingController(
    text: "314",
  ); // Default to White Fox
  bool _isLoading = false;

  Future<void> fetchStudioAnime() async {
    String idText = _idController.text.trim();

    if (idText.isEmpty) {
      print("❌ Please enter a Studio ID");
      return;
    }

    final int? producerId = int.tryParse(idText);
    if (producerId == null) {
      print("❌ Please enter a valid number only");
      return;
    }

    setState(() => _isLoading = true);

    final url = Uri.parse(
      'https://api.jikan.moe/v4/producers/$producerId/anime',
    );

    print('\n🔍 Fetching anime for Studio ID: $producerId');
    print('URL: $url\n');

    try {
      final response = await http.get(url);

      print('Status Code: ${response.statusCode}');

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        final List<dynamic> animeList = data['data'] ?? [];

        print("✅ Success! Found ${animeList.length} anime(s)\n");

        if (animeList.isEmpty) {
          print("This studio has no anime listed.");
        } else {
          for (var anime in animeList) {
            String title = anime['title'] ?? 'Unknown';
            int? year = anime['year'];
            int? episodes = anime['episodes'];
            String status = anime['status'] ?? 'Unknown';

            print(
              "• $title ${year != null ? '($year)' : ''} "
              "- ${episodes ?? '?'} episodes - $status",
            );
          }
        }
      } else if (response.statusCode == 404) {
        print("❌ 404 Not Found");
        print("This usually means:");
        print("   • The Studio ID does not exist on MyAnimeList");
        print("   • Or the studio has no anime entries");
        print("Try these working IDs:");
        print("   314  → White Fox");
        print("   1    → Studio Pierrot");
        print("   2    → Kyoto Animation");
        print("   7    → J.C.Staff");
      } else {
        print("❌ Error ${response.statusCode}");
        print(response.body);
      }
    } catch (e) {
      print("❌ Network / Connection Error: $e");
      print("Make sure you have internet and try again.");
    }

    setState(() => _isLoading = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Jikan Studio Anime Printer')),
      body: Padding(
        padding: const EdgeInsets.all(20.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _idController,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Studio ID',
                hintText: '314 for White Fox',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 20),
            ElevatedButton(
              onPressed: _isLoading ? null : fetchStudioAnime,
              child: _isLoading
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(
                        color: Colors.white,
                        strokeWidth: 3,
                      ),
                    )
                  : const Text('Fetch & Print to Terminal'),
            ),
            const SizedBox(height: 30),
            const Text(
              "Open your IDE terminal (VS Code / Android Studio)\n"
              "and look for the printed list of anime.",
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey, fontSize: 14),
            ),
          ],
        ),
      ),
    );
  }
}
