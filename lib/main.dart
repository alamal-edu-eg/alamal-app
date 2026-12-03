import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'home.dart';
import 'board.dart';
import 'cartoonmap.dart';
import 'liveroom.dart';
import 'store.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try { await Supabase.initialize(url: sbUrl, anonKey: sbKey); sbReady = true; } catch (_) {}
  await store.restoreSession(); // signed in before? pick up where we left off
  runApp(const AlAmalApp());
}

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
          useMaterial3: true, fontFamily: 'Baloo2', fontFamilyFallback: const ['Cairo', 'AlamalEmoji'],
          scaffoldBackgroundColor: cream,
          colorScheme: ColorScheme.fromSeed(seedColor: coral, primary: coral, secondary: teal),
          appBarTheme: const AppBarTheme(backgroundColor: cream, foregroundColor: ink, elevation: 0, centerTitle: true),
          textTheme: const TextTheme(bodyMedium: TextStyle(color: ink, fontSize: 18)),
        ),
        home: switch (Uri.base.queryParameters['v']) {
          'parent' => const ParentHome(), 'teacher' => const TeacherHome(), 'trips' => const TeacherTrip(), 'fees' => const FeesPage(), 'questions' => const QuestionsPage(), 'students' => const StudentsPage(), 'addq' => const Scaffold(body: SafeArea(child: AddQuestionSheet())), 'adds' => const Scaffold(body: SafeArea(child: AddStudentSheet())), 'pay' => Scaffold(body: SafeArea(child: PaySheet(store.students[1]))), 'student' => const StudentHome(), _ => const LoginPage() },
      );
}

/// Pressable card with a 3D look: top-lit gradient, hard bottom edge, dips when pressed.
/// Pure Flutter painting (no assets, no cost): a gradient, one hard offset shadow and a
/// 90ms translate - a few cheap paints, stays fast on weak phones.
Color shade(Color c, double f) => Color.fromARGB((c.a * 255).round(),
    (c.r * 255 * f).round().clamp(0, 255), (c.g * 255 * f).round().clamp(0, 255), (c.b * 255 * f).round().clamp(0, 255));

class DepthCard extends StatefulWidget {
  final Color color; final BorderRadius radius; final Widget child; final VoidCallback? onTap; final EdgeInsetsGeometry padding;
  const DepthCard({required this.color, required this.child, this.onTap, this.radius = const BorderRadius.all(Radius.circular(26)), this.padding = const EdgeInsets.all(16), super.key});
  @override
  State<DepthCard> createState() => _DepthCardState();
}
class _DepthCardState extends State<DepthCard> {
  bool _down = false;
  void _set(bool v) { if (widget.onTap != null && mounted) setState(() => _down = v); }
  @override
  Widget build(BuildContext c) {
    final col = widget.color;
    return GestureDetector(
      onTapDown: (_) => _set(true), onTapUp: (_) => _set(false), onTapCancel: () => _set(false), onTap: widget.onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 90),
        transform: Matrix4.translationValues(0, _down ? 4 : 0, 0),
        decoration: BoxDecoration(
          gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter,
            colors: [shade(col, 1.22), col, shade(col, 0.9)]),
          borderRadius: widget.radius,
          border: Border(top: BorderSide(color: Colors.white.withValues(alpha: 0.45), width: 1.5)),
          boxShadow: [BoxShadow(color: shade(col, 0.58), offset: Offset(0, _down ? 2 : 6))],
        ),
        child: Padding(padding: widget.padding, child: widget.child),
      ),
    );
  }
}

/// Icon with a soft drop shade so it reads as raised on colored cards.
Widget icon3d(IconData icon, double size, Color color) =>
    Icon(icon, size: size, color: color, shadows: const [Shadow(color: Colors.black26, offset: Offset(0, 2.5), blurRadius: 1)]);

class Blob extends StatelessWidget {
  final Color color; final double size;
  const Blob(this.color, this.size, {super.key});
  @override
  Widget build(BuildContext c) => Container(width: size, height: size, decoration: BoxDecoration(color: color, shape: BoxShape.circle));
}

/// Light kid-friendly vector background: soft pastel blobs and sparkles drawn once (never repaints), zero image weight.
class PatternBg extends StatelessWidget {
  final Widget child; const PatternBg({super.key, required this.child});
  @override
  Widget build(BuildContext c) => Stack(children: [Positioned.fill(child: CustomPaint(painter: _PatternPainter())), child]);
}

