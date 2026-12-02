import 'dart:convert';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// True after Supabase.initialize succeeded in main(). Stays false in tests.
bool sbReady = false;

const sbUrl = 'https://vrqkffglczjegbyplskm.supabase.co';
const sbKey = 'sb_publishable_M2EZG_70weqmYLA_Vmjzsw_jTWG-7G4'; // publishable: safe to ship, every table is behind RLS

/// A student/parent code is 12 letters+digits; dashes, spaces and small letters are fine when typed.
String normalizeCode(String raw) => raw.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');

class ClaimResult {
  final String status; final String? email; final String? error;
  const ClaimResult(this.status, [this.email]) : error = null;
  const ClaimResult.err(this.error) : status = 'err', email = null;
}

/// Parses the claim_student_code response. Pure and testable, no network.
ClaimResult parseClaim(String body) {
  if (body.startsWith('ERR:')) {
    return switch (body) {
      'ERR:locked' => const ClaimResult.err('محاولات غلط كتير، استنى ربع ساعة وجرب تاني'),
      'ERR:not_allowed' => const ClaimResult.err('الكود ده مش لحسابك'),
      _ => const ClaimResult.err('الكود مش صح أو اتلغى أو انتهى'),
    };
  }
  try {
    final j = jsonDecode(body);
    return ClaimResult(j['status'] as String, j['email'] as String?);
  } catch (_) { return const ClaimResult.err('حصلت مشكلة، جرب تاني'); }
}

class Subject { final String id, name; final IconData icon; final Color color; const Subject(this.id, this.name, this.icon, this.color); }
class Question { final String id, subject, prompt, visual; final List<String> options; final int correct;
  const Question(this.id, this.subject, this.prompt, this.visual, this.options, this.correct); }
class Student { final String id, name, className; final String boardToken; const Student(this.id, this.name, this.className, [this.boardToken = '']); }
class Payment { final String student; final int piastres; final String method; Payment(this.student, this.piastres, this.method); }
class Account { final String email, pass, role, name; final List<String> kids; const Account(this.email, this.pass, this.role, this.name, [this.kids = const []]); }
class Visit { final String student; String trip; String? zone; Visit(this.student, this.trip); }
class Plan { final int monthly, dueDay, startY, startM; const Plan(this.monthly, this.dueDay, this.startY, this.startM); }
/// Monthly subscription state. total = everything due so far, remaining < 0 means paid ahead.
class Balance {
  final int total, paid, monthly, lateMonths; final String state; final DateTime nextDue;
  Balance(this.total, this.paid, this.monthly, this.lateMonths, this.state, this.nextDue);
  int get remaining => total - paid;
  bool get late => state == 'late';
}
const monthNames = ['يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو', 'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر'];

String egp(int piastres) {
  final p = piastres < 0 ? 0 : piastres;
  final whole = p ~/ 100, rest = p % 100;
  final s = whole.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (m) => ',');
  return rest == 0 ? '$s جنيه' : '$s.${rest.toString().padLeft(2, '0')} جنيه';
}

/// Demo in-memory store. Replaced by a Supabase-backed repository once the project exists.
class Store extends ChangeNotifier {
  final demoRooms = <String, String>{}; // demo preview: studentId -> live room link (never stored server-side)
  // Demo accounts for the preview only. The real app signs in with Supabase Auth.
  final accounts = const [
    Account('amal@demo', '1234', 'teacher', 'أستاذة أمل'),
    Account('parent@demo', '1234', 'parent', 'ولي الأمر', ['s1', 's2']),
    Account('mohamed@demo', '1234', 'student', 'محمد', ['s1']),
  ];
  Account? me;
  bool demoLogin = false; // demo preview accounts are local only and never touch the server
  int loginFails = 0; DateTime? lockUntil;
  String? login(String email, String pass) {
    if (lockUntil != null && DateTime.now().isBefore(lockUntil!)) return 'حاول بعد شوية';
    final e = email.trim().toLowerCase();
    if (e.isEmpty || pass.isEmpty) return 'اكتب الإيميل وكلمة السر';
    for (final a in accounts) {
      if (a.email == e && a.pass == pass) { me = a; loginFails = 0; kid = byId(a.kids.isEmpty ? 's1' : a.kids.first); notifyListeners(); return null; }
    }
    if (++loginFails >= 5) { lockUntil = DateTime.now().add(const Duration(seconds: 30)); loginFails = 0; }
    return 'الإيميل أو كلمة السر مش صح';
  }
  void logout() {
    if (!demoLogin && sbReady) { try { Supabase.instance.client.auth.signOut(); } catch (_) {} }
    me = null; demoLogin = false; notifyListeners();
  }

