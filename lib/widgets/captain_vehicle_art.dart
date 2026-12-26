import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import '../core/theme/app_theme.dart';

/// Shared website-matched yellow oval Captain badge.
class GoTurantCaptainOvalBadge extends StatelessWidget {
  final double fontSize;

  const GoTurantCaptainOvalBadge({super.key, this.fontSize = 16});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 5),
      decoration: BoxDecoration(
        color: AppTheme.primaryYellow,
        borderRadius: BorderRadius.circular(999),
        boxShadow: [
          BoxShadow(
            color: AppTheme.primaryYellow.withAlpha(80),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'GoTurant',
            style: TextStyle(
              color: const Color(0xFF111827),
              fontWeight: FontWeight.w900,
              fontSize: fontSize,
              letterSpacing: -0.5,
              height: 1.0,
            ),
          ),
          const Text(
            'Captain',
            style: TextStyle(
              color: Color(0xFF111827),
              fontWeight: FontWeight.w800,
              fontSize: 9,
              letterSpacing: 0.4,
              height: 1.05,
            ),
          ),
        ],
      ),
    );
  }
}

/// 3D-shaded vehicle vector matching GoTurant web Our Services visuals.
class CaptainVehicleArt3D extends StatelessWidget {
  final String category;
  final double width;
  final double height;
  final bool podium;

  const CaptainVehicleArt3D({
    super.key,
    required this.category,
    this.width = 58,
    this.height = 40,
    this.podium = false,
  });

  static String svgForCategory(String raw) {
    switch (raw) {
      case 'auto':
        return 'assets/images/service_auto.svg';
      case 'bike':
        return 'assets/images/service_bike.svg';
      case 'cab_non_ac':
        return 'assets/images/service_cab_non_ac.svg';
      case 'cab':
        return 'assets/images/service_cab.svg';
      case 'cab_suv':
        return 'assets/images/service_cab_suv.svg';
      case 'e_rickshaw':
      default:
        return 'assets/images/service_erickshaw.svg';
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final svg = SvgPicture.asset(
      svgForCategory(category),
      width: width,
      height: height,
      fit: BoxFit.contain,
    );
    if (!podium) return svg;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E1E24) : const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isDark ? Colors.white12 : const Color(0xFFE2E8F0),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(isDark ? 65 : 14),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: svg,
    );
  }
}
