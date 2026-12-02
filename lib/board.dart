import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show PointMode;
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'home.dart';
import 'main.dart';
import 'store.dart';

/// Live whiteboard: the teacher draws, the selected student's phone shows it in real time.
/// Transport: Supabase Realtime broadcast on a secret per-student channel `board:<token>`.
/// The token lives in students.board_token, readable only by the teacher and that student (RLS),
/// so nobody else can join the channel. Nothing is recorded: strokes are ephemeral messages.
/// Free-plan budget: 100 messages/sec and 2M/month; strokes go out in batches of up to 6 points
/// (or every 120ms), so a full lesson stays far inside the limits.
/// Toolbar: pen, eraser, colors, widths, Arabic text tool (font + size), and local
/// ready-made templates (tracing letters/numbers/shapes/drawings) - all drawn in code, no paid assets.

double _rnd(double v) => double.parse(v.toStringAsFixed(4));

/// One segment of one stroke. Pure and testable.
Map<String, dynamic> encodeSeg(int id, int color, double width, bool erase, List<Offset> pts, {bool guide = false}) => {
      'op': 's', 'i': id, 'c': color, 'w': width, 'e': erase ? 1 : 0, 'g': guide ? 1 : 0,
      'p': [for (final o in pts) ...[_rnd(o.dx), _rnd(o.dy)]],
    };
Map<String, dynamic> encodeClear() => {'op': 'c'};
Map<String, dynamic> encodeHello() => {'op': 'hi'};
Map<String, dynamic> encodeText(int id, String text, Offset pos, int color, double size, String font, bool guide) => {
      'op': 't', 'i': id, 'x': _rnd(pos.dx), 'y': _rnd(pos.dy),
      'c': color, 's': size, 'f': font, 'g': guide ? 1 : 0, 'txt': text,
    };

class Seg {
  final int id; final int color; final double width; final bool erase; final bool guide; final List<Offset> pts;
  const Seg(this.id, this.color, this.width, this.erase, this.guide, this.pts);
}
Seg? decodeSeg(Map m) {
  if (m['op'] != 's') return null;
  final p = (m['p'] as List?) ?? const [];
  final pts = <Offset>[];
  for (var i = 0; i + 1 < p.length; i += 2) {
    pts.add(Offset((p[i] as num).toDouble(), (p[i + 1] as num).toDouble()));
  }
  return Seg((m['i'] as num).toInt(), (m['c'] as num).toInt(), (m['w'] as num).toDouble(), (m['e'] as num?) == 1, (m['g'] as num?) == 1, pts);
}

/// A drawn stroke on the shared canvas. Coordinates are normalized (0..1 of canvas width).
class LiveStroke {
  int id; Color color; double width; bool erase; bool guide; List<Offset> pts;
  LiveStroke(this.id, this.color, this.width, this.erase, this.pts, [this.guide = false]);
}

/// A text item on the board. Size is logical pixels at a 400px-wide canvas; both sides scale it.
class BoardText {
  int id; String text; Offset pos; int color; double size; String font; bool guide;
  BoardText(this.id, this.text, this.pos, this.color, this.size, this.font, this.guide);
}
BoardText? decodeText(Map m) {
  if (m['op'] != 't') return null;
  final txt = (m['txt'] as String?) ?? '';
  if (txt.isEmpty || txt.length > 60) return null;
  return BoardText((m['i'] as num).toInt(), txt,
      Offset((m['x'] as num).toDouble(), (m['y'] as num).toDouble()),
      (m['c'] as num).toInt(), (m['s'] as num).toDouble(), (m['f'] as String?) ?? 'Baloo2', (m['g'] as num?) == 1);
}

/// The shared board content. Pure and testable.
class Board {
  final strokes = <LiveStroke>[];
  final texts = <BoardText>[];
  void apply(Map m) {
    if (m['op'] == 'c') { strokes.clear(); texts.clear(); return; }
    final t = decodeText(m);
    if (t != null) {
      final i = texts.indexWhere((x) => x.id == t.id);
      if (i < 0) { texts.add(t); } else { texts[i] = t; }
      return;
    }
    final s = decodeSeg(m);
    if (s == null || s.pts.isEmpty) return;
    final i = strokes.indexWhere((x) => x.id == s.id);
    if (i < 0) {
      strokes.add(LiveStroke(s.id, Color(s.color), s.width, s.erase, List.of(s.pts), s.guide));
    } else {
      strokes[i].pts.addAll(s.pts);
    }
  }
}

