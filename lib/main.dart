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
      title: 'MF English Academy',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        fontFamily: 'HindSiliguri',
        scaffoldBackgroundColor: kBg,
        colorScheme: ColorScheme.fromSeed(seedColor: kIndigo),
        appBarTheme: const AppBarTheme(
          backgroundColor: kBg,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
        ),
        cardTheme: CardThemeData(
          color: Colors.white,
          elevation: 1,
          shadowColor: const Color(0x14000000),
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
      const SettingsPage(),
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
          NavigationDestination(icon: Icon(Icons.settings), label: 'সেটিংস'),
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
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.07),
                          blurRadius: 10,
                          offset: const Offset(0, 3),
                        ),
                      ],
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: Image.asset('assets/logo.png', fit: BoxFit.cover),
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

// ---------------- Settings ----------------

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});
  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  final _institute = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  int _balance = 0;
  bool _loggedIn = false;
  String _savedEmail = '';
  bool _loggingIn = false;
  bool _refreshing = false;
  bool _savingProfile = false;
  String? _loginError;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    _institute.text = await Settings.getInstitute();
    final bal = await Settings.getCachedBalance();
    final token = await Settings.getToken();
    final email = await Settings.getEmail();
    if (!mounted) return;
    setState(() {
      _balance = bal;
      _loggedIn = token != null;
      _savedEmail = email;
    });
  }

  @override
  void dispose() {
    _institute.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  InputDecoration _dec(String label, IconData icon) => InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon),
        filled: true,
        fillColor: const Color(0xFFF7F7FB),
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

  Future<void> _saveProfile() async {
    setState(() => _savingProfile = true);
    await Settings.save('institute', _institute.text.trim());
    if (!mounted) return;
    setState(() => _savingProfile = false);
    _snack('সেভ হয়েছে');
  }

  Future<void> _login() async {
    final email = _email.text.trim();
    if (email.isEmpty || _password.text.isEmpty) {
      setState(() => _loginError = 'ইমেইল ও পাসওয়ার্ড দুটোই দিন');
      return;
    }
    setState(() {
      _loggingIn = true;
      _loginError = null;
    });
    final token = await SmsService.login(email, _password.text);
    int? bal;
    if (token != null) bal = await SmsService.fetchBalance();
    if (!mounted) return;
    setState(() {
      _loggingIn = false;
      if (token != null) {
        _loggedIn = true;
        _savedEmail = email;
        _password.clear();
        if (bal != null) _balance = bal;
      } else {
        _loginError = 'লগইন ব্যর্থ হয়েছে — ইমেইল/পাসওয়ার্ড বা ইন্টারনেট সংযোগ দেখুন';
      }
    });
    if (token != null) _snack('লগইন হয়েছে');
  }

  Future<void> _refreshBalance() async {
    setState(() => _refreshing = true);
    final bal = await SmsService.fetchBalance();
    if (!mounted) return;
    setState(() {
      _refreshing = false;
      if (bal != null) _balance = bal;
    });
    _snack(bal != null ? 'ব্যালেন্স আপডেট হয়েছে' : 'ব্যালেন্স আনা যায়নি — ইন্টারনেট দেখুন');
  }

  Future<void> _logout() async {
    await SmsService.logout();
    if (!mounted) return;
    setState(() {
      _loggedIn = false;
      _savedEmail = '';
      _loginError = null;
    });
    _snack('লগআউট হয়েছে');
  }

  Widget _logoBadge(double size) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(size * 0.3),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.08),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(size * 0.3),
          child: Image.asset('assets/logo.png', fit: BoxFit.cover),
        ),
      );

  Widget _gradientButton({
    required VoidCallback? onPressed,
    required bool loading,
    required String label,
    required String loadingLabel,
  }) {
    return Container(
      height: 52,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF3730A3), Color(0xFF6366F1)],
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
        ),
        borderRadius: BorderRadius.circular(14),
      ),
      child: ElevatedButton(
        onPressed: onPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor: Colors.transparent,
          shadowColor: Colors.transparent,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
        child: loading
            ? Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                          color: Colors.white, strokeWidth: 2.5)),
                  const SizedBox(width: 10),
                  Text(loadingLabel,
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.w600)),
                ],
              )
            : Text(label,
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w600)),
      ),
    );
  }

  Widget _loginCard() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 22, 20, 20),
        child: Column(
          children: [
            _logoBadge(76),
            const SizedBox(height: 14),
            const Text('MF Cloud-এ লগইন করুন',
                style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold)),
            const SizedBox(height: 4),
            const Text('SMS ব্যালেন্স দেখতে ও SMS পাঠাতে লগইন করুন',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.grey)),
            const SizedBox(height: 18),
            TextField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              decoration: _dec('ইমেইল', Icons.mail_outline),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _password,
              obscureText: true,
              decoration: _dec('পাসওয়ার্ড', Icons.lock_outline),
            ),
            if (_loginError != null) ...[
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFFEE2E2),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.error_outline,
                        color: Color(0xFFDC2626), size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(_loginError!,
                          style: const TextStyle(color: Color(0xFF991B1B))),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 16),
            _gradientButton(
              onPressed: _loggingIn ? null : _login,
              loading: _loggingIn,
              label: 'লগইন করুন',
              loadingLabel: 'লগইন হচ্ছে…',
            ),
          ],
        ),
      ),
    );
  }

  Widget _accountCard() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                _logoBadge(52),
                const SizedBox(width: 12),
                const Expanded(
                  child: Text('MF Cloud অ্যাকাউন্ট',
                      style:
                          TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: const Color(0xFFD1FAE5),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.check_circle,
                          size: 15, color: Color(0xFF059669)),
                      SizedBox(width: 4),
                      Text('সংযুক্ত আছে',
                          style: TextStyle(
                              color: Color(0xFF059669),
                              fontSize: 12,
                              fontWeight: FontWeight.bold)),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                const Icon(Icons.mail_outline, size: 18, color: Colors.grey),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(_savedEmail,
                      style: const TextStyle(fontSize: 15)),
                ),
              ],
            ),
            const Divider(height: 28),
            Row(
              children: [
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('SMS ব্যালেন্স',
                          style: TextStyle(color: Colors.grey, fontSize: 13)),
                      SizedBox(height: 2),
                    ],
                  ),
                ),
              ],
            ),
            Row(
              children: [
                Text('${bn(_balance)} ক্রেডিট',
                    style: const TextStyle(
                        fontSize: 24, fontWeight: FontWeight.bold)),
                const Spacer(),
                _refreshing
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(strokeWidth: 2.5))
                    : IconButton(
                        onPressed: _refreshBalance,
                        icon: const Icon(Icons.refresh,
                            color: Color(0xFF4338CA)),
                        tooltip: 'ব্যালেন্স রিফ্রেশ',
                      ),
              ],
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: _logout,
                icon: const Icon(Icons.logout, size: 19),
                label: const Text('লগআউট'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFFDC2626),
                  side: const BorderSide(color: Color(0xFFFECACA)),
                  minimumSize: const Size.fromHeight(48),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        children: [
          const Text('সেটিংস',
              style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold)),
          const SizedBox(height: 14),
          if (_loggedIn) _accountCard() else _loginCard(),
          const SizedBox(height: 14),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('প্রতিষ্ঠান',
                      style:
                          TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _institute,
                    decoration: _dec('প্রতিষ্ঠানের নাম', Icons.school_outlined),
                  ),
                  const SizedBox(height: 12),
                  _gradientButton(
                    onPressed: _savingProfile ? null : _saveProfile,
                    loading: _savingProfile,
                    label: 'সেভ করুন',
                    loadingLabel: 'সেভ হচ্ছে…',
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
                      style:
                          TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                  SizedBox(height: 8),
                  Text(
                      'ছাত্র, ব্যাচ, হাজিরা ও SMS লগ — সব ডাটা শুধু এই ফোনেই থাকে (অফলাইন)। '
                      'শুধু SMS পাঠানো ও ক্রেডিট ব্যালেন্সের জন্য ইন্টারনেট লাগে। '
                      'ক্রেডিট শেষ হলে অ্যাডমিন আপনার MF Cloud অ্যাকাউন্টে নতুন ক্রেডিট যোগ করে দেবেন।'),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
