import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import '../core/theme/app_theme.dart';
import '../core/utils/logout_confirm.dart';
import '../services/osm_service.dart';
import '../state/captain_controller.dart';
import '../widgets/captain_vehicle_art.dart';

class CaptainKycScreen extends StatefulWidget {
  const CaptainKycScreen({super.key});

  @override
  State<CaptainKycScreen> createState() => _CaptainKycScreenState();
}

class _CaptainKycScreenState extends State<CaptainKycScreen> {
  final _picker = ImagePicker();
  int _step = 0;

  // Step 1: Personal Details
  final _nameCtrl = TextEditingController();
  final _fatherNameCtrl = TextEditingController();
  final _dobCtrl = TextEditingController();
  final _cityCtrl = TextEditingController(text: 'Auraiya');
  final _villageCtrl = TextEditingController();
  final _districtCtrl = TextEditingController();
  final _stateCtrl = TextEditingController(text: 'Uttar Pradesh');
  final _pincodeCtrl = TextEditingController();
  final _refCtrl = TextEditingController();
  File? _profileFile;
  bool _detectingLocation = false;

  // Step 2: Identity (Aadhaar) & Safe Compliance
  final _aadhaarCtrl = TextEditingController();
  final _policeStationCtrl = TextEditingController();
  File? _aadhaarFrontFile;
  File? _aadhaarBackFile;
  File? _pccFile;
  bool _selfDeclarationAccepted = false;

  // Step 3: Driving & Vehicle
  final _dlCtrl = TextEditingController();
  File? _dlFrontFile;
  File? _dlBackFile;
  String _vehicleCategory = 'e_rickshaw';
  bool _isLowSpeedEv = false;
  final _modelCtrl = TextEditingController();
  final _numberCtrl = TextEditingController();
  final _chassisCtrl = TextEditingController();
  final _rcCtrl = TextEditingController();
  File? _rcFrontFile;
  File? _rcBackFile;
  File? _vehicleFile;

  // Step 4: Bank & Payout
  final _holderCtrl = TextEditingController();
  final _acCtrl = TextEditingController();
  final _acConfirmCtrl = TextEditingController();
  final _ifscCtrl = TextEditingController();
  final _upiCtrl = TextEditingController();
  String _verifiedBankName = '';
  String _verifiedBranch = '';
  bool _verifyingIfsc = false;

