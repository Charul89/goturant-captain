import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/theme/app_theme.dart';
import '../state/captain_controller.dart';
import '../widgets/help_pill_button.dart';
import 'order_details_screen.dart';

class CaptainHistoryScreen extends StatefulWidget {
  const CaptainHistoryScreen({super.key});

  @override
  State<CaptainHistoryScreen> createState() => _CaptainHistoryScreenState();
}

class _CaptainHistoryScreenState extends State<CaptainHistoryScreen> {
  String _period = '1m'; // today | 1w | 1m | 1y
  String _payFilter = 'all'; // all | cash | upi | wallet
  String _query = '';
  DateTime? _customStart;
  DateTime? _customEnd;

  Future<void> _pickCustomRange() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: now.subtract(const Duration(days: 365)),
      lastDate: now,
    );
    if (picked != null) {
      setState(() {
        _period = 'custom';
        _customStart = picked.start;
        _customEnd = picked.end.add(const Duration(days: 1));
      });
    }
  }

  List<Map<String, dynamic>> _filteredRides(List<Map<String, dynamic>> all) {
    final now = DateTime.now();
    DateTime? after;
    if (_period == 'today') {
      after = DateTime(now.year, now.month, now.day);
    } else if (_period == '1w') {
      after = now.subtract(const Duration(days: 7));
    } else if (_period == '1m') {
      after = now.subtract(const Duration(days: 30));
    } else if (_period == '1y') {
      after = now.subtract(const Duration(days: 365));
    }

    final q = _query.trim().toLowerCase();
    return all.where((r) {
      final created = DateTime.tryParse((r['created_at'] ?? '').toString());
      if (_period == 'custom' && _customStart != null && _customEnd != null) {
        if (created == null ||
            created.isBefore(_customStart!) ||
            created.isAfter(_customEnd!)) {
          return false;
        }
      } else if (after != null && created != null && created.isBefore(after)) {
        return false;
      }

      final pm = (r['payment_method'] ?? 'cash').toString().toLowerCase();
      if (_payFilter != 'all' && pm != _payFilter) return false;

      if (q.isNotEmpty) {
        final code = (r['ride_code'] ?? '').toString().toLowerCase();
        final pName = (r['pickup_name'] ?? '').toString().toLowerCase();
        final dName = (r['drop_name'] ?? '').toString().toLowerCase();
        final prof = r['profiles'] as Map<String, dynamic>?;
        final passPhone = (prof?['phone'] ?? '').toString().toLowerCase();
        if (!code.contains(q) &&
            !pName.contains(q) &&
            !dName.contains(q) &&
            !passPhone.contains(q)) {
          return false;
        }
      }
      return true;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = context.watch<CaptainController>();
    final items = _filteredRides(ctrl.rideHistory);
    final completed = items.where((r) => r['status'] == 'completed').toList();
    final totalFare = completed.fold<int>(
        0, (s, r) => s + (r['final_fare'] as num? ?? 0).toInt());
    final cashCount =
        completed.where((r) => (r['payment_method'] ?? 'cash') == 'cash').length;
    final onlineCount = completed.length - cashCount;

    return RefreshIndicator(
      onRefresh: ctrl.refreshCaptainState,
      child: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Ride History (1 Year Retention)',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
                ),
              ),
              TextButton.icon(
                onPressed: _pickCustomRange,
                icon: const Icon(Icons.date_range, size: 16),
                label: const Text('Dates'),
              ),
              HelpPillButton(
                onPressed: () => showGoTurantHelpSheet(
                  context: context,
                  supportEmail: ctrl.supportEmail,
                  supportPhone: ctrl.supportPhone,
                  officeAddress: ctrl.officeAddress,
                  sourceScreen: 'captain_history',
                  onSubmitTicket: ctrl.submitSupportTicket,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          TextField(
            onChanged: (v) => setState(() => _query = v),
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.search),
              hintText: 'Search Ride ID, location or customer phone...',
            ),
          ),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final opt in [
                  ('today', 'Today'),
                  ('1w', '1 Week'),
                  ('1m', 'Last 30 Days'),
                  ('1y', '1 Year'),
                ])
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: Text(opt.$2),
                      selected: _period == opt.$1,
                      onSelected: (_) => setState(() => _period = opt.$1),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final pf in [
                  ('all', 'All Payments'),
                  ('cash', 'CASH'),
                  ('upi', 'UPI'),
                  ('wallet', 'WALLET'),
                ])
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: Text(pf.$2),
                      selected: _payFilter == pf.$1,
                      onSelected: (_) => setState(() => _payFilter = pf.$1),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: ctrl.isDark ? AppTheme.darkCard : AppTheme.charcoal,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _StatCol('Trips', '${completed.length}', Colors.white),
                _StatCol('Total ₹', '₹$totalFare', AppTheme.primaryYellow),
                _StatCol('Cash', '$cashCount', const Color(0xFFFBBF24)),
                _StatCol('UPI/Online', '$onlineCount', const Color(0xFF4ADE80)),
              ],
            ),
          ),
          const SizedBox(height: 10),
          if (items.isEmpty)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(20),
                child: Text('No rides found for selected dates/filter.'),
              ),
            )
          else
            for (final r in items) _buildRideCard(r),
        ],
      ),
    );
  }

  Widget _buildRideCard(Map<String, dynamic> r) {
    final pm = (r['payment_method'] ?? 'cash').toString().toUpperCase();
    final isCash = pm == 'CASH';
    final status = (r['status'] ?? '').toString().toUpperCase();
    final fare = (r['final_fare'] as num? ?? 0).toInt();
    final comm = (r['commission_amount'] as num? ?? 0).toInt();
    final delta = (r['captain_wallet_delta'] as num? ?? 0).toInt();
    final km = r['actual_distance_km'] ?? r['distance_km'] ?? 0;
    final dt = DateTime.tryParse((r['created_at'] ?? '').toString())?.toLocal();
    final dtStr = dt != null
        ? '${dt.day}/${dt.month}/${dt.year} ${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}'
        : '';

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => CaptainOrderDetailsScreen(ride: r),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    '${r['booking_type'] == 'parcel' ? '📦 ' : ''}${r['ride_code']} • $status',
                    style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: isCash
                          ? const Color(0xFFFEF3C7)
                          : const Color(0xFFDCFCE7),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      pm,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w900,
                        color: isCash
                            ? const Color(0xFFB45309)
                            : const Color(0xFF15803D),
                      ),
                    ),
                  ),
                  const Spacer(),
                  Text(
                    '₹$fare',
                    style: const TextStyle(
                        fontWeight: FontWeight.w900, fontSize: 16),
                  ),
                  const SizedBox(width: 4),
                  const Icon(Icons.chevron_right, size: 18, color: AppTheme.mutedText),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                '${r['pickup_name']} → ${r['drop_name']}',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 6),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('$km km • Comm: ₹$comm',
                      style: const TextStyle(
                          fontSize: 11, color: AppTheme.mutedText)),
                  Text(
                    'Wallet: ${delta >= 0 ? '+' : ''}₹$delta',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: delta >= 0 ? AppTheme.ecoGreen : AppTheme.dangerRed,
                    ),
                  ),
                ],
              ),
              if (dtStr.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 3),
                  child: Text(dtStr,
                      style: const TextStyle(
                          fontSize: 10, color: AppTheme.mutedText)),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatCol extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _StatCol(this.label, this.value, this.color);

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(value,
            style: TextStyle(
                color: color, fontWeight: FontWeight.w900, fontSize: 16)),
        const SizedBox(height: 2),
        Text(label,
            style: const TextStyle(color: Colors.white70, fontSize: 11)),
      ],
    );
  }
}
