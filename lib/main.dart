import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'store.dart';

void main() => runApp(const AlAmalApp());

const coral = Color(0xFFFF6F59), sun = Color(0xFFFFC233), teal = Color(0xFF1FB5A8),
    sky = Color(0xFF5B8DEF), ink = Color(0xFF2B2A4C), cream = Color(0xFFFFF8EC);

class AlAmalApp extends StatelessWidget {
  const AlAmalApp({super.key});
  @override
  Widget build(BuildContext c) => MaterialApp(
        debugShowCheckedModeBanner: false,
        title: 'الأمل',
        locale: const Locale('ar'),
        builder: (c, w) => Directionality(textDirection: TextDirection.rtl, child: w!),
        theme: ThemeData(
          useMaterial3: true, fontFamily: 'Cairo', fontFamilyFallback: const ['AlamalEmoji'],
          scaffoldBackgroundColor: cream,
          colorScheme: ColorScheme.fromSeed(seedColor: coral, primary: coral, secondary: teal),
          appBarTheme: const AppBarTheme(backgroundColor: cream, foregroundColor: ink, elevation: 0, centerTitle: true),
          textTheme: const TextTheme(bodyMedium: TextStyle(color: ink, fontSize: 18)),
        ),
        home: switch (Uri.base.queryParameters['v']) {
          'parent' => const ParentHome(), 'teacher' => const TeacherTrip(), 'fees' => const FeesPage(), 'questions' => const QuestionsPage(), 'students' => const StudentsPage(), 'admin' => const AdminHome(), 'addq' => const Scaffold(body: SafeArea(child: AddQuestionSheet())), 'adds' => const Scaffold(body: SafeArea(child: AddStudentSheet())), 'pay' => Scaffold(body: SafeArea(child: PaySheet(store.students[1]))), 'student' => const StudentHome(), _ => const Welcome() },
      );
}

class Blob extends StatelessWidget {
  final Color color; final double size;
  const Blob(this.color, this.size, {super.key});
  @override
  Widget build(BuildContext c) => Container(width: size, height: size, decoration: BoxDecoration(color: color, shape: BoxShape.circle));
}

class BigCard extends StatelessWidget {
  final String emoji, title, sub; final Color color; final VoidCallback onTap;
  const BigCard(this.emoji, this.title, this.sub, this.color, this.onTap, {super.key});
  @override
  Widget build(BuildContext c) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Material(
          color: color, borderRadius: BorderRadius.circular(28),
          child: InkWell(
            borderRadius: BorderRadius.circular(28), onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Row(children: [
                Container(width: 64, height: 64, decoration: const BoxDecoration(color: Colors.white24, shape: BoxShape.circle),
                    alignment: Alignment.center, child: Text(emoji, style: const TextStyle(fontSize: 34))),
                const SizedBox(width: 16),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(title, style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w800)),
                  Text(sub, style: const TextStyle(color: Colors.white70, fontSize: 15)),
                ])),
                const Icon(Icons.chevron_left, color: Colors.white, size: 32),
              ]),
            ),
          ),
        ),
      );
}

