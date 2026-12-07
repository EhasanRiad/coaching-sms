import 'package:flutter/material.dart';
import 'attendance_page.dart';
import 'db.dart';
import 'sms_pages.dart';
import 'sms_service.dart';
import 'students_page.dart';
import 'util.dart';

const Color kIndigo = Color(0xFF4338CA);
const Color kBg = Color(0xFFF2F3F9);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AppDb().seedIfEmpty();
  runApp(const CoachingSmsApp());
}

class CoachingSmsApp extends StatelessWidget {
  const CoachingSmsApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'কোচিং খাতা SMS',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        scaffoldBackgroundColor: kBg,
        colorScheme: ColorScheme.fromSeed(seedColor: kIndigo),
        cardTheme: CardThemeData(
          color: Colors.white,
          elevation: 0,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(backgroundColor: kIndigo),
        ),
        floatingActionButtonTheme: const FloatingActionButtonThemeData(
          backgroundColor: kIndigo,
          foregroundColor: Colors.white,
        ),
      ),
      home: const HomeShell(),
    );
  }
}

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});
  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final pages = <Widget>[
      DashboardPage(onGoSms: () => setState(() => _tab = 3)),
      const StudentsPage(),
      const AttendancePage(),
      const SmsHomePage(),
      const MorePage(),
    ];
    return Scaffold(
      body: pages[_tab],
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        backgroundColor: Colors.white,
        destinations: const [
          NavigationDestination(icon: Icon(Icons.grid_view), label: 'ড্যাশবোর্ড'),
          NavigationDestination(icon: Icon(Icons.groups), label: 'ছাত্র'),
          NavigationDestination(
              icon: Icon(Icons.assignment_turned_in), label: 'হাজিরা'),
          NavigationDestination(icon: Icon(Icons.sms), label: 'SMS'),
          NavigationDestination(icon: Icon(Icons.apps), label: 'আরও'),
        ],
      ),
    );
  }
}

// ---------------- Dashboard ----------------

class DashboardPage extends StatelessWidget {
  final VoidCallback onGoSms;
  const DashboardPage({super.key, required this.onGoSms});

