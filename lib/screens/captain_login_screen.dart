import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/config/app_config.dart';
import '../core/theme/app_theme.dart';
import '../state/captain_controller.dart';
import '../widgets/captain_vehicle_art.dart';

class CaptainLoginScreen extends StatefulWidget {
  const CaptainLoginScreen({super.key});

  @override
  State<CaptainLoginScreen> createState() => _CaptainLoginScreenState();
}

class _CaptainLoginScreenState extends State<CaptainLoginScreen> {
  final _phoneCtrl = TextEditingController();
  final _nameCtrl = TextEditingController();
  bool _loading = false;
  bool _prefilledName = false;
  String? _error;

  @override
  void dispose() {
    _phoneCtrl.dispose();
    _nameCtrl.dispose();
    super.dispose();
  }

  Future<void> _signInGoogle() async {
    final ctrl = context.read<CaptainController>();
    setState(() {
      _loading = true;
      _error = null;
    });
    final err = await ctrl.signInWithGoogle();
    if (!mounted) return;
    setState(() {
      _loading = false;
      _error = err;
    });
  }

  Future<void> _completeGooglePhone() async {
    final ctrl = context.read<CaptainController>();
    setState(() {
      _loading = true;
      _error = null;
    });
    final effectiveName = _nameCtrl.text.trim().isNotEmpty
        ? _nameCtrl.text.trim()
        : ctrl.pendingGoogleName;
    final err = await ctrl.completeGooglePhoneSignup(
      rawPhone: _phoneCtrl.text,
      fullName: effectiveName,
    );
    if (!mounted) return;
    setState(() {
      _loading = false;
      _error = err;
    });
  }

