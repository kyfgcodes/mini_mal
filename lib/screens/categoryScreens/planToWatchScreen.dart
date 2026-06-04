// ignore_for_file: file_names

import 'package:flutter/material.dart';
import 'package:mini_mal/providers/animeListProvider.dart';
import 'package:mini_mal/screens/categoryScreens/category_page.dart';

class PlanToWatchScreen extends StatelessWidget {
  const PlanToWatchScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return CategoryPage(
      currentLabel: 'Plan to Watch',
      currentRoute: '/plantowatch',
      animeListGetter: (p) => p.planToWatch,
      loadStatus: AnimeListStatus.plan_to_watch,
    );
  }
}