class Welcome extends StatelessWidget {
  const Welcome({super.key});
  @override
  Widget build(BuildContext c) => Scaffold(
        body: SafeArea(
          child: ListView(padding: const EdgeInsets.all(20), children: [
            const SizedBox(height: 12),
            Stack(alignment: Alignment.center, children: [
              const Positioned(right: 30, top: 0, child: Blob(sun, 70)),
              const Positioned(left: 40, top: 30, child: Blob(teal, 40)),
              Column(children: const [
                SizedBox(height: 18),
                Text('🌱', style: TextStyle(fontSize: 70)),
                Text('الأمل', style: TextStyle(fontSize: 48, fontWeight: FontWeight.w900, color: coral)),
                Text('نتعلم ونلعب ونكبر', style: TextStyle(fontSize: 20, color: ink)),
              ]),
            ]),
            const SizedBox(height: 18),
            const Text('اختار دخولك (نسخة تجريبية)', textAlign: TextAlign.center, style: TextStyle(fontSize: 16, color: Colors.black54)),
            BigCard('🧒', 'أنا طالب', 'ألعاب وتعلم', coral, () => Navigator.push(c, MaterialPageRoute(builder: (_) => const StudentHome()))),
            BigCard('👩', 'ولي الأمر', 'حالة ابني ومصاريفه', teal, () => Navigator.push(c, MaterialPageRoute(builder: (_) => const ParentHome()))),
            BigCard('👩‍🏫', 'ميس أمل', 'زيارات النهارده وحالتها', sun, () => Navigator.push(c, MaterialPageRoute(builder: (_) => const TeacherTrip()))),
            BigCard('🏫', 'إدارة المدرسة', 'الطلاب والمصاريف والأسئلة', sky, () => Navigator.push(c, MaterialPageRoute(builder: (_) => const AdminHome()))),
          ]),
        ),
      );
}

// ---------------- Student ----------------
class StudentHome extends StatelessWidget {
  const StudentHome({super.key});
  @override
  Widget build(BuildContext c) => Scaffold(
        appBar: AppBar(title: const Text('أهلاً يا محمد 👋')),
        body: ListenableBuilder(
          listenable: store,
          builder: (c, _) => ListView(padding: const EdgeInsets.all(16), children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(color: sun, borderRadius: BorderRadius.circular(28)),
              child: Row(children: [
                const Text('⭐', style: TextStyle(fontSize: 40)),
                const SizedBox(width: 12),
                Text('${store.stars} نجمة', style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w900)),
              ]),
            ),
            const SizedBox(height: 10),
            GridView.count(
              crossAxisCount: 2, shrinkWrap: true, physics: const NeverScrollableScrollPhysics(), mainAxisSpacing: 12, crossAxisSpacing: 12,
              children: [
                for (final s in store.subjects)
                  InkWell(
                    onTap: () => Navigator.push(c, MaterialPageRoute(builder: (_) => QuizPage(s))),
                    child: Container(
                      decoration: BoxDecoration(color: s.color, borderRadius: BorderRadius.circular(28)),
                      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                        Text(s.emoji, style: const TextStyle(fontSize: 54)),
                        Text(s.name, style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800)),
                      ]),
                    ),
                  ),
              ],
            ),
          ]),
        ),
      );
}

final tts = FlutterTts();

class QuizPage extends StatefulWidget {
  final Subject subject; const QuizPage(this.subject, {super.key});
  @override
  State<QuizPage> createState() => _QuizPageState();
}

class _QuizPageState extends State<QuizPage> {
  int i = 0, right = 0; int? picked;
  late final qs = store.questionsFor(widget.subject);
  @override
  Widget build(BuildContext c) {
    if (i >= qs.length) {
      final stars = qs.isEmpty ? 0 : (right * 3 / qs.length).round();
      return Scaffold(appBar: AppBar(title: Text(widget.subject.name)), body: Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
        Text('⭐' * stars + '☆' * (3 - stars), style: const TextStyle(fontSize: 50)),
        const SizedBox(height: 8), Text('أجبت صح على $right من ${qs.length}', style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
        const SizedBox(height: 20),
        FilledButton(onPressed: () { store.addStars(stars); Navigator.pop(c); }, child: const Padding(padding: EdgeInsets.all(10), child: Text('خلصت', style: TextStyle(fontSize: 22)))),
      ])));
    }
    final q = qs[i];
    return Scaffold(
      appBar: AppBar(title: Text('${widget.subject.name}  ${i + 1}/${qs.length}')),
      body: Padding(padding: const EdgeInsets.all(16), child: Column(children: [
        LinearProgressIndicator(value: i / qs.length, minHeight: 10, borderRadius: BorderRadius.circular(8), color: teal),
        const Spacer(),
        Text(q.visual, style: const TextStyle(fontSize: 90)),
        Text(q.prompt, textAlign: TextAlign.center, style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800)),
        IconButton(iconSize: 40, color: coral, icon: const Icon(Icons.volume_up_rounded), onPressed: () async {
          await tts.setLanguage('ar-EG'); await tts.speak(q.prompt); }),
        const Spacer(),
        for (var k = 0; k < q.options.length; k++)
          Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: SizedBox(width: double.infinity, height: 64, child: FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: picked == null ? Colors.white : (k == q.correct ? teal : (k == picked ? coral : Colors.white)),
              foregroundColor: picked != null && (k == q.correct || k == picked) ? Colors.white : ink,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22))),
            onPressed: picked != null ? null : () {
              setState(() { picked = k; if (k == q.correct) right++; });
              Future.delayed(const Duration(milliseconds: 900), () { if (mounted) setState(() { i++; picked = null; }); });
            },
            child: Text(q.options[k], style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700)),
          ))),
        const SizedBox(height: 12),
      ])),
    );
  }
}