// ---------------------------------------------------------------------------
// Ready-made templates: tracing letters and numbers (outline text), shapes and
// simple drawings (guide strokes). All generated locally in code, no assets.
// ---------------------------------------------------------------------------

const guideGrey = 0xFF9E9E9E;
const arabicLetters = ['ا', 'ب', 'ت', 'ث', 'ج', 'ح', 'خ', 'د', 'ذ', 'ر', 'ز', 'س', 'ش', 'ص', 'ض', 'ط', 'ظ', 'ع', 'غ', 'ف', 'ق', 'ك', 'ل', 'م', 'ن', 'ه', 'و', 'ي'];
const arabicNumbers = ['٠', '١', '٢', '٣', '٤', '٥', '٦', '٧', '٨', '٩'];

List<Offset> _poly(List<List<double>> pts, [bool close = false]) => [
      for (final p in pts) Offset(p[0], p[1]),
      if (close) Offset(pts.first[0], pts.first[1]),
    ];
List<Offset> _circle(double cx, double cy, double r, [int n = 28]) => [
      for (var i = 0; i <= n; i++) Offset(cx + r * math.cos(2 * math.pi * i / n), cy + r * math.sin(2 * math.pi * i / n)),
    ];

/// Guide-stroke point lists for a named shape/drawing template. Pure and testable.
List<List<Offset>> templateShape(String key) => switch (key) {
      'دائرة' => [_circle(0.5, 0.375, 0.22)],
      'مربع' => [_poly([[0.35, 0.2], [0.65, 0.2], [0.65, 0.5], [0.35, 0.5]], true)],
      'مثلث' => [_poly([[0.5, 0.15], [0.7, 0.55], [0.3, 0.55]], true)],
      'نجمة' => [[
          for (var i = 0; i <= 10; i++)
            Offset(0.5 + (i.isEven ? 0.22 : 0.09) * math.cos(-math.pi / 2 + math.pi * i / 5),
                   0.375 + (i.isEven ? 0.22 : 0.09) * math.sin(-math.pi / 2 + math.pi * i / 5)),
        ]],
      'قلب' => [[
          for (var i = 0; i <= 40; i++)
            Offset(0.5 + 0.014 * 16 * math.pow(math.sin(i / 40 * 2 * math.pi), 3),
                   0.4 - 0.014 * (13 * math.cos(i / 40 * 2 * math.pi) - 5 * math.cos(2 * i / 40 * 2 * math.pi) - 2 * math.cos(3 * i / 40 * 2 * math.pi) - math.cos(4 * i / 40 * 2 * math.pi))),
        ]],
      'شمس' => [
          _circle(0.5, 0.375, 0.14),
          for (var i = 0; i < 8; i++)
            _poly([[0.5 + 0.19 * math.cos(math.pi * i / 4), 0.375 + 0.19 * math.sin(math.pi * i / 4)],
                   [0.5 + 0.26 * math.cos(math.pi * i / 4), 0.375 + 0.26 * math.sin(math.pi * i / 4)]]),
        ],
      'بيت' => [
          _poly([[0.35, 0.4], [0.65, 0.4], [0.65, 0.65], [0.35, 0.65]], true),
          _poly([[0.3, 0.4], [0.5, 0.2], [0.7, 0.4]]),
          _poly([[0.46, 0.65], [0.46, 0.52], [0.54, 0.52], [0.54, 0.65]]),
        ],
      'وردة' => [
          _poly([[0.5, 0.42], [0.5, 0.65]]),
          _circle(0.5, 0.32, 0.04),
          for (var i = 0; i < 5; i++)
            _circle(0.5 + 0.085 * math.cos(2 * math.pi * i / 5 - math.pi / 2), 0.32 + 0.085 * math.sin(2 * math.pi * i / 5 - math.pi / 2), 0.05),
          _poly([[0.5, 0.55], [0.43, 0.5]]),
        ],
      _ => const [],
    };

/// Messages to insert a template. Letters/numbers become outline text for tracing;
/// shapes/drawings become dashed guide strokes. Pure and testable.
List<Map<String, dynamic>> templateMsgs(String key, int startId) {
  var id = startId;
  if (arabicLetters.contains(key) || arabicNumbers.contains(key)) {
    return [encodeText(id, key, const Offset(0.5, 0.375), guideGrey, 150, 'Baloo2', true)];
  }
  return [for (final pts in templateShape(key)) encodeSeg(id++, guideGrey, 3, false, pts, guide: true)];
}