  /// Miss Amal signs in with her email. Demo accounts (@demo) stay local for the preview.
  Future<String?> loginEmail(String email, String pass) async {
    if (email.trim().toLowerCase().endsWith('@demo')) {
      final r = login(email, pass);
      if (r == null) demoLogin = true;
      return r;
    }
    if (!sbReady) return 'السيرفر مش جاهز، جرب تاني';
    if (email.trim().isEmpty || pass.isEmpty) return 'اكتب الإيميل وكلمة السر';
    try {
      await Supabase.instance.client.auth.signInWithPassword(email: email.trim().toLowerCase(), password: pass);
      return _loadMe();
    } on AuthException catch (e) {
      return e.message.contains('Invalid login') ? 'الإيميل أو كلمة السر مش صح' : 'مش قادر أوصل للسيرفر، جرب تاني';
    } catch (_) { return 'مش قادر أوصل للسيرفر، جرب تاني'; }
  }

  /// Parents and kids sign in with the code Miss Amal gave them. The code IS the password:
  /// the database turns it into a shadow account and hands back its derived email.
  Future<String?> loginWithCode(String raw) async {
    final norm = normalizeCode(raw);
    if (norm.length != 12) return 'الكود ١٢ حرف ورقم زي XXXX-XXXX-XXXX';
    if (!sbReady) return 'السيرفر مش جاهز، جرب تاني';
    final String body;
    try {
      body = await Supabase.instance.client.rpc('claim_student_code', params: {'p_code': raw}) as String;
    } catch (_) { return 'النت مش شغال أو السيرفر مش متاح، جرب تاني'; }
    final r = parseClaim(body);
    if (r.error != null) return r.error;
    if (r.status == 'login') {
      try {
        await Supabase.instance.client.auth.signInWithPassword(email: r.email!, password: norm);
      } catch (_) { return 'حصلت مشكلة في الدخول، جرب تاني'; }
    }
    return _loadMe();
  }

  /// After a real sign-in: who is this, and which kids can they see (RLS decides).
  Future<String?> _loadMe() async {
    final u = Supabase.instance.client.auth.currentUser;
    if (u == null) return 'حصلت مشكلة في الدخول، جرب تاني';
    try {
      final p = await Supabase.instance.client.from('profiles').select('role, full_name').eq('id', u.id).single();
      me = Account(u.email ?? '', '', p['role'] as String, (p['full_name'] as String?) ?? '');
      final rows = await Supabase.instance.client.from('students').select('id, full_name, board_token') as List;
      final list = [for (final r in rows) Student(r['id'] as String, (r['full_name'] as String?) ?? '', '', (r['board_token'] as String?) ?? '')];
      if (list.isNotEmpty) {
        students..clear()..addAll(list); kid = list.first;
        route.clear(); // demo visits reference demo student ids; real accounts start with an empty route
      }
      notifyListeners();
      return null;
    } catch (_) { return 'حصلت مشكلة في تحميل حسابك، جرب تاني'; }
  }