// ---------------- Parent ----------------
class ParentHome extends StatelessWidget {
  const ParentHome({super.key});
  @override
  Widget build(BuildContext c) {
    return Scaffold(
      appBar: AppBar(title: const Text('ولي الأمر')),
      body: ListenableBuilder(listenable: store, builder: (c, _) {
        final s = store.kid;
        final b = store.balance(s);
        return ListView(padding: const EdgeInsets.all(16), children: [
          Wrap(spacing: 8, children: [for (final k in store.students) ChoiceChip(label: Text(k.name.split(' ').first), selected: k.id == s.id, onSelected: (_) => store.pickKid(k))]),
          Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Text('${s.name} • ${s.className}', style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900))),
          _tile('🚗', 'ميس أمل', store.tripText(store.visitOf(s)), store.tripColor(store.visitOf(s))),
          _tile('📚', 'حصة النهارده', 'حرف الباء + العدد ٣ • ٤:٠٠ م', sky),
          _tile('⭐', 'النجوم', '${store.stars} نجمة', sun, dark: true),
          _tile(b.remaining > 0 ? '💳' : '🎉', 'المصاريف', b.remaining > 0 ? 'المتبقي ${egp(b.remaining)}' : 'مسدّدة بالكامل', b.remaining > 0 ? coral : teal),
        ]);
      }),
    );
  }
  Widget _tile(String e, String t, String v, Color col, {bool dark = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(color: col, borderRadius: BorderRadius.circular(26)),
          child: Row(children: [
            Text(e, style: const TextStyle(fontSize: 38)), const SizedBox(width: 14),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(t, style: TextStyle(color: dark ? ink : Colors.white70, fontSize: 15)),
              Text(v, style: TextStyle(color: dark ? ink : Colors.white, fontSize: 22, fontWeight: FontWeight.w800)),
            ])),
          ]),
        ),
      );
}

// ---------------- Admin ----------------
class AdminHome extends StatelessWidget {
  const AdminHome({super.key});
  @override
  Widget build(BuildContext c) => Scaffold(
        appBar: AppBar(title: const Text('لوحة المدرسة')),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          BigCard('💰', 'المصاريف', 'مدفوع / متأخر / متبقي', coral, () => Navigator.push(c, MaterialPageRoute(builder: (_) => const FeesPage()))),
          BigCard('❓', 'بنك الأسئلة', 'إضافة وتعديل الأسئلة', teal, () => Navigator.push(c, MaterialPageRoute(builder: (_) => const QuestionsPage()))),
          BigCard('👦', 'الطلاب', 'إضافة وعرض الطلاب', coral, () => Navigator.push(c, MaterialPageRoute(builder: (_) => const StudentsPage()))),
          BigCard('🚗', 'حصص اليوم', 'متابعة رحلة المدرّسة', sky, () => Navigator.push(c, MaterialPageRoute(builder: (_) => const TeacherTrip()))),
        ]),
      );
}

