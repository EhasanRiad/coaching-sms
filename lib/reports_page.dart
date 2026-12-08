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
    final marked = _present + _absent + _late;
    final pct = marked == 0 ? 0 : (attended * 100 / marked).round();
    return Scaffold(
      appBar: AppBar(
        leading: Container(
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
        ),
        leadingWidth: 60,
        title: const Text('রিপোর্ট',
            style: TextStyle(fontWeight: FontWeight.bold)),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              children: [
                // ---------- Header ring card ----------
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 104,
                          height: 104,
                          child: CustomPaint(
                            painter: _RingPainter(pct / 100),
                            child: Center(
                              child: Text('${bn(pct)}%',
                                  style: const TextStyle(
                                      fontSize: 20,
                                      fontWeight: FontWeight.bold,
                                      color: cMintDark)),
                            ),
                          ),
                        ),
                        const SizedBox(width: 18),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('আজকের হাজিরার হার',
                                  style: TextStyle(
                                      color: Colors.grey, fontSize: 13.5)),
                              const SizedBox(height: 4),
                              RichText(
                                text: TextSpan(
                                  style: const TextStyle(
                                      color: Colors.black87,
                                      fontFamily: 'HindSiliguri'),
                                  children: [
                                    TextSpan(
                                        text: bn(attended),
                                        style: const TextStyle(
                                            fontSize: 30,
                                            fontWeight: FontWeight.bold)),
                                    TextSpan(
                                        text: ' / ${bn(marked)}',
                                        style: const TextStyle(
                                            fontSize: 17,
                                            color: Colors.grey)),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                  '${bn(_absent)} অনুপস্থিত • ${bn(_late)} দেরি',
                                  style: const TextStyle(
                                      color: Colors.grey, fontSize: 13)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                // ---------- Per-batch today ----------
                _sectionTitle('ব্যাচ অনুযায়ী আজ'),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (_batches.isEmpty)
                          const Padding(
                            padding: EdgeInsets.only(bottom: 10),
                            child: Text('কোনো ব্যাচ নেই',
                                style: TextStyle(color: Colors.grey)),
                          ),
                        for (final b in _batches) ...[
                          Row(
                            children: [
                              Expanded(
                                child: Text(b.name,
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w600)),
                              ),
                              if (b.present + b.absent + b.late == 0)
                                const Text('বাকি',
                                    style: TextStyle(
                                        color: cAmberDark,
                                        fontWeight: FontWeight.bold,
                                        fontSize: 13))
                              else
                                Text(
                                    '${bn(b.total == 0 ? 0 : ((b.present + b.late) * 100 / b.total).round())}%',
                                    style: const TextStyle(
                                        fontWeight: FontWeight.bold)),
                            ],
                          ),
                          const SizedBox(height: 6),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(7),
                            child: LinearProgressIndicator(
                              value: b.total == 0
                                  ? 0
                                  : (b.present + b.late) / b.total,
                              minHeight: 9,
                              color: (b.present + b.absent + b.late) == 0
                                  ? const Color(0xFFE5E7EB)
                                  : cMint,
                              backgroundColor: const Color(0xFFEFF6F1),
                            ),
                          ),
                          const SizedBox(height: 13),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                // ---------- Last 7 days bars ----------
                _sectionTitle('গত ৭ দিন'),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
                    child: _days.isEmpty
                        ? const Text('ডাটা নেই',
                            style: TextStyle(color: Colors.grey))
                        : Row(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              for (var i = 0; i < _days.length; i++)
                                Expanded(child: _dayBar(_days[i], i == _days.length - 1)),
                            ],
                          ),
                  ),
                ),
                const SizedBox(height: 18),
                // ---------- SMS report tiles ----------
                _sectionTitle('SMS রিপোর্ট'),
                Row(
                  children: [
                    Expanded(
                        child: _smsTile('আজ পাঠানো', '${bn(_sms.sentToday)}',
                            cMintBg, cMintDark)),
                    const SizedBox(width: 9),
                    Expanded(
                        child: _smsTile('মোট পাঠানো', '${bn(_sms.totalSent)}',
                            cLavBg, cIndigo)),
                    const SizedBox(width: 9),
                    Expanded(
                        child: _smsTile('ব্যর্থ', '${bn(_sms.failed)}', cRoseBg,
                            cRoseDark)),
                    const SizedBox(width: 9),
                    Expanded(
                        child: _smsTile('অপেক্ষমাণ', '${bn(_sms.pending)}',
                            cAmberBg, cAmberDark)),
                  ],
                ),
                const SizedBox(height: 12),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 13),
                    child: Row(
                      children: [
                        const Expanded(
                            child: Text('মোট ক্রেডিট খরচ',
                                style: TextStyle(color: Colors.grey))),
                        Text('${bn(_sms.creditUsed)} ক্রেডিট',
                            style: const TextStyle(
                                fontWeight: FontWeight.bold, fontSize: 15)),
                      ],
                    ),
                  ),
                ),
              ],
            ),
    );
  }

  Widget _dayBar(DayAttendance d, bool isToday) {
    final ratio = d.marked == 0 ? 0.0 : d.present / d.marked;
    final dt = DateTime.tryParse(d.date);
    final label = dt == null
        ? ''
        : isToday
            ? 'আজ'
            : '${bn(dt.day)}/${bn(dt.month)}';
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 30,
          height: 84,
          alignment: Alignment.bottomCenter,
          child: Container(
            width: 30,
            height: d.marked == 0 ? 6 : (8 + ratio * 76),
            decoration: BoxDecoration(
              color: d.marked == 0
                  ? const Color(0xFFE9EAF3)
                  : isToday
                      ? cIndigo
                      : const Color(0xFFB9BDF0),
              borderRadius: BorderRadius.circular(9),
            ),
          ),
        ),
        const SizedBox(height: 7),
        Text(label,
            style: TextStyle(
                fontSize: 11.5,
                color: isToday ? cIndigo : Colors.grey,
                fontWeight: isToday ? FontWeight.bold : FontWeight.normal)),
      ],
    );
  }

  Widget _smsTile(String label, String value, Color bg, Color fg) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        children: [
          Text(label,
              style: TextStyle(
                  color: fg, fontSize: 12, fontWeight: FontWeight.w600),
              textAlign: TextAlign.center),
          const SizedBox(height: 5),
          Text(value,
              style: TextStyle(
                  color: fg, fontSize: 21, fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }

  Widget _sectionTitle(String t) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Text(t,
            style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.bold)),
      );
}

/// Simple ring (donut) painter for the attendance-rate header.
class _RingPainter extends CustomPainter {
  final double ratio; // 0..1
  _RingPainter(this.ratio);

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 11.0;
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (size.width - stroke) / 2;
    final bg = Paint()
      ..color = const Color(0xFFE3F4EA)
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;
    canvas.drawCircle(center, radius, bg);
    if (ratio > 0) {
      final fg = Paint()
        ..color = cMint
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round;
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        -1.5708,
        6.2832 * ratio.clamp(0, 1),
        false,
        fg,
      );
    }
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.ratio != ratio;
}