  int stars = 12;
  String bus = 'on_way';
  final subjects = const [
    Subject('ar', 'حروفي', Icons.abc_rounded, Color(0xFFFF6F59)),
    Subject('num', 'أرقامي', Icons.numbers_rounded, Color(0xFF1FB5A8)),
    Subject('col', 'ألواني', Icons.palette_rounded, Color(0xFF5B8DEF)),
    Subject('ani', 'حيواناتي', Icons.pets_rounded, Color(0xFF9B6BFF)),
  ];
  final List<Question> questions = [
    const Question('1', 'ar', 'أي حرف يبدأ به "بطة"؟', '🦆', ['ب', 'ت', 'م'], 0),
    const Question('2', 'ar', 'أي حرف يبدأ به "قمر"؟', '🌙', ['ك', 'ق', 'ف'], 1),
    const Question('3', 'num', 'كام تفاحة؟', '🍎🍎🍎', ['٢', '٣', '٤'], 1),
    const Question('4', 'num', 'كام نجمة؟', '⭐⭐⭐⭐⭐', ['٤', '٦', '٥'], 2),
    const Question('5', 'col', 'ما لون الشمس؟', '☀️', ['أصفر', 'أزرق', 'أخضر'], 0),
    const Question('6', 'ani', 'مين بيقول ميو؟', '🐱', ['كلب', 'قطة', 'بقرة'], 1),
  ];
  final students = <Student>[Student('s1', 'محمد أحمد', 'تأسيس ١'), Student('s2', 'أحمد سامي', 'تأسيس ١'), Student('s3', 'منى خالد', 'تأسيس ٢')];
  Student kid = const Student('s1', 'محمد أحمد', 'تأسيس ١');
  static final _t = DateTime.now();
  static Plan _p(int m, int back) { final d = DateTime(_t.year, _t.month - back); return Plan(m, 5, d.year, d.month); }
  final Map<String, Plan> plans = {'s1': _p(40000, 3), 's2': _p(40000, 3), 's3': _p(50000, 0)};
  final List<Payment> payments = [Payment('s1', 80000, 'cash'), Payment('s2', 120000, 'wallet')];
  final List<String> audit = ['تسجيل 800 جنيه كاش: محمد أحمد', 'تسجيل 1,200 جنيه محفظة: أحمد سامي'];

