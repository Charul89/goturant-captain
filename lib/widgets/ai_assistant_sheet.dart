import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/theme/app_theme.dart';
import '../state/captain_controller.dart';

class CaptainAiAssistantSheet extends StatefulWidget {
  const CaptainAiAssistantSheet({super.key});

  static Future<void> open(BuildContext context) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => const CaptainAiAssistantSheet(),
    );
  }

  @override
  State<CaptainAiAssistantSheet> createState() =>
      _CaptainAiAssistantSheetState();
}

class _CaptainAiAssistantSheetState extends State<CaptainAiAssistantSheet> {
  final TextEditingController _inputCtrl = TextEditingController();
  final ScrollController _scrollCtrl = ScrollController();
  final List<Map<String, String>> _messages = [
    {
      'sender': 'ai',
      'text':
          'Namaste Captain! Aap Hindi (हिंदी) ya English dono mein kuchh bhi poochh sakte hain — GT ID, Aaj ki kamai, Wallet/PayU recharge, 0% Daily Pass, KYC ya Date/Time!',
    },
  ];
  bool _busy = false;
  String _replyLang = 'auto'; // 'auto' | 'hi' | 'en'

  @override
  void initState() {
    super.initState();
    final ctrl = context.read<CaptainController>();
    if (ctrl.isHindi) {
      _replyLang = 'hi';
    }
  }

  @override
  void dispose() {
    _inputCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  Future<void> _send([String? preset]) async {
    final msg = (preset ?? _inputCtrl.text).trim();
    if (msg.isEmpty || _busy) return;
    if (preset == null) _inputCtrl.clear();

    setState(() {
      _messages.add({'sender': 'user', 'text': msg});
      _busy = true;
    });
    _scrollToBottom();

    final ctrl = context.read<CaptainController>();
    final reply = await ctrl.askAiAssistant(msg, lang: _replyLang);
    if (!mounted) return;

    setState(() {
      _busy = false;
      _messages.add({'sender': 'ai', 'text': reply});
    });
    _scrollToBottom();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollCtrl.hasClients) {
        _scrollCtrl.animateTo(
          _scrollCtrl.position.maxScrollExtent + 140,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = context.watch<CaptainController>();
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.78,
        child: Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey.shade400,
                borderRadius: BorderRadius.circular(99),
              ),
            ),
            ListTile(
              leading: const CircleAvatar(
                backgroundColor: AppTheme.primaryYellow,
                child: Icon(Icons.auto_awesome, color: AppTheme.charcoal),
              ),
              title: const Text(
                'Captain AI (हिंदी + English)',
                style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15),
              ),
              subtitle: Text(
                '${ctrl.captainCode} • Wallet ₹${ctrl.walletBalance}',
                style: const TextStyle(fontSize: 11.5),
              ),
              trailing: IconButton(
                icon: const Icon(Icons.close, size: 20),
                onPressed: () => Navigator.pop(context),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 6),
              child: Row(
                children: [
                  const Text(
                    'Reply Language:',
                    style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(width: 8),
                  for (final opt in const [
                    ('auto', 'Auto'),
                    ('hi', 'हिंदी'),
                    ('en', 'English'),
                  ])
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ChoiceChip(
                        visualDensity: VisualDensity.compact,
                        label: Text(
                          opt.$2,
                          style: const TextStyle(
                              fontSize: 11, fontWeight: FontWeight.w800),
                        ),
                        selected: _replyLang == opt.$1,
                        onSelected: (_) => setState(() => _replyLang = opt.$1),
                      ),
                    ),
                ],
              ),
            ),
            const Divider(height: 1),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Row(
                children: [
                  for (final q in const [
                    'मेरी आज की कमाई और कैप्टन आईडी बताओ',
                    'Check my Wallet & PayU recharge',
                    'मेरा नाम और प्रोफ़ाइल विवरण बताओ',
                    '0% Daily Pass & Credit limit rules',
                    'आज कौन सा दिन और समय है?',
                  ])
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ActionChip(
                        label: Text(q,
                            style: const TextStyle(
                                fontSize: 11, fontWeight: FontWeight.w700)),
                        onPressed: _busy ? null : () => _send(q),
                      ),
                    ),
                ],
              ),
            ),
            Expanded(
              child: ListView.builder(
                controller: _scrollCtrl,
                padding: const EdgeInsets.all(14),
                itemCount: _messages.length,
                itemBuilder: (_, i) {
                  final m = _messages[i];
                  final isAi = m['sender'] == 'ai';
                  return Align(
                    alignment:
                        isAi ? Alignment.centerLeft : Alignment.centerRight,
                    child: Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 10),
                      constraints: BoxConstraints(
                        maxWidth: MediaQuery.of(context).size.width * 0.80,
                      ),
                      decoration: BoxDecoration(
                        color: isAi
                            ? (ctrl.isDark
                                ? AppTheme.darkCard
                                : const Color(0xFFF3F4F6))
                            : AppTheme.primaryYellow,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Text(
                        m['text'] ?? '',
                        style: TextStyle(
                          fontSize: 13.5,
                          height: 1.38,
                          fontWeight: isAi ? FontWeight.w500 : FontWeight.w700,
                          color: isAi
                              ? (ctrl.isDark ? Colors.white : AppTheme.charcoal)
                              : AppTheme.charcoal,
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            if (_busy)
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                child: LinearProgressIndicator(minHeight: 2),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 6, 12, 14),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _inputCtrl,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _send(),
                      decoration: InputDecoration(
                        hintText: 'हिंदी या English में कोई भी सवाल पूछें...',
                        isDense: true,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(24),
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 12),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  CircleAvatar(
                    backgroundColor: AppTheme.charcoal,
                    child: IconButton(
                      icon: const Icon(Icons.send_rounded,
                          color: AppTheme.primaryYellow, size: 19),
                      onPressed: _busy ? null : () => _send(),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
