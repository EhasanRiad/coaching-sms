import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'config.dart';
import 'sms_service.dart';
import 'util.dart';

// ---------------- Recharge page ----------------

class RechargePage extends StatefulWidget {
  const RechargePage({super.key});
  @override
  State<RechargePage> createState() => _RechargePageState();
}

class _RechargePageState extends State<RechargePage> {
  final _amount = TextEditingController();
  final _trx = TextEditingController();
  final _senderNumber = TextEditingController();
  bool _submitting = false;
  String _bkashNumber = bkashNumber;
  List<Map<String, dynamic>> _history = [];

  @override
  void initState() {
    super.initState();
    _amount.addListener(() {
      if (mounted) setState(() {});
    });
    _load();
  }

  Future<void> _load() async {
    final history = await Settings.getRechargeHistory();
    final cachedBkash = await Settings.getBkashNumberCached();
    if (!mounted) return;
    setState(() {
      _history = history;
      _bkashNumber = cachedBkash ?? bkashNumber;
    });
    SmsService.fetchBkashNumber().then((v) {
      if (mounted && v != null && v != _bkashNumber) {
        setState(() => _bkashNumber = v);
      }
    });
    _syncStatuses();
  }

  /// Maps server statuses onto the local history entries:
  /// pending -> যাচাই চলছে, done -> যোগ হয়েছে, rejected -> বাতিল হয়েছে.
  Future<void> _syncStatuses() async {
    final statuses = await SmsService.fetchRechargeStatuses();
    if (statuses == null || !mounted || _history.isEmpty) return;
    var changed = false;
    final updated = _history.map((h) {
      final server = statuses[h['trx_id']?.toString()];
      if (server == null) return h;
      final label = server == 'done'
          ? 'যোগ হয়েছে'
          : server == 'rejected'
              ? 'বাতিল হয়েছে'
              : 'যাচাই চলছে';
      if (h['status'] == label && h['server_status'] == server) return h;
      changed = true;
      return {...h, 'status': label, 'server_status': server};
    }).toList();
    if (!changed) return;
    await Settings.saveRechargeHistory(updated);
    if (!mounted) return;
    setState(() => _history = updated);
  }

  @override
  void dispose() {
    _amount.dispose();
    _trx.dispose();
    _senderNumber.dispose();
    super.dispose();
  }

