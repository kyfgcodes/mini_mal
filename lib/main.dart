import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mini_mal/providers/animeListProvider.dart';
import 'package:mini_mal/screens/categoryScreens/completedScreen.dart';
import 'package:mini_mal/screens/categoryScreens/droppedScreen.dart';
import 'package:mini_mal/screens/categoryScreens/onHoldScreen.dart';
import 'package:mini_mal/screens/categoryScreens/planToWatchScreen.dart';
import 'package:mini_mal/screens/categoryScreens/watchingScreen.dart';
import 'package:mini_mal/screens/start.dart';
import 'package:provider/provider.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]).then((_) {
    runApp(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => Animelistprovider()),
        ],
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          initialRoute: '/start',
          routes: {
            '/start': (context) => const StartScreen(),
            '/watching': (context) => const WatchingScreen(),
            '/plantowatch': (context) => const PlanToWatchScreen(),
            '/completed': (context) => const CompletedScreen(),
            '/onhold': (context) => const OnHoldScreen(),
            '/dropped': (context) => const DroppedScreen(),
          },
          theme: ThemeData(
            pageTransitionsTheme: const PageTransitionsTheme(
              builders: {
                TargetPlatform.android: FadeUpwardsPageTransitionsBuilder(),
              },
            ),
          ),
        ),
      ),
    );
  });
}
