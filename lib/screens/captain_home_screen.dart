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
import '../widgets/in_app_payment_sheet.dart';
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
  LatLng? _lastMapCenter;
  String _lastFittedTripKey = '';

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
    if (state == AppLifecycleState.resumed && mounted) {
      _checkAlertReadiness();
      final ctrl = context.read<CaptainController>();
      ctrl.refreshLocationOnResume();
      ctrl.autoVerifyPendingRecharges();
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
    final dialogKey = '$topId:${top['offer_expires_at'] ?? ''}';
    if (topId.isEmpty || dialogKey == _shownCallDialogRideId) return;
    _shownCallDialogRideId = dialogKey;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final pickupKm = OsmService.haversineKm(
        ctrl.currentLocation,
        LatLng(
          (top['pickup_lat'] as num).toDouble(),
          (top['pickup_lng'] as num).toDouble(),
        ),
      );
      bool dialogClosed = false;
      void safeCloseDialog(BuildContext dlgCtx) {
        if (dialogClosed) return;
        dialogClosed = true;
        if (dlgCtx.mounted && Navigator.of(dlgCtx).canPop()) {
          Navigator.of(dlgCtx).pop();
        }
      }
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => Consumer<CaptainController>(
          builder: (_, liveCtrl, __) {
            final stillWaiting = liveCtrl.pendingRides
                .any((r) => (r['id'] ?? '').toString() == topId);
            if (!stillWaiting || liveCtrl.activeTrip != null) {
              WidgetsBinding.instance.addPostFrameCallback((_) => safeCloseDialog(ctx));
            }
            final isParcel = top['booking_type'] == 'parcel';
            final fare = top['final_fare'] ?? 0;
            final rideCat = (top['vehicle_category'] ?? 'e_rickshaw').toString();
            final tierLabel = switch (rideCat) {
              'cab_non_ac' => 'CAB NON-AC (Without AC)',
              'cab' => 'CAB AC',
              'cab_suv' => 'CAB SUV (6-7 Seater)',
              'auto' => 'AUTO',
              'bike' => 'BIKE',
              _ => 'E-RICKSHAW',
            };
            final payLabel = (top['payment_method'] ?? 'cash').toString().toUpperCase() == 'CASH'
                ? 'Cash Payment (₹$fare) • $tierLabel'
                : 'Online Payment (₹$fare) • $tierLabel';
            final deadline = liveCtrl.offerDeadline(top);
            return Dialog(
              backgroundColor: Colors.transparent,
              insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Material(
                        color: Colors.white,
                        shape: const CircleBorder(),
                        child: IconButton(
                          icon: const Icon(Icons.volume_off, color: AppTheme.charcoal, size: 20),
                          tooltip: 'Mute ringtone',
                          onPressed: liveCtrl.stopRideAlertSound,
                        ),
                      ),
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.white,
                          foregroundColor: AppTheme.charcoal,
                          elevation: 3,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                        ),
                        onPressed: () {
                          dialogClosed = true;
                          liveCtrl.rejectRide(topId);
                          if (ctx.mounted && Navigator.of(ctx).canPop()) {
                            Navigator.of(ctx).pop();
                          }
                        },
                        child: const Text(
                          'Skip Order',
                          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Stack(
                    clipBehavior: Clip.none,
                    alignment: Alignment.topCenter,
                    children: [
                      Container(
                        margin: const EdgeInsets.only(top: 32),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(18),
                          boxShadow: const [
                            BoxShadow(color: Colors.black38, blurRadius: 20, offset: Offset(0, 8)),
                          ],
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.fromLTRB(16, 40, 16, 14),
                              decoration: const BoxDecoration(
                                color: Color(0xFF152935),
                                borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
                              ),
                              child: Column(
                                children: [
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(
                                        isParcel ? Icons.inventory_2_rounded : Icons.directions_bike_rounded,
                                        color: AppTheme.primaryYellow,
                                        size: 24,
                                      ),
                                      const SizedBox(width: 8),
                                      Text(
                                        isParcel ? 'Parcel Delivery' : 'GoTurant Ride',
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontWeight: FontWeight.w900,
                                          fontSize: 17,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    payLabel,
                                    style: const TextStyle(
                                      color: Color(0xFFCBD5E1),
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.all(16),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Column(
                                        children: [
                                          const SizedBox(height: 4),
                                          Container(
                                            width: 11,
                                            height: 11,
                                            decoration: const BoxDecoration(
                                              color: Color(0xFF16A34A),
                                              shape: BoxShape.circle,
                                            ),
                                          ),
                                          Container(width: 2, height: 28, color: const Color(0xFFE2E8F0)),
                                          Container(
                                            width: 11,
                                            height: 11,
                                            decoration: const BoxDecoration(
                                              color: Color(0xFFDC2626),
                                              shape: BoxShape.circle,
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              'Pickup • $pickupKm km away',
                                              style: const TextStyle(
                                                fontWeight: FontWeight.w900,
                                                fontSize: 13,
                                                color: Colors.black87,
                                              ),
                                            ),
                                            Text(
                                              '${top['pickup_name'] ?? ''}',
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(fontSize: 12.5, color: Color(0xFF4B5563)),
                                            ),
                                            const SizedBox(height: 10),
                                            Text(
                                              'Drop • ${top['distance_km'] ?? 0} kms',
                                              style: const TextStyle(
                                                fontWeight: FontWeight.w900,
                                                fontSize: 13,
                                                color: Colors.black87,
                                              ),
                                            ),
                                            Text(
                                              '${top['drop_name'] ?? ''}',
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(fontSize: 12.5, color: Color(0xFF4B5563)),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 16),
                                  Row(
                                    children: [
                                      SizedBox(
                                        height: 50,
                                        width: 52,
                                        child: OutlinedButton(
                                          style: OutlinedButton.styleFrom(
                                            padding: EdgeInsets.zero,
                                            foregroundColor: AppTheme.charcoal,
                                            side: const BorderSide(color: Color(0xFFD1D5DB)),
                                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                          ),
                                          onPressed: () {
                                            dialogClosed = true;
                                            liveCtrl.rejectRide(topId);
                                            if (ctx.mounted && Navigator.of(ctx).canPop()) {
                                              Navigator.of(ctx).pop();
                                            }
                                          },
                                          child: const Icon(Icons.close, size: 22),
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: SizedBox(
                                          height: 50,
                                          child: ElevatedButton(
                                            style: ElevatedButton.styleFrom(
                                              backgroundColor: AppTheme.primaryYellow,
                                              foregroundColor: AppTheme.charcoal,
                                              elevation: 0,
                                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                            ),
                                            onPressed: () async {
                                              dialogClosed = true;
                                              final err = await liveCtrl.acceptRide(topId);
                                              if (ctx.mounted && Navigator.of(ctx).canPop()) {
                                                Navigator.of(ctx).pop();
                                              }
                                              if (err != null && context.mounted) {
                                                ScaffoldMessenger.of(context)
                                                    .showSnackBar(SnackBar(content: Text(err)));
                                              }
                                            },
                                            child: Row(
                                              mainAxisAlignment: MainAxisAlignment.center,
                                              children: [
                                                const Text(
                                                  'ACCEPT RIDE',
                                                  style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15),
                                                ),
                                                const SizedBox(width: 10),
                                                _RapidoTimerRing(
                                                  deadline: deadline,
                                                  size: 30,
                                                  compact: true,
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      Positioned(
                        top: 0,
                        child: _RapidoTimerRing(
                          deadline: deadline,
                          size: 64,
                          onExpired: () {
                            dialogClosed = true;
                            liveCtrl.expireTimedOutOffer(topId);
                            if (ctx.mounted && Navigator.of(ctx).canPop()) {
                              Navigator.of(ctx).pop();
                            }
                          },
                        ),
                      ),
                    ],
                  ),
                ],
              ),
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
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(20),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Captain Performance & Active Quests',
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
              if (ctrl.activeCampaigns.isNotEmpty) ...[
                const SizedBox(height: 12),
                const Text(
                  'Live Cash Bonus Quests & Peak Hours',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900),
                ),
                const SizedBox(height: 6),
                for (final camp in ctrl.activeCampaigns)
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFEFCE8),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFFDE047)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.emoji_events, color: Color(0xFFCA8A04), size: 22),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                (camp['title'] ?? 'Bonus Quest').toString(),
                                style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13.5, color: Colors.black87),
                              ),
                              Text(
                                camp['campaign_type'] == 'daily_quest'
                                    ? 'Today: ${ctrl.todayCompletedRides}/${camp['target_rides'] ?? 5} rides • Auto-credited to wallet'
                                    : 'Peak Hour: ${camp['start_hour']}:00 - ${camp['end_hour']}:00 (+₹${camp['bonus_amount']} per ride)',
                                style: const TextStyle(fontSize: 11.5, color: Colors.black54),
                              ),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                          decoration: BoxDecoration(
                            color: const Color(0xFF16A34A),
                            borderRadius: BorderRadius.circular(99),
                          ),
                          child: Text(
                            '+₹${camp['bonus_amount'] ?? 0}',
                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 12),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
              decoration: BoxDecoration(
                color: Theme.of(context).brightness == Brightness.dark
                    ? AppTheme.darkInput
                    : const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: Theme.of(context).brightness == Brightness.dark
                      ? Colors.white12
                      : const Color(0xFFE2E8F0),
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  _MiniStatCol(label: 'Rating', value: '${ctrl.captainRating.toStringAsFixed(1)}★', color: AppTheme.primaryYellowDark),
                  _MiniStatCol(label: 'Accept Rate', value: '${ctrl.acceptanceRatePercent}%', color: AppTheme.ecoGreen),
                  _MiniStatCol(label: 'Cancel Rate', value: '${ctrl.cancelRatePercent}%', color: ctrl.cancelRatePercent > 15 ? AppTheme.dangerRed : AppTheme.accentBlue),
                  _MiniStatCol(label: 'Trips', value: '${ctrl.totalTripsCount}', color: AppTheme.charcoal),
                ],
              ),
            ),
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Auto-Accept Nearby Rides', style: TextStyle(fontWeight: FontWeight.w800)),
              subtitle: const Text('Automatically accept rides dispatched directly to you'),
              value: ctrl.autoAcceptRides,
              onChanged: (v) {
                ctrl.toggleAutoAcceptRides(v);
                Navigator.pop(ctx);
              },
            ),
            if (((ctrl.captain?['vehicle_category'] ?? '') == 'cab' ||
                (ctrl.captain?['vehicle_category'] ?? '') == 'cab_suv'))
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Accept Economy / Lower Cab Tiers', style: TextStyle(fontWeight: FontWeight.w800)),
                subtitle: Text(
                  (ctrl.captain?['vehicle_category'] == 'cab_suv')
                      ? 'Also receive Cab AC & Cab Non-AC rides when idle'
                      : 'Also receive Cab Non-AC (Without AC) rides when idle',
                ),
                value: ctrl.allowLowerCabTiers,
                onChanged: (v) {
                  ctrl.toggleAllowLowerCabTiers(v);
                  Navigator.pop(ctx);
                },
              ),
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

  Future<void> _openQuickWalletRechargeSheet(
    CaptainController ctrl,
  ) async {
    final amtCtrl = TextEditingController(text: '100');
    String? msg;
    bool busy = false;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => Padding(
          padding: EdgeInsets.fromLTRB(
            18,
            18,
            18,
            MediaQuery.of(ctx).viewInsets.bottom + 20,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.account_balance_wallet, color: AppTheme.ecoGreen),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'Captain Wallet & Online Pay',
                      style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900),
                    ),
                  ),
                  Text(
                    '₹${ctrl.walletBalance}',
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w900,
                      color: AppTheme.ecoGreen,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                'Credit Limit: -₹${ctrl.creditLimit} • Recharge via UPI, Cards, or NetBanking inside app.',
                style: const TextStyle(fontSize: 12, color: AppTheme.mutedText),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                children: [
                  for (final preset in [50, 100, 200, 500])
                    ActionChip(
                      label: Text('₹$preset', style: const TextStyle(fontWeight: FontWeight.w800)),
                      onPressed: () => amtCtrl.text = '$preset',
                    ),
                ],
              ),
              const SizedBox(height: 10),
              TextField(
                controller: amtCtrl,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  prefixText: '₹ ',
                  labelText: 'Recharge Amount (₹10 – ₹10,000)',
                  errorText: msg,
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.ecoGreen,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 13),
                      ),
                      onPressed: busy
                          ? null
                          : () async {
                              final amt = int.tryParse(amtCtrl.text.trim()) ?? 0;
                              if (amt < 10 || amt > 10000) {
                                setModal(() => msg = 'Enter ₹10 to ₹10,000');
                                return;
                              }
                              setModal(() {
                                busy = true;
                                msg = null;
                              });
                              try {
                                final res = await ctrl.createWalletRechargeOrderUrl(amt);
                                if (res.error != null) {
                                  if (ctx.mounted) {
                                    setModal(() {
                                      busy = false;
                                      msg = res.error;
                                    });
                                  }
                                  return;
                                }
                                if (res.paymentUrl != null && ctx.mounted) {
                                  Navigator.pop(ctx);
                                  if (!mounted) return;
                                  await InAppPaymentScreen.open(
                                    context,
                                    paymentUrl: res.paymentUrl!,
                                    title: 'Recharge Wallet • ₹$amt',
                                  );
                                  if (mounted) {
                                    final ok = await ctrl.verifyWalletRecharge();
                                    if (mounted) {
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        SnackBar(
                                          content: Text(ok
                                              ? 'Wallet recharged successfully!'
                                              : 'Checking gateway status — open Earnings -> Wallet to verify.'),
                                        ),
                                      );
                                    }
                                  }
                                }
                              } finally {
                                if (ctx.mounted) setModal(() => busy = false);
                              }
                            },
                      icon: const Icon(Icons.qr_code_2),
                      label: Text(busy ? 'Opening...' : 'Pay Online (In-App)'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    amtCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = context.watch<CaptainController>();
    final activeTrip = ctrl.activeTrip;
    final cap = ctrl.captain;
    final vehicleCategory = (cap?['vehicle_category'] ?? 'e_rickshaw').toString();
    _maybeShowIncomingRideDialog(context, ctrl);
    if (activeTrip == null &&
        (_lastMapCenter == null ||
            OsmService.haversineKm(_lastMapCenter!, ctrl.currentLocation) > 0.15)) {
      final target = ctrl.currentLocation;
      _lastMapCenter = target;
      _lastFittedTripKey = '';
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        try {
          _mapController.move(target, 14.8);
        } catch (_) {}
      });
    } else if (activeTrip != null) {
      final fKey = '${activeTrip['id']}:${activeTrip['status']}';
      if (_lastFittedTripKey != fKey) {
        _lastFittedTripKey = fKey;
        final pts = <LatLng>[
          ctrl.currentLocation,
          LatLng((activeTrip['pickup_lat'] as num).toDouble(), (activeTrip['pickup_lng'] as num).toDouble()),
          LatLng((activeTrip['drop_lat'] as num).toDouble(), (activeTrip['drop_lng'] as num).toDouble()),
          ...ctrl.navRoute,
        ];
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          try {
            final bounds = LatLngBounds.fromPoints(pts);
            if ((bounds.north - bounds.south).abs() < 0.0005 &&
                (bounds.east - bounds.west).abs() < 0.0005) {
              _mapController.move(ctrl.currentLocation, 15.2);
            } else {
              _mapController.fitCamera(
                CameraFit.bounds(bounds: bounds, padding: const EdgeInsets.all(46)),
              );
            }
          } catch (_) {}
        });
      }
    }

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
        // Rapido-Style Top Duty Pill Bar + Dark Today's Earnings Header
        Container(
          decoration: BoxDecoration(
            color: ctrl.isDark ? AppTheme.darkCard : Colors.white,
            border: Border(
              bottom: BorderSide(
                color: ctrl.isDark ? Colors.white12 : const Color(0xFFE2E8F0),
              ),
            ),
          ),
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
          child: Row(
            children: [
              CaptainVehicleArt3D(
                category: vehicleCategory,
                width: 40,
                height: 28,
                podium: true,
              ),
              const Spacer(),
              GestureDetector(
                onTap: () async {
                  final nextVal = !(ctrl.isOnDutyFree || ctrl.isOnRide);
                  final err = await ctrl.toggleDuty(nextVal);
                  if (err != null && context.mounted) {
                    ScaffoldMessenger.of(context)
                        .showSnackBar(SnackBar(content: Text(err)));
                  }
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(99),
                    border: Border.all(
                      color: ctrl.isOnDutyFree || ctrl.isOnRide
                          ? const Color(0xFF16A34A)
                          : const Color(0xFFD1D5DB),
                      width: 2,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        ctrl.isOnRide
                            ? 'ON RIDE'
                            : (ctrl.isOnDutyFree ? 'ON DUTY' : 'OFFLINE'),
                        style: TextStyle(
                          color: ctrl.isOnRide
                              ? AppTheme.primaryYellowDark
                              : (ctrl.isOnDutyFree
                                  ? const Color(0xFF16A34A)
                                  : Colors.black54),
                          fontWeight: FontWeight.w900,
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        width: 18,
                        height: 18,
                        decoration: BoxDecoration(
                          color: ctrl.isOnDutyFree || ctrl.isOnRide
                              ? const Color(0xFF16A34A)
                              : Colors.grey.shade400,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const Spacer(),
              IconButton(
                onPressed: ctrl.triggerSos,
                icon: const Icon(Icons.sos, color: AppTheme.dangerRed, size: 26),
                tooltip: 'Emergency SOS',
              ),
            ],
          ),
        ),
        InkWell(
          onTap: () => _openStreakAndControlsSheet(context, ctrl),
          child: Container(
            width: double.infinity,
            color: const Color(0xFF1F2937),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Row(
              children: [
                const Text(
                  "Today's",
                  style: TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.w700),
                ),
                const SizedBox(width: 6),
                Text(
                  '₹${ctrl.todayEarnings}.0',
                  style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w900),
                ),
                const Spacer(),
                InkWell(
                  borderRadius: BorderRadius.circular(999),
                  onTap: () => _openQuickWalletRechargeSheet(ctrl),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: AppTheme.primaryYellow.withAlpha(32),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: AppTheme.primaryYellow, width: 1.1),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.account_balance_wallet, size: 13, color: AppTheme.primaryYellow),
                        const SizedBox(width: 5),
                        Text(
                          'Wallet ₹${ctrl.walletBalance} • Pay',
                          style: const TextStyle(
                            color: Color(0xFFFDE047),
                            fontSize: 11.5,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                const Icon(Icons.keyboard_arrow_down, color: Colors.white70, size: 18),
              ],
            ),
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
        if (ctrl.isSuspended)
          Container(
            width: double.infinity,
            color: const Color(0xFFFEE2E2),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Row(
              children: [
                const Icon(Icons.gpp_bad, size: 18, color: AppTheme.dangerRed),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Cooldown Active (Strikes: ${ctrl.strikeCount}) • ${ctrl.blockReason.isNotEmpty ? ctrl.blockReason : 'Duty paused by Admin'}',
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.dangerRed,
                    ),
                  ),
                ),
              ],
            ),
          ),
        if (ctrl.gpsDisabled && !ctrl.gpsBannerDismissed)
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
                  onPressed: ctrl.dismissGpsBanner,
                  child: const Text('Not now', style: TextStyle(fontSize: 12)),
                ),
                TextButton(
                  onPressed: ctrl.openDeviceLocationSettings,
                  child: const Text('Turn On', style: TextStyle(fontWeight: FontWeight.w800)),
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
                      : (ctrl.isDark ? AppTheme.primaryYellow : AppTheme.charcoal),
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
                          : (ctrl.isDark ? const Color(0xFFFDE68A) : AppTheme.charcoal),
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
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF15803D), Color(0xFF16A34A)],
              ),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                const CircleAvatar(
                  radius: 14,
                  backgroundColor: Colors.white,
                  child: Icon(Icons.timer_outlined, color: Color(0xFF15803D), size: 17),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        ctrl.hasZeroCommissionStreakPass
                            ? '0% Commission Streak ACTIVE'
                            : 'Incentive streak active (${ctrl.todayCompletedRides} rides today)',
                        style: const TextStyle(color: Colors.white70, fontSize: 10.5, fontWeight: FontWeight.w700),
                      ),
                      Text(
                        '${ctrl.streakRidesCount}/${ctrl.streakTarget} Orders Complete',
                        style: const TextStyle(color: Colors.white, fontSize: 13.5, fontWeight: FontWeight.w900),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                  decoration: BoxDecoration(
                    color: AppTheme.primaryYellow,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: const Text(
                    'Live',
                    style: TextStyle(color: AppTheme.charcoal, fontSize: 11, fontWeight: FontWeight.w900),
                  ),
                ),
              ],
            ),
          ),
        ),

        // Live Map View + Demand Zones + Work Zone / Best Pickup Pills
        Expanded(
          flex: (activeTrip == null && ctrl.awaitingPaymentTrip != null) ? 2 : 5,
          child: Stack(
            children: [
              Container(
                color: const Color(0xFFF3F4F6),
                child: FlutterMap(
                  mapController: _mapController,
                  options: MapOptions(
                    initialCenter: ctrl.currentLocation,
                    initialZoom: 14.8,
                  ),
                  children: [
                    TileLayer(
                      urlTemplate:
                          'https://mt{s}.google.com/vt/lyrs=m&hl=en&x={x}&y={y}&z={z}',
                      subdomains: const ['0', '1', '2', '3'],
                      maxZoom: 20,
                      userAgentPackageName: 'in.goturant.captain',
                    ),
                  if (activeTrip == null && ctrl.showHighDemandAreas && ctrl.demandZones.isNotEmpty)
                    CircleLayer(
                      circles: [
                        for (final dz in ctrl.demandZones)
                          CircleMarker(
                            point: LatLng((dz['lat'] as num).toDouble(), (dz['lng'] as num).toDouble()),
                            radius: 620,
                            useRadiusInMeter: true,
                            color: const Color(0xFFEF4444).withAlpha(65),
                            borderColor: const Color(0xFFDC2626).withAlpha(185),
                            borderStrokeWidth: 2,
                          ),
                      ],
                    ),
                  if (ctrl.navRoute.isNotEmpty)
                    PolylineLayer(
                      polylines: [
                        Polyline(
                          points: ctrl.navRoute,
                          strokeWidth: 6.0,
                          borderStrokeWidth: 2.0,
                          borderColor: const Color(0xFF1E3A8A),
                          color: const Color(0xFF2563EB),
                        ),
                      ],
                    ),
                  MarkerLayer(
                    markers: [
                      ...markers,
                      if (activeTrip == null && ctrl.showHighDemandAreas)
                        for (final dz in ctrl.demandZones.take(5))
                          Marker(
                            point: LatLng((dz['lat'] as num).toDouble(), (dz['lng'] as num).toDouble()),
                            width: 36,
                            height: 36,
                            child: Container(
                              decoration: BoxDecoration(
                                color: const Color(0xFF16A34A),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: Colors.white, width: 2),
                                boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 5)],
                              ),
                              alignment: Alignment.center,
                              child: Text(
                                ctrl.surgeEnabled ? '${ctrl.maxSurgeMultiplier}x' : '₹',
                                style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w900),
                              ),
                            ),
                          ),
                    ],
                  ),
                  ],
                ),
              ),
              if (activeTrip != null)
                Positioned(
                  top: 10,
                  left: 10,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: AppTheme.charcoal.withAlpha(230),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppTheme.primaryYellow, width: 1.2),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.route, color: AppTheme.primaryYellow, size: 15),
                        const SizedBox(width: 6),
                        Text(
                          activeTrip['status'] == 'started'
                              ? 'To Drop • ${OsmService.haversineKm(ctrl.currentLocation, LatLng((activeTrip['drop_lat'] as num).toDouble(), (activeTrip['drop_lng'] as num).toDouble()))} km'
                              : 'To Pickup • ${OsmService.haversineKm(ctrl.currentLocation, LatLng((activeTrip['pickup_lat'] as num).toDouble(), (activeTrip['pickup_lng'] as num).toDouble()))} km',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              Positioned(
                top: 10,
                right: 10,
                child: FloatingActionButton.small(
                  heroTag: 'cap_gps_fab',
                  backgroundColor: Colors.white,
                  foregroundColor: AppTheme.charcoal,
                  onPressed: () async {
                    await ctrl.refreshLocationNow(userInitiated: true);
                    if (!mounted) return;
                    _mapController.move(ctrl.currentLocation, 15.0);
                  },
                  child: const Icon(Icons.my_location),
                ),
              ),
              if (activeTrip == null)
                Positioned(
                  left: 10,
                  right: 10,
                  bottom: 8,
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(20),
                            boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 6)],
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Text(
                                'High demand',
                                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 11.5, color: Colors.black87),
                              ),
                              const SizedBox(width: 4),
                              SizedBox(
                                height: 28,
                                child: Switch(
                                  value: ctrl.showHighDemandAreas,
                                  activeColor: const Color(0xFFDC2626),
                                  onChanged: ctrl.toggleHighDemandAreas,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 6),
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
                        const SizedBox(width: 6),
                        ActionChip(
                          avatar: const Icon(Icons.currency_rupee, size: 16, color: AppTheme.accentBlue),
                          backgroundColor: Colors.white,
                          label: const Text(
                            'Best Pickup',
                            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12, color: Colors.black87),
                          ),
                          onPressed: () => _focusBestPickup(context, ctrl),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),

        // Bottom Active Trip OR Dynamic Payment QR OR Incoming Ride Requests
        Expanded(
          flex: (activeTrip == null && ctrl.awaitingPaymentTrip != null) ? 8 : 5,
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
              final rid = r['id'].toString();
              final isParcel = r['booking_type'] == 'parcel';
              final fare = r['final_fare'] ?? 0;
              final payText = (r['payment_method'] ?? 'cash').toString().toUpperCase();
              final rTier = switch ((r['vehicle_category'] ?? '').toString()) {
                'cab_non_ac' => 'CAB NON-AC',
                'cab' => 'CAB AC',
                'cab_suv' => 'CAB SUV',
                'auto' => 'AUTO',
                'bike' => 'BIKE',
                _ => 'E-RICKSHAW',
              };
              final deadline = ctrl.offerDeadline(r);
              final pickupKm = OsmService.haversineKm(
                ctrl.currentLocation,
                LatLng((r['pickup_lat'] as num).toDouble(),
                    (r['pickup_lng'] as num).toDouble()),
              );
              return Card(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18),
                  side: const BorderSide(color: Color(0xFFE5E7EB), width: 1.5),
                ),
                elevation: 2,
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          CircleAvatar(
                            radius: 17,
                            backgroundColor: const Color(0xFFF3F4F6),
                            child: Icon(
                              isParcel ? Icons.inventory_2 : Icons.directions_bike,
                              color: AppTheme.charcoal,
                              size: 18,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${idx + 1} Order • ${isParcel ? 'PARCEL' : rTier}',
                                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: AppTheme.mutedText),
                                ),
                                Text(
                                  '₹$fare ($payText)',
                                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900),
                                ),
                              ],
                            ),
                          ),
                          _RapidoTimerRing(
                            deadline: deadline,
                            size: 38,
                            onExpired: () => ctrl.expireTimedOutOffer(rid),
                          ),
                        ],
                      ),
                      const Divider(height: 18),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Column(
                            children: [
                              const SizedBox(height: 4),
                              Container(width: 9, height: 9, decoration: const BoxDecoration(color: Color(0xFF16A34A), shape: BoxShape.circle)),
                              Container(width: 1.5, height: 20, color: const Color(0xFFD1D5DB)),
                              Container(width: 9, height: 9, decoration: const BoxDecoration(color: Color(0xFFDC2626), shape: BoxShape.circle)),
                            ],
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('${r['pickup_name']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5)),
                                const SizedBox(height: 8),
                                Text('${r['drop_name']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Text('Pickup: $pickupKm Km', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
                          const SizedBox(width: 16),
                          Text('Drop: ${r['distance_km']} Km', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          SizedBox(
                            height: 46,
                            width: 48,
                            child: OutlinedButton(
                              style: OutlinedButton.styleFrom(
                                padding: EdgeInsets.zero,
                                foregroundColor: AppTheme.charcoal,
                                side: const BorderSide(color: Color(0xFFD1D5DB)),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              ),
                              onPressed: () => ctrl.rejectRide(rid),
                              child: const Icon(Icons.close, size: 20),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: SizedBox(
                              height: 46,
                              child: ElevatedButton(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: AppTheme.primaryYellow,
                                  foregroundColor: AppTheme.charcoal,
                                  elevation: 0,
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                ),
                                onPressed: () async {
                                  final err = await ctrl.acceptRide(rid);
                                  if (err != null && context.mounted) {
                                    ScaffoldMessenger.of(context)
                                        .showSnackBar(SnackBar(content: Text(err)));
                                  }
                                },
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    const Text(
                                      'Accept',
                                      style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15),
                                    ),
                                    const SizedBox(width: 10),
                                    _RapidoTimerRing(
                                      deadline: deadline,
                                      size: 28,
                                      compact: true,
                                    ),
                                  ],
                                ),
                              ),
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
                onCompleted: () async {
                  try {
                    await ctrl.markArriving(trip['id'].toString());
                  } catch (e) {
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          backgroundColor: AppTheme.dangerRed,
                          content: Text(CaptainController.friendlyErrorMessage(e)),
                        ),
                      );
                    }
                  }
                },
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
                  try {
                    await ctrl.completeActiveTrip();
                  } catch (e) {
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          backgroundColor: AppTheme.dangerRed,
                          content: Text(CaptainController.friendlyErrorMessage(
                            e,
                            fallback: 'Could not complete ride. Please try again.',
                          )),
                        ),
                      );
                    }
                  }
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

  Future<void> _askOtpDialog(BuildContext context) async {
    final otpCtrl = TextEditingController();
    String? err;
    bool submitting = false;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Text('Enter 4-Digit Pickup OTP'),
          content: TextField(
            controller: otpCtrl,
            keyboardType: TextInputType.number,
            maxLength: 4,
            autofocus: true,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, letterSpacing: 8),
            enabled: !submitting,
            decoration: InputDecoration(
              labelText: 'Ride OTP',
              errorText: err,
              errorMaxLines: 3,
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
                      final entered = otpCtrl.text.replaceAll(RegExp(r'\D'), '');
                      if (entered.length != 4) {
                        setModal(() => err = 'Enter the 4-digit OTP.');
                        return;
                      }
                      setModal(() {
                        submitting = true;
                        err = null;
                      });
                      FocusManager.instance.primaryFocus?.unfocus();
                      try {
                        final resErr = await ctrl.verifyOtpAndStart(
                          trip['id'].toString(),
                          entered,
                        );
                        if (resErr == null) {
                          if (ctx.mounted) Navigator.of(ctx).pop();
                        } else if (ctx.mounted) {
                          setModal(() {
                            submitting = false;
                            err = resErr;
                          });
                        }
                      } catch (e) {
                        if (ctx.mounted) {
                          setModal(() {
                            submitting = false;
                            err = CaptainController.friendlyErrorMessage(
                              e,
                              fallback: 'Could not verify OTP. Try again.',
                            );
                          });
                        }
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
    otpCtrl.dispose();
  }

  Future<void> _askSmartDropPinDialog(BuildContext context) async {
    final pinCtrl = TextEditingController();
    String? err;
    bool submitting = false;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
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
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, letterSpacing: 8),
                enabled: !submitting,
                decoration: InputDecoration(
                  labelText: '4-digit Smart Drop PIN',
                  errorText: err,
                  errorMaxLines: 3,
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
                      final entered = pinCtrl.text.replaceAll(RegExp(r'\D'), '');
                      if (entered.length != 4) {
                        setModal(() => err = 'Enter the 4-digit Drop PIN.');
                        return;
                      }
                      setModal(() {
                        submitting = true;
                        err = null;
                      });
                      FocusManager.instance.primaryFocus?.unfocus();
                      try {
                        final resErr = await ctrl.completeWithDropPin(entered);
                        if (resErr == null) {
                          if (ctx.mounted) Navigator.of(ctx).pop();
                        } else if (ctx.mounted) {
                          setModal(() {
                            submitting = false;
                            err = resErr;
                          });
                        }
                      } catch (e) {
                        if (ctx.mounted) {
                          setModal(() {
                            submitting = false;
                            err = CaptainController.friendlyErrorMessage(
                              e,
                              fallback: 'Could not complete ride. Try again.',
                            );
                          });
                        }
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
    pinCtrl.dispose();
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
    final waitFare = (trip['waiting_fare'] as num? ?? 0).toInt();
    final nightFare = (trip['night_fare'] as num? ?? 0).toInt();
    final finalFare = (trip['final_fare'] as num? ?? 0).toInt();
    final payMethod = (trip['payment_method'] ?? 'cash').toString().toUpperCase();
    final isCompanyUpi = trip['collected_to_company'] == true;
    final isPaid = trip['payment_status'] == 'paid';

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 16),
      child: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: isCompanyUpi && !isPaid
                    ? const [Color(0xFF1E3A8A), Color(0xFF2563EB)]
                    : const [Color(0xFF15803D), Color(0xFF16A34A)],
              ),
              borderRadius: BorderRadius.circular(18),
            ),
            child: Row(
              children: [
                const CircleAvatar(
                  radius: 20,
                  backgroundColor: Colors.white24,
                  child: Icon(Icons.payments_rounded, color: Colors.white, size: 22),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${payMethod == 'CASH' ? 'COLLECT CASH / UPI' : 'ONLINE COLLECTION'} • ${trip['ride_code']}',
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Booked $bookedKm km • Actual $actualKm km',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                  decoration: BoxDecoration(
                    color: AppTheme.primaryYellow,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Text(
                    '₹$finalFare',
                    style: const TextStyle(
                      color: AppTheme.charcoal,
                      fontWeight: FontWeight.w900,
                      fontSize: 22,
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (extraFare > 0 || waitFare > 0 || nightFare > 0) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                if (extraFare > 0)
                  _FareTagChip(label: 'Extra KM +₹$extraFare', color: AppTheme.dangerRed),
                if (waitFare > 0)
                  _FareTagChip(label: 'Waiting +₹$waitFare', color: const Color(0xFFB45309)),
                if (nightFare > 0)
                  _FareTagChip(label: 'Night +₹$nightFare', color: const Color(0xFF4338CA)),
              ],
            ),
          ],
          const SizedBox(height: 10),
          if (qrUri.isNotEmpty)
            Container(
              width: double.infinity,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: AppTheme.primaryYellow, width: 2),
                boxShadow: const [
                  BoxShadow(color: Color(0x18000000), blurRadius: 12, offset: Offset(0, 4)),
                ],
              ),
              child: Column(
                children: [
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 14),
                    decoration: const BoxDecoration(
                      color: AppTheme.charcoal,
                      borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const GoTurantCaptainOvalBadge(fontSize: 12),
                        const SizedBox(width: 8),
                        const Flexible(
                          child: Text(
                            'SCAN & PAY VIA ANY UPI APP',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: AppTheme.primaryYellow,
                              fontWeight: FontWeight.w900,
                              fontSize: 11.5,
                              letterSpacing: 0.5,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
                    child: Column(
                      children: [
                        QrImageView(
                          data: qrUri,
                          version: QrVersions.auto,
                          size: 162,
                          backgroundColor: Colors.white,
                        ),
                        const SizedBox(height: 8),
                        const Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            _UpiAppPill(label: 'GPay', color: Color(0xFF1A73E8)),
                            SizedBox(width: 6),
                            _UpiAppPill(label: 'PhonePe', color: Color(0xFF5F259F)),
                            SizedBox(width: 6),
                            _UpiAppPill(label: 'Paytm', color: Color(0xFF00BAF2)),
                            SizedBox(width: 6),
                            _UpiAppPill(label: 'BHIM', color: Color(0xFF16A34A)),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'UPI: ${ctrl.paymentUpiId}',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: Colors.black54,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            )
          else
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFFFEF2F2),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppTheme.dangerRed),
              ),
              child: const Text(
                'Add your UPI ID in Profile or Company UPI in Admin Panel to show QR code.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppTheme.dangerRed, fontWeight: FontWeight.w700),
              ),
            ),
          const SizedBox(height: 10),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: isCompanyUpi
                  ? (isPaid ? const Color(0xFFDCFCE7) : const Color(0xFFFFEDD5))
                  : const Color(0xFFFEF3C7),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              isCompanyUpi
                  ? (isPaid
                      ? 'Verified Paid Online: +₹${trip['captain_wallet_delta'] ?? 0} credited to Wallet'
                      : 'Online Payment Pending — ₹${trip['captain_wallet_delta'] ?? 0} credits automatically after confirmation')
                  : 'Cash Ride Completed: ₹$finalFare added to Total Earnings (Commission: ₹${(trip['captain_wallet_delta'] as num? ?? 0).abs()})',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w800,
                color: isCompanyUpi
                    ? (isPaid ? const Color(0xFF166534) : const Color(0xFF9A3412))
                    : const Color(0xFF92400E),
              ),
            ),
          ),
          const SizedBox(height: 10),
          if (isCompanyUpi && !isPaid) ...[
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () async {
                      final res = await ctrl.createRidePaymentOrderUrl();
                      if (res.error != null) {
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(res.error!)));
                        }
                        return;
                      }
                      if (res.paymentUrl != null && context.mounted) {
                        await InAppPaymentScreen.open(
                          context,
                          paymentUrl: res.paymentUrl!,
                          title: 'Collect Ride Payment',
                        );
                        if (context.mounted) {
                          final verifyErr = await ctrl.confirmPaymentAndCloseQr();
                          if (verifyErr != null && context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(verifyErr)));
                          }
                        }
                      }
                    },
                    icon: const Icon(Icons.qr_code_scanner, size: 16),
                    label: const Text('In-App Pay', style: TextStyle(fontSize: 12)),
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
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                onPressed: () async {
                  final err = await ctrl.confirmPaymentAndCloseQr();
                  if (err != null && context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err)));
                  }
                },
                icon: const Icon(Icons.check_circle_outline),
                label: Text('Cash Collected (₹$finalFare) • Next Ride', style: const TextStyle(fontWeight: FontWeight.w900)),
              ),
            ),
        ],
      ),
    );
  }
}

