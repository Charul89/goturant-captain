import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../core/theme/app_theme.dart';
import '../core/utils/logout_confirm.dart';
import '../services/permission_service.dart';
import '../state/captain_controller.dart';
import '../widgets/help_pill_button.dart';
import '../widgets/in_app_payment_sheet.dart';
import 'order_details_screen.dart';

class CaptainEarningsScreen extends StatefulWidget {
  const CaptainEarningsScreen({super.key});

  @override
  State<CaptainEarningsScreen> createState() => _CaptainEarningsScreenState();
}

class _CaptainEarningsScreenState extends State<CaptainEarningsScreen> {
  final TextEditingController _withdrawCtrl = TextEditingController(text: '200');
  final TextEditingController _customRechargeCtrl = TextEditingController();
  String _withdrawMethod = 'upi';
  int _selectedSubTab = 1; // 0 = All earnings, 1 = Wallet (matches Screenshot #2)
  bool _txPendingOnly = false;
  String _txKindFilter = 'all'; // all | order | payout | incentive
  bool _showAllWithdrawals = false;
  String _ledgerFilter = 'all'; // all | debit | credit
  bool _showAllLedger = false;
  bool _verifyingRecharge = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final ctrl = context.read<CaptainController>();
      final credited = await ctrl.autoVerifyPendingRecharges();
      if (credited > 0 && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Pending recharge verified! Wallet balance credited.'),
          ),
        );
      }
    });
  }

  @override
  void dispose() {
    _withdrawCtrl.dispose();
    _customRechargeCtrl.dispose();
    super.dispose();
  }

  void _openEditPayoutSheet(BuildContext context, CaptainController ctrl) {
    final cap = ctrl.captain ?? {};
    final holderCtrl = TextEditingController(
        text: (cap['account_holder_name'] ?? '').toString());
    final acCtrl = TextEditingController(
        text: (cap['bank_account_number'] ?? '').toString());
    final ifscCtrl =
        TextEditingController(text: (cap['ifsc_code'] ?? '').toString());
    final upiCtrl =
        TextEditingController(text: (cap['upi_id'] ?? '').toString());
    String bankName = (cap['bank_name'] ?? '').toString();
    String bankBranch = (cap['bank_branch'] ?? '').toString();
    String? msg;
    bool checking = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => Padding(
          padding: EdgeInsets.fromLTRB(
            18,
            18,
            18,
            MediaQuery.of(ctx).viewInsets.bottom + 20,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Add / Change Bank Account & UPI',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: holderCtrl,
                  decoration:
                      const InputDecoration(labelText: 'Account Holder Name'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: acCtrl,
                  keyboardType: TextInputType.number,
                  decoration:
                      const InputDecoration(labelText: 'Bank Account Number'),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: ifscCtrl,
                        textCapitalization: TextCapitalization.characters,
                        maxLength: 11,
                        decoration: const InputDecoration(
                          labelText: 'IFSC Code',
                          counterText: '',
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton(
                      onPressed: checking
                          ? null
                          : () async {
                              setModal(() => checking = true);
                              final res = await ctrl.verifyIfsc(ifscCtrl.text);
                              setModal(() {
                                checking = false;
                                if (res == null) {
                                  bankName = '';
                                  bankBranch = '';
                                  msg = 'Invalid IFSC code.';
                                } else {
                                  bankName = res['bank'] ?? '';
                                  bankBranch = res['branch'] ?? '';
                                  msg = 'Bank Verified: $bankName ($bankBranch)';
                                }
                              });
                            },
                      child: Text(checking ? '...' : 'Verify IFSC'),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: upiCtrl,
                  decoration: const InputDecoration(
                      labelText: 'UPI ID (e.g. name@okaxis)'),
                ),
                if (msg != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    msg!,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: bankName.isNotEmpty
                          ? AppTheme.ecoGreen
                          : AppTheme.dangerRed,
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: () async {
                      final err = await ctrl.updatePayoutAccount(
                        holderName: holderCtrl.text,
                        accountNumber: acCtrl.text,
                        ifscCode: ifscCtrl.text,
                        bankName: bankName,
                        bankBranch: bankBranch,
                        upiId: upiCtrl.text,
                      );
                      if (!ctx.mounted) return;
                      if (err != null) {
                        setModal(() => msg = err);
                      } else {
                        Navigator.pop(ctx);
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                                content: Text('Bank & UPI payout details saved!')),
                          );
                        }
                      }
                    },
                    child: const Text('Save Bank & UPI Details'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _openVehicleChangeSheet(BuildContext context, CaptainController ctrl) {
    final picker = ImagePicker();
    String category = (ctrl.captain?['vehicle_category'] ?? 'e_rickshaw').toString();
    bool isLowSpeedEv = false;
    final modelCtrl = TextEditingController();
    final numberCtrl = TextEditingController();
    final rcCtrl = TextEditingController();
    final chassisCtrl = TextEditingController();
    File? rcFront;
    File? rcBack;
    File? vehPhoto;
    String? errMsg;
    bool sending = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => Padding(
          padding: EdgeInsets.fromLTRB(
            18,
            18,
            18,
            MediaQuery.of(ctx).viewInsets.bottom + 20,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Request Vehicle Change (Admin Approval)',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Submit new vehicle details. Your old vehicle stays active until Office Admin clicks Accept.',
                  style: TextStyle(fontSize: 12, color: AppTheme.mutedText),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  value: category,
                  items: const [
                    DropdownMenuItem(value: 'e_rickshaw', child: Text('E-Rickshaw')),
                    DropdownMenuItem(value: 'auto', child: Text('Auto Rickshaw')),
                    DropdownMenuItem(value: 'bike', child: Text('Bike / Electric Scooter')),
                    DropdownMenuItem(value: 'cab_non_ac', child: Text('Cab Non-AC (4-Seater)')),
                    DropdownMenuItem(value: 'cab', child: Text('Cab AC (Mini / Sedan)')),
                    DropdownMenuItem(value: 'cab_suv', child: Text('Cab SUV (6-7 Seater)')),
                  ],
                  onChanged: (v) => setModal(() {
                    category = v ?? 'e_rickshaw';
                    if (category != 'bike') isLowSpeedEv = false;
                  }),
                  decoration: const InputDecoration(labelText: 'New Vehicle Type'),
                ),
                if (category == 'bike')
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      'Low-Speed Electric Scooter (<=250W — No Plate / RC)',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                    ),
                    value: isLowSpeedEv,
                    onChanged: (v) => setModal(() => isLowSpeedEv = v),
                  ),
                const SizedBox(height: 8),
                TextField(
                  controller: modelCtrl,
                  decoration:
                      const InputDecoration(labelText: 'New Vehicle Model *'),
                ),
                const SizedBox(height: 8),
                if (isLowSpeedEv && category == 'bike')
                  TextField(
                    controller: chassisCtrl,
                    textCapitalization: TextCapitalization.characters,
                    decoration: const InputDecoration(
                        labelText: 'Chassis / Purchase Invoice Number *'),
                  )
                else ...[
                  TextField(
                    controller: numberCtrl,
                    textCapitalization: TextCapitalization.characters,
                    decoration: const InputDecoration(
                        labelText: 'New Vehicle Number Plate *'),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: rcCtrl,
                    textCapitalization: TextCapitalization.characters,
                    decoration:
                        const InputDecoration(labelText: 'New RC Number *'),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: [
                      OutlinedButton.icon(
                        onPressed: () async {
                          final x = await picker.pickImage(
                              source: ImageSource.gallery, imageQuality: 70);
                          if (x != null) setModal(() => rcFront = File(x.path));
                        },
                        icon: const Icon(Icons.photo, size: 16),
                        label: Text(rcFront == null ? 'RC Front' : 'RC Front ✓'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () async {
                          final x = await picker.pickImage(
                              source: ImageSource.gallery, imageQuality: 70);
                          if (x != null) setModal(() => rcBack = File(x.path));
                        },
                        icon: const Icon(Icons.photo, size: 16),
                        label: Text(rcBack == null ? 'RC Back' : 'RC Back ✓'),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: () async {
                    final x = await picker.pickImage(
                        source: ImageSource.gallery, imageQuality: 70);
                    if (x != null) setModal(() => vehPhoto = File(x.path));
                  },
                  icon: const Icon(Icons.camera_alt, size: 16),
                  label: Text(vehPhoto == null
                      ? 'Upload New Vehicle Photo *'
                      : 'Vehicle Photo Ready ✓'),
                ),
                if (errMsg != null) ...[
                  const SizedBox(height: 8),
                  Text(errMsg!, style: const TextStyle(color: AppTheme.dangerRed)),
                ],
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: sending
                        ? null
                        : () async {
                            if (modelCtrl.text.trim().isEmpty ||
                                vehPhoto == null) {
                              setModal(() => errMsg =
                                  'Enter Vehicle Model and upload Vehicle Photo.');
                              return;
                            }
                            if (!isLowSpeedEv &&
                                (numberCtrl.text.trim().isEmpty ||
                                    rcCtrl.text.trim().isEmpty ||
                                    rcFront == null ||
                                    rcBack == null)) {
                              setModal(() => errMsg =
                                  'Vehicle Number, RC Number & RC Front/Back photos are required.');
                              return;
                            }
                            if (isLowSpeedEv &&
                                chassisCtrl.text.trim().length < 5) {
                              setModal(() => errMsg =
                                  'Enter Chassis / Invoice number for Low-Speed EV.');
                              return;
                            }
                            setModal(() {
                              sending = true;
                              errMsg = null;
                            });
                            final err = await ctrl.submitVehicleChangeRequest(
                              newCategory: category,
                              newModel: modelCtrl.text,
                              newNumber: numberCtrl.text,
                              newRcNumber: rcCtrl.text,
                              isLowSpeedEv: isLowSpeedEv && category == 'bike',
                              chassisNumber: chassisCtrl.text,
                              rcFrontFile: rcFront,
                              rcBackFile: rcBack,
                              vehicleFile: vehPhoto!,
                            );
                            if (!ctx.mounted) return;
                            setModal(() => sending = false);
                            if (err != null) {
                              setModal(() => errMsg = err);
                            } else {
                              Navigator.pop(ctx);
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                      content: Text(
                                          'Vehicle Change Request sent to Admin!')),
                                );
                              }
                            }
                          },
                    child: Text(sending
                        ? 'Submitting Request...'
                        : 'Submit Vehicle Change Request'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _startRecharge(CaptainController ctrl, int amt) async {
    final res = await ctrl.createWalletRechargeOrderUrl(amt);
    if (!mounted) return;
    if (res.error != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(res.error!)),
      );
      return;
    }
    if (res.paymentUrl != null) {
      await InAppPaymentScreen.open(
        context,
        paymentUrl: res.paymentUrl!,
        title: 'Captain Wallet Recharge • ₹$amt',
      );
      if (mounted) {
        await _verifyRecharge(ctrl);
      }
    }
  }

  Future<void> _verifyRecharge(CaptainController ctrl) async {
    setState(() => _verifyingRecharge = true);
    final credited = await ctrl.autoVerifyPendingRecharges();
    final ok = credited > 0 || await ctrl.verifyWalletRecharge();
    if (!mounted) return;
    setState(() => _verifyingRecharge = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? 'Recharge verified! Wallet balance updated.'
              : 'Payment still pending confirmation from gateway.',
        ),
      ),
    );
  }

  String _fmtDateHeader(String? raw) {
    final dt = DateTime.tryParse(raw ?? '')?.toLocal();
    if (dt == null) return 'Recent';
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return '${dt.day.toString().padLeft(2, '0')} ${months[dt.month - 1]} ${dt.year}';
  }

  String _fmtTime(String? raw) {
    final dt = DateTime.tryParse(raw ?? '')?.toLocal();
    if (dt == null) return '';
    final hr = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final min = dt.minute.toString().padLeft(2, '0');
    final ap = dt.hour >= 12 ? 'PM' : 'AM';
    return '${hr.toString().padLeft(2, '0')}:$min $ap';
  }

  String _fmtFullDateTime(String? raw) {
    final dt = DateTime.tryParse(raw ?? '')?.toLocal();
    if (dt == null) return '-';
    return '${_fmtDateHeader(raw)}, ${_fmtTime(raw)}';
  }

  List<Map<String, dynamic>> _buildCombinedTransactions(CaptainController ctrl) {
    final List<Map<String, dynamic>> txns = [];

    for (final p in ctrl.payouts) {
      final st = (p['status'] ?? 'pending').toString().toLowerCase();
      txns.add({
        'kind': 'payout',
        'title': 'Money transferred',
        'amount': (p['amount'] as num? ?? 0).toInt(),
        'isPositive': false,
        'status': st,
        'isPending': st == 'pending' || st == 'processing' || st == 'hold',
        'created_at': (p['created_at'] ?? '').toString(),
        'subtitle': p['failure_reason']?.toString().isNotEmpty == true
            ? '${st.toUpperCase()} • ${p['failure_reason']}'
            : '${_fmtTime(p['created_at']?.toString())} • ${st.toUpperCase()}',
      });
    }

    for (final r in ctrl.rideHistory) {
      if (r['status'] != 'completed') continue;
      final fare = (r['final_fare'] as num? ?? 0).toInt();
      final comm = (r['commission_amount'] as num? ?? 0).toInt();
      final net = (fare - comm).clamp(0, fare);
      final isPending = (r['collected_to_company'] == true && r['payment_status'] != 'paid');
      txns.add({
        'kind': 'order',
        'title': 'Order earnings',
        'amount': net,
        'isPositive': true,
        'status': isPending ? 'pending' : 'paid',
        'isPending': isPending,
        'created_at': (r['completed_at'] ?? r['created_at'] ?? '').toString(),
        'subtitle': '${_fmtTime((r['completed_at'] ?? r['created_at'])?.toString())} • ${r['ride_code']}',
        'ride': r,
      });
    }

    for (final inc in ctrl.incentiveTxns) {
      txns.add({
        'kind': 'incentive',
        'title': (inc['title'] ?? 'Incentive').toString(),
        'amount': (inc['amount'] as num? ?? 0).toInt(),
        'isPositive': true,
        'status': 'paid',
        'isPending': false,
        'created_at': (inc['created_at'] ?? '').toString(),
        'subtitle': _fmtTime(inc['created_at']?.toString()),
      });
    }

    txns.sort((a, b) => (b['created_at'] as String).compareTo(a['created_at'] as String));

    return txns.where((t) {
      if (_txPendingOnly && t['isPending'] != true) return false;
      if (_txKindFilter != 'all' && t['kind'] != _txKindFilter) return false;
      return true;
    }).toList();
  }

  void _openTxFilterSheet() {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Filter Transactions', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
            const SizedBox(height: 10),
            for (final opt in [
              ('all', 'All Types'),
              ('order', 'Order earnings'),
              ('payout', 'Money transferred (Payouts)'),
              ('incentive', 'Incentives & Streak Rewards'),
            ])
              ListTile(
                title: Text(opt.$2, style: const TextStyle(fontWeight: FontWeight.w700)),
                trailing: _txKindFilter == opt.$1 ? const Icon(Icons.check, color: AppTheme.ecoGreen) : null,
                onTap: () {
                  setState(() => _txKindFilter = opt.$1);
                  Navigator.pop(ctx);
                },
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = context.watch<CaptainController>();
    final cap = ctrl.captain;
    final todayEarnings = (cap?['today_earnings'] as num? ?? 0).toInt();
    final totalTrips = (cap?['total_trips'] as num? ?? 0).toInt();
    final wallet = ctrl.walletBalance;
    final combinedTxns = _buildCombinedTransactions(ctrl);

    return RefreshIndicator(
      onRefresh: ctrl.refreshCaptainState,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Screenshot #2 Header: Earnings + Top-Right Help Pill
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Earnings',
                  style: TextStyle(fontSize: 21, fontWeight: FontWeight.w900),
                ),
              ),
              HelpPillButton(
                onPressed: () => showGoTurantHelpSheet(
                  context: context,
                  supportEmail: ctrl.supportEmail,
                  supportPhone: ctrl.supportPhone,
                  officeAddress: ctrl.officeAddress,
                  sourceScreen: 'captain_earnings',
                  onSubmitTicket: ctrl.submitSupportTicket,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          // All earnings | Wallet Tab Switcher (Screenshot #2)
          Row(
            children: [
              Expanded(
                child: InkWell(
                  onTap: () => setState(() => _selectedSubTab = 0),
                  child: Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        child: Text(
                          'All earnings',
                          style: TextStyle(
                            fontWeight: _selectedSubTab == 0 ? FontWeight.w900 : FontWeight.w600,
                            color: _selectedSubTab == 0 ? AppTheme.accentBlue : AppTheme.mutedText,
                          ),
                        ),
                      ),
                      Container(
                        height: 2.5,
                        color: _selectedSubTab == 0 ? AppTheme.accentBlue : Colors.transparent,
                      ),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: InkWell(
                  onTap: () => setState(() => _selectedSubTab = 1),
                  child: Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        child: Text(
                          'Wallet',
                          style: TextStyle(
                            fontWeight: _selectedSubTab == 1 ? FontWeight.w900 : FontWeight.w600,
                            color: _selectedSubTab == 1 ? AppTheme.accentBlue : AppTheme.mutedText,
                          ),
                        ),
                      ),
                      Container(
                        height: 2.5,
                        color: _selectedSubTab == 1 ? AppTheme.accentBlue : Colors.transparent,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const Divider(height: 1),
          const SizedBox(height: 12),

          if (_selectedSubTab == 0) ...[
            Row(
              children: [
                Expanded(
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        children: [
                          const Text('Total Earnings', style: TextStyle(fontSize: 11)),
                          Text('₹${ctrl.totalEarnings}',
                              style: const TextStyle(
                                  fontSize: 20, fontWeight: FontWeight.w900, color: AppTheme.ecoGreen)),
                        ],
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        children: [
                          const Text('Today', style: TextStyle(fontSize: 11)),
                          Text('₹$todayEarnings',
                              style: const TextStyle(
                                  fontSize: 20, fontWeight: FontWeight.w900, color: AppTheme.primaryYellowDark)),
                        ],
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        children: [
                          const Text('Trips', style: TextStyle(fontSize: 11)),
                          Text('$totalTrips',
                              style: const TextStyle(
                                  fontSize: 20, fontWeight: FontWeight.w900, color: AppTheme.accentBlue)),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                const Expanded(
                  child: Text('Transaction History', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
                ),
                TextButton(
                  onPressed: _openTxFilterSheet,
                  child: const Text('Filter', style: TextStyle(fontWeight: FontWeight.w800)),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                ChoiceChip(
                  label: const Text('All transactions'),
                  selected: !_txPendingOnly,
                  onSelected: (_) => setState(() => _txPendingOnly = false),
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: const Text('Pending'),
                  selected: _txPendingOnly,
                  onSelected: (_) => setState(() => _txPendingOnly = true),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (combinedTxns.isEmpty)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: Text('No transactions matching selected filter.'),
                ),
              )
            else
              for (int i = 0; i < combinedTxns.length; i++) ...[
                if (i == 0 ||
                    _fmtDateHeader(combinedTxns[i]['created_at']?.toString()) !=
                        _fmtDateHeader(combinedTxns[i - 1]['created_at']?.toString()))
                  Padding(
                    padding: const EdgeInsets.only(top: 10, bottom: 6),
                    child: Text(
                      _fmtDateHeader(combinedTxns[i]['created_at']?.toString()),
                      style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13),
                    ),
                  ),
                Card(
                  margin: const EdgeInsets.only(bottom: 6),
                  child: ListTile(
                    onTap: combinedTxns[i]['ride'] != null
                        ? () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => CaptainOrderDetailsScreen(
                                  ride: Map<String, dynamic>.from(combinedTxns[i]['ride'] as Map),
                                ),
                              ),
                            )
                        : null,
                    leading: CircleAvatar(
                      backgroundColor: const Color(0xFFEFF6FF),
                      child: Icon(
                        combinedTxns[i]['kind'] == 'payout'
                            ? Icons.account_balance
                            : (combinedTxns[i]['kind'] == 'incentive'
                                ? Icons.card_giftcard
                                : Icons.currency_rupee),
                        size: 18,
                        color: AppTheme.accentBlue,
                      ),
                    ),
                    title: Text(
                      combinedTxns[i]['title'].toString(),
                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
                    ),
                    subtitle: Text(
                      combinedTxns[i]['subtitle'].toString(),
                      style: TextStyle(
                        fontSize: 11,
                        color: combinedTxns[i]['status'] == 'failed' || combinedTxns[i]['status'] == 'hold'
                            ? AppTheme.dangerRed
                            : AppTheme.mutedText,
                      ),
                    ),
                    trailing: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          '${combinedTxns[i]['isPositive'] == true ? '+' : '-'} ₹${combinedTxns[i]['amount']}',
                          style: TextStyle(
                            fontWeight: FontWeight.w900,
                            fontSize: 14,
                            color: combinedTxns[i]['isPositive'] == true
                                ? AppTheme.ecoGreen
                                : (ctrl.isDark ? Colors.white : AppTheme.charcoal),
                          ),
                        ),
                        if (combinedTxns[i]['ride'] != null)
                          const Icon(Icons.chevron_right, size: 16, color: AppTheme.mutedText),
                      ],
                    ),
                  ),
                ),
              ],
          ] else ...[
            // WALLET TAB
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: ctrl.isDark ? AppTheme.darkCard : AppTheme.charcoal,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: AppTheme.primaryYellow.withAlpha(ctrl.isDark ? 140 : 40),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: AppTheme.primaryYellow,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          'ID: ${ctrl.captainCode}',
                          style: const TextStyle(
                            color: AppTheme.charcoal,
                            fontWeight: FontWeight.w900,
                            fontSize: 12,
                          ),
                        ),
                      ),
                      const Spacer(),
                      Text(
                        'Credit Limit: -₹${ctrl.creditLimit}',
                        style: const TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  const Text('Wallet Balance',
                      style: TextStyle(color: Colors.white70, fontSize: 13, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 4),
                  Text(
                    wallet < 0 ? '-₹${wallet.abs()}' : '₹$wallet',
                    style: TextStyle(
                      color: ctrl.isCreditLimitExceeded
                          ? const Color(0xFFF87171)
                          : (wallet < 0 ? const Color(0xFFFBBF24) : AppTheme.primaryYellow),
                      fontSize: 30,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  Text(
                    wallet < 0
                        ? (ctrl.isCreditLimitExceeded
                            ? 'Credit limit exceeded! Recharge ₹${(-ctrl.creditLimit - wallet)} to go ON DUTY.'
                            : 'Pending Commission • Remaining credit ₹${(ctrl.creditLimit + wallet).clamp(0, ctrl.creditLimit)} of ₹${ctrl.creditLimit}')
                        : (ctrl.minWalletReserve > 0
                            ? 'Withdrawable: ₹${ctrl.maxWithdrawable} (₹${ctrl.minWalletReserve} withdrawal reserve)'
                            : 'Withdrawable: ₹${ctrl.maxWithdrawable} • ON DUTY allowed from ₹0'),
                    style: TextStyle(
                        color: ctrl.isCreditLimitExceeded
                            ? const Color(0xFFF87171)
                            : const Color(0xFF4ADE80),
                        fontSize: 11,
                        fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final amt in [100, 200, 500])
                        ElevatedButton(
                          onPressed: () => _startRecharge(ctrl, amt),
                          child: Text('+ ₹$amt'),
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'Direct Online Recharge (Min ₹10 – Max ₹10,000)',
                    style: TextStyle(
                        color: Colors.white70,
                        fontSize: 12,
                        fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _customRechargeCtrl,
                          keyboardType: TextInputType.number,
                          style: const TextStyle(
                              color: AppTheme.charcoal,
                              fontWeight: FontWeight.w800),
                          decoration: const InputDecoration(
                            prefixText: '₹ ',
                            prefixStyle: TextStyle(
                                color: AppTheme.charcoal,
                                fontWeight: FontWeight.w900,
                                fontSize: 16),
                            hintText: 'e.g. 250',
                            hintStyle: TextStyle(
                                color: Colors.black38,
                                fontWeight: FontWeight.w500),
                            fillColor: Colors.white,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      ElevatedButton(
                        onPressed: () {
                          final amt =
                              int.tryParse(_customRechargeCtrl.text.trim()) ?? 0;
                          _startRecharge(ctrl, amt);
                        },
                        child: const Text('Add Money'),
                      ),
                    ],
                  ),
                  if (ctrl.activePaymentGateway == 'manual') ...[
                    const SizedBox(height: 8),
                    const Text(
                      'Add money anytime securely via UPI, Cards, or NetBanking.',
                      style: TextStyle(color: Colors.amberAccent, fontSize: 11),
                    ),
                  ],
                  if (ctrl.lastRechargeOrderRef.isNotEmpty || ctrl.pendingOnlineRecharges.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.white,
                          side: const BorderSide(color: AppTheme.primaryYellow),
                        ),
                        onPressed: _verifyingRecharge ? null : () => _verifyRecharge(ctrl),
                        icon: const Icon(Icons.verified_outlined, size: 16),
                        label: Text(
                          _verifyingRecharge
                              ? 'Checking Payment Gateway...'
                              : 'Verify Pending Recharge (${ctrl.pendingOnlineRecharges.isNotEmpty ? ctrl.pendingOnlineRecharges.length : 1})',
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 12),
            // Daily 0% Commission Pass Card
            Card(
              child: ListTile(
                leading: Icon(
                  ctrl.hasActiveDailyPass ? Icons.verified : Icons.bolt_rounded,
                  color: ctrl.hasActiveDailyPass ? AppTheme.ecoGreen : AppTheme.primaryYellowDark,
                  size: 30,
                ),
                title: Text(
                  ctrl.hasActiveDailyPass
                      ? '0% Commission Pass ACTIVE'
                      : '₹${ctrl.dailyPassPrice} Daily Pass (0% Commission)',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                subtitle: Text(
                  ctrl.hasActiveDailyPass
                      ? 'Keep 100% of every cash & online ride fare today!'
                      : 'Activate for 24 hours & pay zero ride commission.',
                  style: const TextStyle(fontSize: 12),
                ),
                trailing: ctrl.hasActiveDailyPass
                    ? null
                    : ElevatedButton(
                        onPressed: () async {
                          final err = await ctrl.activateDailyPass();
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(err ?? '₹${ctrl.dailyPassPrice} Daily Pass Activated!'),
                              ),
                            );
                          }
                        },
                        child: const Text('Activate'),
                      ),
              ),
            ),
            const SizedBox(height: 10),
            // Change Vehicle Card
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Expanded(
                          child: Text('Vehicle & Change Request',
                              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                        ),
                        ElevatedButton.icon(
                          onPressed: () => _openVehicleChangeSheet(context, ctrl),
                          icon: const Icon(Icons.swap_horiz, size: 16),
                          label: const Text('Change Vehicle'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Active: ${cap?['vehicle_category']} • ${cap?['vehicle_model']} (${cap?['vehicle_number']})',
                      style: const TextStyle(fontSize: 12),
                    ),
                    if (ctrl.vehicleChanges.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      for (final vc in ctrl.vehicleChanges.take(2))
                        Text(
                          'Request (${vc['new_category']} • ${vc['new_number']}): ${vc['status'].toString().toUpperCase()}',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: vc['status'] == 'approved'
                                ? AppTheme.ecoGreen
                                : (vc['status'] == 'rejected'
                                    ? AppTheme.dangerRed
                                    : AppTheme.primaryYellowDark),
                          ),
                        ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),
            // Captain Refer & Earn
            Card(
              child: ListTile(
                leading: const CircleAvatar(
                  backgroundColor: AppTheme.primaryYellow,
                  child: Icon(Icons.card_giftcard, color: AppTheme.charcoal),
                ),
                title: const Text('Refer & Earn Bonus',
                    style: TextStyle(fontWeight: FontWeight.w800)),
                subtitle: Text(
                  'Code: ${ctrl.myReferralCode} • Earn ₹${ctrl.referralBonusAmount} after friend completes ${ctrl.referralRequiredRides} ride(s)',
                  style: const TextStyle(fontSize: 12),
                ),
                trailing: TextButton(
                  onPressed: () {
                    final msg = Uri.encodeComponent(
                      'Join GoTurant Captain & earn daily with low commission! Use my referral code ${ctrl.myReferralCode} in KYC. Reward ₹${ctrl.referralBonusAmount} after ${ctrl.referralRequiredRides} completed rides! https://goturant.dpdns.org',
                    );
                    launchUrl(Uri.parse('https://wa.me/?text=$msg'),
                        mode: LaunchMode.externalApplication);
                  },
                  child: const Text('Share'),
                ),
              ),
            ),
            const SizedBox(height: 10),
            // Withdraw Card (24h Max 2 limit)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Expanded(
                          child: Text('Withdraw to Bank / UPI',
                              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                        ),
                        TextButton.icon(
                          onPressed: () => _openEditPayoutSheet(context, ctrl),
                          icon: const Icon(Icons.edit, size: 16),
                          label: const Text('Add / Change'),
                        ),
                      ],
                    ),
                    const Text(
                      'Instant Auto-Payout when enabled • Max 2 withdrawals per 24 hours',
                      style: TextStyle(fontSize: 11, color: AppTheme.mutedText, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Bank: ${(cap?['bank_account_number'] ?? '').toString().isNotEmpty ? '${cap?['account_holder_name'] ?? ''} • ${cap?['bank_account_number']} (${cap?['ifsc_code']})' : 'Not added'}',
                      style: const TextStyle(fontSize: 12),
                    ),
                    Text(
                      'UPI: ${(cap?['upi_id'] ?? '').toString().isNotEmpty ? cap!['upi_id'] : 'Not set'}',
                      style: const TextStyle(fontSize: 12),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      children: [
                        ChoiceChip(
                          label: const Text('UPI Transfer'),
                          selected: _withdrawMethod == 'upi',
                          onSelected: (_) => setState(() => _withdrawMethod = 'upi'),
                        ),
                        ChoiceChip(
                          label: const Text('Bank Account'),
                          selected: _withdrawMethod == 'bank',
                          onSelected: (_) => setState(() => _withdrawMethod = 'bank'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _withdrawCtrl,
                            keyboardType: TextInputType.number,
                            decoration: InputDecoration(
                              labelText: 'Amount (Max ₹${ctrl.maxWithdrawable})',
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        ElevatedButton(
                          onPressed: () async {
                            final amt = int.tryParse(_withdrawCtrl.text) ?? 0;
                            final err = await ctrl.requestPayout(amt, method: _withdrawMethod);
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(err ?? 'Withdrawal processed / queued cleanly!'),
                                ),
                              );
                            }
                          },
                          child: const Text('Withdraw'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            // Compact Withdrawal History with Date & Time + More History + × Close button
            Row(
              children: [
                const Expanded(
                  child: Text('Withdrawal History',
                      style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                ),
                if (ctrl.payouts.length > 1 && !_showAllWithdrawals)
                  TextButton(
                    onPressed: () => setState(() => _showAllWithdrawals = true),
                    child: Text('More History (${ctrl.payouts.length})',
                        style: const TextStyle(fontWeight: FontWeight.w800)),
                  ),
                if (_showAllWithdrawals)
                  IconButton(
                    tooltip: 'Close full history',
                    onPressed: () => setState(() => _showAllWithdrawals = false),
                    icon: const Icon(Icons.close, color: AppTheme.dangerRed),
                  ),
              ],
            ),
            if (ctrl.payouts.isEmpty)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(14),
                  child: Text('No withdrawals yet.'),
                ),
              )
            else
              for (final p in (_showAllWithdrawals ? ctrl.payouts : ctrl.payouts.take(1)))
                Card(
                  child: ListTile(
                    title: Text(
                      p['payout_method'] == 'bank' ||
                              (p['bank_account_number'] ?? '').toString().isNotEmpty
                          ? '₹${p['amount']} → Bank A/C ${p['bank_account_number']}'
                          : '₹${p['amount']} → ${p['upi_id']}',
                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
                    ),
                    subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(_fmtFullDateTime(p['created_at']?.toString()),
                            style: const TextStyle(fontSize: 11, color: AppTheme.mutedText)),
                        if ((p['failure_reason'] ?? '').toString().isNotEmpty)
                          Text(
                            p['failure_reason'].toString(),
                            style: const TextStyle(
                                fontSize: 11, color: AppTheme.dangerRed, fontWeight: FontWeight.w700),
                          ),
                      ],
                    ),
                    trailing: Text(
                      p['status'].toString().toUpperCase(),
                      style: TextStyle(
                        fontWeight: FontWeight.w900,
                        color: p['status'] == 'paid'
                            ? AppTheme.ecoGreen
                            : (['failed', 'hold', 'rejected'].contains(p['status'])
                                ? AppTheme.dangerRed
                                : AppTheme.primaryYellowDark),
                      ),
                    ),
                  ),
                ),
            const SizedBox(height: 14),
            // Transparent Wallet & Commission Deduction Ledger
            Row(
              children: [
                const Icon(Icons.receipt_long, size: 18, color: AppTheme.primaryYellowDark),
                const SizedBox(width: 6),
                const Text(
                  'Wallet & Commission History',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900),
                ),
                const Spacer(),
                Text(
                  '${ctrl.walletLedger.length} entries',
                  style: const TextStyle(fontSize: 11, color: AppTheme.mutedText, fontWeight: FontWeight.w700),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                for (final opt in [
                  {'k': 'all', 'label': 'All'},
                  {'k': 'debit', 'label': 'Deductions'},
                  {'k': 'credit', 'label': 'Credits'},
                ])
                  ChoiceChip(
                    label: Text(opt['label']!),
                    selected: _ledgerFilter == opt['k'],
                    selectedColor: AppTheme.primaryYellow,
                    onSelected: (_) => setState(() => _ledgerFilter = opt['k']!),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            () {
              final filtered = ctrl.walletLedger.where((row) {
                if (_ledgerFilter == 'all') return true;
                return (row['tx_type'] ?? '').toString() == _ledgerFilter;
              }).toList();
              if (filtered.isEmpty) {
                return const Card(
                  child: Padding(
                    padding: EdgeInsets.all(14),
                    child: Text(
                      'No wallet deductions or credits recorded yet. Completed rides, commissions, Daily Passes, recharges, and payouts will appear here with exact reasons.',
                      style: TextStyle(fontSize: 12, color: AppTheme.mutedText),
                    ),
                  ),
                );
              }
              final visible = _showAllLedger ? filtered : filtered.take(10).toList();
              return Column(
                children: [
                  for (final row in visible) ...[
                    () {
                      final txType = (row['tx_type'] ?? 'debit').toString();
                      final amt = (row['amount'] as num? ?? 0).toInt();
                      final balAfter = (row['balance_after'] as num? ?? 0).toInt();
                      final isCredit = txType == 'credit';
                      final isZero = amt == 0;
                      final amountText = isZero
                          ? '₹0 (Pass)'
                          : '${isCredit ? '+' : '-'}₹$amt';
                      final amountColor = isZero
                          ? AppTheme.mutedText
                          : (isCredit ? AppTheme.ecoGreen : AppTheme.dangerRed);
                      return Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                padding: const EdgeInsets.all(7),
                                decoration: BoxDecoration(
                                  color: amountColor.withAlpha(24),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Icon(
                                  isZero
                                      ? Icons.verified_outlined
                                      : (isCredit ? Icons.arrow_downward : Icons.arrow_upward),
                                  size: 16,
                                  color: amountColor,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      (row['title'] ?? 'Wallet Entry').toString(),
                                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      (row['reason'] ?? '').toString(),
                                      style: const TextStyle(fontSize: 11.5, color: AppTheme.mutedText, height: 1.3),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      _fmtFullDateTime(row['created_at']?.toString()),
                                      style: const TextStyle(fontSize: 10.5, color: AppTheme.mutedText),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text(
                                    amountText,
                                    style: TextStyle(
                                      fontWeight: FontWeight.w900,
                                      fontSize: 13.5,
                                      color: amountColor,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'Bal: ${balAfter < 0 ? '-₹${balAfter.abs()}' : '₹$balAfter'}',
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: AppTheme.mutedText,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      );
                    }(),
                  ],
                  if (filtered.length > 10)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton(
                        onPressed: () => setState(() => _showAllLedger = !_showAllLedger),
                        child: Text(
                          _showAllLedger
                              ? 'Show Less'
                              : 'Show All (${filtered.length} entries)',
                        ),
                      ),
                    ),
                ],
              );
            }(),
            const SizedBox(height: 12),
            Card(
              child: ListTile(
                leading: const Icon(Icons.rate_review_outlined, color: AppTheme.primaryYellowDark),
                title: const Text('Share Captain Feedback', style: TextStyle(fontWeight: FontWeight.w800)),
                subtitle: const Text(
                  'Rate your app experience or suggest new features',
                  style: TextStyle(fontSize: 11),
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _openFeedbackSheet(context, ctrl),
              ),
            ),
            const SizedBox(height: 8),
            // Dynamic Contact Us Card
            Card(
              child: ListTile(
                leading: const Icon(Icons.support_agent, color: AppTheme.accentBlue),
                title: const Text('Contact GoTurant Support', style: TextStyle(fontWeight: FontWeight.w800)),
                subtitle: Text('${ctrl.supportPhone} • ${ctrl.supportEmail}\n${ctrl.officeAddress}',
                    style: const TextStyle(fontSize: 11)),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => showGoTurantHelpSheet(
                  context: context,
                  supportEmail: ctrl.supportEmail,
                  supportPhone: ctrl.supportPhone,
                  officeAddress: ctrl.officeAddress,
                  sourceScreen: 'captain_contact',
                  onSubmitTicket: ctrl.submitSupportTicket,
                ),
              ),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () async {
                await CaptainPermissionService.requestAll();
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                        content: Text('Location, Camera, Photos & Notification permissions checked.')),
                  );
                }
              },
              icon: const Icon(Icons.security),
              label: const Text('Check App Permissions'),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(foregroundColor: AppTheme.dangerRed),
              onPressed: () => confirmCaptainLogout(context, ctrl.logout),
              icon: const Icon(Icons.logout),
              label: const Text('Logout'),
            ),
          ],
        ],
      ),
    );
  }

  void _openFeedbackSheet(BuildContext context, CaptainController ctrl) {
    int stars = 5;
    final cats = ['Ride Alerts', 'Payouts & Wallet', 'Work Zone & Map', 'Suggestion'];
    String selectedCat = cats.first;
    final commentCtrl = TextEditingController();
    bool submitting = false;

    showModalBottomSheet(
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
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.rate_review, color: AppTheme.primaryYellowDark),
                    SizedBox(width: 8),
                    Text(
                      'Share Captain Feedback',
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                const Text('Rate your Captain app experience',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                const SizedBox(height: 6),
                Row(
                  children: List.generate(5, (i) {
                    final s = i + 1;
                    return IconButton(
                      onPressed: () => setModal(() => stars = s),
                      icon: Icon(
                        s <= stars ? Icons.star : Icons.star_border,
                        color: AppTheme.primaryYellowDark,
                        size: 30,
                      ),
                    );
                  }),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: cats.map((c) {
                    return ChoiceChip(
                      label: Text(c, style: const TextStyle(fontSize: 11)),
                      selected: selectedCat == c,
                      onSelected: (_) => setModal(() => selectedCat = c),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: commentCtrl,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Your Feedback / Suggestion',
                    hintText: 'Share ideas or issues to help improve GoTurant Captain...',
                  ),
                ),
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: submitting
                        ? null
                        : () async {
                            setModal(() => submitting = true);
                            final err = await ctrl.submitFeedback(
                              stars: stars,
                              category: selectedCat,
                              comment: commentCtrl.text,
                            );
                            if (ctx.mounted) {
                              setModal(() => submitting = false);
                              if (err == null) {
                                Navigator.pop(ctx);
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text('Thank you! Feedback submitted to GoTurant.'),
                                    ),
                                  );
                                }
                              } else {
                                ScaffoldMessenger.of(ctx).showSnackBar(
                                  SnackBar(content: Text(err)),
                                );
                              }
                            }
                          },
                    child: Text(submitting ? 'Submitting...' : 'Submit Feedback'),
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