// ---------------------------------------------------------------------------
// Transport
// ---------------------------------------------------------------------------

abstract class BoardBus {
  Stream<Map<String, dynamic>> get messages;
  Future<void> send(Map<String, dynamic> m);
  Future<void> dispose();
}

/// Demo preview: loops inside the app instance, no server, no cost.
class LocalBoardBus extends BoardBus {
  static final _all = StreamController<Map<String, dynamic>>.broadcast();
  final _ctrl = StreamController<Map<String, dynamic>>.broadcast();
  late final StreamSubscription _sub;
  late final String _room;
  LocalBoardBus(String room) : _room = room {
    _sub = _all.stream.listen((e) { if (e['_room'] == room) _ctrl.add(e); });
  }
  @override
  Stream<Map<String, dynamic>> get messages => _ctrl.stream;
  @override
  Future<void> send(Map<String, dynamic> m) async { _all.add({...m, '_room': _room}); }
  @override
  Future<void> dispose() async { await _sub.cancel(); await _ctrl.close(); }
}

/// Real: Supabase Realtime broadcast on the student's secret channel.
class SupaBoardBus extends BoardBus {
  final _ctrl = StreamController<Map<String, dynamic>>.broadcast();
  final RealtimeChannel _ch;
  SupaBoardBus(String token) : _ch = Supabase.instance.client.channel('board:$token') {
    _ch.onBroadcast(event: 'b', callback: (p) => _ctrl.add(Map<String, dynamic>.from(p)));
    _ch.subscribe();
  }
  @override
  Stream<Map<String, dynamic>> get messages => _ctrl.stream;
  @override
  Future<void> send(Map<String, dynamic> m) async { await _ch.sendBroadcastMessage(event: 'b', payload: m); }
  @override
  Future<void> dispose() async { await Supabase.instance.client.removeChannel(_ch); await _ctrl.close(); }
}

BoardBus boardBus(String token) => (sbReady && !store.demoLogin) ? SupaBoardBus(token) : LocalBoardBus(token);

const boardColors = [0xFF3B3B6B, 0xFFFF6F59, 0xFF1FB5A8, 0xFF5B8DEF, 0xFF9B6BFF, 0xFFF2B705];
const boardFonts = {'Baloo2': 'بالو', 'Cairo': 'القاهرة'};

// ---------------------------------------------------------------------------
// Shared painter: white canvas, dashed grey guides, solid strokes, texts.
// ---------------------------------------------------------------------------

class BoardPainter extends CustomPainter {
  BoardPainter(this.board, this.widthPx);
  final Board board; final double widthPx;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = Colors.white);
    for (final s in board.strokes) {
      final paint = Paint()
        ..color = s.erase ? Colors.white : (s.guide ? const Color(guideGrey) : s.color)
        ..strokeWidth = s.width
        ..strokeCap = StrokeCap.round
        ..style = PaintingStyle.stroke;
      final pts = [for (final p in s.pts) Offset(p.dx * widthPx, p.dy * widthPx)];
      if (pts.length == 1) { canvas.drawPoints(PointMode.points, pts, paint); continue; }
      for (var i = 0; i + 1 < pts.length; i++) {
        if (s.guide) { _dashed(canvas, pts[i], pts[i + 1], paint); } else { canvas.drawLine(pts[i], pts[i + 1], paint); }
      }
    }
    for (final t in board.texts) {
      final style = t.guide
          ? TextStyle(fontFamily: t.font, fontSize: t.size * widthPx / 400, height: 1.1, foreground: Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.6
              ..color = const Color(guideGrey))
          : TextStyle(fontFamily: t.font, fontSize: t.size * widthPx / 400, height: 1.1, color: Color(t.color), fontWeight: FontWeight.w800);
      var tp = TextPainter(text: TextSpan(text: t.text, style: style), textDirection: TextDirection.rtl)..layout();
      var k = 1.0; // auto-fit: never wider than 92% of the canvas, on any device
      if (tp.width > widthPx * 0.92) {
        k = widthPx * 0.92 / tp.width;
        final s2 = t.guide
            ? TextStyle(fontFamily: t.font, fontSize: t.size * widthPx / 400 * k, height: 1.1, foreground: Paint()
                ..style = PaintingStyle.stroke
                ..strokeWidth = 1.6
                ..color = const Color(guideGrey))
            : TextStyle(fontFamily: t.font, fontSize: t.size * widthPx / 400 * k, height: 1.1, color: Color(t.color), fontWeight: FontWeight.w800);
        tp = TextPainter(text: TextSpan(text: t.text, style: s2), textDirection: TextDirection.rtl)..layout();
      }
      tp.paint(canvas, Offset(t.pos.dx * widthPx - tp.width / 2, t.pos.dy * widthPx - tp.height / 2));
    }
  }
  void _dashed(Canvas canvas, Offset a, Offset b, Paint paint) {
    const dash = 8.0, gap = 6.0;
    final d = b - a; final len = d.distance; if (len == 0) return;
    final dir = d / len;
    for (double s = 0; s < len; s += dash + gap) {
      final e = math.min(s + dash, len);
      canvas.drawLine(a + dir * s, a + dir * e, paint);
    }
  }
  @override
  bool shouldRepaint(BoardPainter old) => true;
}

