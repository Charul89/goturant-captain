import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/theme/app_theme.dart';
import '../state/captain_controller.dart';
import '../widgets/captain_vehicle_art.dart';

/// Rapido/GoTurant Captain 3-slide welcome onboarding carousel (White Mode default).
class CaptainOnboardingScreen extends StatefulWidget {
  final VoidCallback onStartDriving;

  const CaptainOnboardingScreen({super.key, required this.onStartDriving});

  @override
  State<CaptainOnboardingScreen> createState() =>
      _CaptainOnboardingScreenState();
}

class _CaptainOnboardingScreenState extends State<CaptainOnboardingScreen> {
  final PageController _pageCtrl = PageController();
  int _page = 0;

  @override
  void dispose() {
    _pageCtrl.dispose();
    super.dispose();
  }

  Widget _buildSlideVisual(int index, bool isDark) {
    if (index == 0) {
      return Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withAlpha(isDark ? 90 : 22),
              blurRadius: 22,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: Image.asset(
            'assets/images/earn_captains.jpg',
            height: 210,
            width: double.infinity,
            fit: BoxFit.cover,
          ),
        ),
      );
    }
    if (index == 1) {
      const items = [
        ('bike', 'Bike-Taxi'),
        ('auto', 'Auto'),
        ('e_rickshaw', 'E-Rickshaw'),
        ('cab_non_ac', 'Cab Non-AC'),
        ('cab', 'Cab AC'),
        ('cab_suv', 'Cab SUV (6-7S)'),
      ];
      return GridView.count(
        crossAxisCount: 2,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        mainAxisSpacing: 12,
        crossAxisSpacing: 12,
        childAspectRatio: 1.55,
        children: [
          for (final item in items)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: isDark ? AppTheme.darkCard : const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: isDark
                      ? AppTheme.primaryYellow.withAlpha(80)
                      : const Color(0xFFE2E8F0),
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withAlpha(isDark ? 55 : 10),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  CaptainVehicleArt3D(
                    category: item.$1,
                    width: 66,
                    height: 44,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    item.$2,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
        ],
      );
    }
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: AppTheme.accentBlue,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: AppTheme.accentBlue.withAlpha(85),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
            decoration: BoxDecoration(
              color: const Color(0xFFDCFCE7),
              borderRadius: BorderRadius.circular(99),
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.circle, size: 10, color: AppTheme.ecoGreen),
                SizedBox(width: 6),
                Text(
                  'ON DUTY • FREE',
                  style: TextStyle(
                    color: AppTheme.ecoGreen,
                    fontWeight: FontWeight.w900,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          const Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              CaptainVehicleArt3D(category: 'auto', width: 88, height: 58),
              SizedBox(width: 12),
              CaptainVehicleArt3D(category: 'bike', width: 78, height: 54),
            ],
          ),
          const SizedBox(height: 12),
          const Text(
            'Go Online Anytime • Instant Payouts',
            style: TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w800,
              fontSize: 14,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = context.watch<CaptainController>();
    final isDark = ctrl.isDark;
    const slides = [
      (
        'Drive & Earn Daily',
        'Earn up to ₹30,000/month with E-Rickshaw, Auto, Bike & Cab',
      ),
      (
        'Every Vehicle Supported',
        'Quick online KYC approval & instant nearby ride alerts',
      ),
      (
        'Work on Your Schedule',
        'Switch ON DUTY / OFF DUTY anytime with low platform fee',
      ),
    ];

    return Scaffold(
      backgroundColor: isDark ? AppTheme.darkBg : Colors.white,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(18),
              child: Row(
                children: [
                  const GoTurantCaptainOvalBadge(fontSize: 17),
                  const Spacer(),
                  IconButton(
                    onPressed: ctrl.toggleTheme,
                    tooltip: isDark ? 'White Mode' : 'Dark Mode',
                    icon: Icon(
                      isDark ? Icons.wb_sunny_rounded : Icons.nightlight_round,
                      color: isDark ? AppTheme.primaryYellow : AppTheme.charcoal,
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: PageView.builder(
                controller: _pageCtrl,
                itemCount: slides.length,
                onPageChanged: (i) => setState(() => _page = i),
                itemBuilder: (_, idx) {
                  final s = slides[idx];
                  return Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        _buildSlideVisual(idx, isDark),
                        const SizedBox(height: 28),
                        Text(
                          s.$1,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: isDark ? Colors.white : AppTheme.charcoal,
                            fontSize: 27,
                            fontWeight: FontWeight.w900,
                            letterSpacing: -0.5,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          s.$2,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: isDark ? Colors.white70 : AppTheme.mutedText,
                            fontSize: 15,
                            height: 1.45,
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(
                slides.length,
                (i) => Container(
                  width: _page == i ? 24 : 8,
                  height: 8,
                  margin: const EdgeInsets.symmetric(horizontal: 4),
                  decoration: BoxDecoration(
                    color: _page == i
                        ? AppTheme.primaryYellow
                        : (isDark ? Colors.white24 : const Color(0xFFCBD5E1)),
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(20),
              child: SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: widget.onStartDriving,
                  child: const Text('Start Driving'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
