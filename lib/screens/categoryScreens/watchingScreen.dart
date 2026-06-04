// ignore_for_file: file_names

import 'package:flutter/material.dart';
import 'package:mini_mal/providers/animeListProvider.dart';
import 'package:mini_mal/screens/categoryScreens/category_page.dart';

class WatchingScreen extends StatelessWidget {
  const WatchingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return CategoryPage(
      currentLabel: 'Watching',
      currentRoute: '/watching',
      animeListGetter: (p) => p.watching,
      loadStatus: AnimeListStatus.watching,
    );
  }
}