// ---------------------------------------------------------------------------
// Teacher side
// ---------------------------------------------------------------------------

enum Tool { pen, text }

class BoardTeacherPage extends StatefulWidget {
  const BoardTeacherPage({super.key});
  @override
  State<BoardTeacherPage> createState() => _BoardTeacherState();
}

class _BoardTeacherState extends State<BoardTeacherPage> {
  late Student student = store.students.first;
  BoardBus? bus;
  final board = Board();
  int _nextId = 1, _color = boardColors[0];
  double _width = 5;
  bool _erase = false, _live = false;
  Tool _tool = Tool.pen;
  String _font = 'Baloo2';
  double _textSize = 96;
  List<Offset> _pending = [];
  Timer? _flusher;
  StreamSubscription? _sub;

  @override
  void initState() { super.initState(); _open(); }

  void _open() {
    bus?.dispose();
    bus = boardBus(student.boardToken.isEmpty ? 'demo-${student.id}' : student.boardToken);
    _sub = bus!.messages.listen((m) { if (m['op'] == 'hi') { _resendAll(); if (mounted) setState(() => _live = true); } });
  }

  /// A student just opened their board: replay everything so they catch up.
  void _resendAll() {
    for (final s in board.strokes) { bus?.send(encodeSeg(s.id, s.color.value, s.width, s.erase, s.pts, guide: s.guide)); }
    for (final t in board.texts) { bus?.send(encodeText(t.id, t.text, t.pos, t.color, t.size, t.font, t.guide)); }
  }

  void _flush() {
    if (_pending.isEmpty) return;
    bus?.send(encodeSeg(board.strokes.last.id, _color, _width, _erase, _pending));
    _pending = [];
  }

  void _panStart(DragStartDetails d, double w) {
    final p = Offset(d.localPosition.dx / w, d.localPosition.dy / w);
    if (_tool == Tool.text) { _placeText(p); return; }
    board.strokes.add(LiveStroke(_nextId++, Color(_color), _width, _erase, [p]));
    _pending = [p];
    _flusher?.cancel();
    _flusher = Timer.periodic(const Duration(milliseconds: 120), (_) => _flush());
  }
  void _panUpdate(DragUpdateDetails d, double w) {
    if (_tool == Tool.text || board.strokes.isEmpty) return;
    final p = Offset(d.localPosition.dx / w, d.localPosition.dy / w);
    board.strokes.last.pts.add(p);
    _pending.add(p);
    if (_pending.length >= 6) _flush();
    setState(() {});
  }
  void _panEnd(DragEndDetails _) { _flusher?.cancel(); if (_tool == Tool.pen) _flush(); }

