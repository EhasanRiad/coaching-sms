import 'package:flutter/material.dart';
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
              child: Row(
                children: [
                  const Expanded(
                    child: Text('ছাত্র',
                        style: TextStyle(
                            fontSize: 28, fontWeight: FontWeight.bold)),
                  ),
                  TextButton.icon(
                    onPressed: () async {
                      await Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) => const BatchesPage()));
                      setState(() {});
                    },
                    icon: const Icon(Icons.layers, size: 20),
                    label: const Text('ব্যাচসমূহ'),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: TextField(
                onChanged: (v) => setState(() => _query = v.trim()),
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
            FutureBuilder<List<String>>(
              future: AppDb().batches(),
              builder: (context, snap) {
                final batches = snap.data ?? const <String>[];
                return SizedBox(
                  height: 42,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    children: [
                      _chip('সব', _batch.isEmpty, () => setState(() => _batch = '')),
                      for (final b in batches)
                        _chip(b, _batch == b, () => setState(() => _batch = b)),
                    ],
                  ),
                );
              },
            ),
            Expanded(
              child: FutureBuilder<List<Student>>(
                future: AppDb().students(batch: _batch, query: _query),
                builder: (context, snap) {
                  final list = snap.data ?? [];
                  if (snap.connectionState == ConnectionState.waiting) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  if (list.isEmpty) {
                    return const Center(child: Text('কোনো ছাত্র পাওয়া যায়নি'));
                  }
                  return ListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 90),
                    itemCount: list.length,
                    itemBuilder: (context, i) {
                      final s = list[i];
                      return Card(
                        margin: const EdgeInsets.only(bottom: 10),
                        child: ListTile(
                          leading: initialAvatar(s.name),
                          title: Text(s.name,
                              style: const TextStyle(fontWeight: FontWeight.w600)),
                          subtitle: Text(
                              '${s.batch}${s.subject.isEmpty ? '' : ' – ${s.subject}'} • ${bn(s.guardianPhone)}'),
                          trailing: const Icon(Icons.chevron_right),
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          final added = await Navigator.push<bool>(
              context, MaterialPageRoute(builder: (_) => const AddStudentPage()));
          if (added == true) setState(() {});
        },
        icon: const Icon(Icons.add),
        label: const Text('নতুন ছাত্র'),
      ),
    );
  }

  Widget _chip(String label, bool selected, VoidCallback onTap) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text(selected ? '✓ $label' : label),
        selected: selected,
        onSelected: (_) => onTap(),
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

  Future<void> _save() async {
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
    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('নতুন ছাত্র')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(controller: _name, decoration: _fieldDec('নাম *')),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            value: _batch,
            decoration: _fieldDec('ব্যাচ *'),
            items: [
              for (final b in _batches)
                DropdownMenuItem(value: b, child: Text(b)),
              const DropdownMenuItem(
                value: '__add__',
                child: Text('+ নতুন ব্যাচ',
                    style: TextStyle(
                        color: Color(0xFF4338CA),
                        fontWeight: FontWeight.bold)),
              ),
            ],
            onChanged: (v) async {
              if (v == '__add__') {
                final name = await promptAddBatch(context);
                if (name != null) _loadBatches(name);
              } else {
                setState(() => _batch = v);
              }
            },
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _phone,
            keyboardType: TextInputType.phone,
            decoration: _fieldDec('অভিভাবকের মোবাইল *'),
          ),
          const SizedBox(height: 12),
          TextField(controller: _subject, decoration: _fieldDec('বিষয় (যদি থাকে)')),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: _saving ? null : _save,
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16)),
            ),
            child: _saving
                ? const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                              color: Colors.white, strokeWidth: 2.5)),
                      SizedBox(width: 10),
                      Text('সেভ হচ্ছে…', style: TextStyle(fontSize: 16)),
                    ],
                  )
                : const Text('সেভ করুন', style: TextStyle(fontSize: 16)),
          ),
        ],
      ),
    );
  }
}
