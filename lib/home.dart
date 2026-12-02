import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'main.dart';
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
        const Positioned(top: 62, left: 0, right: 0, child: Center(child: Text('🌱', style: TextStyle(fontSize: 54)))),
        const Positioned(bottom: 26, right: 34, child: Text('🧒', style: TextStyle(fontSize: 46))),
        const Positioned(bottom: 26, left: 34, child: Text('👧', style: TextStyle(fontSize: 46))),
        const Positioned(bottom: 18, left: 0, right: 0, child: Center(child: Text('🏠', style: TextStyle(fontSize: 56)))),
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

class _LoginPageState extends State<LoginPage> {
  final email = TextEditingController(), pass = TextEditingController();
  final voice = WelcomeVoice(); String? err; bool hide = true, busy = false;
  @override
  void initState() { super.initState(); WidgetsBinding.instance.addPostFrameCallback((_) => voice.play()); }
  @override
  void dispose() { voice.dispose(); email.dispose(); pass.dispose(); super.dispose(); }
  void go() {
    if (busy) return;
    final r = store.login(email.text, pass.text);
    if (r != null) { setState(() => err = r); return; }
    busy = true; voice.toggleMute();
    Navigator.of(context).pushAndRemoveUntil(MaterialPageRoute(builder: (_) => const RoleHome()), (_) => false);
  }
  @override
  Widget build(BuildContext c) => Scaffold(
        body: SafeArea(child: ListView(padding: EdgeInsets.zero, children: [
          const HeroArt(),
          Padding(padding: const EdgeInsets.fromLTRB(22, 6, 22, 22), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Text('أهلاً بيك في الأمل', textAlign: TextAlign.center, style: TextStyle(fontSize: 34, fontWeight: FontWeight.w900, color: coral)),
            const SizedBox(height: 4),
            const Text('مدرسة ميس أمل: نتعلم ونلعب ونكبر في بيتنا', textAlign: TextAlign.center, style: TextStyle(fontSize: 17, color: ink)),
            const SizedBox(height: 12),
            ListenableBuilder(listenable: voice, builder: (c, _) => Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: voice.blocked ? sun : teal, foregroundColor: voice.blocked ? ink : Colors.white, padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12)),
                onPressed: () => voice.play(user: true), icon: Icon(voice.playing ? Icons.graphic_eq : Icons.volume_up_rounded),
                label: Text(voice.blocked ? 'اضغط عشان تسمع ترحيب ميس أمل' : (voice.playing ? 'ميس أمل بتتكلم...' : 'اسمع الترحيب من جديد'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
              ),
              const SizedBox(width: 8),
              IconButton.filledTonal(tooltip: voice.muted ? 'تشغيل الصوت' : 'كتم الصوت', onPressed: voice.toggleMute, icon: Icon(voice.muted ? Icons.volume_off_rounded : Icons.volume_up_outlined)),
            ])),
            const SizedBox(height: 18),
            TextField(controller: email, keyboardType: TextInputType.emailAddress, textDirection: TextDirection.ltr, autofillHints: const [AutofillHints.email], decoration: _fld('الإيميل', Icons.mail_outline)),
            const SizedBox(height: 12),
            TextField(controller: pass, obscureText: hide, textDirection: TextDirection.ltr, onSubmitted: (_) => go(), decoration: _fld('كلمة السر', Icons.lock_outline).copyWith(suffixIcon: IconButton(icon: Icon(hide ? Icons.visibility_off : Icons.visibility), onPressed: () => setState(() => hide = !hide)), errorText: err)),
            const SizedBox(height: 16),
            SizedBox(height: 58, child: FilledButton(style: FilledButton.styleFrom(backgroundColor: coral, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22))), onPressed: go, child: const Text('دخول', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900)))),
            const SizedBox(height: 14),
            Container(padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: const Color(0xFFFFF0C2), borderRadius: BorderRadius.circular(18)),
              child: const Text('نسخة تجريبية: جرّب amal@demo أو parent@demo أو mohamed@demo وكلمة السر 1234. الحسابات الحقيقية تنعمل من ميس أمل فقط.', style: TextStyle(fontSize: 13.5, color: ink))),
          ])),
        ])),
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
        body: SafeArea(child: ListenableBuilder(listenable: store, builder: (c, _) {
          final done = store.route.where((v) => v.trip == 'finished').length;
          final next = store.route.where((v) => v.trip != 'finished').cast<Visit?>().firstWhere((_) => true, orElse: () => null);
          final late = store.students.where((s) => store.balance(s).remaining > 0).length;
          final hour = DateTime.now().hour;
          return ListView(padding: const EdgeInsets.all(18), children: [
            Row(children: [
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(hour < 12 ? 'صباح الخير يا ميس أمل ☀️' : 'مساء الخير يا ميس أمل 🌙', style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w900, color: ink)),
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
              _stat('👦', '${store.students.length}', 'طالب', teal), const SizedBox(width: 10),
              _stat('💰', '$late', 'عليهم متبقي', sun, dark: true), const SizedBox(width: 10),
              _stat('❓', '${store.questions.length}', 'سؤال', sky),
            ]),
            const SizedBox(height: 14),
            GridView.count(crossAxisCount: 2, shrinkWrap: true, physics: const NeverScrollableScrollPhysics(), mainAxisSpacing: 12, crossAxisSpacing: 12, childAspectRatio: 1.15, children: [
              _tile(c, '🚗', 'كل الزيارات', 'ترتيب وحالة', coral, const TeacherTrip()),
              _tile(c, '👦', 'الطلاب', 'إضافة وعرض', teal, const StudentsPage()),
              _tile(c, '💰', 'المصاريف', 'مدفوع ومتبقي', sky, const FeesPage()),
              _tile(c, '❓', 'بنك الأسئلة', 'أسئلة الأطفال', const Color(0xFF9B6BFF), const QuestionsPage()),
            ]),
          ]);
        })),
      );
  Widget _stat(String e, String n, String l, Color col, {bool dark = false}) => Expanded(child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14), decoration: BoxDecoration(color: col, borderRadius: BorderRadius.circular(22)),
        child: Column(children: [Text(e, style: const TextStyle(fontSize: 26)), Text(n, style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900, color: dark ? ink : Colors.white)), Text(l, style: TextStyle(fontSize: 13, color: dark ? ink : Colors.white70))])));
  Widget _tile(BuildContext c, String e, String t, String sub, Color col, Widget page) => Material(color: col, borderRadius: BorderRadius.circular(26), child: InkWell(
        borderRadius: BorderRadius.circular(26), onTap: () => Navigator.push(c, MaterialPageRoute(builder: (_) => page)),
        child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Text(e, style: const TextStyle(fontSize: 42)),
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(t, style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w900)), Text(sub, style: const TextStyle(color: Colors.white70, fontSize: 13))]),
        ]))));
}
