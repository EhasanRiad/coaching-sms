import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'db.dart';
import 'util.dart';

const List<Color> _pastels = [
  Color(0xFFFEF3C7),
  Color(0xFFFCE7F3),
  Color(0xFFD1FAE5),
  Color(0xFFEDE9FE),
  Color(0xFFDBEAFE),
  Color(0xFFFFEDD5),
];
const List<Color> _pastelText = [
  Color(0xFFD97706),
  Color(0xFFDB2777),
  Color(0xFF059669),
  Color(0xFF7C3AED),
  Color(0xFF2563EB),
  Color(0xFFEA580C),
];

Widget initialAvatar(String name, {double size = 52}) {
  final ch = name.trim().isEmpty ? '?' : String.fromCharCode(name.trim().runes.first);
  final idx = name.hashCode.abs() % _pastels.length;
  return Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: _pastels[idx],
      borderRadius: BorderRadius.circular(size * 0.32),
    ),
    alignment: Alignment.center,
    child: Text(ch,
        style: TextStyle(
            fontSize: size * 0.42,
            fontWeight: FontWeight.bold,
            color: _pastelText[idx])),
  );
}

InputDecoration _fieldDec(String label) => InputDecoration(
      labelText: label,
      filled: true,
      fillColor: Colors.white,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide.none,
      ),
    );

Widget _dialogSaveButton(bool saving, String label) => saving
    ? const SizedBox(
        width: 20,
        height: 20,
        child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.5))
    : Text(label);

/// "নতুন ব্যাচ" dialog with loading state. Returns the new batch name.
Future<String?> promptAddBatch(BuildContext context) async {
  final ctrl = TextEditingController();
  var saving = false;
  String? err;
  final result = await showDialog<String>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setD) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('নতুন ব্যাচ'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: ctrl,
              autofocus: true,
              decoration: _fieldDec('ব্যাচের নাম'),
            ),
            if (err != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(err!,
                    style: const TextStyle(color: Color(0xFFDC2626))),
              ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: saving ? null : () => Navigator.pop(ctx),
            child: const Text('বাতিল'),
          ),
          FilledButton(
            onPressed: saving
                ? null
                : () async {
                    final name = ctrl.text.trim();
                    if (name.isEmpty) {
                      setD(() => err = 'ব্যাচের নাম দিন');
                      return;
                    }
                    setD(() => saving = true);
                    try {
                      await AppDb().addBatch(name);
                      if (ctx.mounted) Navigator.pop(ctx, name);
                    } catch (_) {
                      setD(() {
                        saving = false;
                        err = 'এই নামে ব্যাচ ইতিমধ্যে আছে';
                      });
                    }
                  },
            child: _dialogSaveButton(saving, 'যোগ করুন'),
          ),
        ],
      ),
    ),
  );
  ctrl.dispose();
  return result;
}

/// Rename dialog with loading state. Returns the new name.
Future<String?> promptRenameBatch(BuildContext context, String oldName) async {
  final ctrl = TextEditingController(text: oldName);
  var saving = false;
  String? err;
  final result = await showDialog<String>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setD) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('ব্যাচের নাম বদলান'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: ctrl,
              autofocus: true,
              decoration: _fieldDec('নতুন নাম'),
            ),
            if (err != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(err!,
                    style: const TextStyle(color: Color(0xFFDC2626))),
              ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: saving ? null : () => Navigator.pop(ctx),
            child: const Text('বাতিল'),
          ),
          FilledButton(
            onPressed: saving
                ? null
                : () async {
                    final name = ctrl.text.trim();
                    if (name.isEmpty) {
                      setD(() => err = 'নাম দিন');
                      return;
                    }
                    if (name == oldName) {
                      Navigator.pop(ctx);
                      return;
                    }
                    setD(() => saving = true);
                    try {
                      await AppDb().renameBatch(oldName, name);
                      if (ctx.mounted) Navigator.pop(ctx, name);
                    } catch (_) {
                      setD(() {
                        saving = false;
                        err = 'এই নামে ব্যাচ ইতিমধ্যে আছে';
                      });
                    }
                  },
            child: _dialogSaveButton(saving, 'সেভ করুন'),
          ),
        ],
      ),
    ),
  );
  ctrl.dispose();
  return result;
}

// ---------------- Batches management ----------------

class BatchesPage extends StatefulWidget {
  const BatchesPage({super.key});
  @override
  State<BatchesPage> createState() => _BatchesPageState();
}