  bool _submitting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final ctrl = context.read<CaptainController>();
      final cap = ctrl.captain;
      final prof = ctrl.profile;
      final name = (cap?['kyc_full_name'] ?? prof?['full_name'] ?? '').toString();
      final dob = (cap?['kyc_dob'] ?? cap?['dob'] ?? '').toString();
      final city = (cap?['kyc_city'] ?? cap?['city'] ?? '').toString();
      if (name.isNotEmpty && _nameCtrl.text.isEmpty) _nameCtrl.text = name;
      if (dob.isNotEmpty && _dobCtrl.text.isEmpty) _dobCtrl.text = dob;
      if (city.isNotEmpty) _cityCtrl.text = city;
      final father = (cap?['father_name'] ?? '').toString();
      final ps = (cap?['police_station'] ?? '').toString();
      final village = (cap?['village_area'] ?? '').toString();
      final district = (cap?['district'] ?? '').toString();
      final st = (cap?['state'] ?? '').toString();
      final pin = (cap?['pincode'] ?? '').toString();
      if (father.isNotEmpty) _fatherNameCtrl.text = father;
      if (ps.isNotEmpty) _policeStationCtrl.text = ps;
      if (village.isNotEmpty) _villageCtrl.text = village;
      if (district.isNotEmpty) _districtCtrl.text = district;
      if (st.isNotEmpty) _stateCtrl.text = st;
      if (pin.isNotEmpty) _pincodeCtrl.text = pin;
    });
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _fatherNameCtrl.dispose();
    _dobCtrl.dispose();
    _cityCtrl.dispose();
    _villageCtrl.dispose();
    _districtCtrl.dispose();
    _stateCtrl.dispose();
    _pincodeCtrl.dispose();
    _policeStationCtrl.dispose();
    _refCtrl.dispose();
    _aadhaarCtrl.dispose();
    _dlCtrl.dispose();
    _modelCtrl.dispose();
    _numberCtrl.dispose();
    _chassisCtrl.dispose();
    _rcCtrl.dispose();
    _holderCtrl.dispose();
    _acCtrl.dispose();
    _acConfirmCtrl.dispose();
    _ifscCtrl.dispose();
    _upiCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto(void Function(File) onPicked) async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              leading: const Icon(Icons.camera_alt),
              title: const Text('Take Photo with Camera'),
              onTap: () => Navigator.pop(ctx, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library),
              title: const Text('Choose from Gallery'),
              onTap: () => Navigator.pop(ctx, ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source == null) return;
    final x = await _picker.pickImage(source: source, imageQuality: 72);
    if (x != null) {
      setState(() {
        onPicked(File(x.path));
        _error = null;
      });
    }
  }

  Future<void> _pickDob() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime(now.year - 25, 1, 1),
      firstDate: DateTime(1955),
      lastDate: DateTime(now.year - 18, 12, 31),
    );
    if (picked != null) {
      setState(() {
        _dobCtrl.text =
            '${picked.day.toString().padLeft(2, '0')}/${picked.month.toString().padLeft(2, '0')}/${picked.year}';
      });
    }
  }

  Future<void> _verifyIfsc() async {
    setState(() {
      _verifyingIfsc = true;
      _error = null;
    });
    final res = await context
        .read<CaptainController>()
        .verifyIfsc(_ifscCtrl.text);
    if (!mounted) return;
    setState(() {
      _verifyingIfsc = false;
      if (res == null) {
        _verifiedBankName = '';
        _verifiedBranch = '';
        _error = 'Invalid IFSC code. Check 11-character bank IFSC.';
      } else {
        _verifiedBankName = res['bank'] ?? '';
        _verifiedBranch = res['branch'] ?? '';
      }
    });
  }

  void _openHelpDialog(CaptainController ctrl) {
    final subj = TextEditingController(text: 'KYC Verification Help');
    final desc = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Captain KYC Help'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
                controller: subj,
                decoration: const InputDecoration(labelText: 'Topic')),
            const SizedBox(height: 8),
            TextField(
              controller: desc,
              maxLines: 3,
              decoration:
                  const InputDecoration(labelText: 'Describe document issue'),
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              final err = await ctrl.submitSupportTicket(
                subject: subj.text,
                message: desc.text,
              );
              if (ctx.mounted) {
                Navigator.pop(ctx);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text(err ?? 'Help request sent to Admin!')),
                );
              }
            },
            child: const Text('Send'),
          ),
        ],
      ),
    );
  }

  bool _validateStep() {
    if (_step == 0) {
      if (_nameCtrl.text.trim().isEmpty ||
          _fatherNameCtrl.text.trim().isEmpty ||
          _dobCtrl.text.trim().isEmpty ||
          _cityCtrl.text.trim().isEmpty ||
          _profileFile == null) {
        setState(() => _error =
            'Please fill Full Name, Father Name, Date of Birth, City & upload your Photo.');
        return false;
      }
    } else if (_step == 1) {
      final aad = _aadhaarCtrl.text.replaceAll(RegExp(r'\D'), '');
      if (aad.length != 12 ||
          _aadhaarFrontFile == null ||
          _aadhaarBackFile == null) {
        setState(() => _error =
            'Upload Aadhaar Front & Back photos and enter valid 12-digit Aadhaar number.');
        return false;
      }
      if (!_selfDeclarationAccepted) {
        setState(() => _error =
            'Please tick the Self-Declaration checkbox to continue.');
        return false;
      }
    } else if (_step == 2) {
      if (_isLowSpeedEv && _vehicleCategory == 'bike') {
        if (_modelCtrl.text.trim().isEmpty ||
            _chassisCtrl.text.trim().length < 5 ||
            _vehicleFile == null) {
          setState(() => _error =
              'For Low-Speed Electric Scooter (No Plate), enter Scooter Model, Chassis/Bill Number & upload Scooter Photo.');
          return false;
        }
      } else {
        final dlClean =
            _dlCtrl.text.trim().replaceAll(RegExp(r'[^a-zA-Z0-9]'), '');
        if (dlClean.length < 10 ||
            _dlFrontFile == null ||
            _dlBackFile == null ||
            _modelCtrl.text.trim().isEmpty ||
            _numberCtrl.text.trim().isEmpty ||
            _rcCtrl.text.trim().isEmpty ||
            _rcFrontFile == null ||
            _rcBackFile == null ||
            _vehicleFile == null) {
          setState(() => _error =
              'Complete Driving License (Front & Back + No), Vehicle details & RC (Front & Back + No).');
          return false;
        }
      }
    } else if (_step == 3) {
      final ac = _acCtrl.text.trim();
      final ac2 = _acConfirmCtrl.text.trim();
      final ifsc = _ifscCtrl.text.trim().toUpperCase();
      if (_holderCtrl.text.trim().isEmpty ||
          ac.length < 9 ||
          ac != ac2 ||
          ifsc.length != 11) {
        setState(() => _error =
            'Enter matching Bank Account Number, Account Holder Name & 11-char IFSC.');
        return false;
      }
    }
    setState(() => _error = null);
    return true;
  }

  Future<void> _submitAll() async {
    if (!_validateStep()) return;
    setState(() {
      _submitting = true;
      _error = null;
    });
    final err = await context.read<CaptainController>().submitKycDocuments(
          fullName: _nameCtrl.text,
          fatherName: _fatherNameCtrl.text,
          policeStation: _policeStationCtrl.text,
          dob: _dobCtrl.text,
          city: _cityCtrl.text,
          villageArea: _villageCtrl.text,
          district: _districtCtrl.text,
          state: _stateCtrl.text,
          pincode: _pincodeCtrl.text,
          selfDeclarationAccepted: _selfDeclarationAccepted,
          vehicleCategory: _vehicleCategory,
          vehicleModel: _modelCtrl.text,
          vehicleNumber: _numberCtrl.text,
          aadhaarNumber: _aadhaarCtrl.text,
          dlNumber: _dlCtrl.text,
          rcNumber: _rcCtrl.text,
          isLowSpeedEv: _isLowSpeedEv && _vehicleCategory == 'bike',
          chassisNumber: _chassisCtrl.text,
          referredByCode: _refCtrl.text,
          accountHolderName: _holderCtrl.text,
          bankAccountNumber: _acCtrl.text,
          ifscCode: _ifscCtrl.text,
          bankName: _verifiedBankName,
          bankBranch: _verifiedBranch,
          upiId: _upiCtrl.text,
          profileFile: _profileFile!,
          aadhaarFrontFile: _aadhaarFrontFile!,
          aadhaarBackFile: _aadhaarBackFile!,
          dlFrontFile: _dlFrontFile,
          dlBackFile: _dlBackFile,
          rcFrontFile: _rcFrontFile,
          rcBackFile: _rcBackFile,
          pccFile: _pccFile,
          vehicleFile: _vehicleFile!,
        );
    if (!mounted) return;
    setState(() {
      _submitting = false;
      _error = err;
    });
  }

  String get _stepTitle {
    switch (_step) {
      case 0:
        return 'Personal Details';
      case 1:
        return 'Aadhaar Card';
      case 2:
        return 'Driving License & Vehicle';
      default:
        return 'Bank & Payout Details';
    }
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = context.watch<CaptainController>();
    final phone = (ctrl.profile?['phone'] ?? '').toString();

    return Scaffold(
      appBar: AppBar(
        leading: _step > 0
            ? IconButton(
                icon: const Icon(Icons.arrow_back),
                onPressed: () => setState(() {
                  _step--;
                  _error = null;
                }),
              )
            : null,
        title: Text(_stepTitle,
            style: const TextStyle(fontWeight: FontWeight.w900)),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: AppTheme.primaryYellow,
                side: const BorderSide(color: AppTheme.primaryYellow),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(24)),
                padding: const EdgeInsets.symmetric(horizontal: 12),
              ),
              onPressed: () => _openHelpDialog(ctrl),
              icon: const Icon(Icons.headset_mic_outlined, size: 16),
              label: const Text('Help'),
            ),
          ),
          IconButton(
            onPressed: () => confirmCaptainLogout(context, ctrl.logout),
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      body: Column(
        children: [
          LinearProgressIndicator(
            value: (_step + 1) / 4,
            minHeight: 4,
            color: AppTheme.primaryYellow,
            backgroundColor: Colors.white12,
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (_step == 0) _buildPersonalStep(phone),
                if (_step == 1) _buildAadhaarStep(),
                if (_step == 2) _buildDlAndVehicleStep(),
                if (_step == 3) _buildBankStep(),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Text(_error!,
                      style: const TextStyle(
                          color: AppTheme.dangerRed,
                          fontWeight: FontWeight.w700)),
                ],
                const SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: _submitting
                        ? null
                        : () {
                            if (_step < 3) {
                              if (_validateStep()) {
                                final stepTag = _step == 0
                                    ? 'personal_done'
                                    : (_step == 1 ? 'aadhaar_done' : 'dl_vehicle_pending');
                                ctrl.saveKycCheckpoint(
                                  fullName: _nameCtrl.text,
                                  dob: _dobCtrl.text,
                                  city: _cityCtrl.text,
                                  kycStep: stepTag,
                                  vehicleCategory: _step >= 2 ? _vehicleCategory : null,
                                );
                                setState(() => _step++);
                              }
                            } else {
                              _submitAll();
                            }
                          },
                    child: Text(
                      _submitting
                          ? 'Uploading KYC Documents...'
                          : (_step < 3 ? 'Next Step →' : 'Submit'),
                    ),
                  ),
                ),
                const SizedBox(height: 24),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPersonalStep(String verifiedPhone) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _DocUploadCard(
          title: 'Your Profile Photo (Selfie)',
          subtitle: 'Clear front-facing photo without helmet or sunglasses',
          file: _profileFile,
          primaryButton: true,
          onTap: () => _pickPhoto((f) => _profileFile = f),
        ),
        const SizedBox(height: 14),
        const Text('Full Name (as per Aadhaar)',
            style: TextStyle(fontWeight: FontWeight.w800)),
        const SizedBox(height: 6),
        TextField(
          controller: _nameCtrl,
          decoration: const InputDecoration(hintText: 'Eg: Rahul Kumar'),
        ),
        const SizedBox(height: 12),
        const Text("Father's / Guardian Name *",
            style: TextStyle(fontWeight: FontWeight.w800)),
        const SizedBox(height: 6),
        TextField(
          controller: _fatherNameCtrl,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(hintText: 'Eg: Suresh Kumar'),
        ),
        const SizedBox(height: 12),
        const Text('Verified Mobile Number',
            style: TextStyle(fontWeight: FontWeight.w800)),
        const SizedBox(height: 6),
        TextField(
          readOnly: true,
          controller: TextEditingController(text: verifiedPhone),
          decoration: const InputDecoration(
            suffixIcon: Icon(Icons.verified, color: AppTheme.ecoGreen),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _refCtrl,
          textCapitalization: TextCapitalization.characters,
          decoration: const InputDecoration(
            labelText: 'Referral Code (Optional)',
            hintText: 'e.g. GT4512',
          ),
        ),
        const SizedBox(height: 12),
        const Text('Date of Birth (Min 18 yrs)',
            style: TextStyle(fontWeight: FontWeight.w800)),
        const SizedBox(height: 6),
        TextField(
          controller: _dobCtrl,
          readOnly: true,
          onTap: _pickDob,
          decoration: const InputDecoration(
            hintText: 'DD/MM/YYYY',
            suffixIcon: Icon(Icons.calendar_today),
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            const Expanded(
              child: Text('Operating City, Village & State',
                  style: TextStyle(fontWeight: FontWeight.w800)),
            ),
            TextButton.icon(
              onPressed: _detectingLocation
                  ? null
                  : () async {
                      setState(() => _detectingLocation = true);
                      final ctrl = context.read<CaptainController>();
                      final geo = await OsmService.reverseGeocodeDetails(ctrl.currentLocation);
                      if (!mounted) return;
                      setState(() {
                        _detectingLocation = false;
                        if ((geo['city'] ?? '').isNotEmpty) _cityCtrl.text = geo['city']!;
                        if ((geo['villageArea'] ?? '').isNotEmpty) _villageCtrl.text = geo['villageArea']!;
                        if ((geo['district'] ?? '').isNotEmpty) _districtCtrl.text = geo['district']!;
                        if ((geo['state'] ?? '').isNotEmpty) _stateCtrl.text = geo['state']!;
                        if ((geo['pincode'] ?? '').isNotEmpty) _pincodeCtrl.text = geo['pincode']!;
                      });
                    },
              icon: _detectingLocation
                  ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.my_location, size: 16),
              label: const Text('Auto GPS'),
            ),
          ],
        ),
        const SizedBox(height: 6),
        TextField(
          controller: _cityCtrl,
          decoration: const InputDecoration(labelText: 'City / Town *', hintText: 'Eg: Auraiya'),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _villageCtrl,
          decoration: const InputDecoration(labelText: 'Village / Ward / Mohalla', hintText: 'Eg: Faridapur / Dibiyapur'),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _districtCtrl,
                decoration: const InputDecoration(labelText: 'District', hintText: 'Eg: Kanpur Dehat'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                controller: _pincodeCtrl,
                keyboardType: TextInputType.number,
                maxLength: 6,
                decoration: const InputDecoration(labelText: 'Pincode', counterText: ''),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _stateCtrl,
          decoration: const InputDecoration(labelText: 'State', hintText: 'Eg: Uttar Pradesh'),
        ),
      ],
    );
  }

  Widget _buildAadhaarStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _DocUploadCard(
          title: 'Front side of your Aadhaar',
          file: _aadhaarFrontFile,
          primaryButton: true,
          onTap: () => _pickPhoto((f) => _aadhaarFrontFile = f),
        ),
        const SizedBox(height: 14),
        _DocUploadCard(
          title: 'Back side of your Aadhaar',
          subtitle: 'Upload the back side clearly showing address.',
          file: _aadhaarBackFile,
          primaryButton: false,
          onTap: () => _pickPhoto((f) => _aadhaarBackFile = f),
        ),
        const SizedBox(height: 18),
        const Text('Enter Aadhaar Number',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        TextField(
          controller: _aadhaarCtrl,
          keyboardType: TextInputType.number,
          maxLength: 12,
          decoration: const InputDecoration(
            hintText: '123456789012',
            counterText: '',
            suffixIcon: Icon(Icons.info_outline, color: AppTheme.accentBlue),
          ),
        ),
        const SizedBox(height: 6),
        const Text(
          'Eg: 541298761234\nSpecial characters are not allowed',
          style: TextStyle(fontSize: 12, color: AppTheme.mutedText),
        ),
        const Divider(height: 28),
        const Text('Police Station & Optional PCC Badge',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900)),
        const SizedBox(height: 8),
        TextField(
          controller: _policeStationCtrl,
          decoration: const InputDecoration(
            labelText: 'Nearest Police Station / Thana (Optional)',
            hintText: 'Eg: Thana Akbarpur',
          ),
        ),
        const SizedBox(height: 12),
        _DocUploadCard(
          title: 'Police Verification / PCC Certificate (Optional)',
          subtitle: 'Upload PCC for Verified Safety Badge & faster priority onboarding.',
          file: _pccFile,
          primaryButton: false,
          onTap: () => _pickPhoto((f) => _pccFile = f),
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: AppTheme.primaryYellow.withAlpha(30),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppTheme.primaryYellowDark),
          ),
          child: CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            value: _selfDeclarationAccepted,
            onChanged: (v) => setState(() => _selfDeclarationAccepted = v ?? false),
            title: const Text(
              'Self-Declaration: I confirm all documents are genuine, I possess a valid driving record, and have no disqualifying criminal conviction.',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildDlAndVehicleStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _DocUploadCard(
          title: 'Front side of your DL',
          file: _dlFrontFile,
          primaryButton: true,
          onTap: () => _pickPhoto((f) => _dlFrontFile = f),
        ),
        const SizedBox(height: 12),
        _DocUploadCard(
          title: 'Back side of your DL',
          subtitle: 'Upload the back side even if it is blank.',
          file: _dlBackFile,
          primaryButton: false,
          onTap: () => _pickPhoto((f) => _dlBackFile = f),
        ),
        const SizedBox(height: 14),
        const Text('Enter Driving License number',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
        const SizedBox(height: 6),
        TextField(
          controller: _dlCtrl,
          textCapitalization: TextCapitalization.characters,
          decoration: const InputDecoration(
            hintText: 'UP7920200012345',
            suffixIcon: Icon(Icons.info_outline, color: AppTheme.accentBlue),
          ),
        ),
        const SizedBox(height: 4),
        const Text(
          'Eg: KA12345677899029\nSpecial characters are not allowed',
          style: TextStyle(fontSize: 12, color: AppTheme.mutedText),
        ),
        const Divider(height: 28),
        const Text('Vehicle Details (E-Rickshaw / Auto / Bike / Cab)',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
        const SizedBox(height: 10),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final item in const [
                ('e_rickshaw', 'E-Rickshaw'),
                ('auto', 'Auto'),
                ('bike', 'Bike / EV'),
                ('cab_non_ac', 'Cab Non-AC'),
                ('cab', 'Cab AC'),
                ('cab_suv', 'Cab SUV 6-7S'),
              ])
                GestureDetector(
                  onTap: () => setState(() {
                    _vehicleCategory = item.$1;
                    if (_vehicleCategory != 'bike') _isLowSpeedEv = false;
                  }),
                  child: Container(
                    margin: const EdgeInsets.only(right: 10),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: _vehicleCategory == item.$1
                          ? AppTheme.primaryYellow.withAlpha(55)
                          : const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: _vehicleCategory == item.$1
                            ? AppTheme.primaryYellowDark
                            : const Color(0xFFE2E8F0),
                        width: _vehicleCategory == item.$1 ? 2 : 1,
                      ),
                    ),
                    child: Column(
                      children: [
                        CaptainVehicleArt3D(
                          category: item.$1,
                          width: 54,
                          height: 36,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          item.$2,
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.charcoal,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        DropdownButtonFormField<String>(
          value: _vehicleCategory,
          items: const [
            DropdownMenuItem(value: 'e_rickshaw', child: Text('E-Rickshaw (Plate & RC Required)')),
            DropdownMenuItem(value: 'auto', child: Text('Auto Rickshaw')),
            DropdownMenuItem(value: 'bike', child: Text('Bike / Electric Scooter')),
            DropdownMenuItem(value: 'cab_non_ac', child: Text('Cab Non-AC (4-Seater, Without AC)')),
            DropdownMenuItem(value: 'cab', child: Text('Cab AC (4-Seater Hatchback / Sedan)')),
            DropdownMenuItem(value: 'cab_suv', child: Text('Cab SUV (6-7 Seater AC)')),
          ],
          onChanged: (v) => setState(() {
            _vehicleCategory = v ?? 'e_rickshaw';
            if (_vehicleCategory != 'bike') _isLowSpeedEv = false;
          }),
          decoration: const InputDecoration(labelText: 'Vehicle Type'),
        ),
        if (_vehicleCategory == 'bike') ...[
          const SizedBox(height: 8),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text(
              'Low-Speed Electric Scooter (<=250W — No Plate / No RC)',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
            ),
            subtitle: const Text(
              'Allowed ONLY for low-speed electric scooters without RTO number plate.',
              style: TextStyle(fontSize: 11),
            ),
            value: _isLowSpeedEv,
            onChanged: (v) => setState(() => _isLowSpeedEv = v),
          ),
        ],
        const SizedBox(height: 10),
        TextField(
          controller: _modelCtrl,
          decoration: InputDecoration(
              labelText: _isLowSpeedEv
                  ? 'E-Scooter Brand & Model (e.g. Yulu / Okinawa Lite)'
                  : 'Vehicle Model (e.g. Bajaj RE / Splendor)'),
        ),
        const SizedBox(height: 10),
        if (_isLowSpeedEv && _vehicleCategory == 'bike')
          TextField(
            controller: _chassisCtrl,
            textCapitalization: TextCapitalization.characters,
            decoration: const InputDecoration(
                labelText: 'Chassis Number / Purchase Invoice No. *'),
          )
        else ...[
          TextField(
            controller: _numberCtrl,
            textCapitalization: TextCapitalization.characters,
            decoration: const InputDecoration(
                labelText: 'Vehicle Number (e.g. UP79AB1234)'),
          ),
          const SizedBox(height: 14),
          _DocUploadCard(
            title: 'Front side of your RC',
            file: _rcFrontFile,
            primaryButton: true,
            onTap: () => _pickPhoto((f) => _rcFrontFile = f),
          ),
          const SizedBox(height: 12),
          _DocUploadCard(
            title: 'Back side of your RC',
            subtitle: 'Upload the back side even if it is blank.',
            file: _rcBackFile,
            primaryButton: false,
            onTap: () => _pickPhoto((f) => _rcBackFile = f),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _rcCtrl,
            textCapitalization: TextCapitalization.characters,
            decoration: const InputDecoration(labelText: 'Enter RC Number'),
          ),
        ],
        const SizedBox(height: 14),
        _DocUploadCard(
          title: _isLowSpeedEv
              ? 'Electric Scooter Photo (Front/Side View)'
              : 'Vehicle Photo (with visible Number Plate)',
          file: _vehicleFile,
          primaryButton: true,
          onTap: () => _pickPhoto((f) => _vehicleFile = f),
        ),
      ],
    );
  }

  Widget _buildBankStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Bank Account for Withdrawals',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _holderCtrl,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(labelText: 'Account Holder Name'),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _acCtrl,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'Bank Account Number'),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _acConfirmCtrl,
          keyboardType: TextInputType.number,
          decoration:
              const InputDecoration(labelText: 'Confirm Bank Account Number'),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _ifscCtrl,
                textCapitalization: TextCapitalization.characters,
                maxLength: 11,
                decoration: const InputDecoration(
                  labelText: 'IFSC Code (e.g. SBIN0001234)',
                  counterText: '',
                ),
              ),
            ),
            const SizedBox(width: 8),
            ElevatedButton(
              onPressed: _verifyingIfsc ? null : _verifyIfsc,
              child: Text(_verifyingIfsc ? '...' : 'Verify IFSC'),
            ),
          ],
        ),
        if (_verifiedBankName.isNotEmpty) ...[
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppTheme.ecoGreen.withAlpha(30),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppTheme.ecoGreen),
            ),
            child: Row(
              children: [
                const Icon(Icons.verified, color: AppTheme.ecoGreen, size: 18),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Verified: $_verifiedBankName — $_verifiedBranch',
                    style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 12,
                        color: AppTheme.ecoGreen),
                  ),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 16),
        TextField(
          controller: _upiCtrl,
          decoration: const InputDecoration(
            labelText: 'UPI ID (Optional — e.g. name@okaxis)',
          ),
        ),
      ],
    );
  }
}

