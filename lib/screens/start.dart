import 'package:flutter/material.dart';

import 'package:mini_mal/screens/log_in_screen.dart';

class StartScreen extends StatefulWidget {
  const StartScreen({super.key});

  @override
  State<StartScreen> createState() => _StartScreenState();
}

class _StartScreenState extends State<StartScreen> {
  void logIn() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (ctx) => logInScreen(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text("Mini Mal"),
      ),
      body: Center(
        child: TextButton(
          onPressed: logIn,
          style: TextButton.styleFrom(
            textStyle: TextStyle(fontSize: 25),
          ),
          child: Text("Log In"),
        ),
      ),
    );
  }
}
