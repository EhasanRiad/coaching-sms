import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'config.dart';
import 'db.dart';
import 'util.dart';

/// Online part only (MF Cloud): account login, SMS balance, and sending
/// SMS through the cloud service. Student data never leaves the phone.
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

  static Future<void> logout() async {
    final p = await SharedPreferences.getInstance();
    await p.remove('sb_token');
    await p.remove('sb_email');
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

  /// Sends one chunk (max 50). Returns decoded JSON, or a map with 'error'.
  /// Throws only on network-level failure.
  static Future<Map<String, dynamic>> _sendChunk(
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
    return {'error': 'সার্ভার থেকে সঠিক উত্তর পাওয়া যায়নি (${r.statusCode})'};
  }

  /// Writes one sms_log row per message (pending), then tries to send.
  /// No login / no internet -> rows stay 'pending' and the result says so.
  static Future<SmsSendResult> sendOrQueue(
      List<Map<String, String>> messages) async {
    final db = AppDb();
    final ids = <int>[];
    final segs = <int>[];
    final now = DateTime.now().toIso8601String().substring(0, 19);
    for (final m in messages) {
      final text = m['text'] ?? '';
      final sg = smsSegments(text);
      segs.add(sg);
      ids.add(await db.addSmsLog(SmsLogEntry(
        toNumber: m['to'] ?? '',
        studentName: m['name'] ?? '',
        body: text,
        segments: sg,
        status: 'pending',
        createdAt: now,
      )));
    }

    Future<SmsSendResult> done(int sent, int failed, int queued, int cost) async {
      return SmsSendResult(
        sent: sent,
        failed: failed,
        queued: queued,
        cost: cost,
        balance: await Settings.getCachedBalance(),
      );
    }

    final token = await Settings.getToken();
    if (token == null) {
      return done(0, 0, messages.length, 0);
    }

    var sent = 0, failed = 0, queued = 0, cost = 0;
    for (var i = 0; i < messages.length; i += 50) {
      final end = i + 50 > messages.length ? messages.length : i + 50;
      final chunk = messages.sublist(i, end);
      Map<String, dynamic> res;
      try {
        res = await _sendChunk(token, chunk);
      } catch (_) {
        // Network failure: this chunk and the rest stay pending.
        queued += messages.length - i;
        break;
      }
      if (res['error'] != null) {
        // Server rejected: mark this chunk and everything after it failed.
        for (var k = i; k < messages.length; k++) {
          await db.setSmsLogStatus(ids[k], 'failed');
          failed++;
        }
        break;
      }
      final s = (res['sent'] as num?)?.toInt() ?? 0;
      final f = (res['failed'] as num?)?.toInt() ?? (chunk.length - s);
      for (var k = 0; k < chunk.length; k++) {
        await db.setSmsLogStatus(ids[i + k], k < s ? 'sent' : 'failed');
        if (k < s) cost += segs[i + k];
      }
      sent += s;
      failed += f;
    }
    if (sent > 0) await fetchBalance();
    return done(sent, failed, queued, cost);
  }
}