class _DocUploadCard extends StatelessWidget {
  final String title;
  final String? subtitle;
  final File? file;
  final bool primaryButton;
  final VoidCallback onTap;

  const _DocUploadCard({
    required this.title,
    this.subtitle,
    required this.file,
    required this.primaryButton,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: isDark ? AppTheme.darkCard : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: file != null
              ? AppTheme.ecoGreen
              : (isDark
                  ? AppTheme.primaryYellow.withAlpha(110)
                  : const Color(0xFFD1D5DB)),
          width: 1.5,
        ),
      ),
      child: Column(
        children: [
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 4),
            Text(
              subtitle!,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 12, color: AppTheme.mutedText),
            ),
          ],
          if (file != null) ...[
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: Image.file(file!, height: 110, fit: BoxFit.cover),
            ),
          ],
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: file != null
                    ? AppTheme.ecoGreen
                    : (primaryButton
                        ? AppTheme.primaryYellow
                        : (isDark
                            ? AppTheme.darkInput
                            : const Color(0xFFE5E7EB))),
                foregroundColor: file != null
                    ? Colors.white
                    : (primaryButton
                        ? AppTheme.charcoal
                        : (isDark ? Colors.white : AppTheme.charcoal)),
              ),
              onPressed: onTap,
              icon: Icon(
                  file != null ? Icons.check_circle : Icons.add_photo_alternate),
              label: Text(file != null ? 'Uploaded (Tap to Change)' : 'Upload Photo'),
            ),
          ),
        ],
      ),
    );
  }
}