class _MiniStatCol extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _MiniStatCol({required this.label, required this.value, required this.color});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          value,
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w900,
            color: (isDark && color == AppTheme.charcoal) ? Colors.white : color,
          ),
        ),
        Text(
          label,
          style: const TextStyle(fontSize: 10.5, color: AppTheme.mutedText, fontWeight: FontWeight.w700),
        ),
      ],
    );
  }
}

class _FareTagChip extends StatelessWidget {
  final String label;
  final Color color;

  const _FareTagChip({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withAlpha(25),
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: color.withAlpha(110)),
      ),
      child: Text(
        label,
        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: color),
      ),
    );
  }
}

class _UpiAppPill extends StatelessWidget {
  final String label;
  final Color color;

  const _UpiAppPill({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withAlpha(22),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withAlpha(80)),
      ),
      child: Text(
        label,
        style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w900, color: color),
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

class _RapidoTimerRing extends StatefulWidget {
  final DateTime deadline;
  final double size;
  final bool compact;
  final VoidCallback? onExpired;

  const _RapidoTimerRing({
    required this.deadline,
    this.size = 56,
    this.compact = false,
    this.onExpired,
  });

  @override
  State<_RapidoTimerRing> createState() => _RapidoTimerRingState();
}

class _RapidoTimerRingState extends State<_RapidoTimerRing> {
  Timer? _timer;
  int _sec = 20;
  bool _firedExpired = false;