class _PatternPainter extends CustomPainter {
  @override
  void paint(Canvas cv, Size s) {
    void blob(double x, double y, double r, Color col, double o) => cv.drawCircle(Offset(x * s.width, y * s.height), r, Paint()..color = col.withOpacity(o));
    blob(0.06, 0.06, 90, coral, .07); blob(0.94, 0.14, 60, sun, .10);
    blob(0.10, 0.85, 70, sky, .07); blob(0.92, 0.92, 100, teal, .07);
    blob(0.80, 0.55, 36, const Color(0xFF9B6BFF), .06);
    final p = Paint()..color = ink.withOpacity(.05)..strokeWidth = 3..strokeCap = StrokeCap.round;
    for (var i = 0; i < 14; i++) { // tiny sparkles on a fixed deterministic grid
      final x = ((i * 197) % 100) / 100 * s.width, y = ((i * 331) % 100) / 100 * s.height;
      cv.drawLine(Offset(x - 5, y), Offset(x + 5, y), p); cv.drawLine(Offset(x, y - 5), Offset(x, y + 5), p);
    }
  }
  @override
  bool shouldRepaint(_) => false;
}

class BigCard extends StatelessWidget {
  final IconData emoji; final String title, sub; final Color color; final VoidCallback onTap;
  const BigCard(this.emoji, this.title, this.sub, this.color, this.onTap, {super.key});
  @override
  Widget build(BuildContext c) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: DepthCard(
          color: color, radius: BorderRadius.circular(28), onTap: onTap, padding: const EdgeInsets.all(18),
          child: Row(children: [
            Container(width: 64, height: 64, decoration: const BoxDecoration(color: Colors.white24, shape: BoxShape.circle),
                alignment: Alignment.center, child: icon3d(emoji, 34, Colors.white)),
            const SizedBox(width: 16),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w800)),
              Text(sub, style: const TextStyle(color: Colors.white70, fontSize: 15)),
            ])),
            const Icon(Icons.chevron_left, color: Colors.white, size: 32),
          ]),
        ),
      );
}

