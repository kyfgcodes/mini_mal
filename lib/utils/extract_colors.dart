import 'dart:ui' as ui;
import 'dart:ui';
import 'package:flutter/services.dart';

Future<void> extractColorsFromImage() async {
  // Load your image
  final ByteData data = await rootBundle.load('assets/images/MINIMAL.png');
  final ui.Codec codec = await ui.instantiateImageCodec(
    data.buffer.asUint8List(),
  );
  final ui.FrameInfo frame = await codec.getNextFrame();
  final ui.Image image = frame.image;

  // Create a PictureRecorder to draw the image
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.drawImage(image, Offset.zero, Paint());

  // Get the image bytes
  final imageBytes = await image.toByteData();

  // Sample pixels at various positions to find colors
  // You can sample at different coordinates to find specific colors
}
