import 'package:flutter/material.dart';
import 'db.dart';
import 'recharge_page.dart';
import 'students_page.dart' show initialAvatar;
import 'sms_service.dart';
import 'util.dart';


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
  int _tab = 0; // 0 নতুন SMS, 1 পাঠানো, 2 অপেক্ষমাণ
  String _kind = 'absent'; // absent | template key
  String _msg = defaultAbsenceTemplate;
  String _absenceTemplate = defaultAbsenceTemplate;
  String _institute = 'MF English Academy';
  int _balance = 0;
  int _pendingCount = 0;
  bool _flushingNow = false;
  bool _sending = false;
  List<Student> _absent = [];
  List<Student> _all = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final t = await Settings.getAbsenceTemplate();
    final b = await Settings.getCachedBalance();
    final inst = await Settings.getInstitute();
    final pending = (await AppDb().getPendingSms()).length;
    final absent = await AppDb().absentWithoutSms(todayIso());
    final all = await AppDb().students();
    if (!mounted) return;
    setState(() {
      _absenceTemplate = t;
      if (_kind == 'absent') _msg = t;
      _balance = b;
      _institute = inst;
      _pendingCount = pending;
      _absent = absent;
      _all = all;
    });
  }

  List<Student> get _recipients => _kind == 'absent' ? _absent : _all;

  String _sampleText() {
    final name = _recipients.isNotEmpty ? _recipients.first.name : 'ছাত্রের নাম';
    return fillTemplate(_msg,
        name: name, date: bn(todayIso()), institute: _institute);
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
    _load();
  }

  Future<void> _editMessage() async {
    final ctrl = TextEditingController(text: _msg);
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('মেসেজ এডিট করুন'),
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
      setState(() => _msg = ctrl.text.trim());
      if (_kind == 'absent') {
        await Settings.save('absence_template', ctrl.text.trim());
        _absenceTemplate = ctrl.text.trim();
      }
    }
    ctrl.dispose();
  }

  Future<void> _send() async {
    final recips = _recipients;
    if (recips.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('কোনো প্রাপক নেই')));
      return;
    }
    setState(() => _sending = true);
    final msgs = <Map<String, String>>[
      for (final s in recips)
        {
          'to': s.guardianPhone,
          'name': s.name,
          'text': fillTemplate(_msg,
              name: s.name, date: bn(todayIso()), institute: _institute),
        }
    ];
    final result = await SmsService.sendOrQueue(msgs);
    if (!mounted) return;
    setState(() {
      _sending = false;
      _balance = result.balance;
    });
    await showSmsResultDialog(context, result);
    _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text('SMS',
                      style: TextStyle(
                          fontSize: 28, fontWeight: FontWeight.bold)),
                ),
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.05),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: IconButton(
                    icon: const Icon(Icons.tune, color: cIndigo, size: 22),
                    tooltip: 'বিস্তারিত SMS (নির্দিষ্ট নম্বরসহ)',
                    onPressed: () async {
                      await Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) =>
                                  ComposeSmsPage(initialText: _msg)));
                      _load();
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            // ---------- Balance card ----------
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFFD8F5E4), Color(0xFFEBFBF2)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(22),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('SMS ব্যালেন্স',
                            style: TextStyle(
                                color: Colors.black54, fontSize: 13.5)),
                        const SizedBox(height: 3),
                        Text(bn(_balance),
                            style: const TextStyle(
                                fontSize: 30, fontWeight: FontWeight.bold)),
                        Text(
                            '≈ ৳${bn((_balance * 0.45).round())} • প্রায় ${bn(_balance)}টি SMS',
                            style: const TextStyle(
                                color: Colors.black45, fontSize: 12.5)),
                      ],
                    ),
                  ),
                  Material(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(13),
                    child: InkWell(
                      onTap: () async {
                        await Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) => const RechargePage()));
                        _load();
                      },
                      borderRadius: BorderRadius.circular(13),
                      child: const Padding(
                        padding:
                            EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        child: Row(
                          children: [
                            Icon(Icons.add, color: cMintDark, size: 18),
                            SizedBox(width: 4),
                            Text('রিচার্জ',
                                style: TextStyle(
                                    color: cMintDark,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 14.5)),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            // ---------- Segmented tabs ----------
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: const Color(0xFFECECF3),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                children: [
                  _segTab(0, 'নতুন SMS'),
                  _segTab(1, 'পাঠানো'),
                  _segTab(2, 'অপেক্ষমাণ${_pendingCount > 0 ? ' (${bn(_pendingCount)})' : ''}'),
                ],
              ),
            ),
            const SizedBox(height: 16),
            if (_tab == 0) _composeView(),
            if (_tab == 1) _logList(pending: false),
            if (_tab == 2) _logList(pending: true),
          ],
        ),
      ),
    );
  }

  Widget _segTab(int i, String label) {
    final selected = _tab == i;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _tab = i),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: selected ? Colors.white : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
            boxShadow: selected
                ? [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.08),
                      blurRadius: 6,
                      offset: const Offset(0, 2),
                    ),
                  ]
                : null,
          ),
          alignment: Alignment.center,
          child: Text(label,
              style: TextStyle(
                  color: selected ? cIndigo : Colors.grey.shade600,
                  fontWeight: FontWeight.bold,
                  fontSize: 14)),
        ),
      ),
    );
  }

  Widget _composeView() {
    final recips = _recipients;
    final sample = _sampleText();
    final segs = smsSegments(sample);
    final credits = segs * recips.length;
    final taka = credits * 0.45;
    final takaText =
        taka % 1 == 0 ? bn(taka.toInt()) : bn(taka.toStringAsFixed(2));
    const chipDefs = [
      ('absent', 'অনুপস্থিত'),
      ('ফি রিমাইন্ডার', 'ফি বকেয়া'),
      ('পরীক্ষার নোটিশ', 'পরীক্ষা'),
      ('ছুটির নোটিশ', 'ছুটি'),
      ('নোটিশ', 'নোটিশ'),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Template chips
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final (key, label) in chipDefs)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Material(
                    color: _kind == key ? cLavBg : Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    child: InkWell(
                      onTap: () => setState(() {
                        _kind = key;
                        _msg = key == 'absent'
                            ? _absenceTemplate
                            : (_templates[key] ?? _msg);
                      }),
                      borderRadius: BorderRadius.circular(20),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 15, vertical: 9),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                              color: _kind == key
                                  ? cIndigo
                                  : const Color(0xFFE3E5EF),
                              width: _kind == key ? 1.5 : 1),
                        ),
                        child: Text(label,
                            style: TextStyle(
                                color: _kind == key
                                    ? cIndigo
                                    : Colors.black87,
                                fontWeight: FontWeight.w600,
                                fontSize: 13.5)),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        // Preview card
        Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: _previewText(),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Text(
                '${bn(sample.length)} অক্ষর • ${bn(segs)}টি SMS',
                style: const TextStyle(color: Colors.grey, fontSize: 12.5)),
            const Spacer(),
            TextButton.icon(
              onPressed: _editMessage,
              icon: const Icon(Icons.edit_outlined, size: 16),
              label: const Text('এডিট করুন'),
              style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 6)),
            ),
          ],
        ),
        // Recipients card
        Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text('প্রাপক (${bn(recips.length)} জন)',
                          style: const TextStyle(
                              fontWeight: FontWeight.bold, fontSize: 15.5)),
                    ),
                    TextButton(
                      onPressed: () async {
                        await Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) =>
                                    ComposeSmsPage(initialText: _msg)));
                        _load();
                      },
                      child: const Text('পরিবর্তন'),
                    ),
                  ],
                ),
                if (recips.isEmpty)
                  const Text('আজ কোনো অনুপস্থিত ছাত্র নেই',
                      style: TextStyle(color: Colors.grey))
                else
                  Row(
                    children: [
                      SizedBox(
                        width: 30 + (recips.take(4).length - 1) * 22.0,
                        height: 30,
                        child: Stack(
                          children: [
                            for (var i = 0; i < recips.take(4).length; i++)
                              Positioned(
                                left: i * 22.0,
                                child: initialAvatar(recips[i].name, size: 30),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          _kind == 'absent'
                              ? 'আজকের অনুপস্থিত ছাত্রদের অভিভাবক'
                              : 'সব ব্যাচের অভিভাবক',
                          style: const TextStyle(color: Colors.black54),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        // Cost card
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: cMintBg.withValues(alpha: 0.55),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.check_circle_outline,
                    color: cMintDark, size: 22),
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('খরচ ৳$takaText',
                      style: const TextStyle(
                          color: cMintDark,
                          fontWeight: FontWeight.bold,
                          fontSize: 15.5)),
                  Text('ব্যালেন্স থাকবে ${bn(_balance - credits)} ক্রেডিট',
                      style: const TextStyle(
                          color: Colors.black54, fontSize: 12.5)),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        // Send button
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            onPressed: _sending ? null : _send,
            icon: _sending
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                        color: Colors.white, strokeWidth: 2.5))
                : const Icon(Icons.send, size: 19),
            label: Text(
                _sending
                    ? 'পাঠানো হচ্ছে…'
                    : '${bn(recips.length)} জনকে SMS পাঠান',
                style: const TextStyle(fontSize: 16.5)),
            style: FilledButton.styleFrom(
              backgroundColor: cIndigo,
              minimumSize: const Size.fromHeight(54),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16)),
            ),
          ),
        ),
      ],
    );
  }

  /// Preview with the filled-in values (name/date/institute) highlighted.
  Widget _previewText() {
    final name = _recipients.isNotEmpty ? _recipients.first.name : 'ছাত্রের নাম';
    final date = bn(todayIso());
    final parts = <TextSpan>[];
    var rest = _msg;
    const base = TextStyle(color: Colors.black87, fontSize: 15, height: 1.5);
    const hl = TextStyle(
        color: cIndigo, fontWeight: FontWeight.bold, fontSize: 15, height: 1.5);
    while (true) {
      final idxName = rest.indexOf('{name}');
      final idxDate = rest.indexOf('{date}');
      final idxInst = rest.indexOf('{institute}');
      final candidates = <int, (String, String)>{
        if (idxName >= 0) idxName: ('{name}', name),
        if (idxDate >= 0) idxDate: ('{date}', date),
        if (idxInst >= 0) idxInst: ('{institute}', _institute),
      };
      if (candidates.isEmpty) {
        parts.add(TextSpan(text: rest, style: base));
        break;
      }
      final first = candidates.keys.reduce((a, b) => a < b ? a : b);
      final (token, value) = candidates[first]!;
      if (first > 0) parts.add(TextSpan(text: rest.substring(0, first), style: base));
      parts.add(TextSpan(text: value, style: hl));
      rest = rest.substring(first + token.length);
    }
    return RichText(text: TextSpan(children: parts));
  }

  Widget _logList({required bool pending}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (pending && _pendingCount > 0)
          Card(
            color: cAmberBg,
            margin: const EdgeInsets.only(bottom: 12),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  const Icon(Icons.schedule_send, color: cAmberDark),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('অপেক্ষমাণ SMS: ${bn(_pendingCount)}টি',
                            style:
                                const TextStyle(fontWeight: FontWeight.bold)),
                        const Text('ইন্টারনেট এলেই নিজে নিজে চলে যাবে',
                            style:
                                TextStyle(color: Colors.black54, fontSize: 12)),
                      ],
                    ),
                  ),
                  FilledButton(
                    onPressed: _flushingNow ? null : _flushNow,
                    style: FilledButton.styleFrom(
                        backgroundColor: cAmberDark),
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
        FutureBuilder<List<SmsLogEntry>>(
          future: AppDb().recentSmsLog(limit: 60),
          builder: (context, snap) {
            final all = snap.data ?? [];
            final list = all
                .where((e) => pending
                    ? e.status == 'pending'
                    : e.status != 'pending')
                .toList();
            if (snap.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }
            if (list.isEmpty) {
              return Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(pending
                      ? 'কোনো অপেক্ষমাণ SMS নেই'
                      : 'এখনো কোনো SMS পাঠানো হয়নি'),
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
                          e.studentName.isEmpty
                              ? bn(e.toNumber)
                              : e.studentName,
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
    );
  }

  Widget _statusIcon(String st) {
    if (st == 'sent') {
      return _box(cMintBg, const Icon(Icons.check, color: cMintDark));
    }
    if (st == 'failed') {
      return _box(cRoseBg, const Icon(Icons.close, color: cRoseDark));
    }
    return _box(cAmberBg, const Icon(Icons.schedule, color: cAmberDark));
  }

  Widget _box(Color bg, Widget child) => Container(
        width: 46,
        height: 46,
        decoration:
            BoxDecoration(color: bg, borderRadius: BorderRadius.circular(14)),
        alignment: Alignment.center,
        child: child,
      );

  Widget _statusPill(String st) {
    final (label, bg, fg) = st == 'sent'
        ? ('পাঠানো হয়েছে', cMintBg, cMintDark)
        : st == 'failed'
            ? ('ব্যর্থ', cRoseBg, cRoseDark)
            : ('অপেক্ষমাণ', cAmberBg, cAmberDark);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration:
          BoxDecoration(color: bg, borderRadius: BorderRadius.circular(20)),
      child: Text(label,
          style:
              TextStyle(color: fg, fontSize: 12, fontWeight: FontWeight.w600)),
    );
  }
}

