import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mini_mal/providers/animeListProvider.dart';
import 'package:mini_mal/providers/settings_provider.dart';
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
          ChangeNotifierProvider(create: (_) => SettingsProvider()),
        ],
        child: const MyApp(),
      ),
    );
  });
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    // Now you can get screen size here if needed
    final screenWidth = MediaQuery.of(context).size.width;
    final screenHeight = MediaQuery.of(context).size.height;

    // debugPrint('Screen Width: $screenWidth, Screen Height: $screenHeight');

    return SafeArea(
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        initialRoute: '/start',
        routes: {
          '/start': (context) => StartScreen(
            screenWidth: screenWidth,
          ),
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
    );
  }
}
