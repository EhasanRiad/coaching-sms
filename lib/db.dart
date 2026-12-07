import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import 'util.dart';

const List<String> defaultBatches = [
  'ষষ্ঠ শ্রেণি – সকাল ব্যাচ',
  'অষ্টম শ্রেণি',
  'নবম–দশম (SSC) – বিজ্ঞান',
  'HSC ২০২৭ – রসায়ন',
];

class BatchInfo {
  final String name;
  final int studentCount;
  BatchInfo(this.name, this.studentCount);
}

class Student {
  final int? id;
  final String name;
  final String batch;
  final String guardianPhone;
  final String subject;

  Student({
    this.id,
    required this.name,
    required this.batch,
    required this.guardianPhone,
    this.subject = '',
  });

  Map<String, Object?> toMap() => {
        'id': id,
        'name': name,
        'batch': batch,
        'guardian_phone': guardianPhone,
        'subject': subject,
      };

  factory Student.fromMap(Map<String, Object?> m) => Student(
        id: m['id'] as int?,
        name: '${m['name'] ?? ''}',
        batch: '${m['batch'] ?? ''}',
        guardianPhone: '${m['guardian_phone'] ?? ''}',
        subject: '${m['subject'] ?? ''}',
      );
}

class SmsLogEntry {
  final int? id;
  final String toNumber;
  final String studentName;
  final String body;
  final int segments;
  final String status; // sent | pending | failed
  final String createdAt;

  SmsLogEntry({
    this.id,
    required this.toNumber,
    required this.studentName,
    required this.body,
    required this.segments,
    required this.status,
    required this.createdAt,
  });

  factory SmsLogEntry.fromMap(Map<String, Object?> m) => SmsLogEntry(
        id: m['id'] as int?,
        toNumber: '${m['to_number'] ?? ''}',
        studentName: '${m['student_name'] ?? ''}',
        body: '${m['body'] ?? ''}',
        segments: (m['segments'] as num?)?.toInt() ?? 1,
        status: '${m['status'] ?? 'pending'}',
        createdAt: '${m['created_at'] ?? ''}',
      );
}

class AppDb {
  static final AppDb _i = AppDb._();
  factory AppDb() => _i;
  AppDb._();

  Database? _db;

  Future<Database> get db async {
    _db ??= await _open();
    return _db!;
  }

  static Future<void> _createTables(Database d) async {
    await d.execute(
        'CREATE TABLE batches(id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL UNIQUE)');
    await d.execute(
        'CREATE TABLE students(id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL, batch TEXT NOT NULL, guardian_phone TEXT, subject TEXT)');
    await d.execute(
        'CREATE TABLE attendance(id INTEGER PRIMARY KEY AUTOINCREMENT, student_id INTEGER NOT NULL, date TEXT NOT NULL, status TEXT NOT NULL, UNIQUE(student_id, date))');
    await d.execute(
        'CREATE TABLE sms_log(id INTEGER PRIMARY KEY AUTOINCREMENT, to_number TEXT, student_name TEXT, body TEXT, segments INTEGER, status TEXT, created_at TEXT)');
    for (final b in defaultBatches) {
      await d.insert('batches', {'name': b},
          conflictAlgorithm: ConflictAlgorithm.ignore);
    }
  }

  Future<Database> _open() async {
    final dir = await getDatabasesPath();
    final path = p.join(dir, 'coaching_sms.db');
    return openDatabase(
      path,
      version: 2,
      onCreate: (d, v) => _createTables(d),
      onUpgrade: (d, oldVersion, newVersion) async {
        // v2: batches table added, legacy unused column dropped.
        // Demo-stage data — simplest safe upgrade is a clean recreate.
        if (oldVersion < 2) {
          await d.execute('DROP TABLE IF EXISTS students');
          await d.execute('DROP TABLE IF EXISTS attendance');
          await d.execute('DROP TABLE IF EXISTS sms_log');
          await d.execute('DROP TABLE IF EXISTS batches');
          await _createTables(d);
        }
      },
    );
  }

  // ---------- batches ----------
  Future<List<String>> batches() async {
    final d = await db;
    final rows = await d.query('batches', orderBy: 'id');
    return rows.map((r) => '${r['name']}').toList();
  }

  Future<List<BatchInfo>> batchCounts() async {
    final d = await db;
    final rows = await d.rawQuery(
        'SELECT b.name AS name, (SELECT COUNT(*) FROM students s WHERE s.batch = b.name) AS c FROM batches b ORDER BY b.id');
    return rows
        .map((r) => BatchInfo('${r['name']}', (r['c'] as num).toInt()))
        .toList();
  }

  Future<void> addBatch(String name) async {
    final d = await db;
    await d.insert('batches', {'name': name.trim()});
  }

  Future<void> renameBatch(String oldName, String newName) async {
    final d = await db;
    final b = d.batch();
    b.update('batches', {'name': newName.trim()},
        where: 'name = ?', whereArgs: [oldName]);
    b.update('students', {'batch': newName.trim()},
        where: 'batch = ?', whereArgs: [oldName]);
    await b.commit(noResult: true);
  }

  /// Returns false (and deletes nothing) if the batch still has students.
  Future<bool> deleteBatch(String name) async {
    final d = await db;
    final r = await d.rawQuery(
        'SELECT COUNT(*) c FROM students WHERE batch = ?', [name]);
    if ((r.first['c'] as num).toInt() > 0) return false;
    await d.delete('batches', where: 'name = ?', whereArgs: [name]);
    return true;
  }

