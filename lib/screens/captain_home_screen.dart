import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:image_picker/image_picker.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../core/theme/app_theme.dart';
import '../services/native_bridge_service.dart';
import '../services/osm_service.dart';
import '../state/captain_controller.dart';
import '../widgets/ai_assistant_sheet.dart';
import '../widgets/captain_vehicle_art.dart';
import '../widgets/slide_action_button.dart';

class CaptainHomeScreen extends StatefulWidget {
  const CaptainHomeScreen({super.key});

  @override
  State<CaptainHomeScreen> createState() => _CaptainHomeScreenState();
}

class _CaptainHomeScreenState extends State<CaptainHomeScreen>
    with WidgetsBindingObserver {
  final MapController _mapController = MapController();
  bool _hasOverlay = true;
  bool _canFullScreen = true;
  String _shownCallDialogRideId = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _checkAlertReadiness();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _checkAlertReadiness();
    }
  }

  Future<void> _checkAlertReadiness() async {
    final ov = await NativeBridgeService.hasOverlayPermission();
    final fs = await NativeBridgeService.canUseFullScreenIntent();
    if (!mounted) return;
    setState(() {
      _hasOverlay = ov;
      _canFullScreen = fs;
    });
  }

  void _maybeShowIncomingRideDialog(
      BuildContext context, CaptainController ctrl) {
    if (!ctrl.isOnDutyFree || ctrl.activeTrip != null) {
      _shownCallDialogRideId = '';
      return;
    }
    if (ctrl.pendingRides.isEmpty) {
      _shownCallDialogRideId = '';
      return;
    }
    final top = ctrl.pendingRides.first;
    final topId = (top['id'] ?? '').toString();
    if (topId.isEmpty || topId == _shownCallDialogRideId) return;
    _shownCallDialogRideId = topId;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final pickupKm = OsmService.haversineKm(
        ctrl.currentLocation,
        LatLng(
          (top['pickup_lat'] as num).toDouble(),
          (top['pickup_lng'] as num).toDouble(),
        ),
      );
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => Consumer<CaptainController>(
          builder: (_, liveCtrl, __) {
            final stillWaiting = liveCtrl.pendingRides
                .any((r) => (r['id'] ?? '').toString() == topId);
            if (!stillWaiting || liveCtrl.activeTrip != null) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (ctx.mounted && Navigator.of(ctx).canPop()) {
                  Navigator.of(ctx).pop();
                }
              });
            }
            final isParcel = top['booking_type'] == 'parcel';
            return AlertDialog(
              backgroundColor: const Color(0xFF18181B),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(22),
                side: const BorderSide(color: AppTheme.primaryYellow, width: 2),
              ),
              title: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: AppTheme.primaryYellow,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      isParcel ? Icons.inventory_2 : Icons.directions_bike,
                      color: AppTheme.charcoal,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          isParcel ? 'NEW PARCEL ORDER' : 'NEW RIDE REQUEST',
                          style: const TextStyle(
                            color: AppTheme.primaryYellow,
                            fontSize: 12,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        Text(
                          '₹${top['final_fare']} • ${top['distance_km']} km trip',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: liveCtrl.stopRideAlertSound,
                    icon: const Icon(Icons.volume_off, color: Colors.white70),
                    tooltip: 'Mute alert',
                  ),
                ],
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: AppTheme.ecoGreen.withAlpha(45),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      'Pickup is $pickupKm km from your current location',
                      style: const TextStyle(
                        color: Color(0xFF86EFAC),
                        fontWeight: FontWeight.w800,
                        fontSize: 12,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Pickup: ${top['pickup_name']}',
                    style: const TextStyle(
                        color: Colors.white, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Drop: ${top['drop_name']}',
                    style: const TextStyle(
                        color: Color(0xFFD4D4D8), fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 14),
                  SlideActionButton(
                    label: 'Slide to Accept • ₹${top['final_fare']}',
                    trackColor: AppTheme.ecoGreen,
                    onCompleted: () async {
                      final err = await liveCtrl.acceptRide(topId);
                      if (ctx.mounted && Navigator.of(ctx).canPop()) {
                        Navigator.of(ctx).pop();
                      }
                      if (err != null && context.mounted) {
                        ScaffoldMessenger.of(context)
                            .showSnackBar(SnackBar(content: Text(err)));
                      }
                    },
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () {
                    liveCtrl.rejectRide(topId);
                    if (ctx.mounted && Navigator.of(ctx).canPop()) {
                      Navigator.of(ctx).pop();
                    }
                  },
                  child: const Text(
                    'Reject Order',
                    style: TextStyle(
                        color: Color(0xFFFCA5A5), fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            );
          },
        ),
      );
    });
  }

  void _openStreakAndControlsSheet(BuildContext context, CaptainController ctrl) async {
    final hasOverlay = await NativeBridgeService.hasOverlayPermission();
    if (!context.mounted) return;
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Captain Performance & Smart Controls',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFF16A34A),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Streak Target: ${ctrl.streakRidesCount}/${ctrl.streakTarget} Completed Orders',
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 15),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    ctrl.hasZeroCommissionStreakPass
                        ? '0% Commission Streak Reward is ACTIVE right now!'
                        : 'Complete ${ctrl.streakTarget} rides to unlock a FREE 24h 0% Commission Pass!',
                    style: const TextStyle(color: Colors.white70, fontSize: 12),
                  ),
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: LinearProgressIndicator(
                      value: (ctrl.streakRidesCount / (ctrl.streakTarget > 0 ? ctrl.streakTarget : 10)).clamp(0.0, 1.0),
                      minHeight: 8,
                      backgroundColor: Colors.white24,
                      color: AppTheme.primaryYellow,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Hindi Voice Ride Alert', style: TextStyle(fontWeight: FontWeight.w800)),
              subtitle: const Text('Spoken Hindi fare + pickup km alert'),
              value: ctrl.hindiVoiceEnabled,
              onChanged: (_) {
                ctrl.toggleHindiVoice();
                Navigator.pop(ctx);
              },
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(
                hasOverlay ? Icons.check_circle : Icons.layers_outlined,
                color: hasOverlay ? AppTheme.ecoGreen : AppTheme.primaryYellowDark,
              ),
              title: const Text('Incoming-Call Top Popup Permission', style: TextStyle(fontWeight: FontWeight.w800)),
              subtitle: Text(hasOverlay ? 'Enabled — compact top call banner ready' : 'Tap to allow compact top banner over other apps'),
              onTap: () {
                NativeBridgeService.requestOverlayPermission();
                Navigator.pop(ctx);
              },
            ),
          ],
        ),
      ),
    );
  }

  void _openWorkZoneSheet(BuildContext context, CaptainController ctrl) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Work Zone Mode',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 6),
            const Text(
              'Turn ON Work Zone to receive rides heading toward your saved preferred area.',
              style: TextStyle(fontSize: 12, color: AppTheme.mutedText),
            ),
            const SizedBox(height: 12),
            Text(
              'Saved Home Zone: ${ctrl.homeAddress.isNotEmpty ? ctrl.homeAddress : "Not saved yet"}',
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      final loc = ctrl.currentLocation;
                      await ctrl.setGharWapsiMode(
                        enabled: ctrl.gharWapsiMode,
                        lat: loc.latitude,
                        lng: loc.longitude,
                        address: 'GPS (${loc.latitude.toStringAsFixed(4)}, ${loc.longitude.toStringAsFixed(4)})',
                      );
                      if (ctx.mounted) Navigator.pop(ctx);
                    },
                    icon: const Icon(Icons.home_outlined),
                    label: const Text('Set Current GPS as Home'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: ctrl.gharWapsiMode ? AppTheme.dangerRed : AppTheme.ecoGreen,
                  foregroundColor: Colors.white,
                ),
                onPressed: () async {
                  await ctrl.setGharWapsiMode(
                    enabled: !ctrl.gharWapsiMode,
                    lat: ctrl.captain?['home_lat'] == null ? ctrl.currentLocation.latitude : null,
                    lng: ctrl.captain?['home_lng'] == null ? ctrl.currentLocation.longitude : null,
                  );
                  if (ctx.mounted) Navigator.pop(ctx);
                },
                child: Text(ctrl.gharWapsiMode ? 'Turn OFF Work Zone Mode' : 'Activate Work Zone Mode'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _focusBestPickup(BuildContext context, CaptainController ctrl) {
    final hotspots = List<Map<String, dynamic>>.from(ctrl.demandZones);
    if (hotspots.isEmpty) {
      _mapController.move(ctrl.currentLocation, 15.0);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Centered on your zone — stay near Bus Stand / Railway Station for fastest orders!')),
      );
      return;
    }
    hotspots.sort((a, b) {
      final da = OsmService.haversineKm(
        ctrl.currentLocation,
        LatLng((a['lat'] as num).toDouble(), (a['lng'] as num).toDouble()),
      );
      final db = OsmService.haversineKm(
        ctrl.currentLocation,
        LatLng((b['lat'] as num).toDouble(), (b['lng'] as num).toDouble()),
      );
      return da.compareTo(db);
    });
    final best = hotspots.first;
    final pt = LatLng((best['lat'] as num).toDouble(), (best['lng'] as num).toDouble());
    final dist = OsmService.haversineKm(ctrl.currentLocation, pt);
    _mapController.move(pt, 15.0);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Best Pickup: ${best['name']} ($dist km away)'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = context.watch<CaptainController>();
    final activeTrip = ctrl.activeTrip;
    final cap = ctrl.captain;
    final vehicleCategory = (cap?['vehicle_category'] ?? 'e_rickshaw').toString();
    _maybeShowIncomingRideDialog(context, ctrl);

    final markers = <Marker>[
      Marker(
        point: ctrl.currentLocation,
        width: 48,
        height: 48,
        child: Container(
          padding: const EdgeInsets.all(5),
          decoration: BoxDecoration(
            color: Colors.white,
            shape: BoxShape.circle,
            border: Border.all(color: AppTheme.primaryYellow, width: 2.5),
            boxShadow: const [
              BoxShadow(color: Color(0x45000000), blurRadius: 8, offset: Offset(0, 3)),
            ],
          ),
          child: CaptainVehicleArt3D(
            category: vehicleCategory,
            width: 30,
            height: 22,
          ),
        ),
      ),
      if (activeTrip != null) ...[
        Marker(
          point: LatLng(
            (activeTrip['pickup_lat'] as num).toDouble(),
            (activeTrip['pickup_lng'] as num).toDouble(),
          ),
          width: 40,
          height: 40,
          child:
              const Icon(Icons.location_on, color: AppTheme.ecoGreen, size: 36),
        ),
        Marker(
          point: LatLng(
            (activeTrip['drop_lat'] as num).toDouble(),
            (activeTrip['drop_lng'] as num).toDouble(),
          ),
          width: 40,
          height: 40,
          child: const Icon(Icons.location_on,
              color: AppTheme.dangerRed, size: 36),
        ),
      ],
    ];

    return Column(
      children: [
        // Duty & Availability Bar (Clean Light White / Dark Mode adaptive + 3D vehicle badge)
        Container(
          decoration: BoxDecoration(
            color: ctrl.isDark ? AppTheme.darkCard : Colors.white,
            border: Border(
              bottom: BorderSide(
                color: ctrl.isDark ? Colors.white12 : const Color(0xFFE2E8F0),
              ),
            ),
          ),
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
          child: Row(
            children: [
              CaptainVehicleArt3D(
                category: vehicleCategory,
                width: 44,
                height: 30,
                podium: true,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      ctrl.isOnRide
                          ? 'ON RIDE (BUSY)'
                          : (ctrl.isOnDutyFree
                              ? 'ON DUTY • FREE'
                              : 'OFFLINE'),
                      style: TextStyle(
                        color: ctrl.isOnRide
                            ? AppTheme.primaryYellowDark
                            : (ctrl.isOnDutyFree
                                ? AppTheme.ecoGreen
                                : (ctrl.isDark
                                    ? Colors.white70
                                    : AppTheme.mutedText)),
                        fontWeight: FontWeight.w900,
                        fontSize: 15,
                      ),
                    ),
                    Text(
                      '${ctrl.captainCode} • ${cap?['vehicle_number'] ?? ''} • Wallet ₹${ctrl.walletBalance}',
                      style: TextStyle(
                        color: ctrl.isDark ? Colors.white60 : AppTheme.mutedText,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: ctrl.triggerSos,
                icon: const Icon(Icons.sos, color: AppTheme.dangerRed, size: 28),
                tooltip: 'Emergency SOS',
              ),
              Switch(
                value: ctrl.isOnDutyFree || ctrl.isOnRide,
                activeColor: AppTheme.ecoGreen,
                onChanged: (val) async {
                  final err = await ctrl.toggleDuty(val);
                  if (err != null && context.mounted) {
                    ScaffoldMessenger.of(context)
                        .showSnackBar(SnackBar(content: Text(err)));
                  }
                },
              ),
            ],
          ),
        ),

        // Duty & Availability Bar + GPS Check
        if (!_hasOverlay || !_canFullScreen)
          Container(
            width: double.infinity,
            color: const Color(0xFFFEF3C7),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            child: Row(
              children: [
                const Icon(Icons.notifications_active_outlined,
                    size: 18, color: Color(0xFFB45309)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    !_hasOverlay
                        ? 'Allow "Display over other apps" so call-style ride popups appear even when screen is busy.'
                        : 'Allow Full-Screen Ride Alerts so locked-screen ride calls pop up reliably.',
                    style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF78350F)),
                  ),
                ),
                TextButton(
                  onPressed: () {
                    if (!_hasOverlay) {
                      NativeBridgeService.requestOverlayPermission();
                    } else {
                      NativeBridgeService.openFullScreenIntentSettings();
                    }
                  },
                  child: const Text('Enable'),
                ),
              ],
            ),
          ),
        if (ctrl.gpsDisabled)
          Container(
            width: double.infinity,
            color: AppTheme.primaryYellow.withAlpha(45),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            child: Row(
              children: [
                const Icon(Icons.gps_off, size: 18, color: AppTheme.primaryYellowDark),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'GPS is OFF — Turn ON phone Location for accurate pickup/drop & over-KM.',
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                  ),
                ),
                TextButton(
                  onPressed: ctrl.openDeviceLocationSettings,
                  child: const Text('Turn On'),
                ),
              ],
            ),
          ),

        // Orders Target Progress Banner (Screenshot #1: Best Performance 18/20 style)
        if (ctrl.walletBalance < 0)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.fromLTRB(12, 6, 12, 0),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: ctrl.isCreditLimitExceeded
                  ? AppTheme.dangerRed.withAlpha(24)
                  : AppTheme.primaryYellow.withAlpha(45),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: ctrl.isCreditLimitExceeded
                    ? AppTheme.dangerRed
                    : AppTheme.primaryYellowDark,
              ),
            ),
            child: Row(
              children: [
                Icon(
                  ctrl.isCreditLimitExceeded
                      ? Icons.block
                      : Icons.account_balance_wallet_outlined,
                  size: 18,
                  color: ctrl.isCreditLimitExceeded
                      ? AppTheme.dangerRed
                      : AppTheme.charcoal,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    ctrl.isCreditLimitExceeded
                        ? 'Credit limit exceeded (Wallet: ₹${ctrl.walletBalance}, Limit: -₹${ctrl.creditLimit}). Recharge via Wallet tab to go ON DUTY.'
                        : 'Pending Cash Commission: ₹${ctrl.walletBalance.abs()} • Credit limit: -₹${ctrl.creditLimit} (Remaining ₹${(ctrl.creditLimit + ctrl.walletBalance).clamp(0, ctrl.creditLimit)}).',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                      color: ctrl.isCreditLimitExceeded
                          ? AppTheme.dangerRed
                          : AppTheme.charcoal,
                    ),
                  ),
                ),
              ],
            ),
          ),

        GestureDetector(
          onTap: () => _openStreakAndControlsSheet(context, ctrl),
          child: Container(
            width: double.infinity,
            margin: const EdgeInsets.fromLTRB(12, 6, 12, 4),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF15803D), Color(0xFF16A34A)],
              ),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(
                          color: Colors.white24,
                          borderRadius: BorderRadius.circular(99),
                        ),
                        child: Text(
                          ctrl.hasZeroCommissionStreakPass
                              ? '0% Commission Pass Active'
                              : 'Best Performance',
                          style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w800),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Today: ₹${ctrl.todayEarnings} (${ctrl.todayCompletedRides} rides)  •  Streak ${ctrl.streakRidesCount}/${ctrl.streakTarget} →',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.emoji_events, color: AppTheme.primaryYellow, size: 30),
              ],
            ),
          ),
        ),

        // Live Map View + Demand Zones + Work Zone / Best Pickup Pills
        Expanded(
          flex: 5,
          child: Stack(
            children: [
              FlutterMap(
                mapController: _mapController,
                options: MapOptions(
                  initialCenter: ctrl.currentLocation,
                  initialZoom: 14.2,
                ),
                children: [
                  if (ctrl.isDark)
                    ColorFiltered(
                      colorFilter: const ColorFilter.matrix(<double>[
                        -0.88, 0, 0, 0, 240,
                        0, -0.88, 0, 0, 240,
                        0, 0, -0.88, 0, 240,
                        0, 0, 0, 1, 0,
                      ]),
                      child: TileLayer(
                        urlTemplate:
                            'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                        userAgentPackageName: 'in.goturant.captain',
                      ),
                    )
                  else
                    TileLayer(
                      urlTemplate:
                          'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                      userAgentPackageName: 'in.goturant.captain',
                    ),
                  if (activeTrip == null && ctrl.demandZones.isNotEmpty)
                    CircleLayer(
                      circles: [
                        for (final dz in ctrl.demandZones)
                          CircleMarker(
                            point: LatLng((dz['lat'] as num).toDouble(), (dz['lng'] as num).toDouble()),
                            radius: 520,
                            useRadiusInMeter: true,
                            color: const Color(0xFFF43F5E).withAlpha(42),
                            borderColor: const Color(0xFFE11D48).withAlpha(140),
                            borderStrokeWidth: 1.5,
                          ),
                      ],
                    ),
                  if (ctrl.navRoute.isNotEmpty)
                    PolylineLayer(
                      polylines: [
                        Polyline(
                          points: ctrl.navRoute,
                          strokeWidth: 5,
                          color: ctrl.isDark
                              ? AppTheme.primaryYellow
                              : AppTheme.ecoGreen,
                        ),
                      ],
                    ),
                  MarkerLayer(
                    markers: [
                      ...markers,
                      if (activeTrip == null)
                        for (final dz in ctrl.demandZones.take(5))
                          Marker(
                            point: LatLng((dz['lat'] as num).toDouble(), (dz['lng'] as num).toDouble()),
                            width: 96,
                            height: 28,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                              decoration: BoxDecoration(
                                color: ctrl.surgeEnabled ? AppTheme.ecoGreen : const Color(0xFFE11D48),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              alignment: Alignment.center,
                              child: Text(
                                ctrl.surgeEnabled
                                    ? '₹${ctrl.maxSurgeMultiplier}x >'
                                    : 'High Demand',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w900),
                              ),
                            ),
                          ),
                    ],
                  ),
                ],
              ),
              if (activeTrip == null)
                Positioned(
                  left: 12,
                  right: 12,
                  bottom: 10,
                  child: Row(
                    children: [
                      ActionChip(
                        avatar: Icon(
                          Icons.location_on_outlined,
                          size: 16,
                          color: ctrl.gharWapsiMode ? AppTheme.ecoGreen : AppTheme.charcoal,
                        ),
                        backgroundColor: Colors.white,
                        label: Text(
                          ctrl.gharWapsiMode ? 'Work Zone: ON' : 'Work Zone',
                          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12, color: Colors.black87),
                        ),
                        onPressed: () => _openWorkZoneSheet(context, ctrl),
                      ),
                      const SizedBox(width: 8),
                      ActionChip(
                        avatar: const Icon(Icons.currency_rupee, size: 16, color: AppTheme.accentBlue),
                        backgroundColor: Colors.white,
                        label: const Text(
                          'Best Pickup',
                          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12, color: Colors.black87),
                        ),
                        onPressed: () => _focusBestPickup(context, ctrl),
                      ),
                      if (ctrl.aiAssistantEnabled) ...[
                        const SizedBox(width: 8),
                        ActionChip(
                          avatar: const Icon(Icons.auto_awesome, size: 16, color: AppTheme.primaryYellow),
                          backgroundColor: AppTheme.charcoal,
                          label: const Text(
                            'Ask AI',
                            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12, color: AppTheme.primaryYellow),
                          ),
                          onPressed: () => CaptainAiAssistantSheet.open(context),
                        ),
                      ],
                    ],
                  ),
                ),
            ],
          ),
        ),

        // Bottom Active Trip OR Dynamic Payment QR OR Incoming Ride Requests
        Expanded(
          flex: 5,
          child: Container(
            width: double.infinity,
            color: ctrl.isDark ? AppTheme.darkBg : Colors.white,
            child: activeTrip != null
                ? _ActiveTripPanel(ctrl: ctrl, trip: activeTrip)
                : (ctrl.awaitingPaymentTrip != null
                    ? _DynamicPaymentQrCard(
                        ctrl: ctrl, trip: ctrl.awaitingPaymentTrip!)
                    : _RequestsPanel(ctrl: ctrl)),
          ),
        ),
      ],
    );
  }
}