  /// Every 12 hours (same for all devices: epoch/12h) the kid gets a fresh set: generated number questions
  /// plus a rotated pick from the teacher's bank. No server, no API, works offline.
  static int get window => DateTime.now().toUtc().millisecondsSinceEpoch ~/ (12 * 3600 * 1000);
  List<Question> questionsFor(Subject s, {int? win}) {
    final w = win ?? window;
    final bank = questions.where((q) => q.subject == s.id).toList();
    final r = _Rng(w * 31 + s.id.hashCode);
    final out = <Question>[];
    final pool = [...bank];
    for (var i = pool.length - 1; i > 0; i--) { final j = r.next(i + 1); final t = pool[i]; pool[i] = pool[j]; pool[j] = t; }
    out.addAll(pool.take(5));
    if (s.id == 'num') {
      const ar = ['٠', '١', '٢', '٣', '٤', '٥', '٦', '٧', '٨', '٩', '١٠'];
      for (var k = 0; k < 4; k++) {
        final n = 1 + r.next(9); final opts = <int>{n};
        while (opts.length < 3) { opts.add(1 + r.next(10)); }
        final l = opts.toList()..shuffle(_Shuf(r));
        const em = ['🍎', '⭐', '🎈', '🐟'];
        out.add(Question('g$w-$k', 'num', 'كام عدد؟', em[r.next(4)] * n, l.map((e) => ar[e]).toList(), l.indexOf(n)));
      }
    }
    return out;
  }
  void pickKid(Student k) { kid = k; notifyListeners(); }
  void addStars(int n) { stars += n; notifyListeners(); }
  int _seq = 100;
  String? addQuestion(String subject, String prompt, List<String> opts, int correct) {
    if (correct < 0 || correct >= opts.length || opts[correct].trim().isEmpty) return 'اختار الإجابة الصحيحة';
    final right = opts[correct].trim();
    final o = opts.map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
    if (prompt.trim().length < 3) return 'اكتب نص السؤال';
    if (prompt.trim().length > 300 || o.any((e) => e.length > 80)) return 'النص طويل جدا';
    if (o.length < 2) return 'اكتب اختيارين على الأقل';
    if (o.toSet().length != o.length) return 'الاختيارات مكررة';
    questions.add(Question('q${_seq++}', subject, prompt.trim(), '❓', o, o.indexOf(right)));
    audit.add('إضافة سؤال: ${prompt.trim()}');
    notifyListeners();
    return null;
  }
  String? addStudent(String name, String cls, String zone) {
    final n = name.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (n.length < 2) return 'اكتب اسم الطالب';
    if (n.length > 80) return 'الاسم طويل جدا';
    if (students.any((x) => x.name == n)) return 'الاسم موجود بالفعل';
    students.add(Student('s${_seq++}', n, cls));
    audit.add('إضافة طالب: $n ($zone)');
    notifyListeners();
    return null;
  }
  void removeQuestion(Question q) { questions.remove(q); audit.add('حذف سؤال: ${q.prompt}'); notifyListeners(); }
  Balance balance(Student s, {DateTime? now}) {
    final n = now ?? DateTime.now(); final p = plans[s.id];
    final paid = payments.where((x) => x.student == s.id).fold<int>(0, (a, x) => a + x.piastres);
    if (p == null || p.monthly <= 0) return Balance(0, paid, 0, 0, 'ok', n);
    var months = (n.year * 12 + n.month) - (p.startY * 12 + p.startM) + (n.day >= p.dueDay ? 1 : 0);
    if (months < 0) months = 0;
    final total = months * p.monthly, rem = total - paid;
    final covered = paid ~/ p.monthly < 0 ? 0 : paid ~/ p.monthly;
    final due = DateTime(p.startY, p.startM + covered, p.dueDay);
    final lateM = rem > 0 ? (rem + p.monthly - 1) ~/ p.monthly : 0;
    final st = rem > 0 ? 'late' : (due.difference(n).inDays <= 5 ? 'soon' : 'ok');
    return Balance(total, paid, p.monthly, lateM, st, due);
  }
  String? setPlan(Student s, String rawEgp, int dueDay) {
    final m = RegExp(r'^(\d{1,6})$').firstMatch(rawEgp.trim());
    if (m == null) return 'اكتب المبلغ الشهري بالجنيه (أرقام فقط)';
    final v = int.parse(m.group(1)!);
    if (v <= 0 || v > 100000) return 'المبلغ غير منطقي';
    if (dueDay < 1 || dueDay > 28) return 'يوم الاستحقاق من ١ إلى ٢٨';
    final old = plans[s.id]; final t = DateTime.now();
    plans[s.id] = Plan(v * 100, dueDay, old?.startY ?? t.year, old?.startM ?? t.month);
    audit.add('اشتراك ${s.name}: ${egp(v * 100)} شهرياً، يوم $dueDay');
    notifyListeners();
    return null;
  }
  /// Returns an error message in Arabic, or null on success. Amount parsed exactly into piastres.
  final Set<String> _paid = {};
  String? addPayment(Student s, String raw, String method, [String token = '']) {
    if (token.isNotEmpty && _paid.contains(token)) return null; // double tap: already recorded
    final t = raw.trim();
    if (t.isEmpty) return 'اكتب المبلغ';
    final m = RegExp(r'^(\d{1,7})(?:\.(\d{1,2}))?$').firstMatch(t);
    if (m == null) return 'مبلغ غير صحيح';
    final p = int.parse(m.group(1)!) * 100 + int.parse((m.group(2) ?? '').padRight(2, '0'));
    if (p <= 0) return 'المبلغ لازم يكون أكبر من صفر';
    final bl = balance(s); final cap = (bl.remaining > 0 ? bl.remaining : 0) + 3 * bl.monthly; // up to 3 months ahead
    if (bl.monthly == 0) return 'حدد الاشتراك الشهري الأول';
    if (p > cap) return 'المبلغ أكبر من المسموح (${egp(cap)})';
    if (token.isNotEmpty) _paid.add(token);
    payments.add(Payment(s.id, p, method));
    audit.add('تسجيل ${egp(p)} ${{'cash': 'كاش', 'wallet': 'محفظة', 'instapay': 'إنستاباي'}[method]}: ${s.name}');
    notifyListeners();
    return null;
  }
  // Teacher trip to the student's home. Stages set by tapping (step 1), GPS later (step 2).
  static const stages = ['scheduled', 'on_way', 'approaching', 'near', 'below', 'arrived', 'started', 'finished'];
  static const stageLabel = {
    'scheduled': 'مجدولة', 'on_way': 'في الطريق', 'approaching': 'تقترب', 'near': 'قربت توصل',
    'below': 'تحت البيت', 'arrived': 'وصلت', 'started': 'الحصة بدأت', 'finished': 'الحصة خلصت',
  };
  final zones = const ['سيجر', 'الشون', 'الجمهورية', 'المحطة', 'الأوقاف'];
  static const mapCenter = (30.9704, 31.1669); // El-Mahalla El-Kubra, approx. center, for the OSM map
  String teacherName = 'أستاذة أمل';
  // Today's route, in the order Miss Amal sets (she can reorder during the day).
  final List<Visit> route = [Visit('s1', 'on_way'), Visit('s2', 'scheduled'), Visit('s3', 'scheduled')];
  Visit visitOf(Student s) => route.firstWhere((v) => v.student == s.id);
  Student byId(String id) => students.firstWhere((x) => x.id == id);
  void reorder(int a, int b) { if (b > a) b--; route.insert(b, route.removeAt(a)); audit.add('تغيير ترتيب الزيارات'); notifyListeners(); }
  void setTrip(Visit v, String st, {String? zone}) {
    if (v.trip == 'finished' || v.trip == st) return; // no repeat taps
    v.trip = st; v.zone = st == 'approaching' ? zone : null;
    audit.add('${byId(v.student).name}: ${stageLabel[st]}${v.zone != null ? ' (${v.zone})' : ''}');
    if (st == 'finished') { // next parent sees "on the way"
      final n = route.indexOf(v) + 1;
      if (n < route.length && route[n].trip == 'scheduled') route[n].trip = 'on_way';
    }
    notifyListeners();
  }
  String tripText(Visit v) {
    final t = teacherName;
    switch (v.trip) {
      case 'scheduled': return 'دور ${byId(v.student).name} لسه مجاء. هنبلغكم لما $t تتحرك';
      case 'on_way': return '$t في الطريق إليكم';
      case 'approaching': return '$t تقترب${v.zone != null ? ' في منطقة ${v.zone}' : ''}';
      case 'near': return '$t قربت توصل';
      case 'below': return '$t تحت البيت';
      case 'arrived': return '$t وصلت وداخلة على البيت';
      case 'started': return 'الحصة بدأت مع $t';
      default: return 'الحصة خلصت. شكراً لكم';
    }
  }
  Color tripColor(Visit v) => v.trip == 'scheduled' ? Colors.grey : (v.trip == 'finished' ? const Color(0xFF1FB5A8) : const Color(0xFF5B8DEF));
}

final store = Store();

class _Rng { int _s; _Rng(int seed) : _s = seed & 0x7fffffff; int next(int n) { _s = (_s * 1103515245 + 12345) & 0x7fffffff; return (_s >> 8) % n; } }
class _Shuf implements Random { final _Rng r; _Shuf(this.r); @override int nextInt(int max) => r.next(max); @override bool nextBool() => r.next(2) == 1; @override double nextDouble() => r.next(1000) / 1000; }