class FeesPage extends StatelessWidget {
  const FeesPage({super.key});
  @override
  Widget build(BuildContext c) => Scaffold(
        appBar: AppBar(title: const Text('المصاريف')),
        body: ListenableBuilder(listenable: store, builder: (c, _) => ListView(padding: const EdgeInsets.all(14), children: [
          for (final s in store.students) _row(c, s),
          const SizedBox(height: 14),
          const Text('سجل التعديلات', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
          for (final a in store.audit.reversed.take(8)) ListTile(dense: true, leading: const Icon(Icons.history), title: Text(a)),
        ])),
      );
  Widget _row(BuildContext c, Student s) {
    final b = store.balance(s);
    final st = b.remaining <= 0 ? ('مسدّد', teal) : (b.late ? ('متأخر', coral) : ('جزء مدفوع', sun));
    return Card(
      color: Colors.white, margin: const EdgeInsets.symmetric(vertical: 6),
      child: ListTile(
        contentPadding: const EdgeInsets.all(14),
        title: Text(s.name, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
        subtitle: Text('مدفوع ${egp(b.paid)} • متبقي ${egp(b.remaining < 0 ? 0 : b.remaining)}'),
        trailing: Chip(label: Text(st.$1, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)), backgroundColor: st.$2, side: BorderSide.none),
        onTap: () => showModalBottomSheet(context: c, isScrollControlled: true, backgroundColor: cream, builder: (_) => PaySheet(s)),
      ),
    );
  }
}

class PaySheet extends StatefulWidget {
  final Student s; const PaySheet(this.s, {super.key});
  @override
  State<PaySheet> createState() => _PaySheetState();
}

class _PaySheetState extends State<PaySheet> {
  final ctl = TextEditingController(); String method = 'cash'; String? err; bool busy = false; final token = DateTime.now().microsecondsSinceEpoch.toString();
  @override
  Widget build(BuildContext c) => Padding(
        padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.of(c).viewInsets.bottom + 20),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('تسجيل دفعة: ${widget.s.name}', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
          const SizedBox(height: 12),
          TextField(
            controller: ctl, keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d{0,7}(\.\d{0,2})?'))],
            decoration: InputDecoration(labelText: 'المبلغ بالجنيه', errorText: err, filled: true, fillColor: Colors.white, border: OutlineInputBorder(borderRadius: BorderRadius.circular(18))),
            style: const TextStyle(fontSize: 26),
          ),
          const SizedBox(height: 10),
          Wrap(spacing: 8, children: [
            for (final m in {'cash': 'كاش', 'wallet': 'محفظة', 'instapay': 'إنستاباي'}.entries)
              ChoiceChip(label: Text(m.value), selected: method == m.key, onSelected: (_) => setState(() => method = m.key)),
          ]),
          const SizedBox(height: 14),
          SizedBox(width: double.infinity, height: 56, child: FilledButton(
            onPressed: busy ? null : () {
              final r = store.addPayment(widget.s, ctl.text, method, token);
              if (r != null) { setState(() => err = r); return; }
              setState(() => busy = true); // lock: blocks double tap
              Navigator.pop(c);
            },
            child: const Text('تسجيل الدفعة', style: TextStyle(fontSize: 20)),
          )),
        ]),
      );
}

class QuestionsPage extends StatelessWidget {
  const QuestionsPage({super.key});
  @override
  Widget build(BuildContext c) => Scaffold(
        appBar: AppBar(title: const Text('بنك الأسئلة')),
        floatingActionButton: FloatingActionButton.extended(onPressed: () => showModalBottomSheet(context: c, isScrollControlled: true, backgroundColor: cream, builder: (_) => const AddQuestionSheet()), icon: const Icon(Icons.add), label: const Text('سؤال جديد')),
        body: ListenableBuilder(listenable: store, builder: (c, _) => ListView(padding: const EdgeInsets.all(14), children: [
          for (final q in store.questions) Card(color: Colors.white, child: ListTile(
            leading: Text(q.visual, style: const TextStyle(fontSize: 30)),
            title: Text(q.prompt), subtitle: Text('الصح: ${q.options[q.correct]}'),
            trailing: IconButton(icon: const Icon(Icons.delete_outline), onPressed: () async { final ok = await showDialog<bool>(context: c, builder: (d) => AlertDialog(title: const Text('نمسح السؤال؟'), content: Text(q.prompt), actions: [TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('لا')), FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('امسح'))])); if (ok == true) store.removeQuestion(q); }))),
        ])),
      );
}

