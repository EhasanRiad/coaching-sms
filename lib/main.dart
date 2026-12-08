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
import 'reports_page.dart';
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
          destinations: const [
            NavigationDestination(icon: Icon(Icons.grid_view), label: 'ড্যাশবোর্ড'),
            NavigationDestination(icon: Icon(Icons.groups), label: 'ছাত্র'),
            NavigationDestination(
                icon: Icon(Icons.assignment_turned_in), label: 'হাজিরা'),
            NavigationDestination(icon: Icon(Icons.sms), label: 'SMS'),
            NavigationDestination(icon: Icon(Icons.settings), label: 'সেটিংস'),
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

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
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

  @override
  Widget build(BuildContext context) {
    final d = _data;
    if (d == null) {
      return const SafeArea(
          child: Center(child: CircularProgressIndicator()));
    }
    final pct = d.totalStudents == 0
        ? 0
        : ((d.presentToday + d.lateToday) * 100 / d.totalStudents).round();
    return SafeArea(
      child: ListView(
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
                      _quick(Icons.assignment_turned_in, 'হাজিরা',
                          const Color(0xFFEDE9FE), const Color(0xFF4338CA),
                          () => _goTab(2)),
                      _quick(Icons.sms, 'SMS', const Color(0xFFD1FAE5),
                          const Color(0xFF059669), () => _goTab(3)),
                      _quick(Icons.groups, 'ছাত্র', const Color(0xFFEDE9FE),
                          const Color(0xFF7C3AED), () => _goTab(1)),
                      _quick(
                          Icons.bar_chart,
                          'রিপোর্ট',
                          const Color(0xFFFEF3C7),
                          const Color(0xFFD97706),
                          () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                  builder: (_) => const ReportsPage()))),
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
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Expanded(
                            child: Text('আজ অনুপস্থিত — SMS বাকি',
                                style: TextStyle(
                                    fontSize: 16, fontWeight: FontWeight.bold)),
                          ),
                          if (d.absentList.isNotEmpty)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFEE2E2),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text('${bn(d.absentList.length)} জন',
                                  style: const TextStyle(
                                      color: Color(0xFFDC2626),
                                      fontWeight: FontWeight.bold,
                                      fontSize: 13)),
                            ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      if (d.absentList.isEmpty)
                        const Row(
                          children: [
                            Icon(Icons.check_circle,
                                color: Color(0xFF059669), size: 22),
                            SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                  'আজ সবার অনুপস্থিতির SMS পাঠানো হয়েছে',
                                  style: TextStyle(
                                      color: Color(0xFF059669),
                                      fontWeight: FontWeight.w600)),
                            ),
                          ],
                        )
                      else ...[
                        for (final s in d.absentList.take(4))
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: Row(
                              children: [
                                initialAvatar(s.name, size: 40),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(s.name,
                                          style: const TextStyle(
                                              fontWeight: FontWeight.w600)),
                                      Text(s.batch,
                                          style: const TextStyle(
                                              color: Colors.grey,
                                              fontSize: 12)),
                                    ],
                                  ),
                                ),
                                Text(bn(s.guardianPhone),
                                    style:
                                        const TextStyle(color: Colors.grey)),
                              ],
                            ),
                          ),
                        if (d.absentList.length > 4)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 6),
                            child: Text(
                                'আরও ${bn(d.absentList.length - 4)} জন…',
                                style: const TextStyle(color: Colors.grey)),
                          ),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton.icon(
                            onPressed: _sendingAbsent ? null : _sendAbsentSms,
                            style: FilledButton.styleFrom(
                              backgroundColor: const Color(0xFF0F766E),
                              minimumSize: const Size.fromHeight(48),
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14)),
                            ),
                            icon: _sendingAbsent
                                ? const SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(
                                        color: Colors.white, strokeWidth: 2.5))
                                : const Icon(Icons.send, size: 19),
                            label: Text(
                                _sendingAbsent ? 'পাঠানো হচ্ছে…' : 'SMS দিন'),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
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

  Widget _quick(IconData icon, String label, Color bg, Color fg,
      VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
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
    final absentStudents = await db.absentWithoutSms(date);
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
  final _amount = TextEditingController();
  final _trx = TextEditingController();
  final _senderNumber = TextEditingController();
  int _balance = 0;
  bool _loggedIn = false;
  String _savedEmail = '';
  bool _loggingIn = false;
  bool _refreshing = false;
  bool _savingProfile = false;
  bool _submittingRecharge = false;
  bool _backingUp = false;
  bool _restoring = false;
  String _bkashNumber = bkashNumber;
  List<Map<String, dynamic>> _rechargeHistory = [];
  String? _loginError;

  @override
  void initState() {
    super.initState();
    _amount.addListener(() {
      if (mounted) setState(() {});
    });
    _load();
  }

  Future<void> _load() async {
    _institute.text = await Settings.getInstitute();
    final bal = await Settings.getCachedBalance();
    final token = await Settings.getToken();
    final email = await Settings.getEmail();
    final history = await Settings.getRechargeHistory();
    final cachedBkash = await Settings.getBkashNumberCached();
    if (!mounted) return;
    setState(() {
      _balance = bal;
      _loggedIn = token != null;
      _savedEmail = email;
      _rechargeHistory = history;
      _bkashNumber = cachedBkash ?? bkashNumber;
    });
    // The admin can change the bKash number on the server at any time —
    // pick up the latest value in the background (works logged out too).
    SmsService.fetchBkashNumber().then((v) {
      if (mounted && v != null && v != _bkashNumber) {
        setState(() => _bkashNumber = v);
      }
    });
    if (token != null) {
      // Logged in: pull the live balance and the server-side recharge
      // statuses so approvals (status = done) show up in the app.
      SmsService.fetchBalance().then((b) {
        if (mounted && b != null) setState(() => _balance = b);
      });
      _syncRechargeStatuses();
    }
  }

  /// Maps server statuses onto the local history entries:
  /// pending -> যাচাই চলছে, done -> সম্পন্ন হয়েছে, rejected -> বাতিল হয়েছে.
  Future<void> _syncRechargeStatuses() async {
    final statuses = await SmsService.fetchRechargeStatuses();
    if (statuses == null || !mounted || _rechargeHistory.isEmpty) return;
    var changed = false;
    final updated = _rechargeHistory.map((h) {
      final server = statuses[h['trx_id']?.toString()];
      if (server == null) return h;
      final label = server == 'done'
          ? 'সম্পন্ন হয়েছে'
          : server == 'rejected'
              ? 'বাতিল হয়েছে'
              : 'যাচাই চলছে';
      if (h['status'] == label) return h;
      changed = true;
      return {...h, 'status': label, 'server_status': server};
    }).toList();
    if (!changed) return;
    await Settings.saveRechargeHistory(updated);
    if (!mounted) return;
    setState(() => _rechargeHistory = updated);
  }

  @override
  void dispose() {
    _institute.dispose();
    _email.dispose();
    _password.dispose();
    _amount.dispose();
    _trx.dispose();
    _senderNumber.dispose();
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

  int get _estimatedCredits {
    final amount = double.tryParse(_amount.text.trim()) ?? 0;
    if (amount <= 0) return 0;
    return (amount / smsRateTaka).round();
  }

  Future<void> _submitRecharge() async {
    final token = await Settings.getToken();
    if (token == null) {
      _snack('আগে MF Cloud-এ লগইন করুন');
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
    setState(() => _submittingRecharge = true);
    final result = await SmsService.submitRecharge(
      email: email,
      amount: amount,
      trxId: trx,
      senderNumber: sender,
      credits: credits,
    );
    if (!mounted) return;
    setState(() => _submittingRecharge = false);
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
      _rechargeHistory = history;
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
            const Icon(Icons.check_circle, size: 64, color: Color(0xFF059669)),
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

  Widget _rechargeCard() {
    final credits = _estimatedCredits;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('SMS ক্রেডিট রিচার্জ',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            const SizedBox(height: 6),
            const Text(
                'নিচের bKash নম্বরে টাকা পাঠিয়ে ট্রানজেকশন আইডি জমা দিন — যাচাই হলে ক্রেডিট যোগ হবে।',
                style: TextStyle(color: Colors.grey, fontSize: 13)),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: const Color(0xFFFCE7F3),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  const Icon(Icons.account_balance_wallet_outlined,
                      color: Color(0xFFDB2777)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('bKash (পার্সোনাল)',
                            style:
                                TextStyle(color: Colors.grey, fontSize: 12)),
                        Text(bn(_bkashNumber),
                            style: const TextStyle(
                                fontSize: 17, fontWeight: FontWeight.bold)),
                      ],
                    ),
                  ),
                  OutlinedButton.icon(
                    onPressed: () async {
                      await Clipboard.setData(
                          ClipboardData(text: _bkashNumber));
                      _snack('নম্বর কপি হয়েছে');
                    },
                    icon: const Icon(Icons.copy, size: 16),
                    label: const Text('কপি'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFFDB2777),
                      side: const BorderSide(color: Color(0xFFF9A8D4)),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            const Text('প্রতি SMS: ৳০.৪৫',
                style: TextStyle(
                    color: Colors.grey, fontWeight: FontWeight.w600)),
            const SizedBox(height: 12),
            TextField(
              controller: _amount,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: _dec('পরিমাণ (৳)', Icons.payments_outlined),
              onChanged: (_) => setState(() {}),
            ),
            if (credits > 0)
              Padding(
                padding: const EdgeInsets.only(top: 6, left: 4),
                child: Text('≈ ${bn(credits)} ক্রেডিট পাবেন',
                    style: const TextStyle(
                        color: Color(0xFF059669),
                        fontWeight: FontWeight.w600)),
              ),
            const SizedBox(height: 12),
            TextField(
              controller: _trx,
              decoration: _dec('ট্রানজেকশন আইডি', Icons.receipt_long_outlined),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _senderNumber,
              keyboardType: TextInputType.phone,
              decoration:
                  _dec('যে নম্বর থেকে পাঠিয়েছেন', Icons.phone_outlined),
            ),
            const SizedBox(height: 14),
            _gradientButton(
              onPressed: _submittingRecharge ? null : _submitRecharge,
              loading: _submittingRecharge,
              label: 'সাবমিট করুন',
              loadingLabel: 'পাঠানো হচ্ছে…',
            ),
            if (_rechargeHistory.isNotEmpty) ...[
              const Divider(height: 28),
              const Text('সাম্প্রতিক রিচার্জ অনুরোধ',
                  style: TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              for (final h in _rechargeHistory)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                                '৳${bn(h['amount'])} • ${bn(h['credits'])} ক্রেডিট',
                                style: const TextStyle(
                                    fontWeight: FontWeight.w600)),
                            Text('${h['trx_id'] ?? ''} • ${bn(h['date'] ?? '')}',
                                style: const TextStyle(
                                    color: Colors.grey, fontSize: 12)),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 9, vertical: 4),
                        decoration: BoxDecoration(
                          color: h['server_status'] == 'done'
                              ? const Color(0xFFD1FAE5)
                              : h['server_status'] == 'rejected'
                                  ? const Color(0xFFFEE2E2)
                                  : const Color(0xFFFEF3C7),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Text('${h['status'] ?? ''}',
                            style: TextStyle(
                                color: h['server_status'] == 'done'
                                    ? const Color(0xFF059669)
                                    : h['server_status'] == 'rejected'
                                        ? const Color(0xFFDC2626)
                                        : const Color(0xFFD97706),
                                fontSize: 12,
                                fontWeight: FontWeight.bold)),
                      ),
                    ],
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _securityCard() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.lock_outline, color: Color(0xFF4338CA)),
                SizedBox(width: 8),
                Text('নিরাপত্তা',
                    style:
                        TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              ],
            ),
            const SizedBox(height: 8),
            const Text('অ্যাপ খুললেই পিন চাওয়া হয় — পিন বদলাতে চাইলে নিচের বাটন চাপুন।',
                style: TextStyle(color: Colors.grey, fontSize: 13)),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () => showChangePinDialog(context),
                icon: const Icon(Icons.pin_outlined, size: 19),
                label: const Text('অ্যাপ পিন পরিবর্তন'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFF4338CA),
                  side: const BorderSide(color: Color(0xFFC7D2FE)),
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

  Widget _backupCard() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.backup_outlined, color: Color(0xFF4338CA)),
                SizedBox(width: 8),
                Text('ডাটা ব্যাকআপ ও রিস্টোর',
                    style:
                        TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              ],
            ),
            const SizedBox(height: 8),
            const Text(
                'ছাত্র, ব্যাচ, হাজিরা ও SMS লগ — সব ডাটার একটি ফাইল তৈরি করে রাখুন। ফোন বদলালে বা অ্যাপ মুছে গেলে ওই ফাইল দিয়ে সব ফিরে পাবেন।',
                style: TextStyle(color: Colors.grey, fontSize: 13)),
            const SizedBox(height: 12),
            _gradientButton(
              onPressed: _backingUp ? null : _exportBackup,
              loading: _backingUp,
              label: 'ব্যাকআপ নিন (.json)',
              loadingLabel: 'ব্যাকআপ হচ্ছে…',
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: _restoring ? null : _restoreBackup,
                icon: _restoring
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2.5))
                    : const Icon(Icons.restore_outlined, size: 19),
                label: Text(_restoring ? 'রিস্টোর হচ্ছে…' : 'রিস্টোর করুন'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFF4338CA),
                  side: const BorderSide(color: Color(0xFFC7D2FE)),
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

  /// Gradient header band shared by the MF Cloud login/account cards.
  Widget _cloudHeader({required List<Widget> children}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(20, 22, 20, 20),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [Color(0xFF3730A3), Color(0xFF6D28D9), Color(0xFF7C3AED)],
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

  Widget _accountCard() {
    return Card(
      elevation: 3,
      shadowColor: const Color(0x26000000),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _cloudHeader(children: [
            Row(
              children: [
                _logoBadge(52),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('MF Cloud',
                          style: TextStyle(
                              color: Colors.white,
                              fontSize: 19,
                              fontWeight: FontWeight.bold)),
                      Text('আপনার SMS অ্যাকাউন্ট',
                          style:
                              TextStyle(color: Colors.white70, fontSize: 13)),
                    ],
                  ),
                ),
              ],
            ),
          ]),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 5),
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
                Row(
                  children: [
                    const Icon(Icons.mail_outline,
                        size: 18, color: Colors.grey),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(_savedEmail,
                          style: const TextStyle(fontSize: 15)),
                    ),
                  ],
                ),
                const Divider(height: 28),
                const Text('SMS ব্যালেন্স',
                    style: TextStyle(color: Colors.grey, fontSize: 13)),
                const SizedBox(height: 2),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text('${bn(_balance)}',
                        style: const TextStyle(
                            fontSize: 32, fontWeight: FontWeight.bold)),
                    const SizedBox(width: 6),
                    const Padding(
                      padding: EdgeInsets.only(bottom: 5),
                      child: Text('ক্রেডিট',
                          style: TextStyle(
                              fontSize: 15,
                              color: Colors.grey,
                              fontWeight: FontWeight.w600)),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text('≈ ৳${bn((_balance * smsRateTaka).round())}',
                    style: const TextStyle(color: Colors.grey, fontSize: 14)),
                const SizedBox(height: 14),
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
        ],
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
          _rechargeCard(),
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
          _securityCard(),
          const SizedBox(height: 14),
          _backupCard(),
        ],
      ),
    );
  }
}