class _BatchesPageState extends State<BatchesPage> {
  List<BatchInfo> _list = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final l = await AppDb().batchCounts();
    if (!mounted) return;
    setState(() {
      _list = l;
      _loading = false;
    });
  }

  void _snack(String m) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
    }
  }

  Future<void> _delete(BatchInfo b) async {
    if (b.studentCount > 0) {
      _snack(
          'এই ব্যাচে ${bn(b.studentCount)} জন ছাত্র আছে — আগে তাদের অন্য ব্যাচে সরান বা মুছুন');
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('ব্যাচ মুছবেন?'),
        content: Text('"${b.name}" ব্যাচটি মুছে ফেলা হবে।'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('বাতিল')),
          FilledButton(
            style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFDC2626)),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('মুছুন'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await AppDb().deleteBatch(b.name);
      _snack('ব্যাচ মুছে ফেলা হয়েছে');
      _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('ব্যাচসমূহ')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _list.isEmpty
              ? const Center(child: Text('কোনো ব্যাচ নেই — নতুন ব্যাচ যোগ করুন'))
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 90),
                  itemCount: _list.length,
                  itemBuilder: (context, i) {
                    final b = _list[i];
                    return Card(
                      margin: const EdgeInsets.only(bottom: 10),
                      child: ListTile(
                        leading: Container(
                          width: 46,
                          height: 46,
                          decoration: BoxDecoration(
                            color: const Color(0xFFEDE9FE),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: const Icon(Icons.layers,
                              color: Color(0xFF4338CA)),
                        ),
                        title: Text(b.name,
                            style: const TextStyle(fontWeight: FontWeight.w600)),
                        subtitle: Text('${bn(b.studentCount)} জন ছাত্র'),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              icon: const Icon(Icons.edit_outlined),
                              tooltip: 'নাম বদলান',
                              onPressed: () async {
                                final n =
                                    await promptRenameBatch(context, b.name);
                                if (n != null) _load();
                              },
                            ),
                            IconButton(
                              icon: const Icon(Icons.delete_outline,
                                  color: Color(0xFFDC2626)),
                              tooltip: 'মুছুন',
                              onPressed: () => _delete(b),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          final n = await promptAddBatch(context);
          if (n != null) _load();
        },
        icon: const Icon(Icons.add),
        label: const Text('নতুন ব্যাচ'),
      ),
    );
  }
}

// ---------------- Students ----------------

class StudentsPage extends StatefulWidget {
  const StudentsPage({super.key});
  @override
  State<StudentsPage> createState() => _StudentsPageState();
}

