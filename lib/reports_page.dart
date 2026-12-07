import 'package:flutter/material.dart';
import 'db.dart';
import 'util.dart';

const Color _indigo = Color(0xFF4338CA);
const Color _teal = Color(0xFF0D9488);
const Color _green = Color(0xFF059669);
const Color _red = Color(0xFFDC2626);
const Color _amber = Color(0xFFD97706);

/// Full reports page: today's summary, per-batch attendance, last 7 days,
/// and SMS statistics — everything from the local database.
class ReportsPage extends StatefulWidget {
  const ReportsPage({super.key});
  @override
  State<ReportsPage> createState() => _ReportsPageState();
}

class _ReportsPageState extends State<ReportsPage> {
  bool _loading = true;
  int _totalStudents = 0;
  int _present = 0;
  int _absent = 0;
  int _late = 0;
  List<BatchAttendance> _batches = [];
  List<DayAttendance> _days = [];
  SmsStats _sms = SmsStats(0, 0, 0, 0, 0);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final db = AppDb();
    final date = todayIso();
    final students = await db.students();
    final present = await db.countAttendance(date, 'present');
    final absent = await db.countAttendance(date, 'absent');
    final late = await db.countAttendance(date, 'late');
    final batches = await db.batchAttendanceFor(date);
    final days = await db.last7DaysAttendance();
    final sms = await db.smsStats();
    if (!mounted) return;
    setState(() {
      _loading = false;
      _totalStudents = students.length;
      _present = present;
      _absent = absent;
      _late = late;
      _batches = batches;
      _days = days;
      _sms = sms;
    });
  }

  Widget _statTile(String label, String value, Color color, IconData icon) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFF7F7FB),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 22),
          const SizedBox(height: 8),
          Text(value,
              style:
                  const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
          Text(label, style: const TextStyle(color: Colors.grey, fontSize: 13)),
        ],
      ),
    );
  }

  Widget _sectionTitle(String t) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Text(t,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
      );

  Widget _smsRow(String label, String value, {Color? color}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(
          children: [
            Expanded(
                child: Text(label, style: const TextStyle(color: Colors.grey))),
            Text(value,
                style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                    color: color ?? Colors.black87)),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final attended = _present + _late;
    final pct = _totalStudents == 0
        ? 0
        : (attended * 100 / _totalStudents).round();
    return Scaffold(
      appBar: AppBar(
        title: const Text('রিপোর্ট',
            style: TextStyle(fontWeight: FontWeight.bold)),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _sectionTitle('আজকের সারসংক্ষেপ'),
                        Row(
                          children: [
                            Expanded(
                                child: _statTile('মোট ছাত্র', bn(_totalStudents),
                                    _indigo, Icons.groups)),
                            const SizedBox(width: 12),
                            Expanded(
                                child: _statTile('উপস্থিত', bn(_present),
                                    _green, Icons.check_circle_outline)),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                                child: _statTile('অনুপস্থিত', bn(_absent), _red,
                                    Icons.cancel_outlined)),
                            const SizedBox(width: 12),
                            Expanded(
                                child: _statTile('দেরি', bn(_late), _amber,
                                    Icons.schedule_outlined)),
                          ],
                        ),
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            const Expanded(
                                child: Text('হাজিরার হার',
                                    style: TextStyle(color: Colors.grey))),
                            Text('${bn(pct)}%',
                                style: const TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.bold,
                                    color: _teal)),
                          ],
                        ),
                        const SizedBox(height: 6),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: LinearProgressIndicator(
                            value: pct / 100,
                            minHeight: 10,
                            color: _teal,
                            backgroundColor: const Color(0xFFE0F2F1),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _sectionTitle('ব্যাচ অনুযায়ী আজকের হাজিরা'),
                        if (_batches.isEmpty)
                          const Text('কোনো ব্যাচ নেই',
                              style: TextStyle(color: Colors.grey)),
                        for (final b in _batches) ...[
                          Row(
                            children: [
                              Expanded(
                                child: Text(b.name,
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w600)),
                              ),
                              Text(
                                  'মোট ${bn(b.total)}',
                                  style:
                                      const TextStyle(color: Colors.grey)),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'উপস্থিত ${bn(b.present)} • অনুপস্থিত ${bn(b.absent)} • দেরি ${bn(b.late)}',
                            style: const TextStyle(
                                color: Colors.grey, fontSize: 13),
                          ),
                          const SizedBox(height: 6),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: LinearProgressIndicator(
                              value: b.total == 0
                                  ? 0
                                  : (b.present + b.late) / b.total,
                              minHeight: 8,
                              color: _teal,
                              backgroundColor: const Color(0xFFE0F2F1),
                            ),
                          ),
                          const SizedBox(height: 12),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _sectionTitle('গত ৭ দিনের হাজিরা'),
                        for (final d in _days) ...[
                          Row(
                            children: [
                              Expanded(child: Text(bn(d.date))),
                              Text(
                                d.marked == 0
                                    ? 'হাজিরা নেওয়া হয়নি'
                                    : '${bn(d.present)} / ${bn(d.marked)} • ${bn((d.present * 100 / d.marked).round())}%',
                                style: TextStyle(
                                    color: d.marked == 0
                                        ? Colors.grey
                                        : Colors.black87,
                                    fontWeight: d.marked == 0
                                        ? FontWeight.normal
                                        : FontWeight.w600),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: LinearProgressIndicator(
                              value: d.marked == 0 ? 0 : d.present / d.marked,
                              minHeight: 8,
                              color: _indigo,
                              backgroundColor: const Color(0xFFEDE9FE),
                            ),
                          ),
                          const SizedBox(height: 10),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _sectionTitle('SMS রিপোর্ট'),
                        _smsRow('আজ পাঠানো', '${bn(_sms.sentToday)} টি'),
                        _smsRow('মোট পাঠানো', '${bn(_sms.totalSent)} টি'),
                        _smsRow('ব্যর্থ', '${bn(_sms.failed)} টি', color: _red),
                        _smsRow('অপেক্ষমাণ', '${bn(_sms.pending)} টি',
                            color: _amber),
                        const Divider(height: 20),
                        _smsRow('মোট ক্রেডিট খরচ',
                            '${bn(_sms.creditUsed)} ক্রেডিট'),
                      ],
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}
