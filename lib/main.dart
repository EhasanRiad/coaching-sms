import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'attendance_page.dart';
import 'config.dart';
import 'db.dart';
import 'pin_lock.dart';
import 'recharge_page.dart';
import 'reports_page.dart';
import 'sms_pages.dart';
import 'sms_service.dart';
import 'students_page.dart';
import 'util.dart';

const Color kIndigo = cIndigo;
const Color kBg = cBg;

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
          shadowColor: const Color(0x12000000),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(backgroundColor: kIndigo),
        ),
        floatingActionButtonTheme: const FloatingActionButtonThemeData(
          backgroundColor: kIndigo,
          foregroundColor: Colors.white,
        ),
      ),
      home: const PinGate(child: HomeShell()),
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
  StreamSubscription<List<ConnectivityResult>>? _connSub;

  @override
  void initState() {
    super.initState();
    // App opened (after PIN): send any SMS left pending while offline.
    SmsService.flushPending();
    // Internet comes back while the app is open: flush the queue too.
    _connSub = Connectivity().onConnectivityChanged.listen((results) {
      if (results.any((r) => r != ConnectivityResult.none)) {
        SmsService.flushPending();
      }
    });
  }

  @override
  void dispose() {
    _connSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pages = <Widget>[
      const DashboardPage(),
      const StudentsPage(),
      const AttendancePage(),
      const SmsHomePage(),
      const SettingsPage(),
    ];
    return PopScope(
      canPop: _tab == 0,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && _tab != 0) {
          setState(() => _tab = 0);
        }
      },
      child: Scaffold(
        body: pages[_tab],
        bottomNavigationBar: NavigationBar(
          selectedIndex: _tab,
          onDestinationSelected: (i) => setState(() => _tab = i),
          backgroundColor: Colors.white,
          indicatorColor: cLavBg,
          height: 68,
          labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
          destinations: const [
            NavigationDestination(
                icon: Icon(Icons.home_outlined),
                selectedIcon: Icon(Icons.home, color: cIndigo),
                label: 'হোম'),
            NavigationDestination(
                icon: Icon(Icons.groups_outlined),
                selectedIcon: Icon(Icons.groups, color: cIndigo),
                label: 'ছাত্র'),
            NavigationDestination(
                icon: Icon(Icons.check_box_outlined),
                selectedIcon: Icon(Icons.check_box, color: cIndigo),
                label: 'হাজিরা'),
            NavigationDestination(
                icon: Icon(Icons.chat_bubble_outline),
                selectedIcon: Icon(Icons.chat_bubble, color: cIndigo),
                label: 'SMS'),
            NavigationDestination(
                icon: Icon(Icons.settings_outlined),
                selectedIcon: Icon(Icons.settings, color: cIndigo),
                label: 'সেটিংস'),
          ],
        ),
      ),
    );
  }
}

// ---------------- Dashboard ----------------