class _StudentsPageState extends State<StudentsPage> {
  String _batch = '';
  String _query = '';
  List<BatchInfo> _batchInfos = [];
  List<Student> _students = [];
  Map<int, int> _rates = {};
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final infos = await AppDb().batchCounts();
    final students = await AppDb().students(batch: _batch, query: _query);
    final rates = await AppDb().studentAttendanceRates();
    if (!mounted) return;
    setState(() {
      _batchInfos = infos;
      _students = students;
      _rates = rates;
      _loading = false;
    });
  }

  int get _totalStudents =>
      _batchInfos.fold(0, (s, b) => s + b.studentCount);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 16, 8),
              child: Row(
                children: [
                  const Expanded(
                    child: Text('ছাত্র',
                        style: TextStyle(
                            fontSize: 28, fontWeight: FontWeight.bold)),
                  ),
                  Material(
                    color: cLavBg,
                    borderRadius: BorderRadius.circular(12),
                    child: InkWell(
                      onTap: () async {
                        await Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) => const BatchesPage()));
                        _load();
                      },
                      borderRadius: BorderRadius.circular(12),
                      child: const Padding(
                        padding:
                            EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                        child: Row(
                          children: [
                            Icon(Icons.menu_book_outlined,
                                size: 18, color: cIndigo),
                            SizedBox(width: 6),
                            Text('ব্যাচসমূহ',
                                style: TextStyle(
                                    color: cIndigo,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 13.5)),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: TextField(
                onChanged: (v) {
                  _query = v.trim();
                  _load();
                },
                decoration: InputDecoration(
                  hintText: 'নাম বা মোবাইল দিয়ে খুঁজুন',
                  prefixIcon: const Icon(Icons.search),
                  filled: true,
                  fillColor: Colors.white,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              height: 40,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                children: [
                  _chip('সব (${bn(_totalStudents)})', _batch.isEmpty,
                      () {
                    setState(() => _batch = '');
                    _load();
                  }),
                  for (final b in _batchInfos)
                    _chip(b.name, _batch == b.name, () {
                      setState(() => _batch = b.name);
                      _load();
                    }),
                ],
              ),
            ),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _students.isEmpty
                      ? const Center(
                          child: Text('কোনো ছাত্র পাওয়া যায়নি'))
                      : ListView.builder(
                          padding: const EdgeInsets.fromLTRB(16, 10, 16, 90),
                          itemCount: _students.length,
                          itemBuilder: (context, i) =>
                              _studentCard(_students[i]),
                        ),
            ),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () async {
          final added = await Navigator.push<bool>(context,
              MaterialPageRoute(builder: (_) => const AddStudentPage()));
          if (added == true) _load();
        },
        backgroundColor: cIndigo,
        foregroundColor: Colors.white,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18)),
        child: const Icon(Icons.add, size: 28),
      ),
    );
  }

  Widget _chip(String label, bool selected, VoidCallback onTap) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Material(
        color: selected ? cIndigo : Colors.white,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(20),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              border: selected
                  ? null
                  : Border.all(color: const Color(0xFFE3E5EF)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (selected) ...[
                  const Icon(Icons.check, size: 15, color: Colors.white),
                  const SizedBox(width: 4),
                ],
                Text(label,
                    style: TextStyle(
                        color: selected ? Colors.white : Colors.black87,
                        fontWeight: FontWeight.w600,
                        fontSize: 13.5)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _studentCard(Student s) {
    final rate = _rates[s.id];
    final (Color pillBg, Color pillFg) = rate == null
        ? (const Color(0xFFF1F2F6), Colors.grey)
        : rate >= 90
            ? (cMintBg, cMintDark)
            : rate >= 75
                ? (cAmberBg, cAmberDark)
                : (cRoseBg, cRoseDark);
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
        child: Row(
          children: [
            initialAvatar(s.name),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(s.name,
                      style: const TextStyle(
                          fontWeight: FontWeight.w600, fontSize: 15.5)),
                  const SizedBox(height: 2),
                  Text(
                      '${s.batch}${s.subject.isEmpty ? '' : ' · ${s.subject}'}',
                      style: const TextStyle(
                          color: Colors.black54, fontSize: 12.5),
                      overflow: TextOverflow.ellipsis),
                  Text(bn(s.guardianPhone),
                      style:
                          const TextStyle(color: Colors.grey, fontSize: 12.5)),
                ],
              ),
            ),
            if (rate != null)
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                decoration: BoxDecoration(
                  color: pillBg,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text('${bn(rate)}%',
                    style: TextStyle(
                        color: pillFg,
                        fontWeight: FontWeight.bold,
                        fontSize: 12.5)),
              ),
            const SizedBox(width: 8),
            Material(
              color: cMintBg,
              shape: const CircleBorder(),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: () async {
                  final uri = Uri.parse('tel:${s.guardianPhone}');
                  if (await canLaunchUrl(uri)) {
                    await launchUrl(uri);
                  } else if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                        content: Text('কল করা যায়নি: ${bn(s.guardianPhone)}')));
                  }
                },
                child: const Padding(
                  padding: EdgeInsets.all(10),
                  child: Icon(Icons.call_outlined, color: cMintDark, size: 19),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class AddStudentPage extends StatefulWidget {
  const AddStudentPage({super.key});
  @override
  State<AddStudentPage> createState() => _AddStudentPageState();
}

class _AddStudentPageState extends State<AddStudentPage> {
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _subject = TextEditingController();
  List<String> _batches = [];
  String? _batch;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _loadBatches();
  }

  Future<void> _loadBatches([String? select]) async {
    final b = await AppDb().batches();
    if (!mounted) return;
    setState(() {
      _batches = b;
      if (select != null) {
        _batch = select;
      } else {
        _batch ??= b.isNotEmpty ? b.first : null;
      }
    });
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _subject.dispose();
    super.dispose();
  }

  Future<void> _save({bool addAnother = false}) async {
    if (_name.text.trim().isEmpty ||
        _phone.text.trim().isEmpty ||
        _batch == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('নাম, ব্যাচ ও অভিভাবকের মোবাইল আবশ্যক')));
      return;
    }
    setState(() => _saving = true);
    await AppDb().addStudent(Student(
      name: _name.text.trim(),
      batch: _batch!,
      guardianPhone: _phone.text.trim(),
      subject: _subject.text.trim(),
    ));
    if (!mounted) return;
    if (addAnother) {
      setState(() {
        _saving = false;
        _name.clear();
        _phone.clear();
        _subject.clear();
      });
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('ছাত্র যোগ হয়েছে — আরেকজন যোগ করুন')));
    } else {
      Navigator.pop(context, true);
    }
  }

  Widget _label(String t, {String? hint}) => Padding(
        padding: const EdgeInsets.only(bottom: 7),
        child: RichText(
          text: TextSpan(
            style: const TextStyle(
                color: Colors.black87,
                fontSize: 14,
                fontWeight: FontWeight.w600,
                fontFamily: 'HindSiliguri'),
            children: [
              TextSpan(text: t),
              if (hint != null)
                TextSpan(
                    text: '  $hint',
                    style: const TextStyle(
                        color: Colors.grey,
                        fontWeight: FontWeight.normal,
                        fontSize: 12.5)),
            ],
          ),
        ),
      );

  InputDecoration _dec(String hint) => InputDecoration(
        hintText: hint,
        filled: true,
        fillColor: Colors.white,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: cIndigo, width: 1.6),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: Container(
          width: 42,
          height: 42,
          margin: const EdgeInsets.only(left: 12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(13),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.05),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: IconButton(
            icon: const Icon(Icons.arrow_back_ios_new, size: 18),
            onPressed: () => Navigator.pop(context),
          ),
        ),
        leadingWidth: 60,
        title: const Text('নতুন ছাত্র',
            style: TextStyle(fontWeight: FontWeight.bold)),
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
              children: [
                _label('নাম *'),
                TextField(controller: _name, decoration: _dec('ছাত্রের নাম')),
                const SizedBox(height: 18),
                _label('অভিভাবকের মোবাইল *', hint: '(SMS এই নম্বরে যাবে)'),
                TextField(
                  controller: _phone,
                  keyboardType: TextInputType.phone,
                  decoration: _dec('01XXX-XXXXXX'),
                ),
                const SizedBox(height: 18),
                _label('ব্যাচ *'),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final b in _batches)
                      Material(
                        color: _batch == b ? cLavBg : Colors.white,
                        borderRadius: BorderRadius.circular(20),
                        child: InkWell(
                          onTap: () => setState(() => _batch = b),
                          borderRadius: BorderRadius.circular(20),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 14, vertical: 9),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                  color: _batch == b
                                      ? cIndigo
                                      : const Color(0xFFE3E5EF),
                                  width: _batch == b ? 1.5 : 1),
                            ),
                            child: Text(b,
                                style: TextStyle(
                                    color: _batch == b
                                        ? cIndigo
                                        : Colors.black87,
                                    fontWeight: FontWeight.w600,
                                    fontSize: 13.5)),
                          ),
                        ),
                      ),
                    Material(
                      color: Colors.transparent,
                      borderRadius: BorderRadius.circular(20),
                      child: InkWell(
                        onTap: () async {
                          final name = await promptAddBatch(context);
                          if (name != null) _loadBatches(name);
                        },
                        borderRadius: BorderRadius.circular(20),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 9),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                                color: cIndigo.withValues(alpha: 0.5)),
                          ),
                          child: const Text('+ নতুন ব্যাচ',
                              style: TextStyle(
                                  color: cIndigo,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13.5)),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                _label('বিষয় (যদি থাকে)'),
                TextField(
                    controller: _subject, decoration: _dec('যেমন: ইংরেজি, গ্রামার')),
                const SizedBox(height: 18),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEAF1FE),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: const Row(
                    children: [
                      Icon(Icons.chat_bubble_outline,
                          color: Color(0xFF2563EB), size: 21),
                      SizedBox(width: 10),
                      Expanded(
                        child: Text(
                            'অনুপস্থিত হলে এই নম্বরে স্বয়ংক্রিয়ভাবে SMS পাঠানো যাবে।',
                            style: TextStyle(
                                color: Color(0xFF1E40AF), fontSize: 13.5)),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: FilledButton.icon(
              onPressed: _saving ? null : () => _save(),
              icon: _saving
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                          color: Colors.white, strokeWidth: 2.5))
                  : const Icon(Icons.check, size: 21),
              label: Text(_saving ? 'সেভ হচ্ছে…' : 'ছাত্র সেভ করুন',
                  style: const TextStyle(fontSize: 16.5)),
              style: FilledButton.styleFrom(
                backgroundColor: cIndigo,
                minimumSize: const Size.fromHeight(54),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16)),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: TextButton(
              onPressed: _saving ? null : () => _save(addAnother: true),
              child: const Text('সেভ করে আরেকজন যোগ করুন',
                  style: TextStyle(color: Colors.grey, fontSize: 13.5)),
            ),
          ),
        ],
      ),
    );
  }
}
