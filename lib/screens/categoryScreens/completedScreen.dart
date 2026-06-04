// ignore_for_file: file_names

import 'package:flutter/material.dart';
import 'package:mini_mal/providers/animeListProvider.dart';
import 'package:mini_mal/screens/categoryScreens/category_page.dart';

class CompletedScreen extends StatelessWidget {
  const CompletedScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return CategoryPage(
      currentLabel: 'Completed',
      currentRoute: '/completed',
      animeListGetter: (p) => p.completed,
      loadStatus: AnimeListStatus.completed,
    );
  }
}