class DashboardPage extends StatefulWidget {
  const DashboardPage({super.key});
  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  _DashData? _data;
  bool _sendingAbsent = false;
  int _tplSeg = 1;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final tpl = await Settings.getAbsenceTemplate();
    _tplSeg = smsSegments(tpl);
    final d = await _DashData.load(todayIso());
    if (!mounted) return;
    setState(() => _data = d);
  }

  /// Sends the absence SMS for real (not just navigation) to every
  /// student in the "SMS বাকি" list, then refreshes the dashboard.
  Future<void> _sendAbsentSms() async {
    final d = _data;
    if (d == null || d.absentList.isEmpty || _sendingAbsent) return;
    setState(() => _sendingAbsent = true);
    final tpl = await Settings.getAbsenceTemplate();
    final institute = await Settings.getInstitute();
    final date = todayIso();
    final messages = <Map<String, String>>[
      for (final s in d.absentList)
        {
          'to': s.guardianPhone,
          'name': s.name,
          'text': fillTemplate(tpl,
              name: s.name, date: bn(date), institute: institute),
        }
    ];
    final result = await SmsService.sendOrQueue(messages);
    if (!mounted) return;
    setState(() => _sendingAbsent = false);
    await showSmsResultDialog(context, result);
    await _load();
  }

  void _goTab(int tab) {
    final shell = context.findAncestorStateOfType<_HomeShellState>();
    shell?.setState(() => shell._tab = tab);
  }

  String _greeting() {
    final h = DateTime.now().hour;
    if (h < 12) return 'শুভ সকাল';
    if (h < 16) return 'শুভ দুপুর';
    if (h < 18) return 'শুভ বিকেল';
    if (h < 20) return 'শুভ সন্ধ্যা';
    return 'শুভ রাত্রি';
  }

  String _dateLine() {
    const days = [
      'সোমবার', 'মঙ্গলবার', 'বুধবার', 'বৃহস্পতিবার', 'শুক্রবার', 'শনিবার', 'রবিবার'
    ];
    const months = [
      'জানুয়ারি', 'ফেব্রুয়ারি', 'মার্চ', 'এপ্রিল', 'মে', 'জুন',
      'জুলাই', 'আগস্ট', 'সেপ্টেম্বর', 'অক্টোবর', 'নভেম্বর', 'ডিসেম্বর'
    ];
    final n = DateTime.now();
    return '${days[n.weekday - 1]}, ${bn(n.day)} ${months[n.month - 1]} ${bn(n.year)}';
  }

  @override
  Widget build(BuildContext context) {
    final d = _data;
    if (d == null) {
      return const SafeArea(child: Center(child: CircularProgressIndicator()));
    }
    // Hero: the first batch whose attendance is not fully taken today.
    _BatchStat? hero;
    for (final b in d.batchStats) {
      if (b.marked < b.total) {
        hero = b;
        break;
      }
    }
    hero ??= d.batchStats.isNotEmpty ? d.batchStats.first : null;
    final heroDone = hero != null && hero.marked >= hero.total && hero.total > 0;
    final tplSeg = _tplSeg;
    final absentCost = d.absentList.length * tplSeg;
    final costTaka = absentCost * 0.45;
    final costText = costTaka % 1 == 0
        ? bn(costTaka.toInt())
        : bn(costTaka.toStringAsFixed(2));
    final enough = d.balance >= absentCost;

    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        children: [
          // ---------- Greeting header ----------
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
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${_greeting()}, স্যার 👋',
                        style: const TextStyle(
                            fontSize: 19, fontWeight: FontWeight.bold)),
                    Text(_dateLine(),
                        style:
                            const TextStyle(color: Colors.grey, fontSize: 13)),
                  ],
                ),
              ),
              Material(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                child: InkWell(
                  onTap: () => _goTab(3),
                  borderRadius: BorderRadius.circular(14),
                  child: Container(
                    height: 46,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.05),
                          blurRadius: 8,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.account_balance_wallet_outlined,
                            color: cIndigo, size: 21),
                        const SizedBox(width: 6),
                        Text(bn(d.balance),
                            style: const TextStyle(
                                fontSize: 16, fontWeight: FontWeight.bold)),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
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
                  icon: const Icon(Icons.notifications_none,
                      color: cIndigo, size: 23),
                  tooltip: 'রিপোর্ট',
                  onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => const ReportsPage())),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          // ---------- Hero: next batch ----------
          if (hero != null)
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFFDFE3FB), Color(0xFFEEF0FE)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(24),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: heroDone ? cMint : cAmber,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                            heroDone
                                ? 'আজকের হাজিরা নেওয়া হয়েছে'
                                : 'এখন হাজিরা বাকি',
                            style: const TextStyle(
                                fontSize: 12.5, fontWeight: FontWeight.w600)),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(hero.name,
                      style: const TextStyle(
                          fontSize: 23, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 4),
                  Text(
                      'মোট ${bn(hero.total)} জন ছাত্র • উপস্থিত ${bn(hero.present)} জন',
                      style: const TextStyle(color: Colors.black54)),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: () => _goTab(2),
                      icon: const Icon(Icons.check_box_outlined, size: 21),
                      label: Text(heroDone ? 'হাজিরা দেখুন' : 'হাজিরা নিন',
                          style: const TextStyle(fontSize: 16.5)),
                      style: FilledButton.styleFrom(
                        backgroundColor: cIndigo,
                        minimumSize: const Size.fromHeight(52),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16)),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 14),
          // ---------- Today stat tiles ----------
          Row(
            children: [
              Expanded(
                  child:
                      _statTile('${bn(d.presentToday)}', 'উপস্থিত', cMintBg, cMintDark)),
              const SizedBox(width: 10),
              Expanded(
                  child:
                      _statTile('${bn(d.absentToday)}', 'অনুপস্থিত', cRoseBg, cRoseDark)),
              const SizedBox(width: 10),
              Expanded(
                  child: _statTile('${bn(d.lateToday)}', 'দেরি', cAmberBg, cAmberDark)),
            ],
          ),
          const SizedBox(height: 14),
          // ---------- Absent SMS alert ----------
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(
                  color: d.absentList.isEmpty ? cMintBg : cRoseBg, width: 1.5),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: d.absentList.isEmpty ? cMintBg : cRoseBg,
                        borderRadius: BorderRadius.circular(13),
                      ),
                      child: Icon(
                          d.absentList.isEmpty
                              ? Icons.check_circle_outline
                              : Icons.warning_amber_rounded,
                          color: d.absentList.isEmpty ? cMintDark : cRose,
                          size: 23),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                          d.absentList.isEmpty
                              ? 'সবার অনুপস্থিতির SMS পাঠানো হয়েছে'
                              : '${bn(d.absentList.length)} জনের অভিভাবকের SMS বাকি',
                          style: const TextStyle(
                              fontSize: 16, fontWeight: FontWeight.bold)),
                    ),
                  ],
                ),
                if (d.absentList.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                      'খরচ ≈ ৳$costText • ${enough ? 'ব্যালেন্স যথেষ্ট' : 'ব্যালেন্স কম আছে'}',
                      style: const TextStyle(color: Colors.grey, fontSize: 13)),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      SizedBox(
                        width: 30 + (d.absentList.take(4).length - 1) * 22.0,
                        height: 30,
                        child: Stack(
                          children: [
                            for (var i = 0;
                                i < d.absentList.take(4).length;
                                i++)
                              Positioned(
                                left: i * 22.0,
                                child: initialAvatar(d.absentList[i].name,
                                    size: 30),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          d.absentList.take(3).map((s) => s.name).join(', ') +
                              (d.absentList.length > 3 ? '…' : ''),
                          style: const TextStyle(color: Colors.black54),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: _sendingAbsent ? null : _sendAbsentSms,
                      icon: _sendingAbsent
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                  color: Colors.white, strokeWidth: 2.5))
                          : const Icon(Icons.send, size: 19),
                      label: Text(
                          _sendingAbsent ? 'পাঠানো হচ্ছে…' : 'সবাইকে SMS দিন',
                          style: const TextStyle(fontSize: 16)),
                      style: FilledButton.styleFrom(
                        backgroundColor: cRose,
                        minimumSize: const Size.fromHeight(50),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16)),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 20),
          // ---------- Today's batches ----------
          Row(
            children: [
              const Expanded(
                child: Text('আজকের ব্যাচ',
                    style:
                        TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
              ),
              TextButton(
                onPressed: () => _goTab(2),
                child: const Text('সব দেখুন'),
              ),
            ],
          ),
          for (final b in d.batchStats)
            Card(
              margin: const EdgeInsets.only(bottom: 10),
              child: ListTile(
                onTap: () => _goTab(2),
                leading: Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    color: cLavBg,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Icon(Icons.menu_book_outlined, color: cIndigo),
                ),
                title: Text(b.name,
                    style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text('${bn(b.total)} জন ছাত্র'),
                trailing: b.marked >= b.total && b.total > 0
                    ? Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: cMintBg,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: const Text('হয়েছে ✓',
                            style: TextStyle(
                                color: cMintDark,
                                fontSize: 12,
                                fontWeight: FontWeight.bold)),
                      )
                    : Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: cAmberBg,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: const Text('বাকি',
                            style: TextStyle(
                                color: cAmberDark,
                                fontSize: 12,
                                fontWeight: FontWeight.bold)),
                      ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _statTile(String value, String label, Color bg, Color fg) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        children: [
          Text(value,
              style: TextStyle(
                  fontSize: 26, fontWeight: FontWeight.bold, color: fg)),
          const SizedBox(height: 2),
          Text(label,
              style: TextStyle(
                  color: fg, fontWeight: FontWeight.w600, fontSize: 13.5)),
        ],
      ),
    );
  }
}