  // ---------- students ----------
  Future<List<Student>> students({String batch = '', String query = ''}) async {
    final d = await db;
    final where = <String>[];
    final args = <Object?>[];
    if (batch.isNotEmpty) {
      where.add('batch = ?');
      args.add(batch);
    }
    if (query.isNotEmpty) {
      where.add('(name LIKE ? OR guardian_phone LIKE ?)');
      args.add('%$query%');
      args.add('%$query%');
    }
    final rows = await d.query('students',
        where: where.isEmpty ? null : where.join(' AND '),
        whereArgs: args.isEmpty ? null : args,
        orderBy: 'batch, name');
    return rows.map(Student.fromMap).toList();
  }

  Future<int> addStudent(Student s) async {
    final d = await db;
    return d.insert('students', s.toMap()..remove('id'));
  }

  // ---------- attendance ----------
  /// Returns map student_id -> status for a date.
  Future<Map<int, String>> attendanceFor(String date, {String batch = ''}) async {
    final d = await db;
    final rows = await d.rawQuery(
      batch.isEmpty
          ? 'SELECT a.student_id, a.status FROM attendance a WHERE a.date = ?'
          : 'SELECT a.student_id, a.status FROM attendance a JOIN students s ON s.id = a.student_id WHERE a.date = ? AND s.batch = ?',
      batch.isEmpty ? [date] : [date, batch],
    );
    return {for (final r in rows) (r['student_id'] as num).toInt(): '${r['status']}'};
  }

  Future<void> saveAttendance(String date, Map<int, String> byStudent) async {
    final d = await db;
    final batch = d.batch();
    for (final e in byStudent.entries) {
      batch.insert(
        'attendance',
        {'student_id': e.key, 'date': date, 'status': e.value},
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
    await batch.commit(noResult: true);
  }

  Future<int> countAttendance(String date, String status) async {
    final d = await db;
    final r = await d.rawQuery(
        'SELECT COUNT(*) c FROM attendance WHERE date = ? AND status = ?', [date, status]);
    return (r.first['c'] as num).toInt();
  }

  // ---------- sms_log ----------
  Future<int> addSmsLog(SmsLogEntry e) async {
    final d = await db;
    return d.insert('sms_log', {
      'to_number': e.toNumber,
      'student_name': e.studentName,
      'body': e.body,
      'segments': e.segments,
      'status': e.status,
      'created_at': e.createdAt,
    });
  }

  Future<void> setSmsLogStatus(int id, String status) async {
    final d = await db;
    await d.update('sms_log', {'status': status}, where: 'id = ?', whereArgs: [id]);
  }

  Future<List<SmsLogEntry>> recentSmsLog({int limit = 30}) async {
    final d = await db;
    final rows = await d.query('sms_log', orderBy: 'id DESC', limit: limit);
    return rows.map(SmsLogEntry.fromMap).toList();
  }

  Future<int> smsSentToday() async {
    final d = await db;
    final r = await d.rawQuery(
        "SELECT COUNT(*) c FROM sms_log WHERE status = 'sent' AND created_at LIKE ?",
        ['${todayIso()}%']);
    return (r.first['c'] as num).toInt();
  }

  // ---------- seed demo data (first launch only) ----------
  Future<void> seedIfEmpty() async {
    final d = await db;
    // Make sure the default batches exist even on upgraded installs.
    final br = await d.rawQuery('SELECT COUNT(*) c FROM batches');
    if ((br.first['c'] as num).toInt() == 0) {
      final bb = d.batch();
      for (final b in defaultBatches) {
        bb.insert('batches', {'name': b},
            conflictAlgorithm: ConflictAlgorithm.ignore);
      }
      await bb.commit(noResult: true);
    }
    final r = await d.rawQuery('SELECT COUNT(*) c FROM students');
    if ((r.first['c'] as num).toInt() > 0) return;
    const seed = [
      ['সুমাইয়া খাতুন', 'ষষ্ঠ শ্রেণি – সকাল ব্যাচ', '01799000006', ''],
      ['সামিয়া রহমান', 'অষ্টম শ্রেণি', '01799000037', ''],
      ['সাবরিনা ইয়াসমিন', 'HSC ২০২৭ – রসায়ন', '01799000044', 'রসায়ন'],
      ['সানজিদা ইসলাম', 'নবম–দশম (SSC) – বিজ্ঞান', '01799000024', 'বিজ্ঞান'],
      ['সাদমান সাকিব', 'নবম–দশম (SSC) – বিজ্ঞান', '01799000021', 'বিজ্ঞান'],
      ['সাকিব আহমেদ', 'অষ্টম শ্রেণি', '01799000019', ''],
      ['রাকিব মিয়া', 'নবম–দশম (SSC) – বিজ্ঞান', '01799000003', 'বিজ্ঞান'],
      ['ফারিয়া রহমান', 'অষ্টম শ্রেণি', '01799000016', ''],
      ['মেহেদী হাসান', 'HSC ২০২৭ – রসায়ন', '01799000007', 'রসায়ন'],
      ['নুসরাত জাহান', 'ষষ্ঠ শ্রেণি – সকাল ব্যাচ', '01799000011', ''],
      ['লাবিবা রহমান', 'নবম–দশম (SSC) – বিজ্ঞান', '01799000028', 'বিজ্ঞান'],
      ['মাহিন আহমেদ', 'HSC ২০২৭ – রসায়ন', '01799000031', 'রসায়ন'],
    ];
    final b = d.batch();
    for (final s in seed) {
      b.insert('students', {
        'name': s[0],
        'batch': s[1],
        'guardian_phone': s[2],
        'subject': s[3],
      });
    }
    await b.commit(noResult: true);
  }
}
