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
    'প্রিয় অভিভাবক, আপনার সন্তান {name} (রোল {roll}) আজ {date} অনুপস্থিত ছিল।';

String fillTemplate(String tpl, {required String name, String roll = '', String date = ''}) {
  return tpl.replaceAll('{name}', name).replaceAll('{roll}', roll).replaceAll('{date}', date);
}

/// Small settings store on SharedPreferences.
class Settings {
  static Future<String> getInstitute() async {
    final p = await SharedPreferences.getInstance();
    return p.getString('institute') ?? 'আপনার প্রতিষ্ঠান';
  }

  static Future<String> getSenderId() async {
    final p = await SharedPreferences.getInstance();
    return p.getString('sender_id') ?? 'SCHOOL';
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

  static Future<void> save(String key, String value) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(key, value);
  }
}
