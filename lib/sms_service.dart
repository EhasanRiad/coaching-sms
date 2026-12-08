import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'config.dart';
import 'db.dart';
import 'util.dart';

/// Result of a login attempt: on failure [error] carries the real,
/// human-readable reason (Bengali) so the UI can show it as-is.
class LoginResult {
  final bool ok;
  final String? token;
  final String? error;
  const LoginResult._(this.ok, this.token, this.error);
  factory LoginResult.success(String token) =>
      LoginResult._(true, token, null);
  factory LoginResult.failure(String error) =>
      LoginResult._(false, null, error);
}

/// Result of a bKash recharge-request submission.
class RechargeResult {
  final bool ok;
  final String message;
  const RechargeResult._(this.ok, this.message);
  factory RechargeResult.success(String message) =>
      RechargeResult._(true, message);
  factory RechargeResult.failure(String message) =>
      RechargeResult._(false, message);
}

/// Online part only (MF Cloud): account login, SMS balance, and sending
/// SMS through the cloud service. Student data never leaves the phone.
class SmsService {
  static Map<String, String> _headers(String? token) => {
        'apikey': sbKey,
        'Content-Type': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
      };

  static const _noNet =
      'ইন্টারনেট সংযোগ পাওয়া যাচ্ছে না — সংযোগ দিয়ে আবার চেষ্টা করুন';

  /// Maps an auth error response body to a clear Bengali message.
  static String _authErrorMessage(String body) {
    String code = '';
    String msg = '';
    try {
      final m = jsonDecode(body);
      if (m is Map) {
        code = (m['error_code'] ?? m['error'] ?? m['code'] ?? '').toString();
        msg = (m['msg'] ?? m['message'] ?? m['error_description'] ?? '')
            .toString();
      }
    } catch (_) {}
    if (code == 'invalid_credentials' ||
        msg.toLowerCase().contains('invalid login credentials')) {
      return 'ইমেইল বা পাসওয়ার্ড ভুল হয়েছে';
    }
    if (code == 'email_not_confirmed' ||
        msg.toLowerCase().contains('email not confirmed')) {
      return 'ইমেইলটি এখনো নিশ্চিত করা হয়নি';
    }
    if (msg.isNotEmpty) return msg;
    return 'লগইন ব্যর্থ হয়েছে — আবার চেষ্টা করুন';
  }

  static Future<void> _storeSession(Map body, {String? email}) async {
    final p = await SharedPreferences.getInstance();
    final token = body['access_token'] as String?;
    if (token != null) await p.setString('sb_token', token);
    final refresh = body['refresh_token'] as String?;
    if (refresh != null) await p.setString('sb_refresh_token', refresh);
    if (email != null) await p.setString('sb_email', email);
  }

  static Future<LoginResult> login(String email, String password) async {
    try {
      final r = await http
          .post(
            Uri.parse('$sbUrl/auth/v1/token?grant_type=password'),
            headers: _headers(null),
            body: jsonEncode({'email': email, 'password': password}),
          )
          .timeout(const Duration(seconds: 20));
      if (r.statusCode != 200) {
        return LoginResult.failure(_authErrorMessage(r.body));
      }
      final body = jsonDecode(r.body) as Map;
      final token = body['access_token'] as String?;
      if (token == null) {
        return LoginResult.failure('লগইন ব্যর্থ হয়েছে — আবার চেষ্টা করুন');
      }
      await _storeSession(body, email: email);
      return LoginResult.success(token);
    } on SocketException {
      return LoginResult.failure(_noNet);
    } on TimeoutException {
      return LoginResult.failure(_noNet);
    } catch (_) {
      return LoginResult.failure('লগইন ব্যর্থ হয়েছে — আবার চেষ্টা করুন');
    }
  }

  /// Exchanges the stored refresh token for a fresh access token.
  /// Returns the new access token, or null if refresh is impossible.
  static Future<String?> refreshSession() async {
    final p = await SharedPreferences.getInstance();
    final refresh = p.getString('sb_refresh_token');
    if (refresh == null || refresh.isEmpty) return null;
    try {
      final r = await http
          .post(
            Uri.parse('$sbUrl/auth/v1/token?grant_type=refresh_token'),
            headers: _headers(null),
            body: jsonEncode({'refresh_token': refresh}),
          )
          .timeout(const Duration(seconds: 20));
      if (r.statusCode != 200) return null;
      final body = jsonDecode(r.body) as Map;
      final token = body['access_token'] as String?;
      if (token == null) return null;
      await _storeSession(body);
      return token;
    } catch (_) {
      return null;
    }
  }

  static Future<void> logout() async {
    final p = await SharedPreferences.getInstance();
    await p.remove('sb_token');
    await p.remove('sb_refresh_token');
    await p.remove('sb_email');
  }