  void _snack(String m) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
    }
  }

  int get _estimatedCredits {
    final amount = double.tryParse(_amount.text.trim()) ?? 0;
    if (amount <= 0) return 0;
    return (amount / smsRateTaka).round();
  }

  Future<void> _submit() async {
    final token = await Settings.getToken();
    if (token == null) {
      _snack('আগে সেটিংস থেকে MF Cloud-এ লগইন করুন');
      return;
    }
    final amount = double.tryParse(_amount.text.trim()) ?? 0;
    final trx = _trx.text.trim();
    final sender = _senderNumber.text.trim();
    if (amount <= 0) {
      _snack('সঠিক পরিমাণ (৳) লিখুন');
      return;
    }
    if (trx.isEmpty) {
      _snack('ট্রানজেকশন আইডি লিখুন');
      return;
    }
    if (sender.isEmpty) {
      _snack('যে নম্বর থেকে পাঠিয়েছেন তা লিখুন');
      return;
    }
    final credits = _estimatedCredits;
    final email = await Settings.getEmail();
    setState(() => _submitting = true);
    final result = await SmsService.submitRecharge(
      email: email,
      amount: amount,
      trxId: trx,
      senderNumber: sender,
      credits: credits,
    );
    if (!mounted) return;
    setState(() => _submitting = false);
    if (!result.ok) {
      _snack(result.message);
      return;
    }
    await Settings.addRechargeHistory({
      'amount': amount % 1 == 0 ? amount.toInt() : amount,
      'trx_id': trx,
      'sender_number': sender,
      'credits': credits,
      'status': 'যাচাই চলছে',
      'date': todayIso(),
    });
    final history = await Settings.getRechargeHistory();
    if (!mounted) return;
    setState(() {
      _history = history;
      _amount.clear();
      _trx.clear();
      _senderNumber.clear();
    });
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        contentPadding: const EdgeInsets.fromLTRB(24, 24, 24, 8),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.check_circle, size: 64, color: cMint),
            const SizedBox(height: 12),
            const Text('অনুরোধ গৃহীত হয়েছে',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Text(
              'যাচাই করে আপনার অ্যাকাউন্টে ${bn(credits)} ক্রেডিট যোগ করা হবে।',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.grey),
            ),
          ],
        ),
        actions: [
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: () => Navigator.pop(ctx),
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14)),
              ),
              child: const Text('ঠিক আছে', style: TextStyle(fontSize: 16)),
            ),
          ),
        ],
      ),
    );
  }

  InputDecoration _dec(String label) => InputDecoration(
        labelText: label,
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
      );

  Widget _backButton() => Container(
        width: 42,
        height: 42,
        margin: const EdgeInsets.only(left: 12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(13),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.05),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new, size: 18),
          onPressed: () => Navigator.pop(context),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final credits = _estimatedCredits;
    return Scaffold(
      appBar: AppBar(
        leading: _backButton(),
        leadingWidth: 60,
        title: const Text('SMS রিচার্জ',
            style: TextStyle(fontWeight: FontWeight.bold)),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          // bKash instruction card
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFFFDF2F7),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: const Color(0xFFFBCFE8)),
            ),
            child: Row(
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: const Color(0xFFE2136E),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  alignment: Alignment.center,
                  child: const Text('bKash',
                      style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 12.5)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('এই নম্বরে Send Money করুন',
                          style: TextStyle(color: Colors.black54, fontSize: 12.5)),
                      Text(bn(_bkashNumber),
                          style: const TextStyle(
                              fontSize: 19,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 0.5)),
                    ],
                  ),
                ),
                OutlinedButton(
                  onPressed: () async {
                    await Clipboard.setData(
                        ClipboardData(text: _bkashNumber));
                    _snack('নম্বর কপি হয়েছে');
                  },
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFFDB2777),
                    side: const BorderSide(color: Color(0xFFF9A8D4)),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10)),
                  ),
                  child: const Text('কপি'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          const Text('পরিমাণ (টাকা)',
              style: TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          TextField(
            controller: _amount,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            decoration: _dec('৳'),
          ),
          if (credits > 0) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
              decoration: BoxDecoration(
                color: cMintBg,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  const Text('আপনি পাবেন',
                      style: TextStyle(color: cMintDark, fontSize: 14.5)),
                  const Spacer(),
                  Text('${bn(credits)} ক্রেডিট',
                      style: const TextStyle(
                          color: cMintDark,
                          fontWeight: FontWeight.bold,
                          fontSize: 16.5)),
                ],
              ),
            ),
          ],
          const SizedBox(height: 16),
          const Text('ট্রানজেকশন আইডি',
              style: TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          TextField(
            controller: _trx,
            decoration: _dec('যেমন: 9K3L2M1NOP'),
          ),
          const SizedBox(height: 16),
          const Text('যে নম্বর থেকে পাঠিয়েছেন',
              style: TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          TextField(
            controller: _senderNumber,
            keyboardType: TextInputType.phone,
            decoration: _dec('01XXX-XXXXXX'),
          ),
          const SizedBox(height: 22),
          FilledButton(
            onPressed: _submitting ? null : _submit,
            style: FilledButton.styleFrom(
              backgroundColor: cIndigo,
              minimumSize: const Size.fromHeight(54),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16)),
            ),
            child: _submitting
                ? const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                              color: Colors.white, strokeWidth: 2.5)),
                      SizedBox(width: 10),
                      Text('পাঠানো হচ্ছে…', style: TextStyle(fontSize: 16)),
                    ],
                  )
                : const Text('সাবমিট করুন', style: TextStyle(fontSize: 16.5)),
          ),
          if (_history.isNotEmpty) ...[
            const SizedBox(height: 26),
            const Text('আপনার অনুরোধ',
                style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.bold)),
            const SizedBox(height: 10),
            for (final h in _history)
              Card(
                margin: const EdgeInsets.only(bottom: 10),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                                '৳${bn(h['amount'])} • ${bn(h['credits'])} ক্রেডিট',
                                style: const TextStyle(
                                    fontWeight: FontWeight.bold, fontSize: 15.5)),
                            const SizedBox(height: 3),
                            Text('${bn(h['date'] ?? '')} • ${h['trx_id'] ?? ''}',
                                style: const TextStyle(
                                    color: Colors.grey, fontSize: 12.5)),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: h['server_status'] == 'done'
                              ? cMintBg
                              : h['server_status'] == 'rejected'
                                  ? cRoseBg
                                  : cAmberBg,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Text(
                            h['server_status'] == 'done'
                                ? 'যোগ হয়েছে ✓'
                                : '${h['status'] ?? ''}',
                            style: TextStyle(
                                color: h['server_status'] == 'done'
                                    ? cMintDark
                                    : h['server_status'] == 'rejected'
                                        ? cRoseDark
                                        : cAmberDark,
                                fontSize: 12,
                                fontWeight: FontWeight.bold)),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }
}
