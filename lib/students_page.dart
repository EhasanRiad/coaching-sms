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
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 16, 20, 8),
              child: Text('ছাত্র',
                  style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold)),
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
                final batches = snap.data ?? defaultBatches;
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
  final _roll = TextEditingController();
  final _phone = TextEditingController();
  final _subject = TextEditingController();
  String? _batch;

  @override
  void dispose() {
    _name.dispose();
    _roll.dispose();
    _phone.dispose();
    _subject.dispose();
    super.dispose();
  }

  InputDecoration _dec(String label) => InputDecoration(
        labelText: label,
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('নতুন ছাত্র')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(controller: _name, decoration: _dec('নাম *')),
          const SizedBox(height: 12),
          FutureBuilder<List<String>>(
            future: AppDb().batches(),
            builder: (context, snap) {
              final batches = snap.data ?? defaultBatches;
              _batch ??= batches.isNotEmpty ? batches.first : null;
              return DropdownButtonFormField<String>(
                value: _batch,
                decoration: _dec('ব্যাচ *'),
                items: [
                  for (final b in batches)
                    DropdownMenuItem(value: b, child: Text(b))
                ],
                onChanged: (v) => setState(() => _batch = v),
              );
            },
          ),
          const SizedBox(height: 12),
          TextField(controller: _roll, decoration: _dec('রোল')),
          const SizedBox(height: 12),
          TextField(
            controller: _phone,
            keyboardType: TextInputType.phone,
            decoration: _dec('অভিভাবকের মোবাইল *'),
          ),
          const SizedBox(height: 12),
          TextField(controller: _subject, decoration: _dec('বিষয় (যদি থাকে)')),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: () async {
              if (_name.text.trim().isEmpty ||
                  _phone.text.trim().isEmpty ||
                  _batch == null) {
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                    content: Text('নাম, ব্যাচ ও অভিভাবকের মোবাইল আবশ্যক')));
                return;
              }
              await AppDb().addStudent(Student(
                name: _name.text.trim(),
                batch: _batch!,
                roll: _roll.text.trim(),
                guardianPhone: _phone.text.trim(),
                subject: _subject.text.trim(),
              ));
              if (context.mounted) Navigator.pop(context, true);
            },
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16)),
            ),
            child: const Text('সেভ করুন', style: TextStyle(fontSize: 16)),
          ),
        ],
      ),
    );
  }
}
