import 'package:compting/core/constants/app_colors.dart';
import 'package:flutter/material.dart';

/// Logo resmi CompTing tunggal yang dipakai seragam di App Icon,
/// Splash Screen, Halaman Login, dan AppBar seluruh role.
class CompTingLogo extends StatelessWidget {
  const CompTingLogo({
    super.key,
    this.size = 72,
    this.borderRadius,
  });

  final double size;
  final double? borderRadius;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _CompTingLogoPainter(
          radiusRatio: borderRadius != null ? borderRadius! / size : 0.22,
        ),
      ),
    );
  }
}

class _CompTingLogoPainter extends CustomPainter {
  const _CompTingLogoPainter({required this.radiusRatio});

  final double radiusRatio;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide;
    final bgRect = Rect.fromLTWH(0, 0, s, s);
    final bgRRect = RRect.fromRectAndRadius(
      bgRect,
      Radius.circular(s * radiusRatio),
    );

    final bgPaint = Paint()
      ..color = AppColors.heroDark
      ..style = PaintingStyle.fill;
    canvas.drawRRect(bgRRect, bgPaint);

    final whitePaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.fill;
    final accentPaint = Paint()
      ..color = AppColors.accent
      ..style = PaintingStyle.fill;

    // Proporsi 3 batang identik dengan ic_launcher & splash_logo.xml
    final iconArea = s * 0.68;
    final offset = (s - iconArea) / 2.0;
    final barW = iconArea * 0.25;
    final gap = iconArea * 0.125;
    final barR = Radius.circular(barW * 0.24);
    final bottomY = offset + iconArea * 0.88;

    // Bar 1 (Kiri — sedang, putih)
    final h1 = iconArea * 0.50;
    final x1 = offset;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(x1, bottomY - h1, barW, h1),
        barR,
      ),
      whitePaint,
    );

    // Bar 2 (Tengah — tinggi, putih)
    final h2 = iconArea * 0.78;
    final x2 = x1 + barW + gap;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(x2, bottomY - h2, barW, h2),
        barR,
      ),
      whitePaint,
    );

    // Bar 3 (Kanan — pendek, emerald accent #00A980)
    final h3 = iconArea * 0.40;
    final x3 = x2 + barW + gap;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(x3, bottomY - h3, barW, h3),
        barR,
      ),
      accentPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _CompTingLogoPainter oldDelegate) =>
      oldDelegate.radiusRatio != radiusRatio;
}
