import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// The app's logo: [AppLogoMark] on a rounded purple tile.
class AppLogo extends StatelessWidget {
  const AppLogo({super.key, this.size = 88});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      image: true,
      label: 'My MoMo Wallet',
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: AppColors.fill,
          borderRadius: BorderRadius.circular(size * 0.28),
        ),
        child: AppLogoMark(size: size),
      ),
    );
  }
}

/// Two white bricks joined by the app's bridge, like a wallet with a clasp.
/// Drawn on a [size] square, inside the middle 60% so it also fits the safe
/// zone of an Android adaptive icon.
class AppLogoMark extends StatelessWidget {
  const AppLogoMark({super.key, required this.size});

  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: size,
      child: const CustomPaint(painter: _MarkPainter()),
    );
  }
}

class _MarkPainter extends CustomPainter {
  const _MarkPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final left = 0.22 * s;
    final right = 0.78 * s;
    final topBrick = Rect.fromLTRB(left, 0.24 * s, right, 0.42 * s);
    final bottomBrick = Rect.fromLTRB(left, 0.465 * s, right, 0.76 * s);
    final white = Paint()..color = AppColors.ink;
    canvas
      ..drawRRect(
        RRect.fromRectAndRadius(topBrick, Radius.circular(0.06 * s)),
        white,
      )
      ..drawRRect(
        RRect.fromRectAndRadius(bottomBrick, Radius.circular(0.07 * s)),
        white,
      );

    // The bridge across the gap, leaving a rounded slit at each side.
    final top = topBrick.bottom - 0.5;
    final bottom = bottomBrick.top + 0.5;
    final flare = (bottomBrick.top - topBrick.bottom) / 2;
    final start = left + 0.09 * s;
    final end = right - 0.09 * s;
    final middle = (top + bottom) / 2;
    final bridge = Path()
      ..moveTo(start - flare, top)
      ..quadraticBezierTo(start, top, start, middle)
      ..quadraticBezierTo(start, bottom, start - flare, bottom)
      ..lineTo(end + flare, bottom)
      ..quadraticBezierTo(end, bottom, end, middle)
      ..quadraticBezierTo(end, top, end + flare, top)
      ..close();
    canvas.drawPath(bridge, white);

    // The clasp: a purple dot on the wallet's front.
    canvas.drawCircle(
      Offset(right - 0.12 * s, bottomBrick.center.dy),
      0.045 * s,
      Paint()..color = AppColors.fill,
    );
  }

  @override
  bool shouldRepaint(_MarkPainter oldDelegate) => false;
}