// ---------------- Student ----------------
class StudentHome extends StatelessWidget {
  const StudentHome({super.key});
  @override
  Widget build(BuildContext c) => Scaffold(
        appBar: AppBar(title: Text('أهلاً يا ${store.kid.name.split(' ').first} 👋'), actions: [logoutButton(c)]),
        body: PatternBg(child: ListenableBuilder(
          listenable: store,
          builder: (c, _) => Align(alignment: Alignment.topCenter, child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 720), child: ListView(padding: const EdgeInsets.all(16), children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(color: sun, borderRadius: BorderRadius.circular(28)),
              child: Row(children: [
                const Icon(Icons.star_rounded, size: 44, color: Colors.white),
                const SizedBox(width: 12),
                Text('${store.stars} نجمة', style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w900)),
              ]),
            ),
            const SizedBox(height: 10),
            GridView.count(
              crossAxisCount: (MediaQuery.of(c).size.width / 300).floor().clamp(2, 4), shrinkWrap: true, physics: const NeverScrollableScrollPhysics(), mainAxisSpacing: 12, crossAxisSpacing: 12,
              children: [
                DepthCard(
                  color: coral, radius: BorderRadius.circular(28), padding: EdgeInsets.zero,
                  onTap: () => Navigator.push(c, MaterialPageRoute(builder: (_) => const BoardViewPage())),
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                    icon3d(Icons.draw_rounded, 58, Colors.white),
                    const Text('السبورة', style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800)),
                  ]),
                ),
                for (final s in store.subjects)
                  DepthCard(
                    color: s.color, radius: BorderRadius.circular(28), padding: EdgeInsets.zero,
                    onTap: () => Navigator.push(c, MaterialPageRoute(builder: (_) => QuizPage(s))),
                    child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      icon3d(s.icon, 58, Colors.white),
                      Text(s.name, style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800)),
                    ]),
                  ),
              ],
            ),
          ]))),
        )),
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
        Row(mainAxisSize: MainAxisSize.min, children: [for (var k = 0; k < 3; k++) Icon(k < stars ? Icons.star_rounded : Icons.star_border_rounded, size: 56, color: sun)]),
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
      appBar: AppBar(title: const Text('ولي الأمر'), actions: [logoutButton(c)]),
      body: PatternBg(child: ListenableBuilder(listenable: store, builder: (c, _) {
        final s = store.kid;
        final b = store.balance(s);
        final v = store.visitOrNull(s);
        return Align(alignment: Alignment.topCenter, child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 720), child: ListView(padding: const EdgeInsets.all(16), children: [
          Wrap(spacing: 8, children: [for (final k in store.students) ChoiceChip(label: Text(k.name.split(' ').first), selected: k.id == s.id, onSelected: (_) => store.pickKid(k))]),
          Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Text('${s.name} • ${s.className}', style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900))),
          if (v != null) _tile(Icons.directions_car_rounded, 'أستاذة أمل', store.tripText(v), store.tripColor(v),
              onTap: () => Navigator.push(c, MaterialPageRoute(builder: (_) => VisitMapPage(s.id, s.name)))),
          _tile(Icons.menu_book_rounded, 'حصة النهارده', 'حرف الباء + العدد ٣ • ٤:٠٠ م', sky),
          _tile(Icons.star_rounded, 'النجوم', '${store.stars} نجمة', sun, dark: true),
          _tile(b.state == 'late' ? Icons.payments_rounded : Icons.celebration_rounded, 'الاشتراك الشهري ${egp(b.monthly)}', b.state == 'late' ? 'متأخر ${b.lateMonths == 1 ? 'شهر' : '${b.lateMonths} شهور'} • المتبقي ${egp(b.remaining)}' : 'مسدّد • القادم ${b.nextDue.day} ${monthNames[b.nextDue.month - 1]}', b.state == 'late' ? coral : teal),
        ])));
      })),
    );
  }
  Widget _tile(IconData e, String t, String v, Color col, {bool dark = false, VoidCallback? onTap}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: DepthCard(
          color: col, onTap: onTap, padding: const EdgeInsets.all(18),
          child: Row(children: [
            icon3d(e, 40, dark ? ink : Colors.white), const SizedBox(width: 14),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(t, style: TextStyle(color: dark ? ink : Colors.white70, fontSize: 15)),
              Text(v, style: TextStyle(color: dark ? ink : Colors.white, fontSize: 22, fontWeight: FontWeight.w800)),
            ])),
          ]),
        ),
      );
}

// ---------------- Admin ----------------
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
    final st = switch (b.state) { 'late' => ('متأخر ${b.lateMonths == 1 ? 'شهر' : '${b.lateMonths} شهور'}', coral), 'soon' => ('قرب الموعد', sun), _ => ('مسدّد', teal) };
    return Card(
      color: Colors.white, margin: const EdgeInsets.symmetric(vertical: 6),
      child: ListTile(
        contentPadding: const EdgeInsets.all(14),
        title: Text(s.name, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
        subtitle: Text('اشتراك ${egp(b.monthly)} شهرياً\nالموعد القادم ${b.nextDue.day} ${monthNames[b.nextDue.month - 1]}\n${b.remaining > 0 ? 'متبقي ${egp(b.remaining)}' : (b.remaining < 0 ? 'مدفوع مقدماً ${egp(-b.remaining)}' : 'مفيش متبقي')}'),
        isThreeLine: true,
        trailing: Chip(label: Text(st.$1, style: TextStyle(color: b.state == 'soon' ? ink : Colors.white, fontWeight: FontWeight.w700)), backgroundColor: st.$2, side: BorderSide.none),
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
  final ctl = TextEditingController(); String method = 'cash'; String? err; bool busy = false; final token = newUuid();
  @override
  Widget build(BuildContext c) => Padding(
        padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.of(c).viewInsets.bottom + 20),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('تجديد الاشتراك: ${widget.s.name}', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
          const SizedBox(height: 12),
          TextField(
            controller: ctl, keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d{0,7}(\.\d{0,2})?'))],
            decoration: InputDecoration(labelText: 'المبلغ بالجنيه', errorText: err, filled: true, fillColor: Colors.white, border: OutlineInputBorder(borderRadius: BorderRadius.circular(18))),
            style: const TextStyle(fontSize: 26),
          ),
          const SizedBox(height: 8),
          Wrap(spacing: 8, children: [
            if (store.balance(widget.s).monthly > 0) ActionChip(label: Text('شهر واحد ${egp(store.balance(widget.s).monthly)}'), onPressed: () => setState(() => ctl.text = '${store.balance(widget.s).monthly / 100}'.replaceAll(RegExp(r'\.0$'), ''))),
            if (store.balance(widget.s).remaining > 0) ActionChip(label: Text('المتأخر ${egp(store.balance(widget.s).remaining)}'), onPressed: () => setState(() => ctl.text = '${store.balance(widget.s).remaining / 100}'.replaceAll(RegExp(r'\.0$'), ''))),
            ActionChip(avatar: const Icon(Icons.edit, size: 18), label: const Text('تعديل الاشتراك'), onPressed: () { Navigator.pop(c); showModalBottomSheet(context: c, isScrollControlled: true, backgroundColor: cream, builder: (_) => PlanSheet(widget.s)); }),
          ]),
          const SizedBox(height: 10),
          Wrap(spacing: 8, children: [
            for (final m in {'cash': 'كاش', 'wallet': 'محفظة', 'instapay': 'إنستاباي'}.entries)
              ChoiceChip(label: Text(m.value), selected: method == m.key, onSelected: (_) => setState(() => method = m.key)),
          ]),
          const SizedBox(height: 14),
          SizedBox(width: double.infinity, height: 56, child: FilledButton(
            onPressed: busy ? null : () async {
              setState(() => busy = true); // lock first: blocks double tap while the server writes
              final r = await store.addPayment(widget.s, ctl.text, method, token);
              if (r != null) { setState(() { err = r; busy = false; }); return; }
              if (c.mounted) Navigator.pop(c);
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
            trailing: IconButton(icon: const Icon(Icons.delete_outline), onPressed: () async { final ok = await showDialog<bool>(context: c, builder: (d) => AlertDialog(title: const Text('نمسح السؤال؟'), content: Text(q.prompt), actions: [TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('لا')), FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('امسح'))])); if (ok == true) await store.removeQuestion(q); }))),
        ])),
      );
}