// ---------------- Compose ----------------

const Map<String, String> _templates = {
  'ছুটির নোটিশ': 'প্রিয় অভিভাবক, আগামী শুক্রবার প্রতিষ্ঠান বন্ধ থাকবে। শনিবার যথারীতি ক্লাস হবে। ধন্যবাদ।',
  'পরীক্ষার নোটিশ': 'প্রিয় অভিভাবক, আপনার সন্তান {name}-এর পরীক্ষা আগামী সপ্তাহে অনুষ্ঠিত হবে। প্রস্তুতি নিতে বলুন।',
  'ফি রিমাইন্ডার': 'প্রিয় অভিভাবক, {name}-এর চলতি মাসের ফি বকেয়া আছে। অনুগ্রহ করে পরিশোধ করুন। ধন্যবাদ।',
  'মিটিং': 'প্রিয় অভিভাবক, আগামী শনিবার অভিভাবক সভা অনুষ্ঠিত হবে। উপস্থিত থাকার অনুরোধ রইল।',
  'নোটিশ': 'প্রিয় অভিভাবক, {institute}-এর জরুরি নোটিশ: অনুগ্রহ করে অফিসে যোগাযোগ করুন। ধন্যবাদ।',
};

class ComposeSmsPage extends StatefulWidget {
  final String? initialText;
  const ComposeSmsPage({super.key, this.initialText});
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
    if (widget.initialText != null && widget.initialText!.isNotEmpty) {
      _msg.text = widget.initialText!;
    }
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