class _RequestsPanel extends StatelessWidget {
  final CaptainController ctrl;

  const _RequestsPanel({required this.ctrl});

  @override
  Widget build(BuildContext context) {
    if (!ctrl.isOnDutyFree) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'Turn ON DUTY switch above to become FREE and receive nearby ride requests.',
            textAlign: TextAlign.center,
            style: TextStyle(fontWeight: FontWeight.w700, color: AppTheme.mutedText),
          ),
        ),
      );
    }

    if (ctrl.pendingRides.isEmpty) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.radar, size: 42, color: AppTheme.primaryYellowDark),
            SizedBox(height: 8),
            Text(
              'You are ON DUTY & FREE.\nWaiting for nearby passenger rides...',
              textAlign: TextAlign.center,
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ],
        ),
      );
    }

    return Column(
      children: [
        if (ctrl.isAlertRinging)
          Container(
            color: AppTheme.primaryYellow,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            child: Row(
              children: [
                const Icon(Icons.notifications_active,
                    color: AppTheme.charcoal, size: 18),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'New Ride Request Incoming!',
                    style: TextStyle(
                      color: AppTheme.charcoal,
                      fontWeight: FontWeight.w900,
                      fontSize: 12,
                    ),
                  ),
                ),
                TextButton.icon(
                  onPressed: ctrl.stopRideAlertSound,
                  icon: const Icon(Icons.volume_off,
                      color: AppTheme.charcoal, size: 16),
                  label: const Text(
                    'Mute',
                    style: TextStyle(
                      color: AppTheme.charcoal,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
              ],
            ),
          ),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.all(14),
            itemCount: ctrl.pendingRides.length,
            itemBuilder: (_, idx) {
              final r = ctrl.pendingRides[idx];
              final pickupKm = OsmService.haversineKm(
                ctrl.currentLocation,
                LatLng((r['pickup_lat'] as num).toDouble(),
                    (r['pickup_lng'] as num).toDouble()),
              );
              return Card(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: const BorderSide(
                      color: AppTheme.primaryYellowDark, width: 2),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          if (r['booking_type'] == 'parcel')
                            Container(
                              margin: const EdgeInsets.only(right: 6),
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: AppTheme.primaryYellow,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                'PARCEL ${r['parcel_weight_kg'] ?? ''}kg',
                                style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: AppTheme.charcoal),
                              ),
                            ),
                          Expanded(
                            child: Text(
                              'Pickup $pickupKm km away • Trip ${r['distance_km']} km',
                              style: const TextStyle(
                                  fontWeight: FontWeight.w700, fontSize: 12),
                            ),
                          ),
                          Text(
                            '₹${r['final_fare']}',
                            style: const TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w900,
                              color: AppTheme.ecoGreen,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text('Pickup: ${r['pickup_name']}',
                          style: const TextStyle(fontWeight: FontWeight.w700)),
                      if ((r['pickup_landmark'] ?? '').toString().trim().isNotEmpty)
                        Text('Landmark: ${r['pickup_landmark']}',
                            style: const TextStyle(fontSize: 11, color: AppTheme.accentBlue, fontWeight: FontWeight.w700)),
                      Text('Drop: ${r['drop_name']}',
                          style: const TextStyle(fontWeight: FontWeight.w600)),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: AppTheme.dangerRed,
                                side: const BorderSide(
                                    color: AppTheme.dangerRed, width: 1.5),
                                padding:
                                    const EdgeInsets.symmetric(vertical: 12),
                              ),
                              onPressed: () =>
                                  ctrl.rejectRide(r['id'].toString()),
                              icon: const Icon(Icons.close, size: 18),
                              label: const Text('Reject'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            flex: 2,
                            child: SlideActionButton(
                              label: 'Slide to Accept',
                              trackColor: AppTheme.ecoGreen,
                              onCompleted: () async {
                                final err =
                                    await ctrl.acceptRide(r['id'].toString());
                                if (err != null && context.mounted) {
                                  ScaffoldMessenger.of(context)
                                      .showSnackBar(SnackBar(content: Text(err)));
                                }
                              },
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _ActiveTripPanel extends StatelessWidget {
  final CaptainController ctrl;
  final Map<String, dynamic> trip;

  const _ActiveTripPanel({required this.ctrl, required this.trip});

  @override
  Widget build(BuildContext context) {
    final status = (trip['status'] ?? '').toString();
    final passenger = trip['profiles'] as Map<String, dynamic>?;
    final riderName = (trip['rider_name'] ?? '').toString().trim();
    final riderPhone = (trip['rider_phone'] ?? '').toString().trim();
    final pPhone =
        riderPhone.isNotEmpty ? riderPhone : (passenger?['phone'] ?? '').toString();
    final pName = riderName.isNotEmpty
        ? '$riderName (Booked by ${passenger?['full_name'] ?? 'User'})'
        : (passenger?['full_name'] ?? 'Rider').toString();
    final confirmed = trip['passenger_confirmed'] == true;
    final chats = List<dynamic>.from(trip['quick_chat'] as List? ?? []);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                '${trip['ride_code']} • ${status.toUpperCase()}',
                style: const TextStyle(
                    fontWeight: FontWeight.w900, color: AppTheme.ecoGreen),
              ),
              const Spacer(),
              Text(
                '₹${trip['final_fare']} (${trip['payment_method'].toString().toUpperCase()})',
                style:
                    const TextStyle(fontWeight: FontWeight.w900, fontSize: 16),
              ),
            ],
          ),
          if (status == 'accepted' && !confirmed) ...[
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: AppTheme.primaryYellow.withAlpha(45),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Text(
                'Waiting for Passenger confirmation (up to 60s)...',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
              ),
            ),
          ],
          const SizedBox(height: 8),
          Text(
            'Passenger: $pName ($pPhone)',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          Text('Pickup: ${trip['pickup_name']}'),
          if ((trip['pickup_landmark'] ?? '').toString().trim().isNotEmpty)
            Text(
              'Landmark: ${trip['pickup_landmark']}',
              style: const TextStyle(fontSize: 12, color: AppTheme.accentBlue, fontWeight: FontWeight.w700),
            ),
          Text('Drop: ${trip['drop_name']}'),
          if (trip['booking_type'] == 'parcel') ...[
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppTheme.primaryYellow.withAlpha(35),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'PARCEL (${trip['parcel_weight_kg'] ?? 0} kg) • Payer: ${(trip['parcel_payer'] ?? 'sender').toString().toUpperCase()}',
                    style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 12),
                  ),
                  Text(
                    'Receiver: ${trip['receiver_name'] ?? '-'} (${trip['receiver_phone'] ?? '-'})',
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      if ((trip['receiver_phone'] ?? '').toString().isNotEmpty)
                        OutlinedButton.icon(
                          onPressed: () => ctrl.callPassenger(trip['receiver_phone'].toString()),
                          icon: const Icon(Icons.call, size: 15),
                          label: const Text('Call Receiver', style: TextStyle(fontSize: 11)),
                        ),
                      const SizedBox(width: 8),
                      OutlinedButton.icon(
                        onPressed: () async {
                          final x = await ImagePicker().pickImage(
                            source: ImageSource.camera,
                            imageQuality: 65,
                          );
                          if (x == null || !context.mounted) return;
                          final err = await ctrl.uploadParcelPacketPhoto(File(x.path));
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text(err ?? 'Packet pickup photo uploaded!')),
                            );
                          }
                        },
                        icon: const Icon(Icons.camera_alt, size: 15),
                        label: Text(
                          (trip['parcel_photo_url'] ?? '').toString().isNotEmpty
                              ? 'Packet Photo ✓'
                              : 'Packet Photo',
                          style: const TextStyle(fontSize: 11),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
          if (status == 'arriving' && ctrl.arrivingStartedAt != null) ...[
            const SizedBox(height: 6),
            _ArrivingWaitBadge(since: ctrl.arrivingStartedAt!),
          ],
          if (status == 'started') ...[
            const SizedBox(height: 6),
            Text(
              'Booked: ${trip['distance_km']} km • Tracked GPS: ${ctrl.trackedRideKm} km (₹${ctrl.perKmRate.toInt()}/extra km)',
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: AppTheme.accentBlue,
              ),
            ),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              if (pPhone.isNotEmpty)
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => ctrl.callPassenger(pPhone),
                    icon: const Icon(Icons.call, color: AppTheme.ecoGreen),
                    label: const Text('Call Passenger'),
                  ),
                ),
              if (pPhone.isNotEmpty) const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () {
                    final dest = status == 'started'
                        ? LatLng(
                            (trip['drop_lat'] as num).toDouble(),
                            (trip['drop_lng'] as num).toDouble(),
                          )
                        : LatLng(
                            (trip['pickup_lat'] as num).toDouble(),
                            (trip['pickup_lng'] as num).toDouble(),
                          );
                    ctrl.navigateInGoogleMaps(dest);
                  },
                  icon: const Icon(Icons.navigation, color: AppTheme.accentBlue),
                  label: const Text('Google Maps'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (status == 'accepted')
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: SlideActionButton(
                label: 'Slide: Arrived at Pickup',
                trackColor: AppTheme.accentBlue,
                onCompleted: () => ctrl.markArriving(trip['id'].toString()),
              ),
            ),
          if (status == 'accepted' || status == 'arriving')
            SlideActionButton(
              label: 'Slide: Verify OTP & Start Ride',
              trackColor: AppTheme.charcoal,
              textColor: AppTheme.primaryYellow,
              onCompleted: () async => _askOtpDialog(context),
            ),
          if (status == 'started')
            SlideActionButton(
              label: 'Slide to Complete Ride',
              trackColor: AppTheme.ecoGreen,
              loading: ctrl.completingTrip,
              onCompleted: () async {
                if (ctrl.isNearDropPoint(trip)) {
                  await ctrl.completeActiveTrip();
                } else {
                  _askSmartDropPinDialog(context);
                }
              },
            ),
          const SizedBox(height: 12),
          const Text('Quick Chat with Passenger',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12)),
          const SizedBox(height: 6),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final msg in [
                  '2 min mein aa raha hoon',
                  'Pickup par pahunch gaya hoon',
                  'Bahar aa jaiye',
                  'Call uthaiye please',
                ])
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ActionChip(
                      label: Text(msg, style: const TextStyle(fontSize: 11)),
                      onPressed: () => ctrl.sendQuickChat(msg),
                    ),
                  ),
              ],
            ),
          ),
          if (chats.isNotEmpty) ...[
            const SizedBox(height: 8),
            for (final c in chats.reversed.take(3))
              Text(
                '${c['sender'] == 'captain' ? 'You' : 'Passenger'}: ${c['text']}',
                style: const TextStyle(fontSize: 12, color: AppTheme.mutedText),
              ),
          ],
        ],
      ),
    );
  }

  void _askOtpDialog(BuildContext context) {
    final otpCtrl = TextEditingController();
    String? err;
    bool submitting = false;
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => AlertDialog(
          title: const Text('Enter 4-digit Passenger OTP'),
          content: TextField(
            controller: otpCtrl,
            keyboardType: TextInputType.number,
            maxLength: 4,
            autofocus: true,
            enabled: !submitting,
            decoration: InputDecoration(
              labelText: 'Ride OTP',
              errorText: err,
            ),
          ),
          actions: [
            TextButton(
              onPressed: submitting ? null : () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: submitting
                  ? null
                  : () async {
                      final entered = otpCtrl.text.trim();
                      if (entered.length != 4) {
                        setModal(() => err = 'Enter the 4-digit OTP.');
                        return;
                      }
                      setModal(() {
                        submitting = true;
                        err = null;
                      });
                      FocusManager.instance.primaryFocus?.unfocus();
                      final ok = await ctrl.verifyOtpAndStart(
                        trip['id'].toString(),
                        entered,
                      );
                      if (!ctx.mounted) return;
                      if (ok) {
                        Navigator.of(ctx).pop();
                      } else {
                        setModal(() {
                          submitting = false;
                          err = 'Incorrect OTP.';
                        });
                      }
                    },
              child: submitting
                  ? const SizedBox(
                      height: 16,
                      width: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Start Ride'),
            ),
          ],
        ),
      ),
    );
  }

  void _askSmartDropPinDialog(BuildContext context) {
    final pinCtrl = TextEditingController();
    String? err;
    bool submitting = false;
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => AlertDialog(
          title: const Text('Drop PIN Verification'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'You are more than 350m away from the booked Drop location. Ask Passenger for the 4-digit Smart Drop PIN shown in their GoTurant app.',
                style: TextStyle(fontSize: 12),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: pinCtrl,
                keyboardType: TextInputType.number,
                maxLength: 4,
                autofocus: true,
                enabled: !submitting,
                decoration: InputDecoration(
                  labelText: '4-digit Smart Drop PIN',
                  errorText: err,
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: submitting ? null : () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: submitting
                  ? null
                  : () async {
                      final entered = pinCtrl.text.trim();
                      if (entered.length != 4) {
                        setModal(() => err = 'Enter the 4-digit Drop PIN.');
                        return;
                      }
                      setModal(() {
                        submitting = true;
                        err = null;
                      });
                      FocusManager.instance.primaryFocus?.unfocus();
                      final resErr = await ctrl.completeWithDropPin(entered);
                      if (!ctx.mounted) return;
                      if (resErr == null) {
                        Navigator.of(ctx).pop();
                      } else {
                        setModal(() {
                          submitting = false;
                          err = resErr;
                        });
                      }
                    },
              child: submitting
                  ? const SizedBox(
                      height: 16,
                      width: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Verify & Complete'),
            ),
          ],
        ),
      ),
    );
  }
}