class _BatchStat {
  final String name;
  final int total;
  final int present; // present + late
  final int marked; // any status recorded today
  _BatchStat(this.name, this.total, this.present, this.marked);
}

class _DashData {
  final String institute;
  final int totalStudents;
  final int presentToday;
  final int absentToday;
  final int lateToday;
  final int smsToday;
  final int balance;
  final List<_BatchStat> batchStats;
  final List<Student> absentList;

  _DashData(this.institute, this.totalStudents, this.presentToday,
      this.absentToday, this.lateToday,
      this.smsToday, this.balance, this.batchStats, this.absentList);

  static Future<_DashData> load(String date) async {
    final db = AppDb();
    final all = await db.students();
    final att = await db.attendanceFor(date);
    final present = att.values.where((v) => v == 'present').length;
    final absent = att.values.where((v) => v == 'absent').length;
    final late = att.values.where((v) => v == 'late').length;
    final absentStudents = await db.absentWithoutSms(date);
    final batches = await db.batches();
    final stats = <_BatchStat>[];
    for (final b in batches) {
      final inBatch = all.where((s) => s.batch == b).toList();
      final p = inBatch
          .where((s) => att[s.id] == 'present' || att[s.id] == 'late')
          .length;
      final m = inBatch.where((s) => att.containsKey(s.id)).length;
      if (inBatch.isNotEmpty) stats.add(_BatchStat(b, inBatch.length, p, m));
    }
    return _DashData(
      await Settings.getInstitute(),
      all.length,
      present,
      absent,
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
  bool _backingUp = false;
  bool _restoring = false;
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
    if (token != null) {
      SmsService.fetchBalance().then((b) {
        if (mounted && b != null) setState(() => _balance = b);
      });
    }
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
    // Read the value back so the field shows exactly what was stored.
    final saved = await Settings.getInstitute();
    if (!mounted) return;
    setState(() {
      _savingProfile = false;
      _institute.text = saved;
    });
    _snack('প্রতিষ্ঠানের নাম সেভ হয়েছে');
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
    final result = await SmsService.login(email, _password.text);
    int? bal;
    if (result.ok) bal = await SmsService.fetchBalance();
    if (!mounted) return;
    setState(() {
      _loggingIn = false;
      if (result.ok) {
        _loggedIn = true;
        _savedEmail = email;
        _password.clear();
        if (bal != null) _balance = bal;
      } else {
        _loginError = result.error ?? 'লগইন ব্যর্থ হয়েছে — আবার চেষ্টা করুন';
      }
    });
    if (result.ok) _snack('লগইন হয়েছে');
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

  // ---------- data backup / restore ----------

  Future<void> _exportBackup() async {
    if (_backingUp) return;
    setState(() => _backingUp = true);
    try {
      final data = await AppDb().exportAll();
      data['settings'] = {
        'institute': await Settings.getInstitute(),
        'absence_template': await Settings.getAbsenceTemplate(),
      };
      final bytes = utf8.encode(jsonEncode(data));
      final path = await FilePicker.platform.saveFile(
        dialogTitle: 'ব্যাকআপ সেভ করুন',
        fileName: 'mf-backup-${todayIso()}.json',
        bytes: bytes,
        type: FileType.custom,
        allowedExtensions: ['json'],
      );
      if (path != null) {
        // Some Android pickers return a path without writing the bytes —
        // write them ourselves when the file is missing/empty.
        try {
          final f = File(path);
          if (!await f.exists() || await f.length() == 0) {
            await f.writeAsBytes(bytes, flush: true);
          }
        } catch (_) {}
        _snack('ব্যাকআপ সেভ হয়েছে');
      }
    } catch (e) {
      _snack('ব্যাকআপ নেওয়া যায়নি: $e');
    } finally {
      if (mounted) setState(() => _backingUp = false);
    }
  }

  Future<void> _restoreBackup() async {
    if (_restoring) return;
    final picked = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['json'],
      withData: true,
    );
    if (picked == null || picked.files.isEmpty) return;
    final file = picked.files.first;
    Map<String, dynamic> data;
    try {
      final String content;
      if (file.bytes != null) {
        content = utf8.decode(file.bytes!);
      } else if (file.path != null) {
        content = await File(file.path!).readAsString();
      } else {
        _snack('ফাইল পড়া যায়নি');
        return;
      }
      final decoded = jsonDecode(content);
      if (decoded is! Map<String, dynamic> ||
          decoded['format'] != 'mf-backup-v1') {
        _snack('এটা সঠিক MF ব্যাকআপ ফাইল নয়');
        return;
      }
      data = decoded;
    } catch (_) {
      _snack('এটা সঠিক MF ব্যাকআপ ফাইল নয়');
      return;
    }
    if (!mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('রিস্টোর করবেন?'),
        content: const Text(
            'বর্তমান সব ডাটা মুছে ব্যাকআপের ডাটা বসবে। নিশ্চিত?'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('বাতিল')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('রিস্টোর করুন')),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => _restoring = true);
    try {
      await AppDb().restoreAll(data);
      final st = data['settings'];
      if (st is Map) {
        if (st['institute'] != null) {
          await Settings.save('institute', '${st['institute']}');
        }
        if (st['absence_template'] != null) {
          await Settings.save('absence_template', '${st['absence_template']}');
        }
      }
      if (!mounted) return;
      setState(() => _restoring = false);
      _snack('রিস্টোর সম্পন্ন');
      _load();
    } catch (e) {
      if (!mounted) return;
      setState(() => _restoring = false);
      _snack('রিস্টোর করা যায়নি: $e');
    }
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
          colors: [cIndigoDark, cIndigo],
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

  /// Gradient header band shared by the MF Cloud login card.
  Widget _cloudHeader({required List<Widget> children}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(20, 22, 20, 20),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [cIndigoDark, Color(0xFF6D28D9), Color(0xFF7C3AED)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Column(children: children),
    );
  }

  Widget _loginCard() {
    return Card(
      elevation: 3,
      shadowColor: const Color(0x26000000),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          _cloudHeader(children: [
            _logoBadge(72),
            const SizedBox(height: 12),
            const Text('MF Cloud',
                style: TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.bold)),
            const SizedBox(height: 3),
            const Text('SMS সার্ভিসে সংযুক্ত হোন',
                style: TextStyle(color: Colors.white70, fontSize: 13.5)),
          ]),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
            child: Column(
              children: [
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
                      color: const Color(0xFFFEF2F2),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFFECACA)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.error_outline,
                            color: Color(0xFFDC2626), size: 20),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(_loginError!,
                              style:
                                  const TextStyle(color: Color(0xFF991B1B))),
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
        ],
      ),
    );
  }

  /// Logged-in MF Cloud card — light blue design from the new UI board.
  Widget _accountCard() {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFFDCEBFE), Color(0xFFEDF4FF)],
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
              _logoBadge(46),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('MF Cloud',
                        style: TextStyle(
                            fontSize: 17, fontWeight: FontWeight.bold)),
                    Text(_savedEmail,
                        style: const TextStyle(
                            color: Colors.black54, fontSize: 13)),
                  ],
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: cMintBg,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.circle, size: 8, color: cMint),
                    SizedBox(width: 5),
                    Text('সংযুক্ত আছে',
                        style: TextStyle(
                            color: cMintDark,
                            fontSize: 12,
                            fontWeight: FontWeight.bold)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          const Text('SMS ব্যালেন্স',
              style: TextStyle(color: Colors.black54, fontSize: 13)),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(bn(_balance),
                  style: const TextStyle(
                      fontSize: 34, fontWeight: FontWeight.bold)),
              const SizedBox(width: 8),
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text('≈ ৳${bn((_balance * smsRateTaka).round())}',
                    style: const TextStyle(
                        color: Colors.black45, fontSize: 13.5)),
              ),
              const Spacer(),
              _smallWhiteButton(
                icon: _refreshing ? null : Icons.refresh,
                label: _refreshing ? '…' : 'রিফ্রেশ',
                color: cIndigo,
                onTap: _refreshing ? null : _refreshBalance,
              ),
              const SizedBox(width: 8),
              _smallWhiteButton(
                icon: Icons.logout,
                label: 'লগআউট',
                color: cRoseDark,
                onTap: _logout,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _smallWhiteButton({
    required IconData? icon,
    required String label,
    required Color color,
    required VoidCallback? onTap,
  }) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 16, color: color),
                const SizedBox(width: 5),
              ],
              Text(label,
                  style: TextStyle(
                      color: color, fontWeight: FontWeight.bold, fontSize: 13)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _sectionTitle(String t) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Text(t,
            style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.bold)),
      );

  Widget _tile({
    required Color bg,
    required IconData icon,
    required Color iconColor,
    required String title,
    required String sub,
    required VoidCallback onTap,
    bool loading = false,
  }) {
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: ListTile(
        onTap: loading ? null : onTap,
        leading: Container(
          width: 46,
          height: 46,
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(14),
          ),
          child: loading
              ? const Padding(
                  padding: EdgeInsets.all(13),
                  child: CircularProgressIndicator(strokeWidth: 2.5),
                )
              : Icon(icon, color: iconColor, size: 23),
        ),
        title: Text(title,
            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15.5)),
        subtitle: Text(sub, style: const TextStyle(fontSize: 12.5)),
        trailing: const Icon(Icons.chevron_right, color: Colors.grey),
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
          const SizedBox(height: 22),
          _sectionTitle('প্রতিষ্ঠান'),
          Card(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 6, 8, 6),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _institute,
                      decoration: const InputDecoration(
                        hintText: 'প্রতিষ্ঠানের নাম',
                        border: InputBorder.none,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: _savingProfile ? null : _saveProfile,
                    child: _savingProfile
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2.5))
                        : const Text('সেভ',
                            style: TextStyle(
                                fontWeight: FontWeight.bold, fontSize: 15)),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 22),
          _sectionTitle('রিচার্জ'),
          _tile(
            bg: const Color(0xFFFCE7F3),
            icon: Icons.add_circle_outline,
            iconColor: const Color(0xFFDB2777),
            title: 'bKash দিয়ে SMS ক্রেডিট কিনুন',
            sub: 'প্রতি SMS ৳০.৪৫',
            onTap: () async {
              await Navigator.push(context,
                  MaterialPageRoute(builder: (_) => const RechargePage()));
              _load();
            },
          ),
          const SizedBox(height: 12),
          _sectionTitle('নিরাপত্তা ও ব্যাকআপ'),
          _tile(
            bg: cLavBg,
            icon: Icons.wb_sunny_outlined,
            iconColor: cIndigo,
            title: 'অ্যাপ পিন পরিবর্তন',
            sub: '৪ সংখ্যার পিন',
            onTap: () => showChangePinDialog(context),
          ),
          _tile(
            bg: cMintBg,
            icon: Icons.send_outlined,
            iconColor: cMintDark,
            title: 'ব্যাকআপ নিন (.json)',
            sub: 'ছাত্র ও হাজিরার সব ডাটা',
            loading: _backingUp,
            onTap: _exportBackup,
          ),
          _tile(
            bg: cAmberBg,
            icon: Icons.restore_outlined,
            iconColor: cAmberDark,
            title: 'রিস্টোর করুন',
            sub: 'ব্যাকআপ ফাইল থেকে ফিরিয়ে আনুন',
            loading: _restoring,
            onTap: _restoreBackup,
          ),
        ],
      ),
    );
  }
}