  @override
  void initState() {
    super.initState();
    _syncTime();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) _syncTime();
    });
  }

  @override
  void didUpdateWidget(covariant _RapidoTimerRing oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.deadline != widget.deadline) {
      _firedExpired = false;
      _syncTime();
    }
  }

  void _syncTime() {
    final diff = widget.deadline.difference(DateTime.now()).inSeconds;
    final clamped = diff.clamp(0, 20);
    setState(() => _sec = clamped);
    if (diff <= 0 && !_firedExpired && widget.onExpired != null) {
      _firedExpired = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        widget.onExpired?.call();
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final urgent = _sec <= 5;
    final ringColor = urgent ? AppTheme.dangerRed : const Color(0xFF16A34A);
    return Container(
      width: widget.size,
      height: widget.size,
      decoration: const BoxDecoration(
        color: Colors.white,
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(color: Colors.black12, blurRadius: 6, offset: Offset(0, 2)),
        ],
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          SizedBox(
            width: widget.size - 4,
            height: widget.size - 4,
            child: CircularProgressIndicator(
              value: (_sec / 20.0).clamp(0.0, 1.0),
              strokeWidth: widget.compact ? 3.2 : 5.0,
              backgroundColor: const Color(0xFFE5E7EB),
              valueColor: AlwaysStoppedAnimation<Color>(ringColor),
            ),
          ),
          Text(
            '$_sec',
            style: TextStyle(
              color: Colors.black87,
              fontWeight: FontWeight.w900,
              fontSize: widget.compact ? 12 : (widget.size * 0.34),
            ),
          ),
        ],
      ),
    );
  }
}
