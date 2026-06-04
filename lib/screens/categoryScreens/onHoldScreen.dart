// ignore_for_file: file_names

import 'package:flutter/material.dart';
import 'package:mini_mal/providers/animeListProvider.dart';
import 'package:mini_mal/screens/categoryScreens/category_page.dart';

class OnHoldScreen extends StatelessWidget {
  const OnHoldScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return CategoryPage(
      currentLabel: 'On Hold',
      currentRoute: '/onhold',
      animeListGetter: (p) => p.onHold,
      loadStatus: AnimeListStatus.on_hold,
    );
  }
}
