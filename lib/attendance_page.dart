import 'package:flutter/material.dart';
import 'db.dart';
import 'sms_service.dart';
import 'students_page.dart' show initialAvatar;
import 'util.dart';

class AttendancePage extends StatefulWidget {
  const AttendancePage({super.key});
  @override
  State<AttendancePage> createState() => _AttendancePageState();
}

class _AttendancePageState extends State<AttendancePage> {
  String? _batch;
  String _date = todayIso();
  String _query = '';
  List<Student> _students = [];
  final Map<int, String> _status = {}; // present | absent | late
  bool _sendSms = true;
  bool _loading = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    final batches = await AppDb().batches();
    _batch = batches.isNotEmpty ? batches.first : null;
    await _load();
  }

  Future<void> _load() async {
    if (_batch == null) {
      setState(() => _loading = false);
      return;
    }
    setState(() => _loading = true);
    final students = await AppDb().students(batch: _batch!);
    final saved = await AppDb().attendanceFor(_date, batch: _batch!);
    _status.clear();
    for (final s in students) {
      _status[s.id!] = saved[s.id] ?? 'present';
    }
    if (!mounted) return;
    setState(() {
      _students = students;
      _loading = false;
    });
  }

  int _count(String st) => _status.values.where((v) => v == st).length;

  Future<void> _save() async {
    setState(() => _saving = true);
    await AppDb().saveAttendance(_date, _status);
    SmsSendResult? result;
    if (_sendSms) {
      final absent = _students.where((s) => _status[s.id] == 'absent').toList();
      if (absent.isNotEmpty) {
        final tpl = await Settings.getAbsenceTemplate();
        final institute = await Settings.getInstitute();
        final msgs = <Map<String, String>>[
          for (final s in absent)
            {
              'to': s.guardianPhone,
              'name': s.name,
              'text': fillTemplate(tpl,
                  name: s.name, date: bn(_date), institute: institute),
            }
        ];
        result = await SmsService.sendOrQueue(msgs);
      }
    }
    if (!mounted) return;
    setState(() => _saving = false);
    if (result != null) {
      await showSmsResultDialog(context, result);
    } else {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('হাজিরা সেভ হয়েছে')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final shown = _query.isEmpty
        ? _students
        : _students
            .where((s) =>
                s.name.contains(_query) || s.guardianPhone.contains(_query))
            .toList();
    final p = _count('present'), a = _count('absent'), l = _count('late');
    final total = p + a + l;
    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 16, 20, 10),
              child: Text('হাজিরা',
                  style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold)),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 3,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('ব্যাচ',
                            style: TextStyle(
                                color: Colors.grey, fontSize: 12.5)),
                        const SizedBox(height: 4),
                        FutureBuilder<List<String>>(
                          future: AppDb().batches(),
                          builder: (context, snap) {
                            final batches = snap.data ?? defaultBatches;
                            return DropdownButtonFormField<String>(
                              value: _batch,
                              isExpanded: true,
                              decoration: _dec(),
                              items: [
                                for (final b in batches)
                                  DropdownMenuItem(value: b, child: Text(b))
                              ],
                              onChanged: (v) {
                                _batch = v;
                                _load();
                              },
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('তারিখ',
                            style: TextStyle(
                                color: Colors.grey, fontSize: 12.5)),
                        const SizedBox(height: 4),
                        InkWell(
                          onTap: () async {
                            final picked = await showDatePicker(
                              context: context,
                              initialDate:
                                  DateTime.tryParse(_date) ?? DateTime.now(),
                              firstDate: DateTime(2024),
                              lastDate: DateTime(2030),
                            );
                            if (picked != null) {
                              String p(int x) => x.toString().padLeft(2, '0');
                              _date =
                                  '${picked.year}-${p(picked.month)}-${p(picked.day)}';
                              _load();
                            }
                          },
                          child: InputDecorator(
                            decoration: _dec(),
                            child: Row(
                              children: [
                                Expanded(child: Text(_prettyDate())),
                                const Icon(Icons.calendar_month_outlined,
                                    size: 20, color: Colors.grey),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            // ---------- Summary card with segmented bar ----------
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        _dotCount(cMint, 'উপস্থিত ${bn(p)}'),
                        const Spacer(),
                        _dotCount(cRose, 'অনুপস্থিত ${bn(a)}'),
                        const Spacer(),
                        _dotCount(cAmber, 'দেরি ${bn(l)}'),
                      ],
                    ),
                    const SizedBox(height: 10),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: Row(
                        children: [
                          if (total == 0)
                            const Expanded(
                                child: SizedBox(
                                    height: 9,
                                    child: ColoredBox(color: Color(0xFFECECF3)))),
                          if (p > 0)
                            Expanded(
                                flex: p,
                                child: const SizedBox(
                                    height: 9, child: ColoredBox(color: cMint))),
                          if (a > 0)
                            Expanded(
                                flex: a,
                                child: const SizedBox(
                                    height: 9, child: ColoredBox(color: cRose))),
                          if (l > 0)
                            Expanded(
                                flex: l,
                                child: const SizedBox(
                                    height: 9,
                                    child: ColoredBox(color: cAmber))),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            // ---------- Search + mark all ----------
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      onChanged: (v) => setState(() => _query = v.trim()),
                      decoration: InputDecoration(
                        hintText: 'নাম দিয়ে খুঁজুন',
                        prefixIcon: const Icon(Icons.search, size: 21),
                        filled: true,
                        fillColor: Colors.white,
                        contentPadding:
                            const EdgeInsets.symmetric(vertical: 0),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Material(
                    color: cMintBg,
                    borderRadius: BorderRadius.circular(14),
                    child: InkWell(
                      onTap: () => setState(() {
                        for (final k in _status.keys) {
                          _status[k] = 'present';
                        }
                      }),
                      borderRadius: BorderRadius.circular(14),
                      child: const Padding(
                        padding:
                            EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                        child: Row(
                          children: [
                            Icon(Icons.check, color: cMintDark, size: 19),
                            SizedBox(width: 5),
                            Text('সবাই উপস্থিত',
                                style: TextStyle(
                                    color: cMintDark,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 14)),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : shown.isEmpty
                      ? const Center(child: Text('কোনো ছাত্র পাওয়া যায়নি'))
                      : ListView.builder(
                          padding: const EdgeInsets.fromLTRB(16, 2, 16, 8),
                          itemCount: shown.length,
                          itemBuilder: (context, i) {
                            final s = shown[i];
                            final st = _status[s.id] ?? 'present';
                            return _studentRow(s, st);
                          },
                        ),
            ),
            // ---------- SMS toggle + save ----------
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 2, 16, 4),
              child: Row(
                children: [
                  const Icon(Icons.chat_bubble_outline,
                      color: cIndigo, size: 21),
                  const SizedBox(width: 9),
                  const Expanded(
                    child: Text('অনুপস্থিতের অভিভাবককে SMS পাঠান',
                        style: TextStyle(
                            fontSize: 14.5, fontWeight: FontWeight.w500)),
                  ),
                  Switch(
                    value: _sendSms,
                    activeTrackColor: cMint,
                    onChanged: (v) => setState(() => _sendSms = v),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
              child: FilledButton.icon(
                onPressed: _saving ? null : _save,
                icon: _saving
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                            color: Colors.white, strokeWidth: 2.5))
                    : const Icon(Icons.check, size: 21),
                label: Text(_saving ? 'সেভ হচ্ছে…' : 'হাজিরা সেভ করুন',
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
        ),
      ),
    );
  }

  String _prettyDate() {
    final d = DateTime.tryParse(_date);
    if (d == null) return bn(_date);
    const months = [
      'জানুয়ারি', 'ফেব্রুয়ারি', 'মার্চ', 'এপ্রিল', 'মে', 'জুন',
      'জুলাই', 'আগস্ট', 'সেপ্টেম্বর', 'অক্টোবর', 'নভেম্বর', 'ডিসেম্বর'
    ];
    return '${bn(d.day)} ${months[d.month - 1]}';
  }

  Widget _dotCount(Color color, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 9,
          height: 9,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(label,
            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5)),
      ],
    );
  }

  Widget _studentRow(Student s, String st) {
    final tint = st == 'absent'
        ? const Color(0xFFFFF5F5)
        : st == 'late'
            ? const Color(0xFFFFFBEB)
            : Colors.white;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: tint,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: st == 'absent'
              ? cRoseBg
              : st == 'late'
                  ? cAmberBg
                  : Colors.transparent,
        ),
      ),
      child: Row(
        children: [
          initialAvatar(s.name, size: 46),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(s.name,
                    style: const TextStyle(
                        fontWeight: FontWeight.w600, fontSize: 15.5)),
                const SizedBox(height: 2),
                if (st == 'absent')
                  const Row(
                    children: [
                      Text('SMS যাবে',
                          style: TextStyle(
                              color: cMintDark,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600)),
                      SizedBox(width: 3),
                      Icon(Icons.check, color: cMintDark, size: 14),
                    ],
                  )
                else
                  Text(bn(s.guardianPhone),
                      style: const TextStyle(
                          color: Colors.grey, fontSize: 12.5)),
              ],
            ),
          ),
          _segmented(s.id!, st),
        ],
      ),
    );
  }

  /// Three-state segmented control: উ (present) / অ (absent) / দে (late).
  Widget _segmented(int id, String current) {
    Widget seg(String value, String label, Color color) {
      final selected = current == value;
      return GestureDetector(
        onTap: () => setState(() => _status[id] = value),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          width: 44,
          height: 42,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? color : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
            boxShadow: selected
                ? [
                    BoxShadow(
                      color: color.withValues(alpha: 0.4),
                      blurRadius: 8,
                      offset: const Offset(0, 3),
                    ),
                  ]
                : null,
          ),
          child: Text(label,
              style: TextStyle(
                color: selected ? Colors.white : Colors.grey.shade500,
                fontWeight: FontWeight.bold,
                fontSize: 15,
              )),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: const Color(0xFFF1F2F6),
        borderRadius: BorderRadius.circular(15),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          seg('present', 'উ', cMint),
          seg('absent', 'অ', cRose),
          seg('late', 'দে', cAmber),
        ],
      ),
    );
  }

  InputDecoration _dec() => InputDecoration(
        filled: true,
        fillColor: Colors.white,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
      );
}
