import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide LaunchMode;
import 'package:supabase_flutter/supabase_flutter.dart' as sb show LaunchMode;
import 'package:url_launcher/url_launcher.dart';
import '../core/config/app_config.dart';
import '../services/native_bridge_service.dart';
import '../services/osm_service.dart';
import '../services/permission_service.dart';

class CaptainController extends ChangeNotifier {
  static String friendlyErrorMessage(
    Object error, {
    String fallback = 'Something went wrong. Please try again.',
  }) {
    if (error is AuthException) {
      final lowerMsg = error.message.toLowerCase();
      if (lowerMsg.contains('provider') && lowerMsg.contains('not enabled')) {
        return 'Google Sign-In is being activated on the server. Please try again shortly.';
      }
      if (lowerMsg.contains('access_denied') || lowerMsg.contains('cancel')) {
        return 'Google Sign-In was cancelled.';
      }
      return error.message.trim().isNotEmpty ? error.message.trim() : fallback;
    }
    if (error is FunctionException) {
      final details = error.details;
      if (details is Map && details['error'] != null) {
        final msg = details['error'].toString().trim();
        final lowerMsg = msg.toLowerCase();
        if (msg.isNotEmpty &&
            !lowerMsg.contains('cashfree') &&
            !lowerMsg.contains('razorpay') &&
            !lowerMsg.contains('owner vault') &&
            !lowerMsg.contains('owner panel') &&
            !lowerMsg.contains('kyc')) {
          return msg;
        }
      }
      return fallback;
    }
    if (error is PostgrestException) {
      final msg = error.message.trim();
      final lowerMsg = msg.toLowerCase();
      if (lowerMsg.contains('socketexception') ||
          lowerMsg.contains('failed host lookup') ||
          lowerMsg.contains('timed out')) {
        return 'Network connection interrupted. Please check your internet and try again.';
      }
      if (msg.isNotEmpty) return msg;
      return fallback;
    }
    final raw = error.toString().trim();
    if (raw.isEmpty) return fallback;
    final lower = raw.toLowerCase();
    if (lower.contains('socketexception') ||
        lower.contains('clientexception') ||
        lower.contains('connection reset') ||
        lower.contains('timed out') ||
        lower.contains('failed host lookup') ||
        lower.contains('errno')) {
      return 'Network connection interrupted. Please check your internet and try again.';
    }
    if (lower.contains('cashfree') ||
        lower.contains('razorpay') ||
        lower.contains('owner vault') ||
        lower.contains('owner panel') ||
        lower.contains('kyc') ||
        lower.contains('link_creation') ||
        lower.contains('gateway')) {
      return 'Online payment is temporarily unavailable. Please try again shortly.';
    }
    if (lower.contains('exception') ||
        lower.contains('uri=') ||
        lower.contains('port =') ||
        lower.contains('http')) {
      return fallback;
    }
    return raw;
  }

  final math.Random _random = math.Random();
  Timer? _resendTimer;
  Timer? _syncTimer;
  Timer? _hapticTimer;
  StreamSubscription<AuthState>? _authSub;
  final AudioPlayer _alertPlayer = AudioPlayer();
  final Set<String> _rejectedRideIds = {};
  final Set<String> _alertedRideIds = {};
  bool _isAlertRinging = false;

  bool _initializing = true;
  bool _backendConfigured = false;
  bool _seenOnboarding = false;
  bool _gpsDisabled = false;
  bool _gpsBannerDismissed = false;
  bool _useNativeLocationManager = false;
  bool _triedPlayServicesAccuracyOnce = false;
  bool _gpsUpdating = false;
  DateTime? _lastAccuracyPromptAt;
  String _supabaseUrl = AppConfig.supabaseUrl;
  String _supabaseAnonKey = AppConfig.supabaseAnonKey;

  bool _isHindi = false;
  bool _isDark = false;
  String _pendingPhone = '';
  String _otpChannel = 'sms';
  int _resendSeconds = 0;
  String _pendingGoogleEmail = '';
  String _pendingGoogleName = '';
  bool _needsGooglePhone = false;
  String? _googleAuthError;

  Map<String, dynamic>? _profile;
  Map<String, dynamic>? _captain;
  String _companyUpiId = '';
  double _perKmRate = 12;
  int _commissionPercent = 12;
  int _dailyPassPrice = 29;
  int _minWalletReserve = 0;
  int _creditLimit = 100;
  bool _completingTrip = false;
  int _referralBonusAmount = 100;
  int _referralRequiredRides = 2;
  String _latestVersion = AppConfig.appVersionName;
  int _latestVersionCode = AppConfig.appVersionCode;
  String _apkUrl = '';
  String _playStoreUrl = '';
  String _releaseNotes = '';
  bool _otaDismissed = false;
  String _supportEmail = 'support@goturant.dpdns.org';
  String _supportPhone = '+919236780472';
  String _officeAddress = 'Faridapur, Kasolar, Kanpur Dehat, 209715, Uttar Pradesh';
  String _activePaymentGateway = 'manual';
  bool _surgeEnabled = false;
  double _maxSurgeMultiplier = 1.5;
  bool _mapplsEnabled = false;
  double _maxPickupRadiusKm = 5.0;
  bool _hindiVoiceEnabled = true;
  String _lastRechargeOrderRef = '';
  String _lastBroadcastIso = '';
  bool _aiAssistantEnabled = true;
  bool _autoVerifyingRecharge = false;
  List<Map<String, dynamic>> _serviceRegions = [];
  List<Map<String, dynamic>> _pendingOnlineRecharges = [];
  Map<String, String> _currentGeoDetails = {};
  DateTime? _lastGeoLookupAt;
  DateTime? _arrivingStartedAt;
  String _arrivingTripId = '';
  bool _showHighDemandAreas = true;
  bool _acceptingRide = false;
  bool _verifyingOtp = false;
  bool _autoAcceptRides = false;
  final Map<String, DateTime> _offerSeenAt = {};
  String _lastNavRouteKey = '';
  LatLng? _lastNavRouteFrom;
  DateTime? _lastNavRouteAt;
  int _waitingFreeMinutes = 3;
  int _waitingChargePerMin = 2;
  List<Map<String, dynamic>> _activeCampaigns = [];

  LatLng _currentLocation = const LatLng(26.4650, 79.5150);
  List<Map<String, dynamic>> _pendingRides = [];
  Map<String, dynamic>? _activeTrip;
  Map<String, dynamic>? _awaitingPaymentTrip;
  String _trackedRideId = '';
  double _trackedRideKm = 0;
  LatLng? _lastTrackedPoint;
  List<LatLng> _navRoute = [];
  List<Map<String, dynamic>> _payouts = [];
  List<Map<String, dynamic>> _rideHistory = [];
  List<Map<String, dynamic>> _vehicleChanges = [];
  List<Map<String, dynamic>> _topupRequests = [];
  List<Map<String, dynamic>> _incentiveTxns = [];
  List<Map<String, dynamic>> _demandZones = [];
  List<Map<String, dynamic>> _walletLedger = [];

  CaptainController() {
    _bootstrap();
  }

  bool get initializing => _initializing;
  bool get isBackendConfigured => _backendConfigured;
  bool get seenOnboarding => _seenOnboarding;
  bool get gpsDisabled => _gpsDisabled;
  bool get gpsBannerDismissed => _gpsBannerDismissed;
  void dismissGpsBanner() {
    _gpsBannerDismissed = true;
    notifyListeners();
    SharedPreferences.getInstance().then((prefs) {
      prefs.setInt('cap_gps_dismissed_at', DateTime.now().millisecondsSinceEpoch);
    });
  }
  String get supabaseUrl => _supabaseUrl;
  bool get isHindi => _isHindi;
  bool get isDark => _isDark;
  bool get isLoggedIn => _profile != null;
  bool get needsKyc {
    if (_captain == null) return true;
    final step = (_captain?['kyc_step'] ?? '').toString();
    final hasDocs = (_captain?['aadhaar_photo_url'] ?? '').toString().isNotEmpty &&
        (_captain?['vehicle_photo_url'] ?? '').toString().isNotEmpty;
    if (!hasDocs &&
        step != 'submitted' &&
        (_captain?['kyc_status'] ?? 'pending') != 'approved') {
      return true;
    }
    return false;
  }
  String get kycStatus => (_captain?['kyc_status'] ?? 'pending').toString();
  String get dutyStatus => (_captain?['duty_status'] ?? 'offline').toString();
  bool get isApproved => !needsKyc && kycStatus == 'approved';
  bool get isOnDutyFree => dutyStatus == 'free';
  bool get isOnRide => dutyStatus == 'on_ride';

  String get pendingPhone => _pendingPhone;
  String get otpChannel => _otpChannel;
  int get resendSeconds => _resendSeconds;
  String get pendingGoogleEmail => _pendingGoogleEmail;
  String get pendingGoogleName => _pendingGoogleName;
  bool get needsGooglePhone => _needsGooglePhone;
  String? get googleAuthError => _googleAuthError;