  static Future<int?> fetchBalance() async {
    var token = await Settings.getToken();
    if (token == null) return null;
    for (var attempt = 0; attempt < 2; attempt++) {
      try {
        final r = await http
            .get(Uri.parse('$sbUrl/rest/v1/sms_wallet?select=balance'),
                headers: _headers(token))
            .timeout(const Duration(seconds: 20));
        if (r.statusCode == 401 && attempt == 0) {
          // Access token expired: refresh once and retry once.
          final fresh = await refreshSession();
          if (fresh == null) return null;
          token = fresh;
          continue;
        }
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
    return null;
  }

  /// Fetches the current bKash recharge number from the server
  /// (app_config table, key 'bkash_number') so the admin can change it
  /// without an app update. Uses the user token when logged in, the
  /// public key otherwise. Caches the value on success; returns null
  /// when unreachable or unset, so callers keep the cached/default one.
  static Future<String?> fetchBkashNumber() async {
    final token = await Settings.getToken();
    try {
      final r = await http
          .get(
              Uri.parse(
                  '$sbUrl/rest/v1/app_config?key=eq.bkash_number&select=value'),
              headers: _headers(token))
          .timeout(const Duration(seconds: 15));
      if (r.statusCode != 200) return null;
      final rows = jsonDecode(r.body) as List;
      if (rows.isEmpty) return null;
      final v = ((rows.first as Map)['value'] ?? '').toString().trim();
      if (v.isEmpty) return null;
      await Settings.save('bkash_number_cached', v);
      return v;
    } catch (_) {
      return null;
    }
  }

  /// Reads this user's recharge request statuses from the server
  /// (trx_id -> status: pending/done/rejected). Returns null when not
  /// logged in or unreachable, so the caller keeps the local statuses.
  static Future<Map<String, String>?> fetchRechargeStatuses() async {
    var token = await Settings.getToken();
    if (token == null) return null;
    for (var attempt = 0; attempt < 2; attempt++) {
      try {
        final r = await http
            .get(
                Uri.parse(
                    '$sbUrl/rest/v1/recharge_requests?select=trx_id,status&order=created_at.desc&limit=50'),
                headers: _headers(token))
            .timeout(const Duration(seconds: 20));
        if (r.statusCode == 401 && attempt == 0) {
          final fresh = await refreshSession();
          if (fresh == null) return null;
          token = fresh;
          continue;
        }
        if (r.statusCode != 200) return null;
        final rows = jsonDecode(r.body) as List;
        final out = <String, String>{};
        for (final row in rows) {
          final m = row as Map;
          final trx = m['trx_id']?.toString() ?? '';
          if (trx.isNotEmpty) out[trx] = m['status']?.toString() ?? 'pending';
        }
        return out;
      } catch (_) {
        return null;
      }
    }
    return null;
  }

  /// Sends one chunk (max 50). Returns decoded JSON plus a '_status' entry
  /// with the HTTP status code, or a map with 'error'.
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
      if (decoded is Map<String, dynamic>) {
        decoded['_status'] = r.statusCode;
        return decoded;
      }
    } catch (_) {}
    return {
      'error': 'সার্ভার থেকে সঠিক উত্তর পাওয়া যায়নি (${r.statusCode})',
      '_status': r.statusCode,
    };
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

    final savedToken = await Settings.getToken();
    if (savedToken == null) {
      return SmsSendResult(
        sent: 0,
        failed: 0,
        queued: messages.length,
        cost: 0,
        balance: await Settings.getCachedBalance(),
      );
    }
    final r = await _deliver(savedToken, ids, messages, segs);
    if (r.sent > 0) await fetchBalance();
    return SmsSendResult(
      sent: r.sent,
      failed: r.failed,
      queued: r.queued,
      cost: r.cost,
      balance: await Settings.getCachedBalance(),
    );
  }

