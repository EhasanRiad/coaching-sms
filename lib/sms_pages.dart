import 'package:flutter/material.dart';
import 'db.dart';
import 'sms_service.dart';
import 'util.dart';

const Color _greenDark = Color(0xFF047857);
const Color _greenLight = Color(0xFF10B981);

/// Hint line under template/message fields: shows the fill-in brackets.
/// With [onTap], tapping a chip inserts that bracket (used in editors);
/// without it the chips are plain display chips.
Widget bracketHint({void Function(String token)? onTap}) {
  const tokens = ['{name}', '{date}', '{institute}'];
  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Text('ব্র্যাকেট বসালে নিজে নিজে বসে যাবে',
          style: TextStyle(color: Colors.grey, fontSize: 12)),
      const SizedBox(height: 6),
      Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final t in tokens)
            if (onTap != null)
              ActionChip(
                label: Text(t),
                visualDensity: VisualDensity.compact,
                onPressed: () => onTap(t),
              )
            else
              Chip(label: Text(t), visualDensity: VisualDensity.compact),
        ],
      ),
    ],
  );
}

class SmsHomePage extends StatefulWidget {
  const SmsHomePage({super.key});
  @override
  State<SmsHomePage> createState() => _SmsHomePageState();
}

class _SmsHomePageState extends State<SmsHomePage> {
  String _template = defaultAbsenceTemplate;
  int _balance = 0;
  int _pendingCount = 0;
  bool _flushingNow = false;

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    final t = await Settings.getAbsenceTemplate();
    final b = await Settings.getCachedBalance();
    final pending = (await AppDb().getPendingSms()).length;
    if (!mounted) return;
    setState(() {
      _template = t;
      _balance = b;
      _pendingCount = pending;
    });
  }

  Future<void> _flushNow() async {
    if (_flushingNow) return;
    setState(() => _flushingNow = true);
    final result = await SmsService.flushPending();
    if (!mounted) return;
    setState(() => _flushingNow = false);
    if (result != null) {
      await showSmsResultDialog(context, result);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('পাঠানো যায়নি — ইন্টারনেট সংযোগ ও MF Cloud লগইন দেখুন')));
    }
    _loadSettings();
  }

  Future<void> _editTemplate() async {
    final ctrl = TextEditingController(text: _template);
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('অনুপস্থিতির টেমপ্লেট'),
        content: SizedBox(
          width: double.maxFinite,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: ctrl,
                maxLines: 4,
                decoration: const InputDecoration(
                  hintText: 'মেসেজ লিখুন…',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 10),
              bracketHint(onTap: (t) {
                ctrl.text = ctrl.text + t;
                ctrl.selection =
                    TextSelection.collapsed(offset: ctrl.text.length);
              }),
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('বাতিল')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('সেভ')),
        ],
      ),
    );
    if (ok == true && ctrl.text.trim().isNotEmpty) {
      await Settings.save('absence_template', ctrl.text.trim());
      _loadSettings();
    }
    ctrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 90),
          children: [
            const Text('SMS',
                style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold)),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                    colors: [_greenDark, _greenLight],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight),
                borderRadius: BorderRadius.circular(22),
              ),
              child: Row(
                children: [
                  Container(
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: const Icon(Icons.send, color: Colors.white, size: 28),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('SMS সার্ভিস সংযুক্ত',
                            style: TextStyle(
                                color: Colors.white,
                                fontSize: 18,
                                fontWeight: FontWeight.bold)),
                        const Text('সংযোগ সক্রিয় আছে',
                            style: TextStyle(color: Colors.white70)),
                      ],
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      const Text('ব্যালেন্স',
                          style: TextStyle(color: Colors.white70)),
                      Text(bn(_balance),
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 24,
                              fontWeight: FontWeight.bold)),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Expanded(
                          child: Text('অনুপস্থিতির টেমপ্লেট',
                              style: TextStyle(
                                  fontSize: 16, fontWeight: FontWeight.bold)),
                        ),
                        TextButton(
                            onPressed: _editTemplate, child: const Text('এডিট')),
                      ],
                    ),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF2F3F9),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(_template),
                    ),
                    const SizedBox(height: 10),
                    bracketHint(),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            if (_pendingCount > 0) ...[
              Card(
                color: const Color(0xFFFEF3C7),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      const Icon(Icons.schedule_send,
                          color: Color(0xFFD97706)),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('অপেক্ষমাণ SMS: ${bn(_pendingCount)}টি',
                                style: const TextStyle(
                                    fontWeight: FontWeight.bold)),
                            const Text(
                                'ইন্টারনেট এলেই নিজে নিজে চলে যাবে',
                                style: TextStyle(
                                    color: Colors.black54, fontSize: 12)),
                          ],
                        ),
                      ),
                      FilledButton(
                        onPressed: _flushingNow ? null : _flushNow,
                        style: FilledButton.styleFrom(
                            backgroundColor: const Color(0xFFD97706)),
                        child: _flushingNow
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                    strokeWidth: 2, color: Colors.white))
                            : const Text('এখনই পাঠান'),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
            ],
            const Text('সাম্প্রতিক SMS',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            FutureBuilder<List<SmsLogEntry>>(
              future: AppDb().recentSmsLog(),
              builder: (context, snap) {
                final list = snap.data ?? [];
                if (list.isEmpty) {
                  return const Card(
                    child: Padding(
                      padding: EdgeInsets.all(16),
                      child: Text('এখনো কোনো SMS পাঠানো হয়নি'),
                    ),
                  );
                }
                return Column(
                  children: [
                    for (final e in list)
                      Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        child: ListTile(
                          leading: _statusIcon(e.status),
                          title: Text(
                              e.studentName.isEmpty ? bn(e.toNumber) : e.studentName,
                              style: const TextStyle(fontWeight: FontWeight.w600)),
                          subtitle: Text(
                              '${bn(e.toNumber)} • ${bn(e.createdAt.replaceAll('T', ' ').substring(0, e.createdAt.length < 16 ? e.createdAt.length : 16))}'),
                          trailing: _statusPill(e.status),
                        ),
                      ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          await Navigator.push(
              context, MaterialPageRoute(builder: (_) => const ComposeSmsPage()));
          _loadSettings();
          setState(() {});
        },
        icon: const Icon(Icons.send),
        label: const Text('নতুন SMS'),
      ),
    );
  }

  Widget _statusIcon(String st) {
    if (st == 'sent') {
      return _box(const Color(0xFFD1FAE5),
          const Icon(Icons.check, color: Color(0xFF059669)));
    }
    if (st == 'failed') {
      return _box(const Color(0xFFFEE2E2),
          const Icon(Icons.close, color: Color(0xFFDC2626)));
    }
    return _box(const Color(0xFFFEF3C7),
        const Icon(Icons.schedule, color: Color(0xFFD97706)));
  }

  Widget _box(Color bg, Widget child) => Container(
        width: 46,
        height: 46,
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(14)),
        alignment: Alignment.center,
        child: child,
      );

  Widget _statusPill(String st) {
    final (label, bg, fg) = st == 'sent'
        ? ('পাঠানো হয়েছে', const Color(0xFFD1FAE5), const Color(0xFF059669))
        : st == 'failed'
            ? ('ব্যর্থ', const Color(0xFFFEE2E2), const Color(0xFFDC2626))
            : ('অপেক্ষমাণ', const Color(0xFFFEF3C7), const Color(0xFFD97706));
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(20)),
      child: Text(label, style: TextStyle(color: fg, fontSize: 12, fontWeight: FontWeight.w600)),
    );
  }
}

