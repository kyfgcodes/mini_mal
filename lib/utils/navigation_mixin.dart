// lib/utils/navigation_mixin.dart
import 'package:flutter/material.dart';

mixin NavigationMixin<T extends StatefulWidget> on State<T> {
  bool _isNavigating = false;

  Future<void> navigateOnce(
    Future<void> Function() navigationAction,
  ) async {
    if (_isNavigating) return;

    _isNavigating = true;
    try {
      await navigationAction();
    } finally {
      _isNavigating = false;
    }
  }

  Future<T?> pushOnce<B>(BuildContext context, Widget page) async {
    if (_isNavigating) return null;

    _isNavigating = true;
    try {
      return await Navigator.push<T>(
        context,
        MaterialPageRoute(builder: (_) => page),
      );
    } finally {
      _isNavigating = false;
    }
  }
}
