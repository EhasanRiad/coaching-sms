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
    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 16, 20, 8),
              child: Text('হাজিরা',
                  style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold)),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: FutureBuilder<List<String>>(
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
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: InkWell(
                      onTap: () async {
                        final picked = await showDatePicker(
                          context: context,
                          initialDate: DateTime.tryParse(_date) ?? DateTime.now(),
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
                        child: Text(bn(_date), textAlign: TextAlign.center),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  _pill('উপস্থিত ${_count('present')}', const Color(0xFFD1FAE5),
                      const Color(0xFF059669)),
                  const SizedBox(width: 8),
                  _pill('অনুপস্থিত ${_count('absent')}', const Color(0xFFFEE2E2),
                      const Color(0xFFDC2626)),
                  const SizedBox(width: 8),
                  _pill('দেরি ${_count('late')}', const Color(0xFFFEF3C7),
                      const Color(0xFFD97706)),
                  const Spacer(),
                  TextButton(
                    onPressed: () => setState(() {
                      for (final k in _status.keys) {
                        _status[k] = 'present';
                      }
                    }),
                    child: const Text('সবাই উপস্থিত'),
                  ),
                ],
              ),
            ),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                      itemCount: _students.length,
                      itemBuilder: (context, i) {
                        final s = _students[i];
                        final st = _status[s.id] ?? 'present';
                        return Card(
                          margin: const EdgeInsets.only(bottom: 10),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 10),
                            child: Row(
                              children: [
                                initialAvatar(s.name, size: 46),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(s.name,
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w600)),
                                ),
                                _toggle(s.id!, st, 'present', Icons.check,
                                    const Color(0xFF059669), const Color(0xFFD1FAE5)),
                                const SizedBox(width: 6),
                                _toggle(s.id!, st, 'absent', Icons.close,
                                    const Color(0xFFDC2626), const Color(0xFFFEE2E2)),
                                const SizedBox(width: 6),
                                _toggle(s.id!, st, 'late', Icons.schedule,
                                    const Color(0xFFD97706), const Color(0xFFFEF3C7)),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
              child: SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('অনুপস্থিত ছাত্রের অভিভাবককে SMS পাঠান'),
                value: _sendSms,
                onChanged: (v) => setState(() => _sendSms = v),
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
                    : const Icon(Icons.check),
                label: Text(_saving ? 'সেভ হচ্ছে…' : 'হাজিরা সেভ করুন',
                    style: const TextStyle(fontSize: 16)),
                style: FilledButton.styleFrom(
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

  InputDecoration _dec() => InputDecoration(
        filled: true,
        fillColor: Colors.white,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
      );

  Widget _pill(String label, Color bg, Color fg) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(20)),
      child: Text(bn(label),
          style: TextStyle(color: fg, fontWeight: FontWeight.w600, fontSize: 13)),
    );
  }

  Widget _toggle(int id, String current, String value, IconData icon, Color fg, Color bg) {
    final selected = current == value;
    return InkWell(
      onTap: () => setState(() => _status[id] = value),
      borderRadius: BorderRadius.circular(14),
      child: Container(
        width: 46,
        height: 46,
        decoration: BoxDecoration(
          color: selected ? bg : const Color(0xFFF1F2F6),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Icon(icon, color: selected ? fg : Colors.grey.shade400, size: 22),
      ),
    );
  }
}