  void _openBackendDialog() {
    final ctrl = context.read<CaptainController>();
    final urlCtrl = TextEditingController(text: ctrl.supabaseUrl);
    final keyCtrl = TextEditingController();
    String? modalErr;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => AlertDialog(
          title: const Text('Connect Supabase Cloud'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: urlCtrl,
                decoration: const InputDecoration(labelText: 'Supabase Project URL'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: keyCtrl,
                decoration: const InputDecoration(labelText: 'Supabase Anon Key'),
              ),
              if (modalErr != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(modalErr!,
                      style: const TextStyle(color: AppTheme.dangerRed)),
                ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () async {
                final err =
                    await ctrl.configureBackend(urlCtrl.text, keyCtrl.text);
                if (err != null) {
                  setModal(() => modalErr = err);
                } else if (ctx.mounted) {
                  Navigator.pop(ctx);
                }
              },
              child: const Text('Save & Connect'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = context.watch<CaptainController>();
    if (ctrl.needsGooglePhone && !_prefilledName && ctrl.pendingGoogleName.isNotEmpty) {
      _prefilledName = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _nameCtrl.text.isEmpty) {
          _nameCtrl.text = ctrl.pendingGoogleName;
        }
      });
    } else if (!ctrl.needsGooglePhone && _prefilledName) {
      _prefilledName = false;
    }

    return Scaffold(
      backgroundColor: ctrl.isDark ? AppTheme.darkBg : Colors.white,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const GoTurantCaptainOvalBadge(fontSize: 17),
                  const Spacer(),
                  if (!AppConfig.hasBuiltInBackend)
                    IconButton(
                      onPressed: _openBackendDialog,
                      icon: Icon(
                        Icons.settings,
                        color: ctrl.isDark ? Colors.white : AppTheme.charcoal,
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
                        color: ctrl.isDark
                            ? AppTheme.primaryYellow
                            : AppTheme.accentBlue,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(24),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withAlpha(ctrl.isDark ? 90 : 20),
                      blurRadius: 20,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(24),
                  child: Image.asset(
                    'assets/images/earn_captains.jpg',
                    height: 150,
                    width: double.infinity,
                    fit: BoxFit.cover,
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Text(
                ctrl.isHindi
                    ? 'कैप्टन पार्टनर लॉगिन'
                    : 'Captain Partner Login',
                style: TextStyle(
                  color: ctrl.isDark ? Colors.white : AppTheme.charcoal,
                  fontSize: 26,
                  fontWeight: FontWeight.w900,
                  letterSpacing: -0.5,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                ctrl.isHindi
                    ? 'ई-रिक्शा, ऑटो, बाइक और कैब चलाकर रोज़ कमाएं'
                    : 'Drive E-Rickshaw, Auto, Bike or Cab & earn daily',
                style: TextStyle(
                  color: ctrl.isDark ? Colors.white70 : AppTheme.mutedText,
                  fontSize: 14,
                ),
              ),
              const SizedBox(height: 18),

              if (!ctrl.isBackendConfigured)
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.only(bottom: 16),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppTheme.primaryYellow.withAlpha(35),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppTheme.primaryYellow),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Cloud Backend Not Connected',
                        style: TextStyle(
                          color: ctrl.isDark
                              ? AppTheme.primaryYellow
                              : AppTheme.charcoal,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 8),
                      ElevatedButton(
                        onPressed: _openBackendDialog,
                        child: const Text('Connect Supabase Now'),
                      ),
                    ],
                  ),
                ),

              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: ctrl.isDark ? AppTheme.darkCard : const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(
                    color: ctrl.isDark
                        ? AppTheme.primaryYellow.withAlpha(110)
                        : const Color(0xFFE2E8F0),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withAlpha(ctrl.isDark ? 60 : 12),
                      blurRadius: 16,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (!ctrl.needsGooglePhone) ...[
                      Text(
                        ctrl.isHindi
                            ? '1-टैप Google साइन-इन (बिल्कुल मुफ्त)'
                            : 'Instant 1-Tap Google Sign-In',
                        style: const TextStyle(
                            fontWeight: FontWeight.w800, fontSize: 15),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        ctrl.isHindi
                            ? 'ड्राइविंग शुरू करने के लिए अपने Google अकाउंट से तुरंत लॉगिन करें।'
                            : 'Sign in securely with your Google account to complete KYC and go On Duty.',
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppTheme.mutedText,
                        ),
                      ),
                      const SizedBox(height: 16),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton(
                          onPressed: _loading ? null : _signInGoogle,
                          style: OutlinedButton.styleFrom(
                            backgroundColor:
                                ctrl.isDark ? AppTheme.charcoal : Colors.white,
                            foregroundColor:
                                ctrl.isDark ? Colors.white : AppTheme.charcoal,
                            side: BorderSide(
                              color: ctrl.isDark
                                  ? Colors.white24
                                  : const Color(0xFFCBD5E1),
                              width: 1.5,
                            ),
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const _CaptainGoogleGIcon(size: 20),
                              const SizedBox(width: 10),
                              Text(
                                _loading
                                    ? 'Opening Google...'
                                    : (ctrl.isHindi
                                        ? 'Google से लॉगिन करें'
                                        : 'Continue with Google'),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 15,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ] else ...[
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              '✓ ${ctrl.pendingGoogleEmail}',
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: AppTheme.ecoGreen,
                              ),
                            ),
                          ),
                          TextButton(
                            onPressed: _loading
                                ? null
                                : () {
                                    _phoneCtrl.clear();
                                    _nameCtrl.clear();
                                    _prefilledName = false;
                                    ctrl.switchGoogleAccount();
                                  },
                            child: const Text('Switch'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        ctrl.isHindi ? 'पूरा नाम' : 'Full Name',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 6),
                      TextField(
                        controller: _nameCtrl,
                        decoration: const InputDecoration(
                          hintText: 'Enter your name',
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        ctrl.isHindi
                            ? '10-अंकों का मोबाइल नंबर'
                            : '10-digit Mobile Number',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 6),
                      TextField(
                        controller: _phoneCtrl,
                        keyboardType: TextInputType.phone,
                        maxLength: 10,
                        decoration: const InputDecoration(
                          prefixText: '+91 ',
                          hintText: '9876543210',
                          counterText: '',
                        ),
                      ),
                      const SizedBox(height: 14),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton(
                          onPressed: _loading ? null : _completeGooglePhone,
                          child: Text(
                            _loading
                                ? 'Saving...'
                                : (ctrl.isHindi
                                    ? 'सेव करें और आगे बढ़ें'
                                    : 'Save & Continue'),
                          ),
                        ),
                      ),
                    ],
                    if (_error != null || ctrl.googleAuthError != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        _error ?? ctrl.googleAuthError ?? '',
                        style: const TextStyle(
                          color: AppTheme.dangerRed,
                          fontWeight: FontWeight.w700,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CaptainGoogleGIcon extends StatelessWidget {
  final double size;
  const _CaptainGoogleGIcon({this.size = 20});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _CaptainGoogleGPainter(),
    );
  }
}

class _CaptainGoogleGPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final stroke = s * 0.2;
    final rect = Rect.fromLTWH(
        stroke / 2, stroke / 2, s - stroke, s - stroke);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.butt;

    paint.color = const Color(0xFFEA4335);
    canvas.drawArc(rect, -2.55, 1.85, false, paint);

    paint.color = const Color(0xFFFBBC05);
    canvas.drawArc(rect, 2.35, 1.38, false, paint);

    paint.color = const Color(0xFF34A853);
    canvas.drawArc(rect, 0.72, 1.63, false, paint);

    paint.color = const Color(0xFF4285F4);
    canvas.drawArc(rect, -0.1, 0.85, false, paint);

    final barPaint = Paint()
      ..color = const Color(0xFF4285F4)
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.butt;
    canvas.drawLine(
      Offset(s * 0.5, s * 0.5),
      Offset(s - stroke / 2, s * 0.5),
      barPaint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