class _DynamicPaymentQrCard extends StatelessWidget {
  final CaptainController ctrl;
  final Map<String, dynamic> trip;

  const _DynamicPaymentQrCard({required this.ctrl, required this.trip});

  @override
  Widget build(BuildContext context) {
    final qrUri = ctrl.buildPaymentQrUri(trip);
    final bookedKm = trip['distance_km'] ?? 0;
    final actualKm = trip['actual_distance_km'] ?? bookedKm;
    final extraFare = (trip['extra_km_fare'] as num? ?? 0).toInt();
    final finalFare = (trip['final_fare'] as num? ?? 0).toInt();

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          Row(
            children: [
              const Icon(Icons.qr_code_2, color: AppTheme.ecoGreen, size: 26),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Collect Payment • ${trip['ride_code']}',
                  style: const TextStyle(
                      fontWeight: FontWeight.w900, fontSize: 16),
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: AppTheme.primaryYellow,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  '₹$finalFare',
                  style: const TextStyle(
                      fontWeight: FontWeight.w900, fontSize: 16),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: ctrl.isDark
                  ? AppTheme.darkCard
                  : const Color(0xFFF3F4F6),
              borderRadius: BorderRadius.circular(12),
              border: ctrl.isDark
                  ? Border.all(color: AppTheme.primaryYellow.withAlpha(80))
                  : null,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Booked: $bookedKm km  •  Actual GPS: $actualKm km',
                  style: const TextStyle(
                      fontWeight: FontWeight.w700, fontSize: 12),
                ),
                const SizedBox(height: 2),
                Text(
                  extraFare > 0
                      ? 'Over-KM Extra Charge: +₹$extraFare'
                      : 'No Over-KM extra charge',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 13,
                    color: extraFare > 0
                        ? AppTheme.dangerRed
                        : AppTheme.ecoGreen,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (qrUri.isNotEmpty) ...[
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.black12),
              ),
              child: QrImageView(
                data: qrUri,
                version: QrVersions.auto,
                size: 168,
                backgroundColor: Colors.white,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Customer can scan any UPI app • Auto-closes once paid online',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 11, color: AppTheme.mutedText),
            ),
          ] else
            const Padding(
              padding: EdgeInsets.all(12),
              child: Text(
                'Add your UPI ID in KYC/Profile or Company UPI in Admin Panel to generate QR.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppTheme.dangerRed),
              ),
            ),
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: trip['collected_to_company'] == true
                  ? (trip['payment_status'] == 'paid' ? const Color(0xFFDCFCE7) : const Color(0xFFFFEDD5))
                  : const Color(0xFFFEF3C7),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              trip['collected_to_company'] == true
                  ? (trip['payment_status'] == 'paid'
                      ? 'Verified Paid Online: +₹${trip['captain_wallet_delta'] ?? 0} credited to Withdrawable Wallet'
                      : 'Online Payment PENDING Verification — ₹${trip['captain_wallet_delta'] ?? 0} credits to Wallet automatically ONLY after PG confirms Paid!')
                  : 'Cash Collected: ₹$finalFare added to Total Earnings (₹${(trip['captain_wallet_delta'] as num? ?? 0).abs()} commission adjusted)',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                color: trip['collected_to_company'] == true
                    ? (trip['payment_status'] == 'paid' ? const Color(0xFF166534) : const Color(0xFF9A3412))
                    : const Color(0xFF92400E),
              ),
            ),
          ),
          const SizedBox(height: 10),
          if (trip['collected_to_company'] == true && trip['payment_status'] != 'paid') ...[
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () async {
                      final err = await ctrl.createRidePaymentOrder();
                      if (err != null && context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err)));
                      }
                    },
                    icon: const Icon(Icons.link, size: 16),
                    label: const Text('Gateway Pay Link', style: TextStyle(fontSize: 12)),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.ecoGreen,
                      foregroundColor: Colors.white,
                    ),
                    onPressed: () async {
                      final err = await ctrl.confirmPaymentAndCloseQr();
                      if (err != null && context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err)));
                      }
                    },
                    icon: const Icon(Icons.verified, size: 16),
                    label: const Text('Verify Paid', style: TextStyle(fontSize: 12)),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                onPressed: () async {
                  final err = await ctrl.switchAwaitingToCash();
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(err ?? 'Switched to Cash Collected cleanly.')),
                    );
                  }
                },
                child: const Text('Customer Paid Cash Instead'),
              ),
            ),
          ] else
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.ecoGreen,
                  foregroundColor: Colors.white,
                ),
                onPressed: () async {
                  final err = await ctrl.confirmPaymentAndCloseQr();
                  if (err != null && context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err)));
                  }
                },
                icon: const Icon(Icons.check_circle_outline),
                label: Text('Confirm ₹$finalFare Completed — Close'),
              ),
            ),
        ],
      ),
    );
  }
}