class TeacherTrip extends StatelessWidget {
  const TeacherTrip({super.key});
  @override
  Widget build(BuildContext c) => Scaffold(
        appBar: AppBar(title: const Text('زيارات النهارده')),
        body: ListenableBuilder(listenable: store, builder: (c, _) => ReorderableListView(
          padding: const EdgeInsets.all(14),
          onReorder: store.reorder,
          children: [
            for (final v in store.route) Padding(key: ValueKey(v.student), padding: const EdgeInsets.symmetric(vertical: 6), child: Material(
              color: Colors.white, borderRadius: BorderRadius.circular(24),
              child: ListTile(
                contentPadding: const EdgeInsets.all(14),
                leading: CircleAvatar(backgroundColor: store.tripColor(v), child: Text('${store.route.indexOf(v) + 1}', style: const TextStyle(color: Colors.white))),
                title: Text(store.byId(v.student).name, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                subtitle: Text(Store.stageLabel[v.trip]! + (v.zone != null ? ' • ${v.zone}' : '')),
                trailing: const Icon(Icons.chevron_left),
                onTap: () => Navigator.push(c, MaterialPageRoute(builder: (_) => VisitPage(v))),
              ),
            )),
          ],
        )),
      );
}

class VisitPage extends StatelessWidget {
  final Visit v; const VisitPage(this.v, {super.key});
  @override
  Widget build(BuildContext c) => Scaffold(
        appBar: AppBar(title: Text('زيارة ${store.byId(v.student).name}')),
        body: ListenableBuilder(listenable: store, builder: (c, _) => ListView(padding: const EdgeInsets.all(16), children: [
          Container(padding: const EdgeInsets.all(18), decoration: BoxDecoration(color: store.tripColor(v), borderRadius: BorderRadius.circular(26)),
            child: Text(store.tripText(v), style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w900))),
          const SizedBox(height: 12),
          for (final st in Store.stages.skip(1)) Padding(padding: const EdgeInsets.symmetric(vertical: 5), child: SizedBox(height: 56,
            child: FilledButton(
              style: FilledButton.styleFrom(backgroundColor: v.trip == st ? coral : Colors.white, foregroundColor: v.trip == st ? Colors.white : ink,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20))),
              onPressed: () async {
                String? z;
                if (st == 'approaching') {
                  z = await showDialog<String>(context: c, builder: (_) => SimpleDialog(title: const Text('أنتِ في أي منطقة؟'),
                    children: [for (final n in store.zones) SimpleDialogOption(onPressed: () => Navigator.pop(c, n), child: Text(n, style: const TextStyle(fontSize: 20)))]));
                  if (z == null) return;
                }
                store.setTrip(v, st, zone: z);
              },
              child: Text(Store.stageLabel[st]!, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
            ))),
        ])),
      );
}

InputDecoration _dec(String l, {String? err}) => InputDecoration(labelText: l, errorText: err, filled: true, fillColor: Colors.white, border: OutlineInputBorder(borderRadius: BorderRadius.circular(18)));

class AddQuestionSheet extends StatefulWidget {
  const AddQuestionSheet({super.key});
  @override
  State<AddQuestionSheet> createState() => _AddQuestionSheetState();
}

