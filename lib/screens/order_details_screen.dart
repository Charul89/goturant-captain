import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/theme/app_theme.dart';
import '../state/captain_controller.dart';
import '../widgets/help_pill_button.dart';

class CaptainOrderDetailsScreen extends StatelessWidget {
  final Map<String, dynamic> ride;

  const CaptainOrderDetailsScreen({super.key, required this.ride});

  String _formatDateTime(String? raw) {
    final dt = DateTime.tryParse(raw ?? '')?.toLocal();
    if (dt == null) return '';
    final hr = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final min = dt.minute.toString().padLeft(2, '0');
    final ap = dt.hour >= 12 ? 'pm' : 'am';
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return '$hr:$min $ap | ${dt.day} ${months[dt.month - 1]}, ${dt.year}';
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = context.watch<CaptainController>();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final rideCode = (ride['ride_code'] ?? '').toString();
    final isParcel = (ride['booking_type'] ?? 'ride') == 'parcel';
    final catRaw = (ride['vehicle_category'] ?? ctrl.captain?['vehicle_category'] ?? 'e_rickshaw').toString();
    final catLabel = switch (catRaw) {
      'e_rickshaw' => 'E-Rickshaw',
      'auto' => 'Auto',
      'bike' => 'Bike',
      'cab_non_ac' => 'Cab Non-AC',
      'cab' => 'Cab AC',
      'cab_suv' => 'Cab SUV',
      _ => 'Auto',
    };
    final status = (ride['status'] ?? 'completed').toString();
    final statusCap = status.isEmpty
        ? 'Completed'
        : '${status[0].toUpperCase()}${status.substring(1)}';
    final fare = (ride['final_fare'] as num? ?? 0).toInt();
    final comm = (ride['commission_amount'] as num? ?? 0).toInt();
    final netEarning = (fare - comm).clamp(0, fare);
    final km = (ride['actual_distance_km'] ?? ride['distance_km'] ?? 0).toDouble();
    final dur = (ride['duration_min'] as num? ?? 0).toInt();
    final mins = dur > 0 ? dur : (km * 3).round().clamp(2, 180);
    final perKmEarned = km > 0 ? (netEarning / km).toStringAsFixed(1) : netEarning.toString();
    final pickupKm = (ride['pickup_distance_km'] as num? ?? 0.5).toDouble();
    final pm = (ride['payment_method'] ?? 'cash').toString().toUpperCase();
    final ps = (ride['payment_status'] ?? 'pending').toString().toUpperCase();
    final walletDelta = (ride['captain_wallet_delta'] as num? ?? 0).toInt();
    final dtLabel = _formatDateTime((ride['completed_at'] ?? ride['created_at'])?.toString());

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '$catLabel ${isParcel ? 'Parcel' : 'Order'} details',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900),
            ),
            if (dtLabel.isNotEmpty)
              Text(
                dtLabel,
                style: const TextStyle(fontSize: 11, color: AppTheme.mutedText, fontWeight: FontWeight.w600),
              ),
          ],
        ),
        actions: [
          HelpPillButton(
            onPressed: () => showGoTurantHelpSheet(
              context: context,
              supportEmail: ctrl.supportEmail,
              supportPhone: ctrl.supportPhone,
              officeAddress: ctrl.officeAddress,
              rideCode: rideCode,
              sourceScreen: 'captain_order_details',
              onSubmitTicket: ctrl.submitSupportTicket,
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          Card(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Order ID : #$rideCode',
                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
                      ),
                      if (isParcel)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: AppTheme.primaryYellow.withAlpha(65),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Text(
                            'PARCEL',
                            style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    statusCap,
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 14,
                      color: status == 'cancelled' ? AppTheme.dangerRed : AppTheme.ecoGreen,
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Estimated Earning',
                    style: TextStyle(fontSize: 13, color: AppTheme.mutedText, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '₹$netEarning',
                    style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w900),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${km.toStringAsFixed(2)} km  •  $mins min',
                    style: const TextStyle(fontSize: 13, color: AppTheme.mutedText, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      const Icon(Icons.check_circle, color: AppTheme.ecoGreen, size: 18),
                      const SizedBox(width: 6),
                      Text(
                        '₹$perKmEarned per km earned',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.ecoGreen,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Estimated Route',
                    style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Column(
                        children: [
                          Icon(Icons.circle, size: 10, color: isDark ? Colors.white : Colors.black87),
                          Container(width: 1.5, height: 42, color: Colors.grey.shade400),
                          Icon(Icons.arrow_downward, size: 14, color: isDark ? Colors.white : Colors.black87),
                        ],
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Pickup ${pickupKm.toStringAsFixed(1)} km',
                              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
                            ),
                            Text(
                              (ride['pickup_name'] ?? '').toString(),
                              style: const TextStyle(fontSize: 13, color: AppTheme.mutedText),
                            ),
                            if ((ride['pickup_landmark'] ?? '').toString().trim().isNotEmpty)
                              Text(
                                'Landmark: ${ride['pickup_landmark']}',
                                style: const TextStyle(fontSize: 11, color: AppTheme.accentBlue, fontWeight: FontWeight.w700),
                              ),
                            const SizedBox(height: 16),
                            Text(
                              'Drop ${km.toStringAsFixed(2)} km',
                              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
                            ),
                            Text(
                              (ride['drop_name'] ?? '').toString(),
                              style: const TextStyle(fontSize: 13, color: AppTheme.mutedText),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Payment & Wallet Breakdown', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14)),
                  const SizedBox(height: 8),
                  _RowPair('Total Customer Fare', '₹$fare'),
                  _RowPair('Platform Commission', '-₹$comm'),
                  _RowPair('Your Net Earning', '₹$netEarning', bold: true),
                  _RowPair('Payment Method & Status', '$pm • $ps'),
                  _RowPair(
                    'Wallet Settlement Delta',
                    '${walletDelta >= 0 ? '+' : ''}₹$walletDelta',
                    color: walletDelta >= 0 ? AppTheme.ecoGreen : AppTheme.dangerRed,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RowPair extends StatelessWidget {
  final String label;
  final String val;
  final bool bold;
  final Color? color;

  const _RowPair(this.label, this.val, {this.bold = false, this.color});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(fontSize: 13, color: AppTheme.mutedText)),
          Text(
            val,
            style: TextStyle(
              fontSize: 13,
              fontWeight: bold ? FontWeight.w900 : FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}