class _ArrivingWaitBadge extends StatefulWidget {
  final DateTime since;

  const _ArrivingWaitBadge({required this.since});

  @override
  State<_ArrivingWaitBadge> createState() => _ArrivingWaitBadgeState();
}

class _ArrivingWaitBadgeState extends State<_ArrivingWaitBadge> {
  Timer? _timer;
  Duration _elapsed = Duration.zero;

  @override
  void initState() {
    super.initState();
    _elapsed = DateTime.now().difference(widget.since);
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) {
        setState(() {
          _elapsed = DateTime.now().difference(widget.since);
        });
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final totalSec = _elapsed.inSeconds < 0 ? 0 : _elapsed.inSeconds;
    final mins = (totalSec ~/ 60).toString().padLeft(2, '0');
    final secs = (totalSec % 60).toString().padLeft(2, '0');
    final overtime = totalSec >= 180;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: overtime
            ? const Color(0xFFFEF2F2)
            : AppTheme.accentBlue.withAlpha(24),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: overtime ? AppTheme.dangerRed : AppTheme.accentBlue,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.timer_outlined,
            size: 16,
            color: overtime ? AppTheme.dangerRed : AppTheme.accentBlue,
          ),
          const SizedBox(width: 6),
          Text(
            'Waiting at Pickup: $mins:$secs${overtime ? ' (Extended Wait)' : ''}',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: overtime ? AppTheme.dangerRed : AppTheme.accentBlue,
            ),
          ),
        ],
      ),
    );
  }
}