  Map<String, dynamic>? get profile => _profile;
  Map<String, dynamic>? get captain => _captain;
  String get captainCode => (_captain?['captain_code'] ?? 'GT-NEW').toString();
  String get myReferralCode => (_profile?['referral_code'] ?? 'GT100').toString();
  int get totalEarnings => (_captain?['total_earnings'] as num? ?? 0).toInt();
  int get walletBalance => (_captain?['prepaid_wallet'] as num? ?? 0).toInt();
  int get minWalletReserve => _minWalletReserve;
  int get creditLimit => _creditLimit;
  bool get isCreditLimitExceeded =>
      walletBalance < -_creditLimit && !_hasActiveDailyPass();
  bool get completingTrip => _completingTrip;
  int get maxWithdrawable => math.max(0, walletBalance - _minWalletReserve);
  List<Map<String, dynamic>> get walletLedger => _walletLedger;
  int get referralBonusAmount => _referralBonusAmount;
  int get referralRequiredRides => _referralRequiredRides;
  String get latestVersion => _latestVersion;
  bool get hasUpdateAvailable =>
      !_otaDismissed && _latestVersionCode > AppConfig.appVersionCode;
  String get releaseNotes => _releaseNotes;
  String get updateDownloadUrl {
    if (_apkUrl.isNotEmpty) return _apkUrl;
    if (_playStoreUrl.isNotEmpty) return _playStoreUrl;
    return AppConfig.websiteUrl;
  }
  String get supportEmail => _supportEmail;
  String get supportPhone => _supportPhone;
  String get officeAddress => _officeAddress;
  String get activePaymentGateway => _activePaymentGateway;
  bool get surgeEnabled => _surgeEnabled;
  double get maxSurgeMultiplier => _maxSurgeMultiplier;
  bool get mapplsEnabled => _mapplsEnabled;
  double get maxPickupRadiusKm => _maxPickupRadiusKm;
  bool get hindiVoiceEnabled => _hindiVoiceEnabled;
  String get lastRechargeOrderRef => _lastRechargeOrderRef;
  bool get aiAssistantEnabled => _aiAssistantEnabled;
  bool get showHighDemandAreas => _showHighDemandAreas;
  void toggleHighDemandAreas(bool v) {
    _showHighDemandAreas = v;
    notifyListeners();
  }
  DateTime offerDeadline(Map<String, dynamic> ride) {
    final rid = (ride['id'] ?? '').toString();
    final expRaw = ride['offer_expires_at']?.toString();
    final dbExp = expRaw != null ? DateTime.tryParse(expRaw)?.toLocal() : null;
    if (dbExp != null) return dbExp;
    final seen = _offerSeenAt.putIfAbsent(rid, () => DateTime.now());
    return seen.add(const Duration(seconds: 20));
  }
  int remainingOfferSeconds(Map<String, dynamic> ride) {
    final diff = offerDeadline(ride).difference(DateTime.now()).inSeconds;
    return diff.clamp(0, 20);
  }
  List<Map<String, dynamic>> get serviceRegions => _serviceRegions;
  List<Map<String, dynamic>> get pendingOnlineRecharges => _pendingOnlineRecharges;
  Map<String, String> get currentGeoDetails => _currentGeoDetails;
  DateTime? get arrivingStartedAt => _arrivingStartedAt;
  int get todayCompletedRides {
    final now = DateTime.now();
    return _rideHistory.where((r) {
      if ((r['status'] ?? '') != 'completed') return false;
      final dt = DateTime.tryParse((r['completed_at'] ?? r['created_at'] ?? '').toString())?.toLocal();
      return dt != null && dt.year == now.year && dt.month == now.month && dt.day == now.day;
    }).length;
  }
  int get todayEarnings {
    final now = DateTime.now();
    var sum = 0;
    for (final r in _rideHistory) {
      if ((r['status'] ?? '') != 'completed') continue;
      final dt = DateTime.tryParse((r['completed_at'] ?? r['created_at'] ?? '').toString())?.toLocal();
      if (dt != null && dt.year == now.year && dt.month == now.month && dt.day == now.day) {
        sum += (r['final_fare'] as num? ?? 0).toInt();
      }
    }
    return sum;
  }
  List<Map<String, dynamic>> get incentiveTxns => _incentiveTxns;
  List<Map<String, dynamic>> get activeCampaigns => _activeCampaigns;
  int get waitingFreeMinutes => _waitingFreeMinutes;
  int get waitingChargePerMin => _waitingChargePerMin;
  DateTime? get blockedUntil {
    final raw = _captain?['blocked_until'];
    return raw != null ? DateTime.tryParse(raw.toString()) : null;
  }
  bool get isSuspended =>
      blockedUntil != null && blockedUntil!.isAfter(DateTime.now());
  String get blockReason => (_captain?['block_reason'] ?? '').toString();
  int get strikeCount => (_captain?['strike_count'] as num? ?? 0).toInt();
  bool get autoAcceptRides => _autoAcceptRides;
  int get totalTripsCount => (_captain?['total_trips'] as num? ?? 0).toInt();
  int get rejectCount => (_captain?['reject_count'] as num? ?? 0).toInt();
  int get cancelCount => (_captain?['cancel_count'] as num? ?? 0).toInt();
  int get acceptanceRatePercent {
    final total = totalTripsCount + rejectCount;
    if (total == 0) return 100;
    return ((totalTripsCount * 100) / total).round().clamp(0, 100);
  }
  int get cancelRatePercent {
    final total = totalTripsCount + cancelCount;
    if (total == 0) return 0;
    return ((cancelCount * 100) / total).round().clamp(0, 100);
  }
  double get captainRating => (_captain?['rating'] as num? ?? 4.9).toDouble();
  bool get allowLowerCabTiers => _captain?['allow_lower_cab_tiers'] != false;
  List<String> get eligibleCategoriesForCaptain {
    final base = (_captain?['vehicle_category'] ?? 'e_rickshaw').toString();
    if (!allowLowerCabTiers) return [base];
    if (base == 'cab') return ['cab', 'cab_non_ac'];
    if (base == 'cab_suv') return ['cab_suv', 'cab', 'cab_non_ac'];
    return [base];
  }
  List<Map<String, dynamic>> get demandZones => _demandZones;
  int get streakRidesCount => (_captain?['streak_rides_count'] as num? ?? 0).toInt();
  int get streakTarget => (_captain?['streak_target'] as num? ?? 10).toInt();
  bool get gharWapsiMode => _captain?['ghar_wapsi_mode'] == true;
  String get homeAddress => (_captain?['home_address'] ?? '').toString();
  bool get hasZeroCommissionStreakPass {
    final raw = _captain?['zero_commission_pass_until'];
    if (raw == null) return false;
    final dt = DateTime.tryParse(raw.toString());
    return dt != null && dt.isAfter(DateTime.now());
  }

  void dismissOtaForSession() {
    _otaDismissed = true;
    notifyListeners();
  }

  Future<void> toggleHindiVoice() async {
    _hindiVoiceEnabled = !_hindiVoiceEnabled;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('cap_hindi_voice', _hindiVoiceEnabled);
    notifyListeners();
  }

  String get companyUpiId => _companyUpiId;
  double get perKmRate => _perKmRate;
  int get dailyPassPrice => _dailyPassPrice;
  bool get hasActiveDailyPass => _hasActiveDailyPass();
  LatLng get currentLocation => _currentLocation;
  List<Map<String, dynamic>> get pendingRides => _pendingRides;
  Map<String, dynamic>? get activeTrip => _activeTrip;
  Map<String, dynamic>? get awaitingPaymentTrip => _awaitingPaymentTrip;
  double get trackedRideKm => double.parse(_trackedRideKm.toStringAsFixed(2));
  List<LatLng> get navRoute => _navRoute;
  List<Map<String, dynamic>> get payouts => _payouts;
  List<Map<String, dynamic>> get rideHistory => _rideHistory;
  List<Map<String, dynamic>> get vehicleChanges => _vehicleChanges;
  List<Map<String, dynamic>> get topupRequests => _topupRequests;
  bool get isAlertRinging => _isAlertRinging;

  String get paymentUpiId {
    if (_companyUpiId.trim().isNotEmpty) return _companyUpiId.trim();
    return (_captain?['upi_id'] ?? '').toString().trim();
  }

  String buildPaymentQrUri(Map<String, dynamic> trip) {
    final upi = paymentUpiId;
    final amount = (trip['final_fare'] as num? ?? 0).toInt();
    final code = (trip['ride_code'] ?? '').toString();
    final pn = _companyUpiId.trim().isNotEmpty
        ? 'GoTurant'
        : (_profile?['full_name'] ?? 'GoTurant Captain').toString();
    if (upi.isEmpty) return '';
    return 'upi://pay?pa=$upi&pn=${Uri.encodeComponent(pn)}&am=$amount&cu=INR&tn=${Uri.encodeComponent('GoTurant Ride $code')}';
  }

  SupabaseClient get _db => Supabase.instance.client;

  Future<void> _bootstrap() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _isHindi = prefs.getBool('cap_hindi') ?? false;
      _isDark = prefs.getBool('cap_dark') ?? false;
      _seenOnboarding = prefs.getBool('cap_seen_onboarding') ?? false;
      _hindiVoiceEnabled = prefs.getBool('cap_hindi_voice') ?? true;
      _autoAcceptRides = prefs.getBool('cap_auto_accept') ?? false;
      _lastRechargeOrderRef = prefs.getString('cap_last_recharge_ref') ?? '';
      final gpsSnoozeMs = prefs.getInt('cap_gps_dismissed_at') ?? 0;
      if (gpsSnoozeMs > 0 &&
          DateTime.now().millisecondsSinceEpoch - gpsSnoozeMs < 12 * 3600 * 1000) {
        _gpsBannerDismissed = true;
      }

      NativeBridgeService.registerAcceptCallback((rideId) async {
        await acceptRide(rideId);
      });

      final savedUrl = prefs.getString('supabase_url') ?? '';
      final savedKey = prefs.getString('supabase_anon_key') ?? '';
      if (_supabaseUrl.isEmpty && savedUrl.isNotEmpty) _supabaseUrl = savedUrl;
      if (_supabaseAnonKey.isEmpty && savedKey.isNotEmpty) {
        _supabaseAnonKey = savedKey;
      }

