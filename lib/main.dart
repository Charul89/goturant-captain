import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'core/theme/app_theme.dart';
import 'core/utils/logout_confirm.dart';
import 'screens/captain_earnings_screen.dart';
import 'screens/captain_history_screen.dart';
import 'screens/captain_home_screen.dart';
import 'screens/captain_kyc_screen.dart';
import 'screens/captain_login_screen.dart';
import 'screens/captain_onboarding_screen.dart';
import 'services/native_bridge_service.dart';
import 'state/captain_controller.dart';
import 'widgets/ai_assistant_sheet.dart';
import 'widgets/captain_vehicle_art.dart';
import 'widgets/ota_update_dialog.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const GoTurantCaptainApp());
}

class GoTurantCaptainApp extends StatelessWidget {
  const GoTurantCaptainApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) => CaptainController(),
      child: Consumer<CaptainController>(
        builder: (_, ctrl, __) => MaterialApp(
          title: 'GoTurant Captain',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.lightTheme,
          darkTheme: AppTheme.darkTheme,
          themeMode: ctrl.isDark ? ThemeMode.dark : ThemeMode.light,
          home: const _CaptainGate(),
        ),
      ),
    );
  }
}

class _CaptainGate extends StatefulWidget {
  const _CaptainGate();

  @override
  State<_CaptainGate> createState() => _CaptainGateState();
}