// ---------------- Compose ----------------

const Map<String, String> _templates = {
  'ছুটির নোটিশ': 'প্রিয় অভিভাবক, আগামী শুক্রবার প্রতিষ্ঠান বন্ধ থাকবে। শনিবার যথারীতি ক্লাস হবে। ধন্যবাদ।',
  'পরীক্ষার নোটিশ': 'প্রিয় অভিভাবক, আপনার সন্তান {name}-এর পরীক্ষা আগামী সপ্তাহে অনুষ্ঠিত হবে। প্রস্তুতি নিতে বলুন।',
  'ফি রিমাইন্ডার': 'প্রিয় অভিভাবক, {name}-এর চলতি মাসের ফি বকেয়া আছে। অনুগ্রহ করে পরিশোধ করুন। ধন্যবাদ।',
  'মিটিং': 'প্রিয় অভিভাবক, আগামী শনিবার অভিভাবক সভা অনুষ্ঠিত হবে। উপস্থিত থাকার অনুরোধ রইল।',
};

class ComposeSmsPage extends StatefulWidget {
  const ComposeSmsPage({super.key});
  @override
  State<ComposeSmsPage> createState() => _ComposeSmsPageState();
}

class _ComposeSmsPageState extends State<ComposeSmsPage> {
  int _audience = 0; // 0 all, 1 by batch, 2 selected, 3 specific numbers
  final Set<String> _batches = {};
  final Set<int> _selectedIds = {};
  final _msg = TextEditingController();
  final _numbers = TextEditingController();
  List<Student> _all = [];
  List<String> _batchList = [];
  int _balance = 0;
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    _load();
    _msg.addListener(() => setState(() {}));
    _numbers.addListener(() => setState(() {}));
  }

  Future<void> _load() async {
    final all = await AppDb().students();
    final bs = await AppDb().batches();
    final bal = await Settings.getCachedBalance();
    if (!mounted) return;
    setState(() {
      _all = all;
      _batchList = bs;
      _balance = bal;
    });
  }

  @override
  void dispose() {
    _msg.dispose();
    _numbers.dispose();
    super.dispose();
  }

  List<Student> get _recipients {
    if (_audience == 0) return _all;
    if (_audience == 1) {
      return _all.where((s) => _batches.contains(s.batch)).toList();
    }
    return _all.where((s) => _selectedIds.contains(s.id)).toList();
  }

  /// Parses the free-typed numbers field: entries split on comma /
  /// newline / space, non-digits stripped (a leading + is kept), only
  /// entries with at least 11 digits count as valid numbers.
  List<String> _parseNumbers() {
    final out = <String>[];
    for (final raw in _numbers.text.split(RegExp(r'[,\n\s]+'))) {
      final p = raw.trim();
      if (p.isEmpty) continue;
      final digits = p.replaceAll(RegExp(r'\D'), '');
      if (digits.length < 11) continue;
      final n = p.startsWith('+') ? '+$digits' : digits;
      if (!out.contains(n)) out.add(n);
    }
    return out;
  }

  /// Unified send targets across all audience modes. For typed numbers
  /// the name is the number itself, so {name} shows the number.
  List<({String to, String name})> get _targets {
    if (_audience == 3) {
      return [for (final n in _parseNumbers()) (to: n, name: n)];
    }
    return [for (final s in _recipients) (to: s.guardianPhone, name: s.name)];
  }

  void _insertToken(String token) {
    final start = _msg.selection.start;
    final end = _msg.selection.end;
    final pos = start < 0 ? _msg.text.length : start;
    final upto = end < 0 ? pos : end;
    _msg.text = _msg.text.replaceRange(pos, upto, token);
    _msg.selection = TextSelection.collapsed(offset: pos + token.length);
  }

  Future<void> _send() async {
    final text = _msg.text.trim();
    void snack(String m) => ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(m)));
    if (_audience == 3 && _parseNumbers().isEmpty) {
      snack('সঠিক মোবাইল নম্বর দিন');
      return;
    }
    if (_audience != 3 && _recipients.isEmpty) {
      snack('প্রাপক ও মেসেজ দুটোই লাগবে');
      return;
    }
    if (text.isEmpty) {
      snack(_audience == 3 ? 'মেসেজ লিখুন' : 'প্রাপক ও মেসেজ দুটোই লাগবে');
      return;
    }
    setState(() => _sending = true);
    final institute = await Settings.getInstitute();
    final msgs = <Map<String, String>>[
      for (final t in _targets)
        {
          'to': t.to,
          'name': t.name,
          'text': fillTemplate(text,
              name: t.name, date: bn(todayIso()), institute: institute),
        }
    ];
    final result = await SmsService.sendOrQueue(msgs);
    if (!mounted) return;
    setState(() {
      _sending = false;
      _balance = result.balance;
    });
    await showSmsResultDialog(context, result);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final targets = _targets;
    final segs = smsSegments(_msg.text);
    final cost = targets.length * segs;
    return Scaffold(
      appBar: AppBar(title: const Text('নতুন SMS')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          SegmentedButton<int>(
            segments: const [
              ButtonSegment(value: 0, label: Text('সবাই')),
              ButtonSegment(value: 1, label: Text('ব্যাচ')),
              ButtonSegment(value: 2, label: Text('নির্বাচিত')),
              ButtonSegment(value: 3, label: Text('নির্দিষ্ট নম্বর')),
            ],
            selected: {_audience},
            onSelectionChanged: (v) => setState(() => _audience = v.first),
          ),
          const SizedBox(height: 14),
          if (_audience == 3) ...[
            TextField(
              controller: _numbers,
              keyboardType: TextInputType.phone,
              maxLines: 3,
              decoration: InputDecoration(
                labelText: 'মোবাইল নম্বর',
                hintText: 'একাধিক হলে কমা দিয়ে লিখুন',
                filled: true,
                fillColor: Colors.white,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
            const SizedBox(height: 12),
          ],
          if (_audience == 1) ...[
            const Text('ব্যাচ বাছাই করুন',
                style: TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final b in _batchList)
                  FilterChip(
                    label: Text(b),
                    selected: _batches.contains(b),
                    onSelected: (v) => setState(() {
                      if (v) {
                        _batches.add(b);
                      } else {
                        _batches.remove(b);
                      }
                    }),
                  ),
              ],
            ),
            const SizedBox(height: 12),
          ],
          if (_audience == 2) ...[
            const Text('শিক্ষার্থী বাছাই করুন',
                style: TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 4),
            for (final s in _all)
              CheckboxListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(s.name),
                subtitle: Text('${s.batch} • ${bn(s.guardianPhone)}'),
                value: _selectedIds.contains(s.id),
                onChanged: (v) => setState(() {
                  if (v == true) {
                    _selectedIds.add(s.id!);
                  } else {
                    _selectedIds.remove(s.id);
                  }
                }),
              ),
            const SizedBox(height: 8),
          ],
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFFECFDF5),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                const Icon(Icons.groups, color: Color(0xFF059669)),
                const SizedBox(width: 10),
                Text(
                    _audience == 3
                        ? 'প্রাপক: ${bn(targets.length)}টি নম্বর'
                        : 'প্রাপক: ${bn(targets.length)} জন অভিভাবক',
                    style: const TextStyle(
                        color: Color(0xFF047857), fontWeight: FontWeight.bold)),
              ],
            ),
          ),
          const SizedBox(height: 16),
          const Text('তৈরি টেমপ্লেট', style: TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final e in _templates.entries)
                ActionChip(
                  label: Text(e.key),
                  onPressed: () => setState(() => _msg.text = e.value),
                ),
            ],
          ),
          const SizedBox(height: 16),
          const Text('আপনার মেসেজ',
              style: TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          TextField(
            controller: _msg,
            maxLines: 5,
            decoration: InputDecoration(
              hintText: 'মেসেজ লিখুন…',
              filled: true,
              fillColor: Colors.white,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          const SizedBox(height: 8),
          bracketHint(onTap: _insertToken),
          const SizedBox(height: 8),
          Row(
            children: [
              Text('${bn(_msg.text.length)} অক্ষর • ${bn(segs)}টি SMS'),
              const Spacer(),
              Text(isUnicodeText(_msg.text)
                  ? 'বাংলা (ইউনিকোড) ৭০ অক্ষর/SMS'
                  : 'ইংরেজি ১৬০ অক্ষর/SMS',
                  style: const TextStyle(color: Colors.grey, fontSize: 12)),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Text('মোট খরচ: ${bn(cost)}টি SMS'),
              const Spacer(),
              Text('ব্যালেন্স: ${bn(_balance)}'),
            ],
          ),
          const SizedBox(height: 18),
          FilledButton.icon(
            onPressed: _sending ? null : _send,
            icon: _sending
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                        color: Colors.white, strokeWidth: 2.5))
                : const Icon(Icons.send),
            label: Text(
                _sending
                    ? 'পাঠানো হচ্ছে…'
                    : _audience == 3
                        ? '${bn(targets.length)}টি নম্বরে SMS পাঠান'
                        : '${bn(targets.length)} জনকে SMS পাঠান',
                style: const TextStyle(fontSize: 16)),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(56),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16)),
            ),
          ),
        ],
      ),
    );
  }
}