class TeacherTrip extends StatelessWidget {
  const TeacherTrip({super.key});
  @override
  Widget build(BuildContext c) => Scaffold(
        appBar: AppBar(title: const Text('زيارات النهارده')),
        floatingActionButton: FloatingActionButton.extended(
          icon: const Icon(Icons.add), label: const Text('زيارة'),
          onPressed: () async {
            final s = await showDialog<Student>(context: c, builder: (d) => SimpleDialog(title: const Text('زيارة لمين؟'), children: [
              for (final st in store.students.where((x) => store.visitOrNull(x) == null)) SimpleDialogOption(onPressed: () => Navigator.pop(d, st), child: Text(st.name, style: const TextStyle(fontSize: 20))),
              if (store.students.every((x) => store.visitOrNull(x) != null)) const SimpleDialogOption(child: Text('كل الطلاب في خط النهارده')),
            ]));
            if (s != null) {
              final err = await store.addVisit(s);
              if (err != null && c.mounted) ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(err)));
            }
          }),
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
          if (liveRoomsEnabled) LiveRoomCard(v), // paused: video provider undecided (see liveroom.dart)
          if (liveRoomsEnabled) const SizedBox(height: 12),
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
                final tripErr = await store.setTrip(v, st, zone: z);
                if (tripErr != null) { if (c.mounted) ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(tripErr))); return; }
                onTripStage(v, st); // start/stop location sharing (demo simulation or real GPS)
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
          SizedBox(width: double.infinity, height: 54, child: FilledButton(onPressed: () async {
            if (saved) return;
            final r = await store.addQuestion(subject, prompt.text, opts.map((e) => e.text).toList(), correct);
            if (r != null) { setState(() => err = r); return; }
            saved = true; if (c.mounted) Navigator.pop(c);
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
          for (final s in store.students) Card(color: Colors.white, child: ListTile(
            leading: const Icon(Icons.face_rounded, size: 36, color: coral),
            title: Text(s.name, style: const TextStyle(fontWeight: FontWeight.w800)), subtitle: Text(s.className),
            trailing: PopupMenuButton<String>(tooltip: 'كود دخول', icon: const Icon(Icons.key_rounded),
              onSelected: (k) => _code(c, s, k),
              itemBuilder: (_) => const [PopupMenuItem(value: 'parent', child: Text('كود ولي الأمر')), PopupMenuItem(value: 'student', child: Text('كود الطالب'))]),
          )),
        ])),
      );
  /// The code shows exactly once; Miss Amal reads it to the parent face to face.
  Future<void> _code(BuildContext c, Student s, String kind) async {
    final (code, err) = await store.createCode(s, kind);
    if (!c.mounted) return;
    if (err != null) { ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(err))); return; }
    await showDialog(context: c, builder: (d) => AlertDialog(
      title: Text(kind == 'parent' ? 'كود ولي أمر ${s.name}' : 'كود الطالب ${s.name}'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        SelectableText(code ?? '', textAlign: TextAlign.center, style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w900, letterSpacing: 2)),
        const SizedBox(height: 10),
        const Text('الكود ده بيظهر مرة واحدة بس. اكتبيه دلوقتي، وهو صالح ٧ أيام.'),
      ]),
      actions: [FilledButton(onPressed: () => Navigator.pop(d), child: const Text('تمام'))]));
  }
}