  /// Shared delivery loop for sendOrQueue and flushPending: sends the
  /// already-logged [messages] in chunks of 50 and updates their log rows.
  static Future<({int sent, int failed, int queued, int cost})> _deliver(
      String savedToken,
      List<int> ids,
      List<Map<String, String>> messages,
      List<int> segs) async {
    final db = AppDb();
    String token = savedToken;
    var sent = 0, failed = 0, queued = 0, cost = 0;
    var refreshed = false;
    for (var i = 0; i < messages.length; i += 50) {
      final end = i + 50 > messages.length ? messages.length : i + 50;
      final chunk = messages.sublist(i, end);
      Map<String, dynamic> res;
      try {
        res = await _sendChunk(token, chunk);
        if (res['_status'] == 401 && !refreshed) {
          // Access token expired: refresh once and retry this chunk once.
          refreshed = true;
          final fresh = await refreshSession();
          if (fresh != null) {
            token = fresh;
            res = await _sendChunk(token, chunk);
          }
        }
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
    return (sent: sent, failed: failed, queued: queued, cost: cost);
  }

  static bool _flushing = false;

  /// Sends every SMS still sitting in 'pending' (queued while offline or
  /// logged out). Called automatically when the app opens and whenever
  /// connectivity comes back. Returns a result only when something was
  /// actually attempted and resolved; null when there is nothing to do,
  /// no login, still offline, or a flush is already running.
  static Future<SmsSendResult?> flushPending() async {
    if (_flushing) return null;
    _flushing = true;
    try {
      final db = AppDb();
      final rows = await db.getPendingSms();
      if (rows.isEmpty) return null;
      final savedToken = await Settings.getToken();
      if (savedToken == null) return null;
      final ids = rows.map((e) => e.id ?? 0).toList();
      final messages = rows
          .map((e) => {'to': e.toNumber, 'name': e.studentName, 'text': e.body})
          .toList();
      final segs = rows.map((e) => e.segments).toList();
      final r = await _deliver(savedToken, ids, messages, segs);
      if (r.sent > 0) await fetchBalance();
      if (r.sent == 0 && r.failed == 0) return null;
      return SmsSendResult(
        sent: r.sent,
        failed: r.failed,
        queued: r.queued,
        cost: r.cost,
        balance: await Settings.getCachedBalance(),
      );
    } catch (_) {
      return null;
    } finally {
      _flushing = false;
    }
  }

  /// Submits a bKash recharge request to the cloud `recharge_requests`
  /// table. Also resolves the user's coaching id (my_coaching RPC) and
  /// stores it on the request, so the database trigger can add the
  /// credit automatically when the admin marks the request done.
  static Future<RechargeResult> submitRecharge({
    required String email,
    required num amount,
    required String trxId,
    required String senderNumber,
    required int credits,
  }) async {
    var token = await Settings.getToken();
    if (token == null) {
      return RechargeResult.failure('আগে MF Cloud-এ লগইন করুন');
    }
    String? coachingId;
    for (var attempt = 0; attempt < 2; attempt++) {
      try {
        // Best effort: which coaching this account belongs to.
        if (coachingId == null) {
          try {
            final cr = await http
                .post(Uri.parse('$sbUrl/rest/v1/rpc/my_coaching'),
                    headers: _headers(token), body: '{}')
                .timeout(const Duration(seconds: 15));
            if (cr.statusCode == 200) {
              final v = jsonDecode(cr.body);
              if (v is String && v.isNotEmpty) coachingId = v;
            }
          } catch (_) {}
        }
        final r = await http
            .post(
              Uri.parse('$sbUrl/rest/v1/recharge_requests'),
              headers: {..._headers(token), 'Prefer': 'return=minimal'},
              body: jsonEncode({
                'email': email,
                'amount': amount,
                'trx_id': trxId,
                'sender_number': senderNumber,
                'credits_expected': credits,
                'status': 'pending',
                if (coachingId != null) 'coaching_id': coachingId,
              }),
            )
            .timeout(const Duration(seconds: 20));
        if (r.statusCode == 401 && attempt == 0) {
          // Access token expired: refresh once and retry once.
          final fresh = await refreshSession();
          if (fresh == null) break;
          token = fresh;
          continue;
        }
        if (r.statusCode == 200 || r.statusCode == 201 || r.statusCode == 204) {
          return RechargeResult.success('অনুরোধ পাঠানো হয়েছে');
        }
        // PostgREST error body: {code, message, details, hint}
        String code = '';
        String msg = '';
        try {
          final m = jsonDecode(r.body);
          if (m is Map) {
            code = '${m['code'] ?? ''}';
            msg = '${m['message'] ?? ''}';
          }
        } catch (_) {}
        if (code == '23505') {
          return RechargeResult.failure(
              'এই ট্রানজেকশন আইডি দিয়ে আগেই অনুরোধ পাঠানো হয়েছে');
        }
        if (msg.isNotEmpty) return RechargeResult.failure(msg);
        return RechargeResult.failure(
            'অনুরোধ পাঠানো যায়নি — আবার চেষ্টা করুন');
      } on SocketException {
        return RechargeResult.failure(_noNet);
      } on TimeoutException {
        return RechargeResult.failure(_noNet);
      } catch (_) {
        return RechargeResult.failure(
            'অনুরোধ পাঠানো যায়নি — আবার চেষ্টা করুন');
      }
    }
    return RechargeResult.failure('লগইন সেশনের মেয়াদ শেষ — আবার লগইন করুন');
  }
}
