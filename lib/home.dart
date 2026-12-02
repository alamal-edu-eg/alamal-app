import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'main.dart';
import 'board.dart';
import 'store.dart';

/// Spoken welcome. A pre-recorded Egyptian Arabic clip bundled in the app (works on any phone, no internet, no cost).
class WelcomeVoice extends ChangeNotifier {
  final _p = AudioPlayer();
  bool muted = false, playing = false, blocked = false;
  WelcomeVoice() { _p.onPlayerComplete.listen((_) { playing = false; notifyListeners(); }); }
  Future<void> play({bool user = false}) async {
    if (muted && !user) return;
    muted = false;
    try {
      await _p.stop();
      await _p.play(AssetSource('audio/welcome.mp3'));
      playing = true; blocked = false;
      Future.delayed(const Duration(milliseconds: 1800), () { // browsers may block autoplay without throwing
        if (_p.state != PlayerState.playing && _p.state != PlayerState.completed && !muted) { blocked = true; playing = false; notifyListeners(); }
      });
    } catch (_) { blocked = true; playing = false; } // browser blocked autoplay: wait for a tap
    notifyListeners();
  }
  Future<void> toggleMute() async {
    if (playing || !muted) { muted = true; playing = false; await _p.stop(); } else { await play(user: true); }
    notifyListeners();
  }
  @override
  void dispose() { _p.dispose(); super.dispose(); }
}

class HeroArt extends StatelessWidget {
  const HeroArt({super.key});
  @override
  Widget build(BuildContext c) => SizedBox(height: 250, width: double.infinity, child: Stack(children: [
        Positioned.fill(child: CustomPaint(painter: _HeroPainter())),
        const Positioned(top: 56, left: 0, right: 0, child: Center(child: Icon(Icons.eco_rounded, size: 60, color: Color(0xFF3E8E5A)))),
        const Positioned(bottom: 24, right: 34, child: Icon(Icons.face_rounded, size: 52, color: Colors.white)),
        const Positioned(bottom: 24, left: 34, child: Icon(Icons.child_care_rounded, size: 52, color: Colors.white)),
        const Positioned(bottom: 16, left: 0, right: 0, child: Center(child: Icon(Icons.home_rounded, size: 64, color: Colors.white))),
      ]));
}

class _HeroPainter extends CustomPainter {
  @override
  void paint(Canvas cv, Size s) {
    cv.drawRect(Offset.zero & s, Paint()..shader = const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFBFE9F2), Color(0xFFFFF3D6)]).createShader(Offset.zero & s));
    cv.drawCircle(Offset(s.width * .84, 46), 34, Paint()..color = sun);
    for (var i = 0; i < 12; i++) {
      final a = i * 0.5236;
      cv.drawLine(Offset(s.width * .84 + 42 * _c(a), 46 + 42 * _s(a)), Offset(s.width * .84 + 54 * _c(a), 46 + 54 * _s(a)), Paint()..color = sun..strokeWidth = 4..strokeCap = StrokeCap.round);
    }
    final cloud = Paint()..color = Colors.white;
    cv.drawOval(Rect.fromLTWH(24, 30, 80, 30), cloud); cv.drawOval(Rect.fromLTWH(50, 18, 60, 34), cloud);
    final h1 = Path()..moveTo(0, s.height * .72)..quadraticBezierTo(s.width * .3, s.height * .45, s.width * .6, s.height * .72)..quadraticBezierTo(s.width * .8, s.height * .85, s.width, s.height * .62)..lineTo(s.width, s.height)..lineTo(0, s.height)..close();
    cv.drawPath(h1, Paint()..color = const Color(0xFF7CCB8B));
    final h2 = Path()..moveTo(0, s.height * .86)..quadraticBezierTo(s.width * .5, s.height * .66, s.width, s.height * .88)..lineTo(s.width, s.height)..lineTo(0, s.height)..close();
    cv.drawPath(h2, Paint()..color = teal);
  }
  double _c(double a) => _cos(a);
  double _s(double a) => _sin(a);
  @override
  bool shouldRepaint(_) => false;
}

