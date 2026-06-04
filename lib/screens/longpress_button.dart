// ignore_for_file: library_private_types_in_public_api

import 'dart:async';

import 'package:flutter/material.dart';

class NewCode extends StatefulWidget {
  const NewCode({super.key});

  @override
  _NewCodeState createState() => _NewCodeState();
}

class _NewCodeState extends State<NewCode> {
  late Timer timer;
  var value = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: GestureDetector(
          child: Container(
            width: 200,
            height: 200,
            color: Colors.blue,
            child: Center(
              child: Text(
                'value $value',
                style: TextStyle(fontSize: 40),
              ),
            ),
          ),
          onTapDown: (TapDownDetails details) {
            timer = Timer.periodic(Duration(milliseconds: 250), (t) {
              setState(() {
                value++;
              });
            });
          },
          onTapUp: (TapUpDetails details) {
            timer.cancel();
          },
          onTapCancel: () {
            timer.cancel();
          },
        ),
      ),
    );
  }
}
