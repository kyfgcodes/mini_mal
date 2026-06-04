// ignore_for_file: file_names

import 'package:flutter/material.dart';
import 'package:mini_mal/providers/animeListProvider.dart';
import 'package:mini_mal/screens/categoryScreens/category_page.dart';

class DroppedScreen extends StatelessWidget {
  const DroppedScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return CategoryPage(
      currentLabel: 'Dropped',
      currentRoute: '/dropped',
      animeListGetter: (p) => p.dropped,
      loadStatus: AnimeListStatus.dropped,
    );
  }
}