double _cos(double a) { double r = 1, t = 1; for (var i = 1; i < 12; i++) { t *= -a * a / ((2 * i - 1) * (2 * i)); r += t; } return r; }
double _sin(double a) { double r = a, t = a; for (var i = 1; i < 12; i++) { t *= -a * a / ((2 * i) * (2 * i + 1)); r += t; } return r; }

// ---------------- Login (single entry, no role chooser) ----------------
class LoginPage extends StatefulWidget {
  const LoginPage({super.key});
  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> with SingleTickerProviderStateMixin {
  final email = TextEditingController(), pass = TextEditingController(), code = TextEditingController();
  final voice = WelcomeVoice(); String? err; bool hide = true, busy = false, codeTab = true;
  late final anim = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100))..forward();
  @override
  void initState() { super.initState(); WidgetsBinding.instance.addPostFrameCallback((_) => voice.play()); }
  @override
  void dispose() { voice.dispose(); email.dispose(); pass.dispose(); code.dispose(); anim.dispose(); super.dispose(); }
  Future<void> go() async {
    if (busy) return;
    setState(() { busy = true; err = null; });
    final r = codeTab ? await store.loginWithCode(code.text) : await store.loginEmail(email.text, pass.text);
    if (r != null) { setState(() { busy = false; err = r; }); return; }
    voice.toggleMute();
    if (mounted) Navigator.of(context).pushAndRemoveUntil(MaterialPageRoute(builder: (_) => const RoleHome()), (_) => false);
  }
  Widget _in(int i, Widget w) { // staggered entrance: crisp one-time motion, no continuous repaint cost
    final a = CurvedAnimation(parent: anim, curve: Interval(0.12 * i, (0.5 + 0.12 * i).clamp(0.0, 1.0), curve: Curves.easeOutCubic));
    return FadeTransition(opacity: a, child: SlideTransition(position: Tween(begin: const Offset(0, 0.12), end: Offset.zero).animate(a), child: w));
  }
  @override
  Widget build(BuildContext c) => Scaffold(
        body: SafeArea(child: Align(alignment: Alignment.topCenter, child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 560), child: ListView(padding: EdgeInsets.zero, children: [
          FadeTransition(opacity: CurvedAnimation(parent: anim, curve: const Interval(0, 0.4)), child: const HeroArt()),
          Padding(padding: const EdgeInsets.fromLTRB(22, 6, 22, 22), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            _in(1, const Text('أهلاً بيك في الأمل', textAlign: TextAlign.center, style: TextStyle(fontSize: 34, fontWeight: FontWeight.w900, color: coral))),
            _in(1, const SizedBox(height: 4)),
            _in(1, const Text('مدرسة أستاذة أمل: نتعلم ونلعب ونكبر في بيتنا', textAlign: TextAlign.center, style: TextStyle(fontSize: 17, color: ink))),
            const SizedBox(height: 12),
            _in(2, ListenableBuilder(listenable: voice, builder: (c, _) => Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: voice.blocked ? sun : teal, foregroundColor: voice.blocked ? ink : Colors.white, padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12)),
                onPressed: () => voice.play(user: true), icon: Icon(voice.playing ? Icons.graphic_eq : Icons.volume_up_rounded),
                label: Text(voice.blocked ? 'اضغط عشان تسمع ترحيب أستاذة أمل' : (voice.playing ? 'أستاذة أمل بتتكلم...' : 'اسمع الترحيب من جديد'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
              ),
              const SizedBox(width: 8),
              IconButton.filledTonal(tooltip: voice.muted ? 'تشغيل الصوت' : 'كتم الصوت', onPressed: voice.toggleMute, icon: Icon(voice.muted ? Icons.volume_off_rounded : Icons.volume_up_outlined)),
            ]))),
            const SizedBox(height: 18),
            _in(3, SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: true, icon: Icon(Icons.key_rounded), label: Text('عندي كود', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800))),
                ButtonSegment(value: false, icon: Icon(Icons.mail_outline), label: Text('أستاذة أمل', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800))),
              ],
              selected: {codeTab}, onSelectionChanged: (s) => setState(() { codeTab = s.first; err = null; }),
            )),
            const SizedBox(height: 14),
            if (codeTab) ...[
              _in(4, TextField(
                controller: code, textDirection: TextDirection.ltr, textAlign: TextAlign.center, maxLength: 14,
                style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w900, letterSpacing: 3),
                textCapitalization: TextCapitalization.characters, autocorrect: false, onSubmitted: (_) => go(),
                decoration: _fld('كود الطالب من أستاذة أمل', Icons.key_rounded).copyWith(hintText: 'XXXX-XXXX-XXXX', counterText: '', errorText: err),
              )),
              const SizedBox(height: 4),
              _in(4, const Text('الكود بيتعمل لكل طالب لوحده من أستاذة أمل، وهو نفسه كلمة السر', textAlign: TextAlign.center, style: TextStyle(fontSize: 14, color: Colors.black54))),
            ] else ...[
              _in(4, TextField(controller: email, keyboardType: TextInputType.emailAddress, textDirection: TextDirection.ltr, autofillHints: const [AutofillHints.email], decoration: _fld('الإيميل', Icons.mail_outline))),
              const SizedBox(height: 12),
              _in(4, TextField(controller: pass, obscureText: hide, textDirection: TextDirection.ltr, onSubmitted: (_) => go(), decoration: _fld('كلمة السر', Icons.lock_outline).copyWith(suffixIcon: IconButton(icon: Icon(hide ? Icons.visibility_off : Icons.visibility), onPressed: () => setState(() => hide = !hide)), errorText: err))),
              const SizedBox(height: 10),
              _in(5, Container(padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: const Color(0xFFFFF0C2), borderRadius: BorderRadius.circular(18)),
                child: const Text('نسخة تجريبية: جرّب amal@demo أو parent@demo أو mohamed@demo وكلمة السر 1234. الحسابات الحقيقية تنعمل من أستاذة أمل فقط.', style: TextStyle(fontSize: 13.5, color: ink)))),
            ],
            const SizedBox(height: 16),
            _in(5, SizedBox(height: 58, child: FilledButton(style: FilledButton.styleFrom(backgroundColor: coral, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22))), onPressed: go,
              child: busy ? const SizedBox(width: 26, height: 26, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 3)) : const Text('دخول', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900))))),
          ])),
        ])))),
      );
}