  Future<void> _placeText(Offset at) async {
    final ctrl = TextEditingController();
    String font = _font; double size = _textSize;
    final ok = await showDialog<bool>(context: context, builder: (c) => StatefulBuilder(builder: (c, setD) => AlertDialog(
      title: const Text('اكتبي على السبورة'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: ctrl, maxLength: 60, textAlign: TextAlign.right, decoration: const InputDecoration(hintText: 'اكتبي هنا…')),
        const SizedBox(height: 8),
        Row(children: [
          const Text('الخط: '), const SizedBox(width: 6),
          for (final f in boardFonts.entries)
            Padding(padding: const EdgeInsetsDirectional.only(end: 6), child: ChoiceChip(label: Text(f.value), selected: font == f.key, onSelected: (_) => setD(() => font = f.key))),
        ]),
        Row(children: [
          const Text('الحجم: '), const SizedBox(width: 6),
          for (final e in {'صغير': 48.0, 'وسط': 96.0, 'كبير': 180.0}.entries)
            Padding(padding: const EdgeInsetsDirectional.only(end: 6), child: ChoiceChip(label: Text(e.key), selected: size == e.value, onSelected: (_) => setD(() => size = e.value))),
        ]),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('إلغاء')),
        FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('حطيها')),
      ],
    )));
    final txt = ctrl.text.trim();
    if (ok != true || txt.isEmpty) return;
    setState(() { _font = font; _textSize = size; });
    final t = BoardText(_nextId++, txt, at, _color, size, font, false);
    board.texts.add(t);
    bus?.send(encodeText(t.id, t.text, t.pos, t.color, t.size, t.font, t.guide));
    setState(() {});
  }

  void _openTemplates() {
    showModalBottomSheet(context: context, isScrollControlled: true, builder: (c) => Padding(padding: const EdgeInsets.all(16), child: SingleChildScrollView(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      const Text('قوالب جاهزة', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
      const SizedBox(height: 10),
      const Text('حروف للتتبع', style: TextStyle(fontWeight: FontWeight.w800)),
      Wrap(spacing: 6, runSpacing: 6, children: [for (final l in arabicLetters) ActionChip(label: Text(l, style: const TextStyle(fontSize: 18)), onPressed: () => _insertTemplate(c, l))]),
      const SizedBox(height: 10),
      const Text('أرقام للتتبع', style: TextStyle(fontWeight: FontWeight.w800)),
      Wrap(spacing: 6, runSpacing: 6, children: [for (final n in arabicNumbers) ActionChip(label: Text(n, style: const TextStyle(fontSize: 18)), onPressed: () => _insertTemplate(c, n))]),
      const SizedBox(height: 10),
      const Text('أشكال ورسوم', style: TextStyle(fontWeight: FontWeight.w800)),
      Wrap(spacing: 6, runSpacing: 6, children: [for (final k in ['دائرة', 'مربع', 'مثلث', 'نجمة', 'قلب', 'شمس', 'بيت', 'وردة']) ActionChip(label: Text(k), onPressed: () => _insertTemplate(c, k))]),
      const SizedBox(height: 16),
    ]))));
  }

  void _insertTemplate(BuildContext sheet, String key) {
    final msgs = templateMsgs(key, _nextId);
    _nextId += msgs.length;
    for (final m in msgs) { board.apply(m); bus?.send(m); }
    Navigator.pop(sheet);
    setState(() {});
  }

  @override
  void dispose() { _flusher?.cancel(); _sub?.cancel(); bus?.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext c) {
    return Scaffold(
      appBar: AppBar(title: const Text('السبورة'), actions: [logoutButton(c)]),
      body: Align(alignment: Alignment.topCenter, child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 900), child: ListView(padding: const EdgeInsets.all(16), children: [
        Row(children: [
          Expanded(child: DropdownButtonFormField<Student>(
            initialValue: student,
            decoration: const InputDecoration(labelText: 'الطالب', border: OutlineInputBorder()),
            items: [for (final s in store.students) DropdownMenuItem(value: s, child: Text(s.name))],
            onChanged: (s) { if (s != null) setState(() { student = s; _open(); }); },
          )),
          const SizedBox(width: 10),
          Chip(avatar: Icon(_live ? Icons.wifi_rounded : Icons.wifi_off_rounded, size: 18, color: _live ? teal : Colors.grey),
            label: Text(_live ? 'الطفل بيتابع' : 'مفتوحة عندك'), backgroundColor: Colors.white),
        ]),
        const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          ChoiceChip(avatar: const Icon(Icons.draw_rounded, size: 18), label: const Text('قلم'), selected: _tool == Tool.pen && !_erase, onSelected: (_) => setState(() { _tool = Tool.pen; _erase = false; })),
          ChoiceChip(avatar: const Icon(Icons.text_fields_rounded, size: 18), label: const Text('نص'), selected: _tool == Tool.text, onSelected: (_) => setState(() { _tool = Tool.text; _erase = false; })),
          ChoiceChip(avatar: const Icon(Icons.grid_on_rounded, size: 18), label: const Text('قوالب'), selected: false, onSelected: (_) => _openTemplates()),
          ChoiceChip(avatar: const Icon(Icons.auto_fix_high_rounded, size: 18), label: const Text('ممحاة'), selected: _erase, onSelected: (_) => setState(() { _tool = Tool.pen; _erase = true; })),
          ActionChip(avatar: const Icon(Icons.delete_outline_rounded, size: 18), label: const Text('امسح الكل'),
            onPressed: () { setState(() { board.strokes.clear(); board.texts.clear(); }); bus?.send(encodeClear()); }),
        ]),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          for (final col in boardColors)
            GestureDetector(onTap: () => setState(() { _color = col; _erase = false; }),
              child: CircleAvatar(backgroundColor: Color(col), radius: 18, child: _color == col && !_erase ? const Icon(Icons.check_rounded, color: Colors.white, size: 18) : null)),
          const SizedBox(width: 6),
          ChoiceChip(label: const Text('رفيع'), selected: _width == 3, onSelected: (_) => setState(() => _width = 3)),
          ChoiceChip(label: const Text('وسط'), selected: _width == 5, onSelected: (_) => setState(() => _width = 5)),
          ChoiceChip(label: const Text('تخين'), selected: _width == 9, onSelected: (_) => setState(() => _width = 9)),
        ]),
        const SizedBox(height: 10),
        LayoutBuilder(builder: (c, cons) {
          final w = cons.maxWidth;
          return ClipRRect(borderRadius: BorderRadius.circular(20), child: Container(
            decoration: BoxDecoration(color: Colors.white, border: Border.all(color: Colors.black12), borderRadius: BorderRadius.circular(20)),
            child: AspectRatio(aspectRatio: 4 / 3, child: GestureDetector(
              onPanStart: (d) => _panStart(d, w),
              onPanUpdate: (d) => _panUpdate(d, w),
              onPanEnd: _panEnd,
              child: CustomPaint(painter: BoardPainter(board, w)),
            )),
          ));
        }),
        const SizedBox(height: 8),
        Text(_tool == Tool.text ? 'دوسي في أي مكان على السبورة عشان تكتبي' : 'اللي بتكتبيه يظهر فوراً عند الطالب المختار بس',
          style: const TextStyle(color: Colors.black45, fontSize: 13)),
      ]))),
    );
  }
}

