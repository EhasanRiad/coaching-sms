import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// English digits -> Bengali digits for display.
String bn(Object? v) {
  const en = ['0', '1', '2', '3', '4', '5', '6', '7', '8', '9'];
  const bd = ['০', '১', '২', '৩', '৪', '৫', '৬', '৭', '৮', '৯'];
  var s = '${v ?? ''}';
  for (var i = 0; i < 10; i++) {
    s = s.replaceAll(en[i], bd[i]);
  }
  return s;
}

bool isUnicodeText(String t) => t.runes.any((r) => r > 127);

// ---------- v7 design palette (soft, teacher-friendly) ----------
const Color cIndigo = Color(0xFF5A54D1); // প্রাইমারি: নরম ইন্ডিগো
const Color cIndigoDark = Color(0xFF463FB4);
const Color cBg = Color(0xFFF7F7FC); // ব্যাকগ্রাউন্ড: অফ-হোয়াইট
const Color cMintBg = Color(0xFFD9F6E6); // উপস্থিত: মিন্ট সবুজ
const Color cMint = Color(0xFF0EA968);
const Color cMintDark = Color(0xFF047857);
const Color cRoseBg = Color(0xFFFDE8E8); // অনুপস্থিত: নরম গোলাপি
const Color cRose = Color(0xFFF43F5E);
const Color cRoseDark = Color(0xFFE11D48);
const Color cAmberBg = Color(0xFFFEF3C7); // দেরি: হালকা অ্যাম্বার
const Color cAmber = Color(0xFFF59E0B);
const Color cAmberDark = Color(0xFFD97706);
const Color cLavBg = Color(0xFFE7E9FC); // হালকা ল্যাভেন্ডার (হিরো/চিপ)

/// SMS segments: ASCII 160 (long: 153/segment), Unicode 70 (long: 67/segment).
int smsSegments(String t) {
  if (t.isEmpty) return 0;
  if (!isUnicodeText(t)) {
    return t.length <= 160 ? 1 : (t.length / 153).ceil();
  }
  return t.length <= 70 ? 1 : (t.length / 67).ceil();
}

String todayIso() {
  final n = DateTime.now();
  String p(int x) => x.toString().padLeft(2, '0');
  return '${n.year}-${p(n.month)}-${p(n.day)}';
}

const String defaultAbsenceTemplate =
    'প্রিয় অভিভাবক, আপনার সন্তান {name} আজ {date} অনুপস্থিত ছিল।';

String fillTemplate(String tpl,
    {required String name, String date = '', String institute = ''}) {
  return tpl
      .replaceAll('{name}', name)
      .replaceAll('{date}', date)
      .replaceAll('{institute}', institute);
}

/// Structured outcome of a send attempt, used by the result dialog.
class SmsSendResult {
  final int sent;
  final int failed;
  final int queued; // left as pending (no login / no internet)
  final int cost; // credits spent on successfully sent messages
  final int balance; // balance after the attempt

  const SmsSendResult({
    required this.sent,
    required this.failed,
    required this.queued,
    required this.cost,
    required this.balance,
  });

  bool get allSent => sent > 0 && failed == 0 && queued == 0;
}

/// Beautiful result popup shown after an SMS send finishes.
Future<void> showSmsResultDialog(BuildContext context, SmsSendResult r) {
  final IconData icon;
  final Color color;
  final String title;
  if (r.allSent) {
    icon = Icons.check_circle;
    color = const Color(0xFF059669);
    title = 'SMS পাঠানো সম্পন্ন';
  } else if (r.sent > 0) {
    icon = Icons.error;
    color = const Color(0xFFD97706);
    title = 'আংশিক SMS পাঠানো হয়েছে';
  } else if (r.queued > 0) {
    icon = Icons.schedule;
    color = const Color(0xFFD97706);
    title = 'SMS অপেক্ষমাণ আছে';
  } else {
    icon = Icons.cancel;
    color = const Color(0xFFDC2626);
    title = 'SMS পাঠানো ব্যর্থ';
  }

  Widget row(String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          children: [
            Expanded(
                child: Text(label, style: const TextStyle(color: Colors.grey))),
            Text(value,
                style:
                    const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
          ],
        ),
      );

  return showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      contentPadding: const EdgeInsets.fromLTRB(24, 24, 24, 8),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 68, color: color),
          const SizedBox(height: 12),
          Text(title,
              textAlign: TextAlign.center,
              style:
                  const TextStyle(fontSize: 19, fontWeight: FontWeight.bold)),
          const SizedBox(height: 14),
          if (r.sent > 0) row('সফল', '${bn(r.sent)} টি'),
          if (r.failed > 0) row('ব্যর্থ', '${bn(r.failed)} টি'),
          if (r.queued > 0) row('অপেক্ষমাণ', '${bn(r.queued)} টি'),
          if (r.cost > 0) row('মোট খরচ', '${bn(r.cost)} ক্রেডিট'),
          row('বর্তমান ব্যালেন্স', '${bn(r.balance)} ক্রেডিট'),
          if (r.queued > 0)
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text(
                'লগইন করা থাকলে ও ইন্টারনেট থাকলে SMS পাঠানো যাবে — মেসেজগুলো লগে অপেক্ষমাণ হিসেবে রাখা হয়েছে।',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.grey, fontSize: 12),
              ),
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

/// Small settings store on SharedPreferences.
class Settings {
  static Future<String> getInstitute() async {
    final p = await SharedPreferences.getInstance();
    return p.getString('institute') ?? 'MF English Academy';
  }

  static Future<String> getAbsenceTemplate() async {
    final p = await SharedPreferences.getInstance();
    return p.getString('absence_template') ?? defaultAbsenceTemplate;
  }

  static Future<int> getCachedBalance() async {
    final p = await SharedPreferences.getInstance();
    return p.getInt('cached_balance') ?? 1240;
  }

  static Future<void> setCachedBalance(int v) async {
    final p = await SharedPreferences.getInstance();
    await p.setInt('cached_balance', v);
  }

  static Future<String?> getToken() async {
    final p = await SharedPreferences.getInstance();
    return p.getString('sb_token');
  }

  static Future<String> getEmail() async {
    final p = await SharedPreferences.getInstance();
    return p.getString('sb_email') ?? '';
  }

  /// Last bKash number fetched from the server (app_config), if any.
  /// Falls back to null so callers can use the built-in default.
  static Future<String?> getBkashNumberCached() async {
    final p = await SharedPreferences.getInstance();
    final v = p.getString('bkash_number_cached');
    return (v == null || v.isEmpty) ? null : v;
  }

  static Future<void> save(String key, String value) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(key, value);
  }

  // ---------- local recharge request history (Settings page) ----------
  static Future<List<Map<String, dynamic>>> getRechargeHistory() async {
    final p = await SharedPreferences.getInstance();
    final raw = p.getString('recharge_history');
    if (raw == null || raw.isEmpty) return [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        return decoded
            .whereType<Map>()
            .map((m) => Map<String, dynamic>.from(m))
            .toList();
      }
    } catch (_) {}
    return [];
  }

  static Future<void> addRechargeHistory(Map<String, dynamic> entry) async {
    final list = await getRechargeHistory();
    list.insert(0, entry);
    final trimmed = list.length > 10 ? list.sublist(0, 10) : list;
    final p = await SharedPreferences.getInstance();
    await p.setString('recharge_history', jsonEncode(trimmed));
  }

  static Future<void> saveRechargeHistory(
      List<Map<String, dynamic>> list) async {
    final p = await SharedPreferences.getInstance();
    await p.setString('recharge_history', jsonEncode(list));
  }
}
