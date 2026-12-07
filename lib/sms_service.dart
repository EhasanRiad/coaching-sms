import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'config.dart';
import 'db.dart';
import 'util.dart';

/// Online part only: Supabase login, SMS balance, and sending via the
/// `send-sms` Edge Function. Student data never leaves the phone.
class SmsService {
  static Map<String, String> _headers(String? token) => {
        'apikey': sbKey,
        'Content-Type': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
      };

  static Future<String?> login(String email, String password) async {
    try {
      final r = await http
          .post(
            Uri.parse('$sbUrl/auth/v1/token?grant_type=password'),
            headers: _headers(null),
            body: jsonEncode({'email': email, 'password': password}),
          )
          .timeout(const Duration(seconds: 20));
      if (r.statusCode != 200) return null;
      final token = (jsonDecode(r.body) as Map)['access_token'] as String?;
      if (token == null) return null;
      final p = await SharedPreferences.getInstance();
      await p.setString('sb_token', token);
      await p.setString('sb_email', email);
      return token;
    } catch (_) {
      return null;
    }
  }

  static Future<int?> fetchBalance() async {
    final token = await Settings.getToken();
    if (token == null) return null;
    try {
      final r = await http
          .get(Uri.parse('$sbUrl/rest/v1/sms_wallet?select=balance'),
              headers: _headers(token))
          .timeout(const Duration(seconds: 20));
      if (r.statusCode != 200) return null;
      final rows = jsonDecode(r.body) as List;
      if (rows.isEmpty) return 0;
      final bal = ((rows.first as Map)['balance'] as num?)?.toInt() ?? 0;
      await Settings.setCachedBalance(bal);
      return bal;
    } catch (_) {
      return null;
    }
  }

  /// Sends messages in chunks of 50. Returns decoded JSON or null on network failure.
  static Future<Map<String, dynamic>?> _sendChunk(
      String token, List<Map<String, String>> msgs) async {
    final r = await http
        .post(
          Uri.parse('$sbUrl/functions/v1/send-sms'),
          headers: _headers(token),
          body: jsonEncode({'messages': msgs}),
        )
        .timeout(const Duration(seconds: 30));
    try {
      final decoded = jsonDecode(r.body);
      if (decoded is Map<String, dynamic>) return decoded;
    } catch (_) {}
    return {'error': 'সার্ভার থেকে উত্তর পাওয়া যায়নি (${r.statusCode})'};
  }

  /// Writes one sms_log row per message (pending), then tries to send.
  /// Returns a short Bengali summary. No login / offline -> rows stay 'pending'.
  static Future<String> sendOrQueue(List<Map<String, String>> messages) async {
    final db = AppDb();
    final ids = <int>[];
    final now = DateTime.now().toIso8601String().substring(0, 19);
    for (final m in messages) {
      final text = m['text'] ?? '';
      ids.add(await db.addSmsLog(SmsLogEntry(
        toNumber: m['to'] ?? '',
        studentName: m['name'] ?? '',
        body: text,
        segments: smsSegments(text),
        status: 'pending',
        createdAt: now,
      )));
    }
    final token = await Settings.getToken();
    if (token == null) {
      return '${bn(messages.length)}টি SMS অপেক্ষমাণ রাখা হয়েছে — আগে "আরও" ট্যাব থেকে Supabase-এ লগইন করুন';
    }
    var sent = 0, failed = 0;
    try {
      for (var i = 0; i < messages.length; i += 50) {
        final end = i + 50 > messages.length ? messages.length : i + 50;
        final chunk = messages.sublist(i, end);
        final res = await _sendChunk(token, chunk);
        if (res == null) throw Exception('network');
        if (res['error'] != null) {
          for (var k = i; k < end; k++) {
            await db.setSmsLogStatus(ids[k], 'failed');
            failed++;
          }
          return 'পাঠানো যায়নি: ${res['error']}';
        }
        final s = (res['sent'] as num?)?.toInt() ?? 0;
        final f = (res['failed'] as num?)?.toInt() ?? (chunk.length - s);
        for (var k = 0; k < chunk.length; k++) {
          await db.setSmsLogStatus(ids[i + k], k < s ? 'sent' : 'failed');
        }
        sent += s;
        failed += f;
      }
    } catch (_) {
      return '${bn(messages.length)}টি SMS অপেক্ষমাণ রাখা হয়েছে — ইন্টারনেট সংযোগ পাওয়া যায়নি';
    }
    await fetchBalance();
    return '${bn(sent)}টি SMS পাঠানো হয়েছে${failed > 0 ? ', ${bn(failed)}টি ব্যর্থ' : ''}';
  }
}