class AddStudentSheet extends StatefulWidget {
  const AddStudentSheet({super.key});
  @override
  State<AddStudentSheet> createState() => _AddStudentSheetState();
}

class _AddStudentSheetState extends State<AddStudentSheet> {
  bool saved = false; final name = TextEditingController(); String cls = 'تأسيس ١'; String zone = store.zones.isEmpty ? '' : store.zones.first; String? err;
  @override
  Widget build(BuildContext c) => Padding(
        padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.of(c).viewInsets.bottom + 20),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('طالب جديد', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
          const SizedBox(height: 10),
          TextField(controller: name, maxLength: 80, decoration: _dec('اسم الطالب', err: err)),
          const SizedBox(height: 10),
          Wrap(spacing: 8, children: [for (final k in store.classes.isEmpty ? const ['تأسيس ١', 'تأسيس ٢'] : store.classes.map((e) => e.name)) ChoiceChip(label: Text(k), selected: cls == k, onSelected: (_) => setState(() => cls = k))]),
          const SizedBox(height: 8),
          Wrap(spacing: 8, children: [for (final z in store.zones) ChoiceChip(label: Text(z), selected: zone == z, onSelected: (_) => setState(() => zone = z))]),
          const SizedBox(height: 12),
          SizedBox(width: double.infinity, height: 54, child: FilledButton(onPressed: () async {
            if (saved) return;
            final r = await store.addStudent(name.text, cls, zone);
            if (r != null) { setState(() => err = r); return; }
            saved = true; if (c.mounted) Navigator.pop(c);
          }, child: const Text('حفظ', style: TextStyle(fontSize: 20)))),
        ]),
      );
}

class PlanSheet extends StatefulWidget {
  final Student s; const PlanSheet(this.s, {super.key});
  @override
  State<PlanSheet> createState() => _PlanSheetState();
}

class _PlanSheetState extends State<PlanSheet> {
  late final amt = TextEditingController(text: store.balance(widget.s).monthly == 0 ? '' : '${store.balance(widget.s).monthly ~/ 100}');
  int day = 5; String? err; bool saved = false;
  @override
  Widget build(BuildContext c) => Padding(
        padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.of(c).viewInsets.bottom + 20),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('اشتراك ${widget.s.name}', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
          const SizedBox(height: 12),
          TextField(controller: amt, keyboardType: TextInputType.number, inputFormatters: [FilteringTextInputFormatter.digitsOnly], maxLength: 6, decoration: InputDecoration(labelText: 'المبلغ الشهري بالجنيه', errorText: err, filled: true, fillColor: Colors.white, border: OutlineInputBorder(borderRadius: BorderRadius.circular(18)))),
          const Text('يوم الاستحقاق من الشهر'),
          Slider(min: 1, max: 28, divisions: 27, value: day.toDouble(), label: '$day', onChanged: (v) => setState(() => day = v.round())),
          Text('يوم $day', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          const SizedBox(height: 10),
          SizedBox(width: double.infinity, height: 54, child: FilledButton(onPressed: () async {
            if (saved) return;
            final r = await store.setPlan(widget.s, amt.text, day);
            if (r != null) { setState(() => err = r); return; }
            saved = true; if (c.mounted) Navigator.pop(c);
          }, child: const Text('حفظ الاشتراك', style: TextStyle(fontSize: 20)))),
        ]),
      );
}