// ---------------------------------------------------------------------------
// Student side: watch the teacher's hand live. Read-only.
// ---------------------------------------------------------------------------

class BoardViewPage extends StatefulWidget {
  const BoardViewPage({super.key});
  @override
  State<BoardViewPage> createState() => _BoardViewState();
}

class _BoardViewState extends State<BoardViewPage> {
  BoardBus? bus;
  final board = Board();
  StreamSubscription? _sub;
  DateTime _lastMsg = DateTime.fromMillisecondsSinceEpoch(0);
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    final token = store.kid.boardToken.isEmpty ? 'demo-${store.kid.id}' : store.kid.boardToken;
    bus = boardBus(token);
    _sub = bus!.messages.listen((m) {
      setState(() { board.apply(m); _lastMsg = DateTime.now(); });
    });
    bus!.send(encodeHello()); // ask the teacher to replay the board
    _ticker = Timer.periodic(const Duration(seconds: 2), (_) { if (mounted) setState(() {}); });
  }

  @override
  void dispose() { _ticker?.cancel(); _sub?.cancel(); bus?.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext c) {
    final live = DateTime.now().difference(_lastMsg).inSeconds < 6;
    return Scaffold(
      appBar: AppBar(title: const Text('سبورة أستاذة أمل')),
      body: Align(alignment: Alignment.topCenter, child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 900), child: ListView(padding: const EdgeInsets.all(16), children: [
        Chip(avatar: Icon(live ? Icons.circle : Icons.circle_outlined, size: 14, color: live ? coral : Colors.grey),
          label: Text(live ? 'أستاذة أمل بتكتب دلوقتي' : 'استني أستاذة أمل تكتب'),
          backgroundColor: Colors.white),
        const SizedBox(height: 10),
        LayoutBuilder(builder: (c, cons) {
          final w = cons.maxWidth;
          return ClipRRect(borderRadius: BorderRadius.circular(20), child: Container(
            decoration: BoxDecoration(color: Colors.white, border: Border.all(color: Colors.black12), borderRadius: BorderRadius.circular(20)),
            child: AspectRatio(aspectRatio: 4 / 3, child: CustomPaint(painter: BoardPainter(board, w))),
          ));
        }),
      ]))),
    );
  }
}
