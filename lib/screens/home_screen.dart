import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:mini_mal/models/anime.dart';
import 'package:mini_mal/providers/animeListProvider.dart';
import 'package:mini_mal/screens/categoryScreens/watchingScreen.dart';
import 'package:provider/provider.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<StatefulWidget> createState() {
    return _HomeScreenState();
  }
}

class _HomeScreenState extends State<HomeScreen> {
  final storage = FlutterSecureStorage();
  // @override
  // void initState() {
  //   super.initState();

  //   final watchingProvider = Provider.of<WatchingListProvider>(
  //     context,
  //     listen: false,
  //   );

  //   watchingProvider.getWatchingList();
  // }

  // Future<Map<String, dynamic>?> getUserProfile() async {
  //   // 1. Retrieve the saved access token
  //   final String? accessToken = await storage.read(key: 'access_token');

  //   if (accessToken == null) {
  //     print("No access token found. User might not be logged in.");
  //     return null;
  //   }

  //   const String url = "https://api.myanimelist.net/v2/users/@me";

  //   try {
  //     // 2. Make the GET request with the Authorization header
  //     final response = await http.get(
  //       Uri.parse(url),
  //       headers: {
  //         'Authorization': 'Bearer $accessToken',
  //       },
  //     );

  //     if (response.statusCode == 200) {
  //       // 3. Parse the JSON response
  //       final Map<String, dynamic> userData = json.decode(response.body);
  //       print("User ID: ${userData['id']}");
  //       print("User Name: ${userData['name']}");
  //       return userData;
  //     } else {
  //       print(
  //         "Error fetching profile: ${response.statusCode} - ${response.body}",
  //       );
  //       return null;
  //     }
  //   } catch (e) {
  //     print("Exception during profile fetch: $e");
  //     return null;
  //   }
  // }

  // Future<void> getWatchingList1() async {
  //   final List<Anime> finalAnimeList = [];
  //   // 1. Retrieve the saved access token
  //   final String? accessToken = await storage.read(key: 'access_token');

  //   if (accessToken == null) {
  //     return;
  //   }

  //   // 2. Build the URL with the 'watching' status filter
  //   final Uri
  //   url = Uri.parse("https://api.myanimelist.net/v2/users/@me/animelist").replace(
  //     queryParameters: {
  //       'status': 'watching', // Filters for "Currently Watching"
  //       'limit': '100', // Number of results per page (max 1000)
  //       'nsfw': 'true',
  //       'fields':
  //           'list_status', // Optional: adds info like your current episode progress
  //     },
  //   );

  //   try {
  //     final response = await http.get(
  //       url,
  //       headers: {
  //         'Authorization': 'Bearer $accessToken',
  //       },
  //     );

  //     if (response.statusCode == 200) {
  //       final Map<String, dynamic> data = json.decode(response.body);

  //       // 3. The list of shows is inside the 'data' array
  //       List animeList = data['data'];

  //       for (var item in animeList) {
  //         final node = item['node'];

  //         finalAnimeList.add(
  //           Anime(
  //             id: node["id"],
  //             title: node["title"],
  //             mainPicture: node["main_picture"],
  //           ),
  //         );
  //       }
  //     } else {
  //       print("Error: ${response.statusCode} - ${response.body}");
  //     }
  //   } catch (e) {
  //     print("Exception: $e");
  //   }
  // }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text("Mini Mal"),
      ),
    );
  }
}