      if (_supabaseUrl.isNotEmpty && _supabaseAnonKey.isNotEmpty) {
        await _initSupabase(_supabaseUrl, _supabaseAnonKey);
        final savedPhone = prefs.getString('captain_phone') ?? '';
        if (savedPhone.isNotEmpty) {
          final prof = await _db
              .from('profiles')
              .select()
              .eq('phone', savedPhone)
              .maybeSingle();
          _profile = prof;
          if (_profile != null) {
            await refreshCaptainState();
            _startSyncLoop();
            unawaited(_refreshCurrentGeoDetails());
            unawaited(autoVerifyPendingRecharges());
            final pendingAccept = await NativeBridgeService.consumePendingAcceptRideId();
            if (pendingAccept.isNotEmpty) {
              await acceptRide(pendingAccept);
            }
          }
        }
        if (_profile == null && _db.auth.currentSession != null) {
          await _onAuthStateChanged(_db.auth.currentSession);
        }
      }
      unawaited(CaptainPermissionService.requestAll());
    } catch (_) {
    } finally {
      _initializing = false;
      notifyListeners();
    }
  }

  Future<void> _initSupabase(String url, String key) async {
    try {
      await Supabase.initialize(url: url, anonKey: key);
    } catch (_) {}
    _backendConfigured = true;
    _authSub ??= _db.auth.onAuthStateChange.listen((data) {
      unawaited(_onAuthStateChanged(data.session));
    });
  }

  Future<String?> configureBackend(String url, String key) async {
    final cleanUrl = url.trim();
    final cleanKey = key.trim();
    if (!cleanUrl.startsWith('https://') || cleanKey.length < 20) {
      return 'Enter a valid Supabase URL and Anon Key.';
    }
    try {
      await _initSupabase(cleanUrl, cleanKey);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('supabase_url', cleanUrl);
      await prefs.setString('supabase_anon_key', cleanKey);
      _supabaseUrl = cleanUrl;
      _supabaseAnonKey = cleanKey;
      notifyListeners();
      return null;
    } catch (e) {
      return e.toString();
    }
  }

  Future<void> completeOnboarding() async {
    _seenOnboarding = true;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('cap_seen_onboarding', true);
    notifyListeners();
  }

  Future<void> toggleLanguage() async {
    _isHindi = !_isHindi;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('cap_hindi', _isHindi);
    notifyListeners();
  }

  Future<void> toggleTheme() async {
    _isDark = !_isDark;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('cap_dark', _isDark);
    notifyListeners();
  }

  Future<void> navigateInGoogleMaps(LatLng destination) async {
    final uri = Uri.parse(
      'https://www.google.com/maps/dir/?api=1&destination=${destination.latitude},${destination.longitude}&travelmode=driving',
    );
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  LocationSettings _gpsSettings({
    bool highAccuracy = true,
    Duration? timeLimit,
  }) {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      return AndroidSettings(
        accuracy: highAccuracy ? LocationAccuracy.high : LocationAccuracy.medium,
        forceLocationManager: _useNativeLocationManager || !highAccuracy,
        timeLimit: timeLimit,
      );
    }
    return LocationSettings(
      accuracy: highAccuracy ? LocationAccuracy.high : LocationAccuracy.medium,
      timeLimit: timeLimit,
    );
  }

  Future<void> openDeviceLocationSettings() async {
    _gpsBannerDismissed = false;
    final serviceInitiallyOn = await Geolocator.isLocationServiceEnabled();
    if (serviceInitiallyOn) {
      _lastAccuracyPromptAt = DateTime.now();
      try {
        await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high,
            timeLimit: Duration(seconds: 12),
          ),
        );
        _gpsDisabled = false;
        _useNativeLocationManager = false;
        await _updateLiveGps(userInitiated: true);
        return;
      } catch (_) {
        // User tapped "No, thanks" on Google Location Accuracy while GPS is already ON
        _useNativeLocationManager = true;
        _gpsDisabled = false;
        await _updateLiveGps(userInitiated: true);
        return;
      }
    }
    await Geolocator.openLocationSettings();
  }

  Future<void> refreshLocationNow({bool userInitiated = false}) =>
      _updateLiveGps(userInitiated: userInitiated);

  Future<void> refreshLocationOnResume() async {
    final now = DateTime.now();
    if (_lastAccuracyPromptAt != null &&
        now.difference(_lastAccuracyPromptAt!).inSeconds < 12) {
      _useNativeLocationManager = true;
      return;
    }
    final serviceOn = await Geolocator.isLocationServiceEnabled();
    final wasDisabled = _gpsDisabled;
    _gpsDisabled = !serviceOn;
    if (!serviceOn) {
      notifyListeners();
      return;
    }
    if (wasDisabled) {
      await _updateLiveGps(userInitiated: false);
    }
  }

  // --- Google Sign-In & Mobile Number Linking ---
  Future<String?> signInWithGoogle() async {
    if (!_backendConfigured) {
      return 'Backend not connected. Open Settings to enter Supabase URL & Key.';
    }
    _googleAuthError = null;
    try {
      final started = await _db.auth.signInWithOAuth(
        OAuthProvider.google,
        redirectTo: 'goturantcaptain://login-callback',
        queryParams: const {'prompt': 'select_account'},
        authScreenLaunchMode: sb.LaunchMode.externalApplication,
      );
      if (!started) {
        return 'Unable to open Google Sign-In. Please check your browser app.';
      }
      return null;
    } catch (e) {
      return friendlyErrorMessage(
        e,
        fallback: 'Google Sign-In could not start. Please try again.',
      );
    }
  }

  Future<void> _onAuthStateChanged(Session? session) async {
    final user = session?.user;
    if (user == null || _profile != null) return;
    final rawEmail = (user.email ?? '').trim();
    final email = rawEmail.toLowerCase();
    if (email.isEmpty) return;

    final meta = user.userMetadata ?? const <String, dynamic>{};
    final gName = (meta['full_name'] ?? meta['name'] ?? '').toString().trim();

    try {
      final variants = {email, if (rawEmail.isNotEmpty) rawEmail}.toList();
      final existing = await _db
          .from('profiles')
          .select()
          .inFilter('email', variants)
          .order('created_at', ascending: true)
          .limit(1)
          .maybeSingle();

      if (existing != null) {
        final existingCap = await _db
            .from('captains')
            .select('id')
            .eq('profile_id', existing['id'])
            .maybeSingle();
        await _loadAccount(
          (existing['phone'] ?? '').toString(),
          createIfMissing: existingCap == null,
        );
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(
          'captain_phone',
          (existing['phone'] ?? '').toString(),
        );
        _pendingGoogleEmail = '';
        _pendingGoogleName = '';
        _needsGooglePhone = false;
        _googleAuthError = null;
      } else {
        _pendingGoogleEmail = email;
        _pendingGoogleName = gName;
        _needsGooglePhone = true;
        _googleAuthError = null;
      }
    } catch (e) {
      _googleAuthError = friendlyErrorMessage(
        e,
        fallback: 'Could not finish Google Sign-In. Please try again.',
      );
    }
    notifyListeners();
  }

  Future<String?> completeGooglePhoneSignup({
    required String rawPhone,
    String fullName = '',
  }) async {
    if (!_backendConfigured) {
      return 'Backend not connected. Open Settings to enter Supabase URL & Key.';
    }
    if (_pendingGoogleEmail.isEmpty) {
      return 'Please sign in with Google first.';
    }
    final digits = rawPhone.replaceAll(RegExp(r'\D'), '');
    if (digits.length != 10) {
      return 'Enter a valid 10-digit mobile number.';
    }
    final formatted = '+91$digits';
    final cleanName =
        fullName.trim().isNotEmpty ? fullName.trim() : _pendingGoogleName;

    try {
      final existing = await _db
          .from('profiles')
          .select()
          .eq('phone', formatted)
          .maybeSingle();

      bool shouldInitKyc = true;
      if (existing != null) {
        final existingEmail =
            (existing['email'] ?? '').toString().trim().toLowerCase();
        if (existingEmail.isNotEmpty && existingEmail != _pendingGoogleEmail) {
          return 'This mobile number is already linked to another Google account. Please enter a different number or switch your Google account.';
        }
        final patch = <String, dynamic>{'email': _pendingGoogleEmail};
        if ((existing['full_name'] ?? '').toString().trim().isEmpty &&
            cleanName.isNotEmpty) {
          patch['full_name'] = cleanName;
        }
        await _db.from('profiles').update(patch).eq('id', existing['id']);
        final existingCap = await _db
            .from('captains')
            .select('id')
            .eq('profile_id', existing['id'])
            .maybeSingle();
        shouldInitKyc = existingCap == null;
      } else {
        final refCode = 'GT${1000 + _random.nextInt(8999)}';
        await _db.from('profiles').insert({
          'phone': formatted,
          'email': _pendingGoogleEmail,
          'full_name': cleanName,
          'role': 'captain',
          'referral_code': refCode,
          'onboarding_stage': 'started',
        });
      }

      await _loadAccount(formatted, createIfMissing: shouldInitKyc);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('captain_phone', formatted);
      _pendingGoogleEmail = '';
      _pendingGoogleName = '';
      _needsGooglePhone = false;
      _googleAuthError = null;
      notifyListeners();
      return null;
    } catch (e) {
      return friendlyErrorMessage(
        e,
        fallback: 'Could not save your mobile number. Please try again.',
      );
    }
  }

  Future<void> switchGoogleAccount() async {
    try {
      await _db.auth.signOut();
    } catch (_) {}
    _pendingGoogleEmail = '';
    _pendingGoogleName = '';
    _needsGooglePhone = false;
    _googleAuthError = null;
    notifyListeners();
  }

  // --- WhatsApp & SMS OTP ---
  Future<String?> sendOtp(String rawPhone, String channel) async {
    if (!_backendConfigured) {
      return 'Backend not connected. Open Settings to enter Supabase URL & Key.';
    }
    final digits = rawPhone.replaceAll(RegExp(r'\D'), '');
    if (digits.length != 10) return 'Enter a valid 10-digit mobile number.';
    final formatted = '+91$digits';
    try {
      final res = await _db.functions.invoke(
        'send-otp',
        body: {'phone': formatted, 'channel': channel},
      );
      final map = res.data is Map ? Map<String, dynamic>.from(res.data as Map) : null;
      if (res.status != 200 || map?['ok'] == false) {
        return friendlyErrorMessage(
          map?['error'] ?? '',
          fallback: 'Unable to send OTP right now. Please try again.',
        );
      }
      _pendingPhone = formatted;
      _otpChannel = channel;
      _startResendTimer();
      notifyListeners();
      return null;
    } catch (e) {
      return friendlyErrorMessage(
        e,
        fallback: 'Unable to send OTP right now. Please try again.',
      );
    }
  }

  void _startResendTimer() {
    _resendTimer?.cancel();
    _resendSeconds = 30;
    notifyListeners();
    _resendTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (_resendSeconds <= 1) {
        _resendSeconds = 0;
        t.cancel();
      } else {
        _resendSeconds--;
      }
      notifyListeners();
    });
  }

  Future<String?> verifyOtp(String code) async {
    if (_pendingPhone.isEmpty) return 'Request OTP first.';
    if (code.trim().length != 6) return 'Enter 6-digit OTP.';
    try {
      final res = await _db.functions.invoke(
        'verify-otp',
        body: {'phone': _pendingPhone, 'code': code.trim()},
      );
      if (res.status != 200) return 'Invalid or expired OTP.';
      await _loadAccount(_pendingPhone, createIfMissing: true);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('captain_phone', _pendingPhone);
      return null;
    } catch (e) {
      return friendlyErrorMessage(
        e,
        fallback: 'OTP verification failed. Please check the code and try again.',
      );
    }
  }

  Future<void> _loadAccount(String phone, {bool createIfMissing = false}) async {
    var prof =
        await _db.from('profiles').select().eq('phone', phone).maybeSingle();
    if (prof == null && createIfMissing) {
      final refCode = 'GT${1000 + _random.nextInt(8999)}';
      prof = await _db
          .from('profiles')
          .insert({
            'phone': phone,
            'role': 'captain',
            'referral_code': refCode,
            'onboarding_stage': 'started',
          })
          .select()
          .single();
    }
    _profile = prof;
    if (_profile != null) {
      if (createIfMissing) {
        try {
          await _db.rpc('upsert_captain_kyc_step', params: {
            'p_profile_id': _profile!['id'],
            'p_phone': phone,
            'p_full_name': (_profile!['full_name'] ?? '').toString(),
            'p_dob': '',
            'p_city': '',
            'p_kyc_step': 'started',
          });
        } catch (_) {}
      }
      await refreshCaptainState();
      _startSyncLoop();
    }
    notifyListeners();
  }

  Future<void> saveKycCheckpoint({
    required String fullName,
    required String dob,
    required String city,
    required String kycStep,
    String? vehicleCategory,
  }) async {
    if (_profile == null) return;
    try {
      await _db.rpc('upsert_captain_kyc_step', params: {
        'p_profile_id': _profile!['id'],
        'p_phone': (_profile!['phone'] ?? '').toString(),
        'p_full_name': fullName.trim(),
        'p_dob': dob.trim(),
        'p_city': city.trim(),
        'p_kyc_step': kycStep,
        if (vehicleCategory != null && vehicleCategory.isNotEmpty)
          'p_vehicle_category': vehicleCategory,
      });
    } catch (_) {}
  }

  Future<String?> submitKycDocuments({
    required String fullName,
    required String dob,
    required String city,
    String fatherName = '',
    String policeStation = '',
    String district = '',
    String state = '',
    String villageArea = '',
    String pincode = '',
    bool selfDeclarationAccepted = true,
    required String vehicleCategory,
    required String vehicleModel,
    required String vehicleNumber,
    required String aadhaarNumber,
    required String dlNumber,
    required String rcNumber,
    required bool isLowSpeedEv,
    required String chassisNumber,
    required String referredByCode,
    required String accountHolderName,
    required String bankAccountNumber,
    required String ifscCode,
    required String bankName,
    required String bankBranch,
    required String upiId,
    required File profileFile,
    required File aadhaarFrontFile,
    required File aadhaarBackFile,
    File? dlFrontFile,
    File? dlBackFile,
    File? rcFrontFile,
    File? rcBackFile,
    File? pccFile,
    required File vehicleFile,
  }) async {
    if (_profile == null) return 'Login required.';
    if (isLowSpeedEv && vehicleCategory != 'bike') {
      return 'No-plate KYC is allowed ONLY for Low-Speed Electric Scooters.';
    }
    try {
      final cleanRef = referredByCode.trim().toUpperCase();
      await _db.from('profiles').update({
        'full_name': fullName.trim(),
        'role': 'captain',
        'onboarding_stage': 'kyc_submitted',
        if (state.trim().isNotEmpty) 'state': state.trim(),
        if (district.trim().isNotEmpty) 'district': district.trim(),
        if (city.trim().isNotEmpty) 'city': city.trim(),
        if (villageArea.trim().isNotEmpty) 'village_area': villageArea.trim(),
        if (pincode.trim().isNotEmpty) 'pincode': pincode.trim(),
        if (cleanRef.isNotEmpty && cleanRef != myReferralCode.toUpperCase())
          'referred_by_code': cleanRef,
      }).eq('id', _profile!['id']);

      final pid = _profile!['id'].toString();
      final ts = DateTime.now().millisecondsSinceEpoch;
      final profileUrl =
          await _uploadKycFile('$pid/profile_$ts.jpg', profileFile);
      final aadhaarUrl =
          await _uploadKycFile('$pid/aadhaar_front_$ts.jpg', aadhaarFrontFile);
      final aadhaarBackUrl =
          await _uploadKycFile('$pid/aadhaar_back_$ts.jpg', aadhaarBackFile);
      final dlUrl = dlFrontFile != null
          ? await _uploadKycFile('$pid/dl_front_$ts.jpg', dlFrontFile)
          : '';
      final dlBackUrl = dlBackFile != null
          ? await _uploadKycFile('$pid/dl_back_$ts.jpg', dlBackFile)
          : '';
      final rcUrl = rcFrontFile != null
          ? await _uploadKycFile('$pid/rc_front_$ts.jpg', rcFrontFile)
          : '';
      final rcBackUrl = rcBackFile != null
          ? await _uploadKycFile('$pid/rc_back_$ts.jpg', rcBackFile)
          : '';
      final pccUrl = pccFile != null
          ? await _uploadKycFile('$pid/pcc_$ts.jpg', pccFile)
          : '';
      final vehUrl = await _uploadKycFile('$pid/vehicle_$ts.jpg', vehicleFile);

      await _db.from('captains').upsert({
        'profile_id': pid,
        'dob': dob.trim(),
        'vehicle_category': vehicleCategory,
        'vehicle_model': vehicleModel.trim(),
        'vehicle_number':
            isLowSpeedEv ? 'EV-NO-PLATE' : vehicleNumber.trim().toUpperCase(),
        'is_low_speed_ev': isLowSpeedEv,
        'chassis_number': chassisNumber.trim().toUpperCase(),
        'city': city.trim(),
        'state': state.trim(),
        'district': district.trim(),
        'village_area': villageArea.trim(),
        'pincode': pincode.trim(),
        'father_name': fatherName.trim(),
        'police_station': policeStation.trim(),
        'pcc_doc_url': pccUrl,
        'self_declaration_accepted': selfDeclarationAccepted,
        'self_declaration_at': DateTime.now().toUtc().toIso8601String(),
        'bgv_status': pccUrl.isNotEmpty ? 'pcc_submitted' : 'self_declared',
        'aadhaar_number': aadhaarNumber.trim(),
        'dl_number': dlNumber.trim().toUpperCase(),
        'rc_number': isLowSpeedEv ? '' : rcNumber.trim().toUpperCase(),
        'account_holder_name': accountHolderName.trim(),
        'bank_account_number': bankAccountNumber.trim(),
        'ifsc_code': ifscCode.trim().toUpperCase(),
        'bank_name': bankName.trim(),
        'bank_branch': bankBranch.trim(),
        'upi_id': upiId.trim(),
        'profile_photo_url': profileUrl,
        'aadhaar_photo_url': aadhaarUrl,
        'aadhaar_back_url': aadhaarBackUrl,
        'dl_photo_url': dlUrl,
        'dl_back_url': dlBackUrl,
        'rc_photo_url': rcUrl,
        'rc_back_url': rcBackUrl,
        'vehicle_photo_url': vehUrl,
        'kyc_full_name': fullName.trim(),
        'kyc_dob': dob.trim(),
        'kyc_city': city.trim(),
        'kyc_step': 'submitted',
        'kyc_status': 'pending',
        'duty_status': 'offline',
      }, onConflict: 'profile_id');

      await refreshCaptainState();
      return null;
    } catch (e) {
      return friendlyErrorMessage(
        e,
        fallback: 'Could not upload documents. Please try again.',
      );
    }
  }

  Future<String?> submitVehicleChangeRequest({
    required String newCategory,
    required String newModel,
    required String newNumber,
    required String newRcNumber,
    required bool isLowSpeedEv,
    required String chassisNumber,
    File? rcFrontFile,
    File? rcBackFile,
    required File vehicleFile,
  }) async {
    if (_captain == null || _profile == null) return 'Captain profile missing.';
    if (isLowSpeedEv && newCategory != 'bike') {
      return 'No-plate registration is allowed ONLY for Low-Speed Electric Scooters.';
    }
    try {
      final pid = _profile!['id'].toString();
      final ts = DateTime.now().millisecondsSinceEpoch;
      final rcUrl = rcFrontFile != null
          ? await _uploadKycFile('$pid/vc_rc_front_$ts.jpg', rcFrontFile)
          : '';
      final rcBackUrl = rcBackFile != null
          ? await _uploadKycFile('$pid/vc_rc_back_$ts.jpg', rcBackFile)
          : '';
      final vehUrl =
          await _uploadKycFile('$pid/vc_vehicle_$ts.jpg', vehicleFile);

      await _db.from('vehicle_change_requests').insert({
        'captain_id': _captain!['id'],
        'new_category': newCategory,
        'new_model': newModel.trim(),
        'new_number':
            isLowSpeedEv ? 'EV-NO-PLATE' : newNumber.trim().toUpperCase(),
        'new_rc_number': isLowSpeedEv ? '' : newRcNumber.trim().toUpperCase(),
        'is_low_speed_ev': isLowSpeedEv,
        'chassis_number': chassisNumber.trim().toUpperCase(),
        'rc_front_url': rcUrl,
        'rc_back_url': rcBackUrl,
        'vehicle_photo_url': vehUrl,
        'status': 'pending',
      });
      await refreshCaptainState();
      return null;
    } catch (e) {
      return friendlyErrorMessage(
        e,
        fallback: 'Could not submit vehicle change request. Please try again.',
      );
    }
  }

  Future<Map<String, String>?> verifyIfsc(String rawIfsc) async {
    final clean = rawIfsc.trim().toUpperCase();
    if (!RegExp(r'^[A-Z]{4}0[A-Z0-9]{6}$').hasMatch(clean)) return null;
    try {
      final res = await http
          .get(Uri.parse('https://ifsc.razorpay.com/$clean'))
          .timeout(const Duration(seconds: 7));
      if (res.statusCode != 200) return null;
      final data = jsonDecode(res.body) as Map<String, dynamic>;
      return {
        'bank': (data['BANK'] ?? '').toString(),
        'branch': (data['BRANCH'] ?? '').toString(),
        'city': (data['CITY'] ?? '').toString(),
      };
    } catch (_) {
      return null;
    }
  }

  Future<String> _uploadKycFile(String path, File file) async {
    await _db.storage.from('kyc-documents').upload(
          path,
          file,
          fileOptions: const FileOptions(upsert: true),
        );
    return _db.storage.from('kyc-documents').getPublicUrl(path);
  }

  Future<void> refreshCaptainState() async {
    if (_profile == null) return;
    final prof = await _db
        .from('profiles')
        .select()
        .eq('id', _profile!['id'])
        .maybeSingle();
    if (prof != null) _profile = prof;

    final cap = await _db
        .from('captains')
        .select()
        .eq('profile_id', _profile!['id'])
        .maybeSingle();
    _captain = cap;

    final settings =
        await _db.from('app_settings').select().eq('id', 1).maybeSingle();
    if (settings != null) {
      _companyUpiId = (settings['company_upi_id'] ?? '').toString();
      _minWalletReserve =
          (settings['min_captain_wallet'] as num? ?? 0).toInt();
      _creditLimit =
          (settings['captain_credit_limit'] as num? ?? 100).toInt();
      _referralBonusAmount =
          (settings['captain_referral_bonus'] as num? ?? 100).toInt();
      _referralRequiredRides =
          (settings['referral_required_rides'] as num? ?? 2).toInt();
      _latestVersion =
          (settings['captain_latest_version'] ?? AppConfig.appVersionName)
              .toString();
      _latestVersionCode = (settings['captain_min_version_code'] as num? ??
              AppConfig.appVersionCode)
          .toInt();
      _apkUrl = (settings['captain_apk_url'] ?? '').toString();
      _playStoreUrl = (settings['captain_play_store_url'] ?? '').toString();
      _releaseNotes = (settings['captain_release_notes'] ?? '').toString();
      _supportEmail =
          (settings['support_email'] ?? 'support@goturant.dpdns.org')
              .toString();
      _supportPhone = (settings['support_phone'] ?? '+919236780472').toString();
      _officeAddress = (settings['office_address'] ??
              'Faridapur, Kasolar, Kanpur Dehat, 209715, Uttar Pradesh')
          .toString();
      _activePaymentGateway =
          (settings['active_payment_gateway'] ?? 'manual').toString();
      _surgeEnabled = settings['surge_enabled'] == true;
      _maxSurgeMultiplier =
          (settings['max_surge_multiplier'] as num? ?? 1.5).toDouble();
      _mapplsEnabled = settings['mappls_enabled'] == true;
      _aiAssistantEnabled = settings['ai_assistant_enabled'] != false;
      _waitingFreeMinutes =
          (settings['waiting_free_minutes'] as num? ?? 3).toInt();
      _waitingChargePerMin =
          (settings['waiting_charge_per_min'] as num? ?? 2).toInt();
    }

    try {
      final regRows = await _db
          .from('service_regions')
          .select()
          .eq('active', true);
      _serviceRegions = List<Map<String, dynamic>>.from(regRows as List);
    } catch (_) {}

    try {
      final since = DateTime.now().subtract(const Duration(hours: 24)).toIso8601String();
      final txRows = await _db
          .from('payment_transactions')
          .select()
          .eq('profile_id', _profile!['id'])
          .eq('purpose', 'captain_wallet_recharge')
          .eq('status', 'created')
          .gte('created_at', since)
          .order('created_at', ascending: false)
          .limit(5);
      _pendingOnlineRecharges = List<Map<String, dynamic>>.from(txRows as List);
    } catch (_) {}

    if (_captain != null) {
      try {
        final pricing = await _db
            .from('pricing_rules')
            .select()
            .eq('vehicle_category', _captain!['vehicle_category'])
            .maybeSingle();
        if (pricing != null) {
          _perKmRate = (pricing['per_km_rate'] as num? ?? 12).toDouble();
          _commissionPercent =
              (pricing['commission_percent'] as num? ?? 12).toInt();
          _dailyPassPrice =
              (pricing['daily_pass_price'] as num? ?? 29).toInt();
          _maxPickupRadiusKm =
              (pricing['max_pickup_radius_km'] as num? ?? 5.0).toDouble();
        }
      } catch (_) {}
      await _refreshRidesAndPayouts();
      await _syncBackgroundService();
    }
    notifyListeners();
  }

  Future<void> _syncBackgroundService() async {
    if (_captain == null || _profile == null || !_backendConfigured) return;
    if (isApproved && (isOnDutyFree || isOnRide)) {
      await NativeBridgeService.startBackgroundMonitor(
        supabaseUrl: _supabaseUrl,
        supabaseKey: _supabaseAnonKey,
        role: 'captain',
        entityId: _captain!['id'].toString(),
        profileId: _profile!['id'].toString(),
        vehicleCategory: eligibleCategoriesForCaptain.join(','),
        lat: _currentLocation.latitude,
        lng: _currentLocation.longitude,
        maxRadiusKm: _maxPickupRadiusKm,
      );
    } else {
      await NativeBridgeService.stopBackgroundMonitor();
    }
  }

  Future<void> _updateLiveGps({bool userInitiated = false}) async {
    if (_gpsUpdating) return;
    _gpsUpdating = true;
    if (userInitiated) {
      _gpsBannerDismissed = false;
    }
    try {
      final serviceOn = await Geolocator.isLocationServiceEnabled();
      _gpsDisabled = !serviceOn;
      if (!serviceOn) {
        notifyListeners();
        return;
      }
      final perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied ||
          perm == LocationPermission.deniedForever) {
        notifyListeners();
        return;
      }
      final lastPos = await Geolocator.getLastKnownPosition();
      if (lastPos != null) {
        _currentLocation = LatLng(lastPos.latitude, lastPos.longitude);
        notifyListeners();
      }
      Position? pos;
      final allowPlayServicesPrompt =
          !_useNativeLocationManager && (!_triedPlayServicesAccuracyOnce || userInitiated);
      if (allowPlayServicesPrompt) {
        _triedPlayServicesAccuracyOnce = true;
        _lastAccuracyPromptAt = DateTime.now();
        try {
          pos = await Geolocator.getCurrentPosition(
            locationSettings: _gpsSettings(
              highAccuracy: true,
              timeLimit: const Duration(seconds: 12),
            ),
          );
        } catch (_) {
          _useNativeLocationManager = true;
        }
      }
      if (pos == null) {
        pos = await Geolocator.getCurrentPosition(
          locationSettings: _gpsSettings(
            highAccuracy: false,
            timeLimit: const Duration(seconds: 10),
          ),
        );
      }
      _gpsDisabled = false;
      final nextPos = LatLng(pos.latitude, pos.longitude);
      if (_activeTrip != null && _activeTrip!['status'] == 'started') {
        final tripId = _activeTrip!['id'].toString();
        if (_trackedRideId != tripId) {
          _trackedRideId = tripId;
          _trackedRideKm = 0;
          _lastTrackedPoint = nextPos;
        } else if (_lastTrackedPoint != null) {
          final delta = OsmService.haversineKm(_lastTrackedPoint!, nextPos);
          if (delta >= 0.02 && delta <= 5.0) {
            _trackedRideKm += delta;
            _lastTrackedPoint = nextPos;
          }
        }
      }
      _currentLocation = nextPos;
      if (_captain != null && dutyStatus != 'offline') {
        try {
          await _db.rpc('sync_captain_heartbeat', params: {
            'p_captain_id': _captain!['id'],
            'p_lat': pos.latitude,
            'p_lng': pos.longitude,
          });
        } catch (_) {
          final nowUtc = DateTime.now().toUtc().toIso8601String();
          await _db.from('captains').update({
            'current_lat': pos.latitude,
            'current_lng': pos.longitude,
            'last_online_at': nowUtc,
            'updated_at': nowUtc,
          }).eq('id', _captain!['id']);
        }
      }
    } catch (_) {
      if (_captain != null && dutyStatus != 'offline') {
        try {
          await _db.rpc('sync_captain_heartbeat', params: {
            'p_captain_id': _captain!['id'],
            'p_lat': _currentLocation.latitude,
            'p_lng': _currentLocation.longitude,
          });
        } catch (_) {}
      }
    } finally {
      _gpsUpdating = false;
    }
  }

  void _startSyncLoop() {
    _syncTimer?.cancel();
    _syncTimer = Timer.periodic(const Duration(seconds: 4), (_) async {
      if (_captain == null || !_backendConfigured) return;
      await _updateLiveGps();
      await _refreshRidesAndPayouts();
      await _checkBroadcastNotifications();
      unawaited(_refreshCurrentGeoDetails());
    });
  }

  Future<void> _checkBroadcastNotifications() async {
    if (_profile == null || !_backendConfigured) return;
    try {
      final rows = await _db
          .from('broadcast_notifications')
          .select()
          .inFilter('target_role', [
            'all',
            'captain',
            'on_duty_captains',
            'inactive_captains',
            'single'
          ])
          .order('created_at', ascending: false)
          .limit(3);
      if ((rows as List).isEmpty) return;
      final first = Map<String, dynamic>.from(rows.first as Map);
      final createdAt = (first['created_at'] ?? '').toString();
      if (createdAt.isEmpty || createdAt == _lastBroadcastIso) return;
      final isFirst = _lastBroadcastIso.isEmpty;
      _lastBroadcastIso = createdAt;
      if (isFirst) return;
      if (first['target_role'] == 'single' &&
          first['target_profile_id']?.toString() != _profile!['id'].toString()) {
        return;
      }
      await NativeBridgeService.showBigBroadcast(
        title: (first['title'] ?? 'GoTurant Captain').toString(),
        body: (first['body'] ?? '').toString(),
      );
    } catch (_) {}
  }

  Future<void> _startRingAlert() async {
    if (_isAlertRinging) return;
    _isAlertRinging = true;
    notifyListeners();
    try {
      await _alertPlayer.setReleaseMode(ReleaseMode.loop);
      await _alertPlayer.play(AssetSource('sounds/ride_alert.wav'));
    } catch (_) {
      SystemSound.play(SystemSoundType.alert);
    }
    _hapticTimer?.cancel();
    HapticFeedback.heavyImpact();
    _hapticTimer = Timer.periodic(const Duration(seconds: 2), (_) {
      if (_isAlertRinging) HapticFeedback.heavyImpact();
    });
  }

  Future<void> stopRideAlertSound() async {
    _hapticTimer?.cancel();
    if (_isAlertRinging) {
      _isAlertRinging = false;
      try {
        await _alertPlayer.stop();
      } catch (_) {}
      notifyListeners();
    }
  }

  Future<void> toggleAutoAcceptRides(bool enabled) async {
    _autoAcceptRides = enabled;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('cap_auto_accept', enabled);
    notifyListeners();
  }

  Future<void> _refreshRidesAndPayouts() async {
    if (_captain == null || _verifyingOtp || _completingTrip) return;
    final capId = _captain!['id'];
    final cat = _captain!['vehicle_category'];

    final activeRows = await _db
        .from('rides')
        .select('*, profiles:passenger_id(full_name, phone)')
        .eq('captain_id', capId)
        .inFilter('status', ['accepted', 'arriving', 'started'])
        .limit(1);

    if ((activeRows as List).isNotEmpty) {
      _activeTrip = activeRows.first as Map<String, dynamic>;
      _pendingRides = [];
      final tripId = _activeTrip!['id'].toString();
      final tripStatus = (_activeTrip!['status'] ?? '').toString();
      if (tripStatus == 'arriving') {
        if (_arrivingTripId != tripId) {
          _arrivingTripId = tripId;
          _arrivingStartedAt = DateTime.now();
        }
      } else {
        _arrivingTripId = '';
        _arrivingStartedAt = null;
      }
      if (_activeTrip!['status'] == 'started' &&
          _trackedRideId != _activeTrip!['id'].toString()) {
        _trackedRideId = _activeTrip!['id'].toString();
        _trackedRideKm = 0;
        _lastTrackedPoint = _currentLocation;
      }
      final targetLatLng = _activeTrip!['status'] == 'started'
          ? LatLng(
              (_activeTrip!['drop_lat'] as num).toDouble(),
              (_activeTrip!['drop_lng'] as num).toDouble(),
            )
          : LatLng(
              (_activeTrip!['pickup_lat'] as num).toDouble(),
              (_activeTrip!['pickup_lng'] as num).toDouble(),
            );
      final routeKey = '$tripId:$tripStatus';
      final shouldFetchRoute = _navRoute.length < 2 ||
          _lastNavRouteKey != routeKey ||
          _lastNavRouteFrom == null ||
          OsmService.haversineKm(_lastNavRouteFrom!, _currentLocation) >= 0.08 ||
          _lastNavRouteAt == null ||
          DateTime.now().difference(_lastNavRouteAt!).inSeconds >= 12;
      if (shouldFetchRoute) {
        final fetchedRoute = await OsmService.fetchRoadRoute(
          _currentLocation,
          targetLatLng,
          supabaseClient: _db,
          mapplsEnabled: _mapplsEnabled,
        );
        if (fetchedRoute.length >= 2) {
          _navRoute = fetchedRoute;
          _lastNavRouteKey = routeKey;
          _lastNavRouteFrom = _currentLocation;
          _lastNavRouteAt = DateTime.now();
        }
      }
    } else {
      _activeTrip = null;
      _arrivingTripId = '';
      _arrivingStartedAt = null;
      _navRoute = [];
      _lastNavRouteKey = '';
      _lastNavRouteFrom = null;
      _lastNavRouteAt = null;
      if (_captain != null && _captain!['duty_status'] == 'on_ride') {
        try {
          await _db
              .from('captains')
              .update({'duty_status': 'free'})
              .eq('id', _captain!['id']);
          _captain!['duty_status'] = 'free';
        } catch (_) {}
      }
      if (_awaitingPaymentTrip != null) {
        try {
          final paidCheck = await _db
              .from('rides')
              .select('payment_status, accounting_settled')
              .eq('id', _awaitingPaymentTrip!['id'])
              .maybeSingle();
          if (paidCheck != null &&
              (paidCheck['payment_status'] == 'paid' ||
                  paidCheck['accounting_settled'] == true)) {
            _awaitingPaymentTrip = null;
          }
        } catch (_) {}
      }
      if (_awaitingPaymentTrip == null) {
        try {
          final cutoffIso = DateTime.now()
              .toUtc()
              .subtract(const Duration(hours: 48))
              .toIso8601String();
          final unpaidRows = await _db
              .from('rides')
              .select('*, profiles:passenger_id(full_name, phone)')
              .eq('captain_id', capId)
              .eq('status', 'completed')
              .neq('payment_method', 'cash')
              .eq('payment_status', 'pending')
              .eq('accounting_settled', false)
              .gte('created_at', cutoffIso)
              .order('completed_at', ascending: false)
              .limit(1);
          if ((unpaidRows as List).isNotEmpty) {
            _awaitingPaymentTrip =
                Map<String, dynamic>.from(unpaidRows.first as Map);
          }
        } catch (_) {}
      }
      if (isApproved && isOnDutyFree) {
        final waiting = await _db
            .from('rides')
            .select()
            .eq('status', 'searching')
            .inFilter('vehicle_category', eligibleCategoriesForCaptain)
            .order('created_at', ascending: true);

        final homeLat = (_captain?['home_lat'] as num?)?.toDouble();
        final homeLng = (_captain?['home_lng'] as num?)?.toDouble();
        final gwActive = gharWapsiMode && homeLat != null && homeLng != null;

        final list = List<Map<String, dynamic>>.from(waiting as List).where((r) {
          final rid = r['id'].toString();
          if (_rejectedRideIds.contains(rid)) return false;
          // Ignore orphaned searching rides older than 120 seconds
          final createdRaw = r['created_at']?.toString();
          final createdDt = createdRaw != null ? DateTime.tryParse(createdRaw)?.toUtc() : null;
          if (createdDt != null &&
              DateTime.now().toUtc().difference(createdDt).inSeconds > 120) {
            return false;
          }
          final dbRejected = (r['rejected_captain_ids'] as List? ?? []);
          if (dbRejected.any((e) => e.toString() == capId.toString())) {
            return false;
          }
          // Sequential Dispatch: honor offered_captain_id if set and offer hasn't expired
          final offeredCap = (r['offered_captain_id'] ?? '').toString();
          final expRaw = r['offer_expires_at']?.toString();
          final expDt = expRaw != null ? DateTime.tryParse(expRaw) : null;
          if (offeredCap.isNotEmpty &&
              offeredCap != capId.toString() &&
              expDt != null &&
              expDt.isAfter(DateTime.now())) {
            return false;
          }
          final pLat = (r['pickup_lat'] as num).toDouble();
          final pLng = (r['pickup_lng'] as num).toDouble();
          final pDist = OsmService.haversineKm(_currentLocation, LatLng(pLat, pLng));
          if (pDist > _maxPickupRadiusKm + 0.5) return false;

          if (gwActive) {
            final dropPt = LatLng(
              (r['drop_lat'] as num).toDouble(),
              (r['drop_lng'] as num).toDouble(),
            );
            final homePt = LatLng(homeLat, homeLng);
            if (OsmService.haversineKm(dropPt, homePt) >
                OsmService.haversineKm(_currentLocation, homePt) + 2.5) {
              return false;
            }
          }
          return true;
        }).toList();

        list.sort((a, b) {
          final da = OsmService.haversineKm(
            _currentLocation,
            LatLng((a['pickup_lat'] as num).toDouble(),
                (a['pickup_lng'] as num).toDouble()),
          );
          final db = OsmService.haversineKm(
            _currentLocation,
            LatLng((b['pickup_lat'] as num).toDouble(),
                (b['pickup_lng'] as num).toDouble()),
          );
          return da.compareTo(db);
        });
        _pendingRides = list;
        for (final r in list) {
          _offerSeenAt.putIfAbsent(r['id'].toString(), () => DateTime.now());
        }
        if (_autoAcceptRides && list.isNotEmpty && !_acceptingRide) {
          final offeredToMe = list.cast<Map<String, dynamic>?>().firstWhere(
                (r) => (r?['offered_captain_id'] ?? '').toString() == capId.toString(),
                orElse: () => null,
              );
          if (offeredToMe != null) {
            unawaited(acceptRide(offeredToMe['id'].toString()));
          }
        }
        final newRides = list
            .where((r) => !_alertedRideIds.contains('${r['id']}:${r['offer_expires_at'] ?? ''}'))
            .toList();
        if (newRides.isNotEmpty) {
          for (final r in list) {
            _alertedRideIds.add('${r['id']}:${r['offer_expires_at'] ?? ''}');
          }
          unawaited(_startRingAlert());
          if (_hindiVoiceEnabled) {
            final top = newRides.first;
            final pKm = OsmService.haversineKm(
              _currentLocation,
              LatLng((top['pickup_lat'] as num).toDouble(),
                  (top['pickup_lng'] as num).toDouble()),
            );
            final isParcel = top['booking_type'] == 'parcel';
            final spoken =
                'Naya GoTurant ${isParcel ? "parcel " : ""}order! ${top['final_fare']} rupaye, pickup $pKm kilometer.';
            unawaited(NativeBridgeService.speakHindi(spoken));
          }
        } else if (list.isEmpty) {
          unawaited(stopRideAlertSound());
        }
      } else {
        _pendingRides = [];
        unawaited(stopRideAlertSound());
      }
    }

    final payRows = await _db
        .from('payout_requests')
        .select()
        .eq('captain_id', capId)
        .order('created_at', ascending: false);
    _payouts = List<Map<String, dynamic>>.from(payRows as List);

    final oneYearAgo =
        DateTime.now().subtract(const Duration(days: 365)).toIso8601String();
    final histRows = await _db
        .from('rides')
        .select('*, profiles:passenger_id(full_name, phone)')
        .eq('captain_id', capId)
        .inFilter('status', ['completed', 'cancelled'])
        .gte('created_at', oneYearAgo)
        .order('created_at', ascending: false)
        .limit(200);
    _rideHistory = List<Map<String, dynamic>>.from(histRows as List);

    try {
      final vcRows = await _db
          .from('vehicle_change_requests')
          .select()
          .eq('captain_id', capId)
          .order('created_at', ascending: false)
          .limit(10);
      _vehicleChanges = List<Map<String, dynamic>>.from(vcRows as List);

      final topups = await _db
          .from('wallet_topup_requests')
          .select()
          .eq('profile_id', _profile!['id'])
          .order('created_at', ascending: false)
          .limit(10);
      _topupRequests = List<Map<String, dynamic>>.from(topups as List);

      final inc = await _db
          .from('incentive_transactions')
          .select()
          .eq('captain_id', capId)
          .order('created_at', ascending: false)
          .limit(20);
      _incentiveTxns = List<Map<String, dynamic>>.from(inc as List);
      try {
        final vCat = (_captain?['vehicle_category'] ?? 'bike').toString();
        final campRows = await _db
            .from('incentive_campaigns')
            .select()
            .eq('is_active', true)
            .order('created_at', ascending: false);
        _activeCampaigns = List<Map<String, dynamic>>.from(campRows as List)
            .where((c) {
              final vc = (c['vehicle_category'] ?? 'all').toString();
              return vc == 'all' || vc == vCat;
            })
            .toList();
      } catch (_) {}
      try {
        final ledger = await _db
            .from('captain_wallet_transactions')
            .select()
            .eq('captain_id', capId)
            .order('created_at', ascending: false)
            .limit(80);
        _walletLedger = List<Map<String, dynamic>>.from(ledger as List);
      } catch (_) {}

      final popPlaces = await _db
          .from('local_places')
          .select()
          .eq('is_popular', true)
          .limit(8);
      _demandZones = List<Map<String, dynamic>>.from(popPlaces as List);
    } catch (_) {}

    notifyListeners();
  }

  Future<String?> setGharWapsiMode({
    required bool enabled,
    double? lat,
    double? lng,
    String? address,
  }) async {
    if (_captain == null) return 'Captain missing.';
    await _db.from('captains').update({
      'ghar_wapsi_mode': enabled,
      if (lat != null) 'home_lat': lat,
      if (lng != null) 'home_lng': lng,
      if (address != null) 'home_address': address,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    }).eq('id', _captain!['id']);
    await refreshCaptainState();
    return null;
  }

  Future<void> toggleAllowLowerCabTiers(bool enabled) async {
    if (_captain == null) return;
    await _db.from('captains').update({
      'allow_lower_cab_tiers': enabled,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    }).eq('id', _captain!['id']);
    await refreshCaptainState();
  }

  Future<void> _refreshCurrentGeoDetails({bool force = false}) async {
    final now = DateTime.now();
    if (!force &&
        _lastGeoLookupAt != null &&
        now.difference(_lastGeoLookupAt!).inSeconds < 120) {
      return;
    }
    _lastGeoLookupAt = now;
    try {
      final geo = await OsmService.reverseGeocodeDetails(_currentLocation);
      if ((geo['state'] ?? '').isNotEmpty || (geo['city'] ?? '').isNotEmpty) {
        _currentGeoDetails = geo;
        if (_captain != null) {
          unawaited(_db.from('captains').update({
            if ((geo['state'] ?? '').isNotEmpty) 'state': geo['state'],
            if ((geo['district'] ?? '').isNotEmpty) 'district': geo['district'],
            if ((geo['villageArea'] ?? '').isNotEmpty) 'village_area': geo['villageArea'],
            if ((geo['pincode'] ?? '').isNotEmpty) 'pincode': geo['pincode'],
          }).eq('id', _captain!['id']));
        }
        if (_profile != null) {
          unawaited(_db.from('profiles').update({
            if ((geo['state'] ?? '').isNotEmpty) 'state': geo['state'],
            if ((geo['district'] ?? '').isNotEmpty) 'district': geo['district'],
            if ((geo['city'] ?? '').isNotEmpty) 'city': geo['city'],
            if ((geo['villageArea'] ?? '').isNotEmpty) 'village_area': geo['villageArea'],
            if ((geo['pincode'] ?? '').isNotEmpty) 'pincode': geo['pincode'],
          }).eq('id', _profile!['id']));
        }
      }
    } catch (_) {}
  }

  /// Checks whether coordinates or regional fields match a government/admin ban rule.
  String? checkLocationRestriction(
    double lat,
    double lng, {
    Map<String, String>? geoDetails,
  }) {
    final g = geoDetails ?? _currentGeoDetails;
    final state = (g['state'] ?? (_captain?['state'] ?? '')).toString().trim().toLowerCase();
    final district = (g['district'] ?? (_captain?['district'] ?? '')).toString().trim().toLowerCase();
    final city = (g['city'] ?? (_captain?['city'] ?? '')).toString().trim().toLowerCase();
    final village = (g['villageArea'] ?? (_captain?['village_area'] ?? '')).toString().trim().toLowerCase();
    final pincode = (g['pincode'] ?? (_captain?['pincode'] ?? '')).toString().trim().toLowerCase();

    for (final rule in _serviceRegions) {
      if (rule['active'] == false || rule['is_allowed'] != false) continue;
      final appliesTo = (rule['applies_to'] ?? 'all').toString().toLowerCase();
      if (appliesTo != 'all' && appliesTo != 'captain') continue;

      final rLat = (rule['lat'] as num?)?.toDouble();
      final rLng = (rule['lng'] as num?)?.toDouble();
      final rKm = (rule['radius_km'] as num?)?.toDouble();
      bool matched = false;
      if (rLat != null && rLng != null && rKm != null && rKm > 0) {
        if (OsmService.haversineKm(LatLng(lat, lng), LatLng(rLat, rLng)) <= rKm) {
          matched = true;
        }
      }
      final rPin = (rule['pincode'] ?? '').toString().trim().toLowerCase();
      final rVil = (rule['village_area'] ?? '').toString().trim().toLowerCase();
      final rCity = (rule['city'] ?? '').toString().trim().toLowerCase();
      final rDist = (rule['district'] ?? '').toString().trim().toLowerCase();
      final rState = (rule['state'] ?? '').toString().trim().toLowerCase();

      if (!matched && rPin.isNotEmpty && pincode == rPin) matched = true;
      if (!matched && rVil.isNotEmpty && (village == rVil || village.contains(rVil))) matched = true;
      if (!matched && rCity.isNotEmpty && (city == rCity || village == rCity || district == rCity)) matched = true;
      if (!matched && rDist.isNotEmpty && district == rDist) matched = true;
      if (!matched && rState.isNotEmpty && state == rState) matched = true;

      if (matched) {
        final reason = (rule['ban_reason'] ?? '').toString().trim();
        return reason.isNotEmpty
            ? reason
            : 'GoTurant operations are temporarily suspended in this area.';
      }
    }
    return null;
  }

  /// Toggles ON DUTY (free) <-> OFFLINE. Allows duty from ₹0 down to -creditLimit unless Daily Pass active.
  Future<String?> toggleDuty(bool goOnline) async {
    if (_captain == null) return 'Complete your profile verification first.';
    if (!isApproved) return 'Your profile verification is pending approval.';
    if (_activeTrip != null) return 'Finish your active trip before going offline.';

    if (goOnline) {
      if (isSuspended) {
        final untilLocal = blockedUntil!.toLocal();
        final hh = untilLocal.hour.toString().padLeft(2, '0');
        final mm = untilLocal.minute.toString().padLeft(2, '0');
        return 'Account on temporary cooldown until ${untilLocal.day}/${untilLocal.month} $hh:$mm. ${blockReason.isNotEmpty ? blockReason : 'Contact Office Support.'}';
      }
      await _refreshCurrentGeoDetails(force: _currentGeoDetails.isEmpty);
      final banMsg = checkLocationRestriction(
        _currentLocation.latitude,
        _currentLocation.longitude,
      );
      if (banMsg != null) {
        return 'Service Restricted in Area: $banMsg';
      }
      final wallet = (_captain!['prepaid_wallet'] as num? ?? 0).toInt();
      if (wallet < -_creditLimit && !_hasActiveDailyPass()) {
        return 'Credit limit exceeded (Wallet: ₹$wallet, Limit: -₹$_creditLimit). Recharge via UPI or activate Daily Pass to go ON DUTY.';
      }
    }

    final nextStatus = goOnline ? 'free' : 'offline';
    final nowUtc = DateTime.now().toUtc().toIso8601String();
    await _db.from('captains').update({
      'duty_status': nextStatus,
      if (goOnline) 'last_online_at': nowUtc,
      'updated_at': nowUtc,
    }).eq('id', _captain!['id']);
    await refreshCaptainState();
    return null;
  }

  bool _hasActiveDailyPass() {
    final raw = _captain?['daily_pass_expiry'];
    final dt = raw != null ? DateTime.tryParse(raw.toString()) : null;
    if (dt != null && dt.isAfter(DateTime.now())) return true;
    return hasZeroCommissionStreakPass;
  }

  Future<String?> acceptRide(String rideId) async {
    if (_captain == null) return 'Captain profile missing.';
    if (_acceptingRide) return null;
    _acceptingRide = true;
    notifyListeners();
    try {
      await stopRideAlertSound();
      final accepted = await _db.rpc('accept_ride_atomic', params: {
        'p_ride_id': rideId,
        'p_captain_id': _captain!['id'],
      });
      if (accepted != true) {
        await refreshCaptainState();
        return 'Ride was already accepted or you are not ON DUTY & FREE.';
      }
      _offerSeenAt.remove(rideId);
      await refreshCaptainState();
      return null;
    } finally {
      _acceptingRide = false;
      notifyListeners();
    }
  }

  Future<void> expireTimedOutOffer(String rideId) async {
    _offerSeenAt.remove(rideId);
    await rejectRide(rideId);
  }

  Future<void> rejectRide(String rideId) async {
    _rejectedRideIds.add(rideId);
    _pendingRides.removeWhere((r) => r['id'].toString() == rideId);
    if (_pendingRides.isEmpty) {
      await stopRideAlertSound();
    }
    notifyListeners();
    if (_captain != null) {
      try {
        await _db.rpc('dispatch_assign_next_captain', params: {
          'p_ride_id': rideId,
          'p_reject_captain_id': _captain!['id'],
        });
      } catch (_) {}
    }
  }

  Future<void> markArriving(String rideId) async {
    await _db.from('rides').update({
      'status': 'arriving',
      'captain_arrived_at': DateTime.now().toUtc().toIso8601String(),
    }).eq('id', rideId);
    await refreshCaptainState();
  }

  Future<String?> verifyOtpAndStart(String rideId, String enteredOtp) async {
    if (_activeTrip == null) return 'No active trip found.';
    final cleanEntered = enteredOtp.replaceAll(RegExp(r'\D'), '');
    if (cleanEntered.length != 4) {
      return 'Enter valid 4-digit OTP.';
    }
    if (_verifyingOtp) return 'Verifying OTP, please wait...';
    _verifyingOtp = true;
    notifyListeners();
    try {
      var expected = (_activeTrip!['otp'] ?? '').toString().replaceAll(RegExp(r'\D'), '');
      if (expected.isEmpty || expected != cleanEntered) {
        final fresh = await _db
            .from('rides')
            .select('id, otp, drop_otp, status')
            .eq('id', rideId)
            .maybeSingle();
        if (fresh == null) {
          return 'Ride record not found or was cancelled.';
        }
        final freshStatus = (fresh['status'] ?? '').toString();
        if (freshStatus == 'started') {
          _activeTrip = {..._activeTrip!, 'status': 'started'};
          return null;
        }
        if (freshStatus == 'cancelled' || freshStatus == 'completed') {
          await refreshCaptainState();
          return 'Ride is already $freshStatus.';
        }
        expected = (fresh['otp'] ?? '').toString().replaceAll(RegExp(r'\D'), '');
      }
      if (expected.isNotEmpty && expected != cleanEntered) {
        return 'Incorrect 4-digit OTP. Ask passenger to read Pickup OTP again.';
      }

      _trackedRideId = rideId;
      _trackedRideKm = 0;
      _lastTrackedPoint = _currentLocation;
      final nowIso = DateTime.now().toUtc().toIso8601String();
      final updated = await _db
          .from('rides')
          .update({
            'status': 'started',
            'pickup_verified_at': nowIso,
          })
          .eq('id', rideId)
          .select('id, status')
          .maybeSingle();
      if (updated == null) {
        return 'Ride could not be started (may have been cancelled).';
      }
      final dropLat = (_activeTrip!['drop_lat'] as num?)?.toDouble();
      final dropLng = (_activeTrip!['drop_lng'] as num?)?.toDouble();
      _activeTrip = {
        ..._activeTrip!,
        'status': 'started',
        'pickup_verified_at': nowIso,
      };
      _lastNavRouteKey = '$rideId:started';
      if (dropLat != null && dropLng != null) {
        unawaited(
          OsmService.fetchRoadRoute(
            _currentLocation,
            LatLng(dropLat, dropLng),
            supabaseClient: _db,
            mapplsEnabled: _mapplsEnabled,
          ).then((route) {
            if (route.length >= 2) {
              _navRoute = route;
              _lastNavRouteFrom = _currentLocation;
              _lastNavRouteAt = DateTime.now();
              notifyListeners();
            }
          }).catchError((_) {}),
        );
      }
      notifyListeners();
      return null;
    } catch (e) {
      return friendlyErrorMessage(
        e,
        fallback: 'Could not verify OTP right now. Please try again.',
      );
    } finally {
      _verifyingOtp = false;
      notifyListeners();
    }
  }

  /// Option A Smart Drop Verification: within 350m of Drop -> completes directly; otherwise needs Drop PIN.
  bool isNearDropPoint(Map<String, dynamic> trip) {
    final dropPt = LatLng(
      (trip['drop_lat'] as num).toDouble(),
      (trip['drop_lng'] as num).toDouble(),
    );
    return OsmService.haversineKm(_currentLocation, dropPt) <= 0.35;
  }

  Future<String?> completeWithDropPin(String enteredPin) async {
    if (_activeTrip == null) return 'No active trip.';
    if (_completingTrip) return 'Completing ride, please wait...';
    final expected = (_activeTrip!['drop_otp'] ?? '').toString().trim();
    if (expected.isNotEmpty && enteredPin.trim() != expected) {
      return 'Incorrect Smart Drop PIN from Passenger app.';
    }
    try {
      await completeActiveTrip();
      return null;
    } catch (e) {
      return friendlyErrorMessage(
        e,
        fallback: 'Could not complete ride. Please try again.',
      );
    }
  }

  Future<void> completeActiveTrip() async {
    if (_activeTrip == null || _captain == null || _completingTrip) return;
    _completingTrip = true;
    notifyListeners();
    try {
      final ride = _activeTrip!;
      final bookedKm = (ride['distance_km'] as num? ?? 0).toDouble();
      final pickupPoint = LatLng(
        (ride['pickup_lat'] as num).toDouble(),
        (ride['pickup_lng'] as num).toDouble(),
      );
      final pickupToEndKm = OsmService.haversineKm(pickupPoint, _currentLocation);
      final rawActualKm =
          math.max(_trackedRideKm > 0 ? _trackedRideKm : bookedKm, pickupToEndKm);
      final actualKm = double.parse(rawActualKm.toStringAsFixed(2));
      final overKm = actualKm > (bookedKm + 0.25)
          ? double.parse((actualKm - bookedKm).toStringAsFixed(2))
          : 0.0;
      final extraKmFare = overKm > 0 ? (overKm * _perKmRate).round() : 0;

      int waitingFare = 0;
      final arrivedIso = (ride['captain_arrived_at'] ?? '').toString();
      final verifiedIso = (ride['pickup_verified_at'] ?? '').toString();
      final arrivedAt = arrivedIso.isNotEmpty
          ? DateTime.tryParse(arrivedIso)
          : _arrivingStartedAt;
      final verifiedAt = verifiedIso.isNotEmpty
          ? DateTime.tryParse(verifiedIso)
          : null;
      if (arrivedAt != null && verifiedAt != null && _waitingChargePerMin > 0) {
        final waitedMins = (verifiedAt.difference(arrivedAt).inSeconds / 60.0).floor();
        final billableWait = math.max(0, waitedMins - _waitingFreeMinutes);
        waitingFare = billableWait * _waitingChargePerMin;
      }
      final nightFare = (ride['night_fare'] as num? ?? 0).toInt();

      final baseFinalFare = (ride['final_fare'] as num).toInt();
      final updatedFinalFare = baseFinalFare + extraKmFare + waitingFare;
      final updatedCommission = (extraKmFare > 0 || waitingFare > 0)
          ? ((updatedFinalFare * _commissionPercent) / 100).round()
          : (ride['commission_amount'] as num? ?? 0).toInt();

      // Online payment through Company UPI / Passenger Wallet credits Captain Withdrawable Wallet.
      // Cash rides add ONLY to Total Earnings & deduct Commission from Captain Wallet.
      final payMethod = (ride['payment_method'] ?? 'cash').toString();
      final collectedToCompany =
          payMethod == 'wallet' || (payMethod == 'upi' && _companyUpiId.trim().isNotEmpty);

      final deltaRes = await _db.rpc('complete_ride_and_settle_atomic', params: {
        'p_ride_id': ride['id'],
        'p_captain_id': _captain!['id'],
        'p_actual_km': actualKm,
        'p_extra_km_fare': extraKmFare,
        'p_final_fare': updatedFinalFare,
        'p_commission': updatedCommission,
        'p_collected_to_company': collectedToCompany,
        'p_waiting_fare': waitingFare,
        'p_night_fare': nightFare,
      });

      final delta = (deltaRes as num? ?? 0).toInt();
      final nextWallet = walletBalance + delta;
      final nextDuty =
          (nextWallet < -_creditLimit && !_hasActiveDailyPass()) ? 'offline' : 'free';

      _awaitingPaymentTrip = {
        ...ride,
        'actual_distance_km': actualKm,
        'extra_km_fare': extraKmFare,
        'waiting_fare': waitingFare,
        'night_fare': nightFare,
        'final_fare': updatedFinalFare,
        'commission_amount': updatedCommission,
        'collected_to_company': collectedToCompany,
        'captain_wallet_delta': delta,
        'over_km': overKm,
        'payment_status': (payMethod == 'cash' || payMethod == 'wallet') ? 'paid' : 'pending',
      };
      _activeTrip = null;
      _captain = {
        ..._captain!,
        'prepaid_wallet': nextWallet,
        'duty_status': nextDuty,
      };
      _trackedRideId = '';
      _trackedRideKm = 0;
      _lastTrackedPoint = null;
      notifyListeners();
      unawaited(refreshCaptainState());
    } finally {
      _completingTrip = false;
      notifyListeners();
    }
  }

  Future<String?> confirmPaymentAndCloseQr() async {
    final trip = _awaitingPaymentTrip;
    if (trip == null) return null;
    final pm = (trip['payment_method'] ?? 'cash').toString().toLowerCase();
    final ps = (trip['payment_status'] ?? 'pending').toString().toLowerCase();
    // Strictly block unverified closure of online UPI rides until Gateway verifies PAID!
    if ((pm == 'upi' || pm == 'online') && ps != 'paid') {
      final paid = await verifyAwaitingPayment();
      if (!paid) {
        return 'Online UPI payment not verified yet by Payment Gateway. Wait for green Paid confirmation OR tap "Customer Paid Cash Instead".';
      }
      return null;
    }
    _awaitingPaymentTrip = null;
    await refreshCaptainState();
    notifyListeners();
    return null;
  }

  Future<bool> verifyAwaitingPayment() async {
    final trip = _awaitingPaymentTrip;
    if (trip == null) return true;
    try {
      final res = await _db.functions.invoke('verify-payment-order', body: {
        'ride_id': trip['id'],
      });
      final map = res.data is Map ? Map<String, dynamic>.from(res.data as Map) : null;
      if (map?['paid'] == true) {
        _awaitingPaymentTrip = null;
        await refreshCaptainState();
        return true;
      }
    } catch (_) {}
    return false;
  }

  Future<({String? paymentUrl, String? orderRef, String? error})> createRidePaymentOrderUrl() async {
    final trip = _awaitingPaymentTrip;
    if (trip == null) {
      return (paymentUrl: null, orderRef: null, error: 'No active unpaid ride.');
    }
    final amt = (trip['final_fare'] as num? ?? 0).toInt();
    try {
      final res = await _db.functions.invoke('create-payment-order', body: {
        'purpose': trip['booking_type'] == 'parcel' ? 'parcel_payment' : 'ride_payment',
        'amount': amt,
        'captain_id': _captain?['id'],
        'ride_id': trip['id'],
        'customer_name': trip['profiles']?['full_name'] ?? 'GoTurant Customer',
        'customer_phone': trip['profiles']?['phone'] ?? '9999999999',
        'source': 'app',
      });
      final map = res.data is Map ? Map<String, dynamic>.from(res.data as Map) : null;
      if (map?['ok'] == true && map?['payment_url'] != null) {
        return (
          paymentUrl: map!['payment_url'].toString(),
          orderRef: (map['order_ref'] ?? '').toString(),
          error: null,
        );
      }
      return (
        paymentUrl: null,
        orderRef: null,
        error: friendlyErrorMessage(
          map?['error'] ?? '',
          fallback: 'Online payment is temporarily unavailable. Please collect Cash.',
        ),
      );
    } catch (e) {
      return (
        paymentUrl: null,
        orderRef: null,
        error: friendlyErrorMessage(
          e,
          fallback: 'Unable to open online payment right now. Please try again.',
        ),
      );
    }
  }

  Future<String?> createRidePaymentOrder() async {
    final res = await createRidePaymentOrderUrl();
    if (res.paymentUrl != null) {
      final uri = Uri.tryParse(res.paymentUrl!);
      if (uri != null) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      }
      return null;
    }
    return res.error;
  }

  Future<String?> switchAwaitingToCash() async {
    final trip = _awaitingPaymentTrip;
    if (trip == null || _captain == null) return 'Missing trip';
    try {
      final res = await _db.rpc('switch_pending_online_to_cash_atomic', params: {
        'p_ride_id': trip['id'],
        'p_captain_id': _captain!['id'],
      });
      if (res != null && res.toString() == 'OK') {
        _awaitingPaymentTrip = null;
        await refreshCaptainState();
        return null;
      }
      return res?.toString() ?? 'Could not switch to Cash.';
    } catch (e) {
      return friendlyErrorMessage(
        e,
        fallback: 'Could not switch to Cash. Please try again.',
      );
    }
  }

  Future<String?> uploadParcelPacketPhoto(File photo) async {
    if (_activeTrip == null || _profile == null) return 'Active parcel trip missing.';
    try {
      final url = await _uploadKycFile(
        '${_profile!['id']}/parcel_${_activeTrip!['id']}_${DateTime.now().millisecondsSinceEpoch}.jpg',
        photo,
      );
      await _db.from('rides').update({'parcel_photo_url': url}).eq('id', _activeTrip!['id']);
      await refreshCaptainState();
      return null;
    } catch (e) {
      return friendlyErrorMessage(
        e,
        fallback: 'Photo upload failed. Please try again.',
      );
    }
  }

  Future<({String? paymentUrl, String? orderRef, String? error})> createWalletRechargeOrderUrl(int amount) async {
    if (_profile == null || _captain == null) {
      return (paymentUrl: null, orderRef: null, error: 'Captain profile missing.');
    }
    if (amount < 10 || amount > 10000) {
      return (paymentUrl: null, orderRef: null, error: 'Enter an amount between ₹10 and ₹10,000.');
    }
    try {
      final res = await _db.functions.invoke('create-payment-order', body: {
        'purpose': 'captain_wallet_recharge',
        'amount': amount,
        'profile_id': _profile!['id'],
        'captain_id': _captain!['id'],
        'customer_name': _profile!['full_name'] ?? 'GoTurant Captain',
        'customer_phone': _profile!['phone'] ?? '9999999999',
        if ((_profile!['email'] ?? '').toString().trim().isNotEmpty)
          'customer_email': _profile!['email'].toString().trim(),
        'source': 'app',
      });
      final map = res.data is Map ? Map<String, dynamic>.from(res.data as Map) : null;
      if (map != null && map['ok'] == true && map['payment_url'] != null) {
        _lastRechargeOrderRef = (map['order_ref'] ?? '').toString();
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('cap_last_recharge_ref', _lastRechargeOrderRef);
        notifyListeners();
        return (
          paymentUrl: map['payment_url'].toString(),
          orderRef: _lastRechargeOrderRef,
          error: null,
        );
      }
      return (
        paymentUrl: null,
        orderRef: null,
        error: friendlyErrorMessage(
          map?['error'] ?? '',
          fallback: 'Online recharge is temporarily unavailable. Please try again shortly.',
        ),
      );
    } catch (e) {
      return (
        paymentUrl: null,
        orderRef: null,
        error: friendlyErrorMessage(
          e,
          fallback: 'Recharge failed. Please check your internet and try again.',
        ),
      );
    }
  }

  Future<String?> createWalletRechargeOrder(int amount) async {
    final res = await createWalletRechargeOrderUrl(amount);
    if (res.paymentUrl != null) {
      final uri = Uri.tryParse(res.paymentUrl!);
      if (uri != null) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      }
      return null;
    }
    return res.error;
  }

  Future<bool> verifyWalletRecharge({String? orderRef}) async {
    final targetRef = (orderRef ?? _lastRechargeOrderRef).trim();
    if (targetRef.isEmpty) return false;
    try {
      final res = await _db.functions.invoke('verify-payment-order', body: {
        'order_ref': targetRef,
      });
      final map = res.data is Map ? Map<String, dynamic>.from(res.data as Map) : null;
      if (map?['paid'] == true) {
        if (targetRef == _lastRechargeOrderRef) {
          _lastRechargeOrderRef = '';
          final prefs = await SharedPreferences.getInstance();
          await prefs.remove('cap_last_recharge_ref');
        }
        await refreshCaptainState();
        return true;
      }
    } catch (_) {}
    return false;
  }

  Future<int> autoVerifyPendingRecharges() async {
    if (_profile == null || !_backendConfigured || _autoVerifyingRecharge) return 0;
    _autoVerifyingRecharge = true;
    int credited = 0;
    try {
      final refs = <String>{};
      if (_lastRechargeOrderRef.isNotEmpty) refs.add(_lastRechargeOrderRef);
      for (final tx in _pendingOnlineRecharges) {
        final ref = (tx['order_ref'] ?? '').toString().trim();
        if (ref.isNotEmpty) refs.add(ref);
      }
      for (final ref in refs.take(4)) {
        final ok = await verifyWalletRecharge(orderRef: ref);
        if (ok) credited++;
      }
    } finally {
      _autoVerifyingRecharge = false;
    }
    return credited;
  }

  Future<void> onAppResumed() async {
    await NativeBridgeService.setAppInForeground(true);
    if (_profile == null || !_backendConfigured) return;
    await refreshCaptainState();
    await autoVerifyPendingRecharges();
  }

  Future<String> askAiAssistant(String message, {String? lang}) async {
    if (_profile == null) return 'Please login first to use GoTurant AI.';
    try {
      final res = await _db.functions.invoke('ai-assistant', body: {
        'role': 'captain',
        'message': message,
        'lang': lang ?? (_isHindi ? 'hi' : 'auto'),
        'profile_id': _profile!['id'],
        'captain_id': _captain?['id'],
        'lat': _currentLocation.latitude,
        'lng': _currentLocation.longitude,
        'city': _currentGeoDetails['city'] ?? (_captain?['city'] ?? ''),
      });
      final map = res.data is Map ? Map<String, dynamic>.from(res.data as Map) : null;
      final reply = (map?['reply'] ?? '').toString().trim();
      if (map?['wallet_synced'] == true) {
        unawaited(refreshCaptainState());
      }
      if (reply.isNotEmpty) return reply;
      return 'Could not get a response right now. Please try again.';
    } catch (_) {
      return 'Network busy. Please check internet connection and retry.';
    }
  }

  Future<String?> submitSupportTicket({
    required String subject,
    required String message,
    String? rideCode,
    String? sourceScreen,
  }) async {
    if (_profile == null) return 'Login required.';
    if (subject.trim().isEmpty || message.trim().isEmpty) {
      return 'Enter subject and details.';
    }
    try {
      await _db.from('support_tickets').insert({
        'profile_id': _profile!['id'],
        'user_phone': (_profile!['phone'] ?? '').toString(),
        'user_role': 'captain',
        'topic': subject.trim(),
        'description': message.trim(),
        if (rideCode != null && rideCode.isNotEmpty) 'ride_code': rideCode,
        if (sourceScreen != null && sourceScreen.isNotEmpty)
          'source_screen': sourceScreen,
        'status': 'open',
      });
      return null;
    } catch (e) {
      return friendlyErrorMessage(
        e,
        fallback: 'Could not submit support ticket. Please try again.',
      );
    }
  }

  Future<String?> submitFeedback({
    required int stars,
    required String category,
    required String comment,
  }) async {
    if (_profile == null) return 'Login required.';
    final clean = comment.trim();
    if (clean.isEmpty) return 'Please enter your feedback first.';
    return submitSupportTicket(
      subject: 'Captain Feedback ($stars/5 ★) • $category',
      message: clean,
      sourceScreen: 'captain_app_feedback',
    );
  }

  Future<String?> updatePayoutAccount({
    required String holderName,
    required String accountNumber,
    required String ifscCode,
    required String bankName,
    required String bankBranch,
    required String upiId,
  }) async {
    if (_captain == null) return 'Captain missing.';
    final cleanUpi = upiId.trim();
    if (cleanUpi.isNotEmpty &&
        !RegExp(r'^[\w.\-_]{2,}@[a-zA-Z]{2,}$').hasMatch(cleanUpi)) {
      return 'Enter a valid UPI ID (e.g. name@okaxis).';
    }
    final cleanAc = accountNumber.trim();
    final cleanIfsc = ifscCode.trim().toUpperCase();
    if (cleanAc.isNotEmpty && (cleanAc.length < 9 || cleanIfsc.length != 11)) {
      return 'Enter valid Bank Account Number & 11-character IFSC Code.';
    }
    if (cleanAc.isEmpty && cleanUpi.isEmpty) {
      return 'Enter at least a Bank Account or UPI ID.';
    }
    try {
      await _db.from('captains').update({
        'account_holder_name': holderName.trim(),
        'bank_account_number': cleanAc,
        'ifsc_code': cleanIfsc,
        'bank_name': bankName.trim(),
        'bank_branch': bankBranch.trim(),
        'upi_id': cleanUpi,
      }).eq('id', _captain!['id']);
      await refreshCaptainState();
      return null;
    } catch (e) {
      return friendlyErrorMessage(
        e,
        fallback: 'Could not update bank/UPI details. Please try again.',
      );
    }
  }

  Future<String?> activateDailyPass() async {
    if (_captain == null) return 'Captain missing.';
    try {
      final res = await _db.rpc('activate_captain_daily_pass_atomic', params: {
        'p_captain_id': _captain!['id'],
        'p_price': _dailyPassPrice,
      });
      final msg = res?.toString() ?? '';
      if (msg == 'OK') {
        await refreshCaptainState();
        return null;
      }
      return msg.isNotEmpty ? msg : 'Could not activate Daily Pass.';
    } catch (e) {
      return friendlyErrorMessage(
        e,
        fallback: 'Could not activate Daily Pass. Please try again.',
      );
    }
  }

  Future<void> sendQuickChat(String text) async {
    if (_activeTrip == null || text.trim().isEmpty) return;
    final current = List<dynamic>.from(_activeTrip!['quick_chat'] as List? ?? []);
    current.add({
      'sender': 'captain',
      'text': text.trim(),
      'at': DateTime.now().toUtc().toIso8601String(),
    });
    await _db
        .from('rides')
        .update({'quick_chat': current}).eq('id', _activeTrip!['id']);
    await refreshCaptainState();
  }

  Future<String?> requestPayout(int amount, {String method = 'upi'}) async {
    if (_captain == null) return 'Captain missing.';
    final upi = (_captain!['upi_id'] ?? '').toString().trim();
    final acNo = (_captain!['bank_account_number'] ?? '').toString().trim();
    final ifsc = (_captain!['ifsc_code'] ?? '').toString().trim();
    final holder = (_captain!['account_holder_name'] ?? '').toString().trim();
    final bankName = (_captain!['bank_name'] ?? '').toString().trim();

    if (method == 'upi' && upi.isEmpty) {
      return 'No UPI ID saved. Add your UPI ID below first.';
    }
    if (method == 'bank' && (acNo.isEmpty || ifsc.isEmpty)) {
      return 'No Bank Account saved. Add your Bank Account below first.';
    }
    try {
      final res = await _db.rpc('request_captain_payout_atomic', params: {
        'p_captain_id': _captain!['id'],
        'p_amount': amount,
        'p_method': method,
        'p_upi': upi,
        'p_holder': holder,
        'p_ac_no': acNo,
        'p_ifsc': ifsc,
        'p_bank_name': bankName,
      });
      final msg = res?.toString() ?? '';
      if (msg == 'OK' || msg.startsWith('OK:')) {
        if (msg.startsWith('OK:')) {
          final payoutId = msg.substring(3).trim();
          try {
            await _db.functions.invoke('process-payout', body: {
              'payout_id': payoutId,
            });
          } catch (_) {}
        }
        await refreshCaptainState();
        return null;
      }
      await refreshCaptainState();
      return msg.isNotEmpty ? msg : 'Withdrawal failed';
    } catch (e) {
      return friendlyErrorMessage(
        e,
        fallback: 'Withdrawal request could not be completed. Please try again.',
      );
    }
  }

  Future<void> triggerSos() async {
    if (_profile == null) return;
    await _db.from('sos_alerts').insert({
      'ride_id': _activeTrip?['id'],
      'triggered_by_phone': _profile!['phone'],
      'triggered_by_role': 'captain',
      'lat': _currentLocation.latitude,
      'lng': _currentLocation.longitude,
      'status': 'active',
    });
    await launchUrl(Uri(scheme: 'tel', path: '112'),
        mode: LaunchMode.externalApplication);
  }

  Future<void> callPassenger(String phone) async {
    await launchUrl(Uri(scheme: 'tel', path: phone),
        mode: LaunchMode.externalApplication);
  }

  Future<void> logout() async {
    _syncTimer?.cancel();
    _resendTimer?.cancel();
    await stopRideAlertSound();
    await NativeBridgeService.stopBackgroundMonitor();
    try {
      await _db.auth.signOut();
    } catch (_) {}
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('captain_phone');
    _profile = null;
    _captain = null;
    _pendingGoogleEmail = '';
    _pendingGoogleName = '';
    _needsGooglePhone = false;
    _googleAuthError = null;
    _activeTrip = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _syncTimer?.cancel();
    _resendTimer?.cancel();
    _hapticTimer?.cancel();
    _authSub?.cancel();
    _alertPlayer.dispose();
    super.dispose();
  }
}