  @override
  Widget build(BuildContext context) {
    final date = todayIso();
    return SafeArea(
      child: FutureBuilder<_DashData>(
        future: _DashData.load(date),
        builder: (context, snap) {
          final d = snap.data;
          if (d == null) {
            return const Center(child: CircularProgressIndicator());
          }
          final pct = d.totalStudents == 0
              ? 0
              : ((d.presentToday + d.lateToday) * 100 / d.totalStudents).round();
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
            children: [
              Row(
                children: [
                  Container(
                    width: 52,
                    height: 52,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                          colors: [Color(0xFF0F766E), Color(0xFF10B981)]),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      d.institute.trim().isEmpty ? 'ক' : String.fromCharCode(d.institute.trim().runes.first),
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 22,
                          fontWeight: FontWeight.bold),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('আসসালামু আলাইকুম',
                          style: TextStyle(color: Colors.grey)),
                      Text(d.institute,
                          style: const TextStyle(
                              fontSize: 18, fontWeight: FontWeight.bold)),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF134E4A), Color(0xFF0D9488), Color(0xFF10B981)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(24),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('আজকের হাজিরা',
                                  style: TextStyle(color: Colors.white70)),
                              Text(
                                '${bn(d.presentToday + d.lateToday)} / ${bn(d.totalStudents)}',
                                style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 34,
                                    fontWeight: FontWeight.bold),
                              ),
                            ],
                          ),
                        ),
                        SizedBox(
                          width: 84,
                          height: 84,
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              CircularProgressIndicator(
                                value: pct / 100,
                                strokeWidth: 9,
                                color: const Color(0xFFFBBF24),
                                backgroundColor: Colors.white.withValues(alpha: 0.25),
                              ),
                              Center(
                                child: Text('${bn(pct)}%',
                                    style: const TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.bold,
                                        fontSize: 16)),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: _miniBox('আজ SMS পাঠানো', '${bn(d.smsToday)} টি'),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _miniBox('SMS ব্যালেন্স', bn(d.balance)),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Card(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      _quick(context, Icons.assignment_turned_in, 'হাজিরা',
                          const Color(0xFFEDE9FE), const Color(0xFF4338CA), 2),
                      _quick(context, Icons.sms, 'SMS', const Color(0xFFD1FAE5),
                          const Color(0xFF059669), 3),
                      _quick(context, Icons.groups, 'ছাত্র', const Color(0xFFEDE9FE),
                          const Color(0xFF7C3AED), 1),
                      _quick(context, Icons.bar_chart, 'রিপোর্ট',
                          const Color(0xFFFEF3C7), const Color(0xFFD97706), 2),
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
                      const Text('ব্যাচ অনুযায়ী আজকের হাজিরা',
                          style: TextStyle(
                              fontSize: 16, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 12),
                      for (final b in d.batchStats) ...[
                        Row(
                          children: [
                            Expanded(child: Text(b.name)),
                            Text(
                                '${bn(b.present)} / ${bn(b.total)} • ${bn(b.total == 0 ? 0 : (b.present * 100 / b.total).round())}%'),
                          ],
                        ),
                        const SizedBox(height: 6),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: LinearProgressIndicator(
                            value: b.total == 0 ? 0 : b.present / b.total,
                            minHeight: 10,
                            color: const Color(0xFF0D9488),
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
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('আজ অনুপস্থিত',
                                style: TextStyle(
                                    fontSize: 16, fontWeight: FontWeight.bold)),
                            Text('${bn(d.absentList.length)} জন',
                                style: const TextStyle(color: Colors.grey)),
                            if (d.absentList.isNotEmpty)
                              Text(
                                d.absentList.map((s) => s.name).take(4).join(', '),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(color: Colors.grey, fontSize: 12),
                              ),
                          ],
                        ),
                      ),
                      FilledButton(
                        onPressed: onGoSms,
                        style: FilledButton.styleFrom(
                            backgroundColor: const Color(0xFF0F766E)),
                        child: const Text('SMS দিন'),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _miniBox(String label, String value) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(color: Colors.white70, fontSize: 13)),
          const SizedBox(height: 4),
          Text(value,
              style: const TextStyle(
                  color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }

  Widget _quick(BuildContext context, IconData icon, String label, Color bg,
      Color fg, int tab) {
    return InkWell(
      onTap: () {
        final shell = context.findAncestorStateOfType<_HomeShellState>();
        shell?.setState(() => shell._tab = tab);
      },
      child: Column(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(18)),
            child: Icon(icon, color: fg, size: 26),
          ),
          const SizedBox(height: 6),
          Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}

class _BatchStat {
  final String name;
  final int total;
  final int present;
  _BatchStat(this.name, this.total, this.present);
}

class _DashData {
  final String institute;
  final int totalStudents;
  final int presentToday;
  final int lateToday;
  final int smsToday;
  final int balance;
  final List<_BatchStat> batchStats;
  final List<Student> absentList;

  _DashData(this.institute, this.totalStudents, this.presentToday, this.lateToday,
      this.smsToday, this.balance, this.batchStats, this.absentList);

  static Future<_DashData> load(String date) async {
    final db = AppDb();
    final all = await db.students();
    final att = await db.attendanceFor(date);
    final present = att.values.where((v) => v == 'present').length;
    final late = att.values.where((v) => v == 'late').length;
    final absentStudents =
        all.where((s) => att[s.id] == 'absent').toList();
    final batches = await db.batches();
    final stats = <_BatchStat>[];
    for (final b in batches) {
      final inBatch = all.where((s) => s.batch == b).toList();
      final p = inBatch
          .where((s) => att[s.id] == 'present' || att[s.id] == 'late')
          .length;
      if (inBatch.isNotEmpty) stats.add(_BatchStat(b, inBatch.length, p));
    }
    return _DashData(
      await Settings.getInstitute(),
      all.length,
      present,
      late,
      await db.smsSentToday(),
      await Settings.getCachedBalance(),
      stats,
      absentStudents,
    );
  }
}

// ---------------- More / Settings ----------------

class MorePage extends StatefulWidget {
  const MorePage({super.key});
  @override
  State<MorePage> createState() => _MorePageState();
}

class _MorePageState extends State<MorePage> {
  final _institute = TextEditingController();
  final _sender = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  int _balance = 0;
  bool _loggedIn = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    _institute.text = await Settings.getInstitute();
    _sender.text = await Settings.getSenderId();
    final bal = await Settings.getCachedBalance();
    final token = await Settings.getToken();
    if (!mounted) return;
    setState(() {
      _balance = bal;
      _loggedIn = token != null;
    });
  }

  @override
  void dispose() {
    _institute.dispose();
    _sender.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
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

  void _snack(String m) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        children: [
          const Text('আরও',
              style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold)),
          const SizedBox(height: 14),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('প্রতিষ্ঠান',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 12),
                  TextField(controller: _institute, decoration: _dec('প্রতিষ্ঠানের নাম')),
                  const SizedBox(height: 12),
                  TextField(controller: _sender, decoration: _dec('সেন্ডার আইডি')),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: () async {
                      await Settings.save('institute', _institute.text.trim());
                      await Settings.save('sender_id', _sender.text.trim());
                      _snack('সেভ হয়েছে');
                    },
                    child: const Text('সেভ করুন'),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('SMS ক্রেডিট (Supabase লগইন)',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 6),
                  Text('ব্যালেন্স: ${bn(_balance)} SMS',
                      style: const TextStyle(fontSize: 15)),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _email,
                    keyboardType: TextInputType.emailAddress,
                    decoration: _dec('ইমেইল'),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _password,
                    obscureText: true,
                    decoration: _dec('পাসওয়ার্ড'),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton(
                          onPressed: _busy
                              ? null
                              : () async {
                                  setState(() => _busy = true);
                                  final token = await SmsService.login(
                                      _email.text.trim(), _password.text);
                                  final bal = token != null
                                      ? await SmsService.fetchBalance()
                                      : null;
                                  if (!mounted) return;
                                  setState(() {
                                    _busy = false;
                                    _loggedIn = token != null;
                                    if (bal != null) _balance = bal;
                                  });
                                  _snack(token != null
                                      ? 'লগইন হয়েছে'
                                      : 'লগইন ব্যর্থ — ইমেইল/পাসওয়ার্ড বা ইন্টারনেট দেখুন');
                                },
                          child: Text(_busy ? 'অপেক্ষা করুন…' : 'লগইন'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () async {
                            final bal = await SmsService.fetchBalance();
                            if (bal != null) {
                              setState(() => _balance = bal);
                              _snack('ব্যালেন্স আপডেট হয়েছে');
                            } else {
                              _snack(_loggedIn
                                  ? 'ব্যালেন্স আনা যায়নি — ইন্টারনেট দেখুন'
                                  : 'আগে লগইন করুন');
                            }
                          },
                          child: const Text('ব্যালেন্স রিফ্রেশ'),
                        ),
                      ),
                    ],
                  ),
                  if (_loggedIn)
                    const Padding(
                      padding: EdgeInsets.only(top: 8),
                      child: Text('✓ Supabase-এ লগইন করা আছে',
                          style: TextStyle(color: Color(0xFF059669))),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          const Card(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('কীভাবে কাজ করে',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                  SizedBox(height: 8),
                  Text(
                      'ছাত্র, ব্যাচ, হাজিরা ও SMS লগ — সব ডাটা শুধু এই ফোনেই থাকে (অফলাইন)। '
                      'শুধু SMS পাঠানো ও ক্রেডিট ব্যালেন্সের জন্য ইন্টারনেট লাগে। '
                      'ক্রেডিট শেষ হলে প্ল্যাটফর্ম অ্যাডমিন sms_wallet-এ ক্রেডিট যোগ করবেন।'),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