class _CaptainGateState extends State<_CaptainGate> with WidgetsBindingObserver {
  int _tab = 0;
  bool _reuploadKyc = false;
  bool _splashDone = false;
  bool _otaDialogShown = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    NativeBridgeService.setAppInForeground(true);
    Timer(const Duration(milliseconds: 850), () {
      if (mounted) setState(() => _splashDone = true);
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      try {
        context.read<CaptainController>().onAppResumed();
      } catch (_) {
        NativeBridgeService.setAppInForeground(true);
      }
    } else {
      NativeBridgeService.setAppInForeground(false);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _maybeShowOtaDialog(BuildContext context, CaptainController ctrl) {
    if (_otaDialogShown || !ctrl.hasUpdateAvailable) return;
    _otaDialogShown = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => OtaUpdateDialog(
          appTitle: 'GoTurant Captain',
          versionName: ctrl.latestVersion,
          releaseNotes: ctrl.releaseNotes,
          downloadUrl: ctrl.updateDownloadUrl,
          onLater: () {
            Navigator.pop(ctx);
            ctrl.dismissOtaForSession();
          },
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = context.watch<CaptainController>();

    if (!_splashDone || ctrl.initializing) {
      return const _CaptainSplashScreen();
    }
    if (!ctrl.isLoggedIn) {
      if (!ctrl.seenOnboarding) {
        return CaptainOnboardingScreen(onStartDriving: ctrl.completeOnboarding);
      }
      return const CaptainLoginScreen();
    }
    if (ctrl.needsKyc || _reuploadKyc) {
      return const CaptainKycScreen();
    }

    if (!ctrl.isApproved) {
      final rejected = ctrl.kycStatus == 'rejected';
      return Scaffold(
        appBar: AppBar(
          title: Text('KYC Review (${ctrl.captainCode})'),
          actions: [
            IconButton(
              onPressed: () => confirmCaptainLogout(context, ctrl.logout),
              icon: const Icon(Icons.logout),
            ),
          ],
        ),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  rejected ? Icons.cancel : Icons.verified_user_outlined,
                  size: 64,
                  color:
                      rejected ? AppTheme.dangerRed : AppTheme.primaryYellowDark,
                ),
                const SizedBox(height: 14),
                Text(
                  rejected
                      ? 'KYC Rejected by Office Admin'
                      : 'KYC Under Office Review',
                  style: const TextStyle(
                      fontSize: 20, fontWeight: FontWeight.w900),
                ),
                const SizedBox(height: 8),
                Text(
                  rejected
                      ? (ctrl.captain?['rejection_reason'] ??
                              'Please re-upload clear photos.')
                          .toString()
                      : 'Your Aadhaar, Driving License/EV details & Vehicle photos are submitted under ID ${ctrl.captainCode}. Once Office Admin approves, you can go ON DUTY.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: AppTheme.mutedText),
                ),
                const SizedBox(height: 18),
                ElevatedButton.icon(
                  onPressed: ctrl.refreshCaptainState,
                  icon: const Icon(Icons.refresh),
                  label: const Text('Check Approval Status'),
                ),
                if (rejected) ...[
                  const SizedBox(height: 10),
                  OutlinedButton(
                    onPressed: () => setState(() => _reuploadKyc = true),
                    child: const Text('Re-upload KYC Documents'),
                  ),
                ],
              ],
            ),
          ),
        ),
      );
    }

    const pages = [
      CaptainHomeScreen(),
      CaptainHistoryScreen(),
      CaptainEarningsScreen(),
    ];

    _maybeShowOtaDialog(context, ctrl);

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            const GoTurantCaptainOvalBadge(fontSize: 14),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                ctrl.captainCode,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 14),
              ),
            ),
          ],
        ),
        actions: [
          if (ctrl.aiAssistantEnabled)
            Padding(
              padding: const EdgeInsets.only(right: 4),
              child: InkWell(
                borderRadius: BorderRadius.circular(99),
                onTap: () => CaptainAiAssistantSheet.open(context),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: ctrl.isDark
                        ? AppTheme.primaryYellow.withAlpha(32)
                        : AppTheme.charcoal,
                    borderRadius: BorderRadius.circular(99),
                    border: Border.all(
                      color: AppTheme.primaryYellow,
                      width: 1.2,
                    ),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.auto_awesome, size: 15, color: AppTheme.primaryYellow),
                      SizedBox(width: 4),
                      Text(
                        'Ask',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w900,
                          color: AppTheme.primaryYellow,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          IconButton(
            onPressed: ctrl.toggleTheme,
            tooltip: ctrl.isDark ? 'White Mode' : 'Dark Mode',
            icon: Icon(
              ctrl.isDark ? Icons.wb_sunny_rounded : Icons.nightlight_round,
              color: ctrl.isDark ? AppTheme.primaryYellow : AppTheme.charcoal,
            ),
          ),
          TextButton(
            onPressed: ctrl.toggleLanguage,
            child: Text(
              ctrl.isHindi ? 'हिं | EN' : 'EN | हिं',
              style: TextStyle(
                color: ctrl.isDark ? AppTheme.primaryYellow : AppTheme.accentBlue,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          if (ctrl.hasUpdateAvailable)
            MaterialBanner(
              backgroundColor: AppTheme.primaryYellow.withAlpha(45),
              leading:
                  const Icon(Icons.system_update, color: AppTheme.primaryYellowDark),
              content: Text(
                'GoTurant Captain v${ctrl.latestVersion} available! Update cleanly in-app (1–100%).',
                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
              ),
              actions: [
                TextButton(
                  onPressed: ctrl.dismissOtaForSession,
                  child: const Text('Later'),
                ),
                ElevatedButton(
                  onPressed: () {
                    showDialog(
                      context: context,
                      barrierDismissible: false,
                      builder: (ctx) => OtaUpdateDialog(
                        appTitle: 'GoTurant Captain',
                        versionName: ctrl.latestVersion,
                        releaseNotes: ctrl.releaseNotes,
                        downloadUrl: ctrl.updateDownloadUrl,
                        onLater: () {
                          Navigator.pop(ctx);
                          ctrl.dismissOtaForSession();
                        },
                      ),
                    );
                  },
                  child: const Text('Update'),
                ),
              ],
            ),
          Expanded(
            child: IndexedStack(index: _tab, children: pages),
          ),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        indicatorColor: AppTheme.primaryYellow.withAlpha(90),
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: const [
          NavigationDestination(
              icon: Icon(Icons.directions), label: 'Duty & Rides'),
          NavigationDestination(
              icon: Icon(Icons.history), label: 'History'),
          NavigationDestination(
              icon: Icon(Icons.account_balance_wallet), label: 'Earnings'),
        ],
      ),
    );
  }
}

class _CaptainSplashScreen extends StatelessWidget {
  const _CaptainSplashScreen();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 32),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0.86, end: 1.0),
                  duration: const Duration(milliseconds: 550),
                  curve: Curves.easeOutBack,
                  builder: (_, scale, child) =>
                      Transform.scale(scale: scale, child: child),
                  child: Column(
                    children: [
                      Container(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(30),
                          boxShadow: [
                            BoxShadow(
                              color: AppTheme.accentBlue.withAlpha(65),
                              blurRadius: 24,
                              offset: const Offset(0, 10),
                            ),
                          ],
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(30),
                          child: Image.asset(
                            'assets/images/captain_brand.jpg',
                            width: 118,
                            height: 118,
                            fit: BoxFit.cover,
                          ),
                        ),
                      ),
                      const SizedBox(height: 18),
                      const GoTurantCaptainOvalBadge(fontSize: 26),
                      const SizedBox(height: 10),
                      const Text(
                        'DRIVE & EARN DAILY',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.4,
                          color: Color(0xFF4B5563),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
                const SizedBox(
                  width: 140,
                  child: LinearProgressIndicator(
                    color: Color(0xFFFFCA20),
                    backgroundColor: Color(0xFFE5E7EB),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