class _AddQuestionSheetState extends State<AddQuestionSheet> {
  bool saved = false; final prompt = TextEditingController(); final opts = List.generate(3, (_) => TextEditingController());
  String subject = 'ar'; int correct = 0; String? err;
  @override
  Widget build(BuildContext c) => SingleChildScrollView(child: Padding(
        padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.of(c).viewInsets.bottom + 20),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('سؤال جديد', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
          const SizedBox(height: 10),
          Wrap(spacing: 8, children: [for (final s in store.subjects) ChoiceChip(label: Text(s.name), selected: subject == s.id, onSelected: (_) => setState(() => subject = s.id))]),
          const SizedBox(height: 10),
          TextField(controller: prompt, maxLength: 300, decoration: _dec('نص السؤال', err: err)),
          for (var i = 0; i < 3; i++) Padding(padding: const EdgeInsets.only(top: 8), child: Row(children: [
            Radio<int>(value: i, groupValue: correct, onChanged: (v) => setState(() => correct = v!)),
            Expanded(child: TextField(controller: opts[i], decoration: _dec('اختيار ${i + 1}${correct == i ? ' (الصح)' : ''}'))),
          ])),
          const SizedBox(height: 12),
          SizedBox(width: double.infinity, height: 54, child: FilledButton(onPressed: () {
            if (saved) return;
            final r = store.addQuestion(subject, prompt.text, opts.map((e) => e.text).toList(), correct);
            if (r != null) { setState(() => err = r); return; }
            saved = true; Navigator.pop(c);
          }, child: const Text('حفظ السؤال', style: TextStyle(fontSize: 20)))),
        ]),
      ));
}

class StudentsPage extends StatelessWidget {
  const StudentsPage({super.key});
  @override
  Widget build(BuildContext c) => Scaffold(
        appBar: AppBar(title: const Text('الطلاب')),
        floatingActionButton: FloatingActionButton.extended(onPressed: () => showModalBottomSheet(context: c, isScrollControlled: true, backgroundColor: cream, builder: (_) => const AddStudentSheet()), icon: const Icon(Icons.add), label: const Text('طالب جديد')),
        body: ListenableBuilder(listenable: store, builder: (c, _) => ListView(padding: const EdgeInsets.all(14), children: [
          for (final s in store.students) Card(color: Colors.white, child: ListTile(leading: const Text('🧒', style: TextStyle(fontSize: 30)), title: Text(s.name, style: const TextStyle(fontWeight: FontWeight.w800)), subtitle: Text(s.className))),
        ])),
      );
}

class AddStudentSheet extends StatefulWidget {
  const AddStudentSheet({super.key});
  @override
  State<AddStudentSheet> createState() => _AddStudentSheetState();
}

class _AddStudentSheetState extends State<AddStudentSheet> {
  bool saved = false; final name = TextEditingController(); String cls = 'تأسيس ١', zone = store.zones.first; String? err;
  @override
  Widget build(BuildContext c) => Padding(
        padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.of(c).viewInsets.bottom + 20),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('طالب جديد', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
          const SizedBox(height: 10),
          TextField(controller: name, maxLength: 80, decoration: _dec('اسم الطالب', err: err)),
          const SizedBox(height: 10),
          Wrap(spacing: 8, children: [for (final k in ['تأسيس ١', 'تأسيس ٢']) ChoiceChip(label: Text(k), selected: cls == k, onSelected: (_) => setState(() => cls = k))]),
          const SizedBox(height: 8),
          Wrap(spacing: 8, children: [for (final z in store.zones) ChoiceChip(label: Text(z), selected: zone == z, onSelected: (_) => setState(() => zone = z))]),
          const SizedBox(height: 12),
          SizedBox(width: double.infinity, height: 54, child: FilledButton(onPressed: () {
            if (saved) return;
            final r = store.addStudent(name.text, cls, zone);
            if (r != null) { setState(() => err = r); return; }
            saved = true; Navigator.pop(c);
          }, child: const Text('حفظ', style: TextStyle(fontSize: 20)))),
        ]),
      );
}