InputDecoration _fld(String l, IconData i) => InputDecoration(labelText: l, prefixIcon: Icon(i), filled: true, fillColor: Colors.white, border: OutlineInputBorder(borderRadius: BorderRadius.circular(20), borderSide: BorderSide.none));

Widget logoutButton(BuildContext c) => IconButton(tooltip: 'خروج', icon: const Icon(Icons.logout_rounded), onPressed: () { store.logout(); Navigator.of(c).pushAndRemoveUntil(MaterialPageRoute(builder: (_) => const LoginPage()), (_) => false); });

/// Shows the right home for the signed-in account.
class RoleHome extends StatelessWidget {
  const RoleHome({super.key});
  @override
  Widget build(BuildContext c) {
    switch (store.me?.role) {
      case 'teacher': return const TeacherHome();
      case 'parent': return const ParentHome();
      case 'student': return const StudentHome();
      default: return const LoginPage();
    }
  }
}

// ---------------- Miss Amal's home (she manages everything) ----------------
class TeacherHome extends StatelessWidget {
  const TeacherHome({super.key});
  static const days = ['الإثنين', 'الثلاثاء', 'الأربعاء', 'الخميس', 'الجمعة', 'السبت', 'الأحد'];
  @override
  Widget build(BuildContext c) => Scaffold(
        body: SafeArea(child: PatternBg(child: ListenableBuilder(listenable: store, builder: (c, _) {
          final done = store.route.where((v) => v.trip == 'finished').length;
          final next = store.route.where((v) => v.trip != 'finished').cast<Visit?>().firstWhere((_) => true, orElse: () => null);
          final late = store.students.where((s) => store.balance(s).remaining > 0).length;
          final hour = DateTime.now().hour;
          return Align(alignment: Alignment.topCenter, child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 900), child: ListView(padding: const EdgeInsets.all(18), children: [
            Row(children: [
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(hour < 12 ? 'صباح الخير يا أستاذة أمل ☀️' : 'مساء الخير يا أستاذة أمل 🌙', style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w900, color: ink)),
                Text('النهارده ${days[DateTime.now().weekday - 1]}', style: const TextStyle(fontSize: 16, color: Colors.black54)),
              ])),
              logoutButton(c),
            ]),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(gradient: const LinearGradient(colors: [coral, Color(0xFFFF9A5B)]), borderRadius: BorderRadius.circular(30)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('زيارات النهارده: $done من ${store.route.length}', style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w900)),
                const SizedBox(height: 8),
                ClipRRect(borderRadius: BorderRadius.circular(10), child: LinearProgressIndicator(value: store.route.isEmpty ? 0 : done / store.route.length, minHeight: 12, backgroundColor: Colors.white30, color: Colors.white)),
                const SizedBox(height: 14),
                if (next != null) ...[
                  Text('الجاي: ${store.byId(next.student).name}', style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800)),
                  Text(Store.stageLabel[next.trip]!, style: const TextStyle(color: Colors.white70, fontSize: 16)),
                  const SizedBox(height: 10),
                  FilledButton(style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: coral), onPressed: () => Navigator.push(c, MaterialPageRoute(builder: (_) => VisitPage(next))), child: const Text('افتح الزيارة', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900))),
                ] else const Text('خلصتي كل زيارات النهارده 🎉', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800)),
              ]),
            ),
            const SizedBox(height: 14),
            Row(children: [
              _stat(Icons.groups_rounded, '${store.students.length}', 'طالب', teal), const SizedBox(width: 10),
              _stat(Icons.payments_rounded, '$late', 'عليهم متبقي', sun, dark: true), const SizedBox(width: 10),
              _stat(Icons.quiz_rounded, '${store.questions.length}', 'سؤال', sky),
            ]),
            const SizedBox(height: 14),
            GridView.count(crossAxisCount: (MediaQuery.of(c).size.width / 280).floor().clamp(2, 4), shrinkWrap: true, physics: const NeverScrollableScrollPhysics(), mainAxisSpacing: 12, crossAxisSpacing: 12, childAspectRatio: 1.15, children: [
              _tile(c, Icons.directions_car_rounded, 'كل الزيارات', 'ترتيب وحالة', coral, const TeacherTrip()),
              _tile(c, Icons.groups_rounded, 'الطلاب', 'إضافة وعرض', teal, const StudentsPage()),
              _tile(c, Icons.payments_rounded, 'المصاريف', 'مدفوع ومتبقي', sky, const FeesPage()),
              _tile(c, Icons.quiz_rounded, 'بنك الأسئلة', 'أسئلة الأطفال', const Color(0xFF9B6BFF), const QuestionsPage()),
              _tile(c, Icons.draw_rounded, 'السبورة', 'اكتبي للطالب لايف', const Color(0xFFF2B705), const BoardTeacherPage()),
            ]),
          ])));
        }))),
      );
  Widget _stat(IconData e, String n, String l, Color col, {bool dark = false}) => Expanded(child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14), decoration: BoxDecoration(color: col, borderRadius: BorderRadius.circular(22)),
        child: Column(children: [Icon(e, size: 30, color: dark ? ink : Colors.white), Text(n, style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900, color: dark ? ink : Colors.white)), Text(l, style: TextStyle(fontSize: 13, color: dark ? ink : Colors.white70))])));
  Widget _tile(BuildContext c, IconData e, String t, String sub, Color col, Widget page) => Material(color: col, borderRadius: BorderRadius.circular(26), child: InkWell(
        borderRadius: BorderRadius.circular(26), onTap: () => Navigator.push(c, MaterialPageRoute(builder: (_) => page)),
        child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Icon(e, size: 46, color: Colors.white),
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(t, style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w900)), Text(sub, style: const TextStyle(color: Colors.white70, fontSize: 13))]),
        ]))));
}
