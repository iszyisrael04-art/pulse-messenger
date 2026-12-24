import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// Builds a transparent Pulse creator watermark for exported videos.
/// Only the mark and text are drawn; the video remains visible underneath.
Future<void> buildPulseDownloadBadge(File output, String? username) async {
  const width = 280.0;
  const height = 76.0;
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);

  // Draw the Pulse mark directly so no square app-icon background is baked in.
  canvas.save();
  canvas.translate(4, 8);
  canvas.scale(.64);
  final markPaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 8
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..shader = const LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [Color(0xff23e5ba), Color(0xffae94ff)],
    ).createShader(const Rect.fromLTWH(20, 20, 65, 65));
  final mark = Path()
    ..moveTo(30, 79)
    ..lineTo(30, 24)
    ..lineTo(53, 24)
    ..cubicTo(70, 24, 79, 32, 79, 45)
    ..cubicTo(79, 58, 69, 64, 53, 64)
    ..lineTo(30, 64);
  canvas.drawPath(mark, markPaint);
  canvas.drawCircle(
    const Offset(77, 80),
    5,
    Paint()..color = const Color(0xffae94ff),
  );
  canvas.restore();

  void drawText(String value, double size, double top, FontWeight weight,
      {double maxWidth = 190}) {
    final painter = TextPainter(
      text: TextSpan(
        text: value,
        style: TextStyle(
          color: Colors.white,
          fontSize: size,
          fontWeight: weight,
          shadows: const [
            Shadow(color: Color(0x99000000), blurRadius: 3, offset: Offset(0, 1)),
          ],
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: maxWidth);
    painter.paint(canvas, Offset(66, top));
  }

  drawText('pulse', 28, 8, FontWeight.w800);
  drawText(
    username == null || username.isEmpty ? 'Made on Pulse' : '@$username',
    16,
    43,
    FontWeight.w600,
  );

  final picture = recorder.endRecording();
  final image = await picture.toImage(width.toInt(), height.toInt());
  try {
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    if (png == null) throw StateError('Could not prepare download watermark');
    await output.writeAsBytes(
      png.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes),
    );
  } finally {
    image.dispose();
    picture.dispose();
  }
}
