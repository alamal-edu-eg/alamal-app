import 'dart:async';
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

double _rnd(double v) => double.parse(v.toStringAsFixed(4));

/// One segment of one stroke. Pure and testable.
Map<String, dynamic> encodeSeg(int id, int color, double width, bool erase, List<Offset> pts) => {
      'op': 's', 'i': id, 'c': color, 'w': width, 'e': erase ? 1 : 0,
      'p': [for (final o in pts) ...[_rnd(o.dx), _rnd(o.dy)]],
    };
Map<String, dynamic> encodeClear() => {'op': 'c'};
Map<String, dynamic> encodeHello() => {'op': 'hi'};

class Seg {
  final int id; final int color; final double width; final bool erase; final List<Offset> pts;
  const Seg(this.id, this.color, this.width, this.erase, this.pts);
}
Seg? decodeSeg(Map m) {
  if (m['op'] != 's') return null;
  final p = (m['p'] as List?) ?? const [];
  final pts = <Offset>[];
  for (var i = 0; i + 1 < p.length; i += 2) {
    pts.add(Offset((p[i] as num).toDouble(), (p[i + 1] as num).toDouble()));
  }
  return Seg((m['i'] as num).toInt(), (m['c'] as num).toInt(), (m['w'] as num).toDouble(), (m['e'] as num?) == 1, pts);
}

/// A drawn stroke on the shared canvas. Coordinates are normalized (0..1 of canvas width).
class LiveStroke {
  int id; Color color; double width; bool erase; List<Offset> pts;
  LiveStroke(this.id, this.color, this.width, this.erase, this.pts);
}

/// Applies one incoming message to the stroke list. Pure and testable.
void applyMsg(List<LiveStroke> strokes, Map m) {
  if (m['op'] == 'c') { strokes.clear(); return; }
  final s = decodeSeg(m);
  if (s == null || s.pts.isEmpty) return;
  final i = strokes.indexWhere((x) => x.id == s.id);
  if (i < 0) {
    strokes.add(LiveStroke(s.id, Color(s.color), s.width, s.erase, List.of(s.pts)));
  } else {
    strokes[i].pts.addAll(s.pts);
  }
}

/// Transport for board messages. Two implementations: Supabase (real) and local echo (demo preview).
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

class _BoardPainter extends CustomPainter {
  _BoardPainter(this.strokes, this.widthPx);
  final List<LiveStroke> strokes; final double widthPx;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = Colors.white);
    for (final s in strokes) {
      final paint = Paint()
        ..color = s.erase ? Colors.white : s.color
        ..strokeWidth = s.width
        ..strokeCap = StrokeCap.round
        ..style = PaintingStyle.stroke;
      final pts = [for (final p in s.pts) Offset(p.dx * widthPx, p.dy * widthPx)];
      if (pts.length == 1) canvas.drawPoints(PointMode.points, pts, paint);
      for (var i = 0; i + 1 < pts.length; i++) { canvas.drawLine(pts[i], pts[i + 1], paint); }
    }
  }
  @override
  bool shouldRepaint(_BoardPainter old) => true;
}

/// Teacher side: pick a student, draw, it appears live on that student's phone.
class BoardTeacherPage extends StatefulWidget {
  const BoardTeacherPage({super.key});
  @override
  State<BoardTeacherPage> createState() => _BoardTeacherState();
}

class _BoardTeacherState extends State<BoardTeacherPage> {
  late Student student = store.students.first;
  BoardBus? bus;
  final strokes = <LiveStroke>[];
  int _nextId = 1, _color = boardColors[0];
  double _width = 5;
  bool _erase = false, _live = false;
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
    for (final s in strokes) { bus?.send(encodeSeg(s.id, s.color.value, s.width, s.erase, s.pts)); }
  }

  void _flush() {
    if (_pending.isEmpty) return;
    bus?.send(encodeSeg(strokes.last.id, _color, _width, _erase, _pending));
    _pending = [];
  }

  void _panStart(DragStartDetails d, double w) {
    final p = Offset(d.localPosition.dx / w, d.localPosition.dy / w);
    strokes.add(LiveStroke(_nextId++, Color(_color), _width, _erase, [p]));
    _pending = [p];
    _flusher?.cancel();
    _flusher = Timer.periodic(const Duration(milliseconds: 120), (_) => _flush());
  }
  void _panUpdate(DragUpdateDetails d, double w) {
    final p = Offset(d.localPosition.dx / w, d.localPosition.dy / w);
    strokes.last.pts.add(p);
    _pending.add(p);
    if (_pending.length >= 6) _flush();
    setState(() {});
  }
  void _panEnd(DragEndDetails _) { _flusher?.cancel(); _flush(); }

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
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final col in boardColors)
            GestureDetector(onTap: () => setState(() { _color = col; _erase = false; }),
              child: CircleAvatar(backgroundColor: Color(col), radius: 18, child: _color == col && !_erase ? const Icon(Icons.check_rounded, color: Colors.white, size: 18) : null)),
          GestureDetector(onTap: () => setState(() => _erase = true),
            child: CircleAvatar(backgroundColor: Colors.white, radius: 18, child: Icon(Icons.auto_fix_high_rounded, size: 18, color: _erase ? coral : Colors.grey))),
          ChoiceChip(label: const Text('رفيع'), selected: _width == 3, onSelected: (_) => setState(() => _width = 3)),
          ChoiceChip(label: const Text('وسط'), selected: _width == 5, onSelected: (_) => setState(() => _width = 5)),
          ChoiceChip(label: const Text('تخين'), selected: _width == 9, onSelected: (_) => setState(() => _width = 9)),
          ActionChip(avatar: const Icon(Icons.delete_outline_rounded, size: 18), label: const Text('امسح الكل'),
            onPressed: () { setState(() => strokes.clear()); bus?.send(encodeClear()); }),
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
              child: CustomPaint(painter: _BoardPainter(strokes, w)),
            )),
          ));
        }),
        const SizedBox(height: 8),
        const Text('اللي بتكتبيه يظهر فوراً عند الطالب المختار بس', style: TextStyle(color: Colors.black45, fontSize: 13)),
      ]))),
    );
  }
}

/// Student side: watch the teacher's hand live. Read-only.
class BoardViewPage extends StatefulWidget {
  const BoardViewPage({super.key});
  @override
  State<BoardViewPage> createState() => _BoardViewState();
}

class _BoardViewState extends State<BoardViewPage> {
  BoardBus? bus;
  final strokes = <LiveStroke>[];
  StreamSubscription? _sub;
  DateTime _lastMsg = DateTime.fromMillisecondsSinceEpoch(0);
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    final token = store.kid.boardToken.isEmpty ? 'demo-${store.kid.id}' : store.kid.boardToken;
    bus = boardBus(token);
    _sub = bus!.messages.listen((m) {
      setState(() { applyMsg(strokes, m); _lastMsg = DateTime.now(); });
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
            child: AspectRatio(aspectRatio: 4 / 3, child: CustomPaint(painter: _BoardPainter(strokes, w))),
          ));
        }),
      ]))),
    );
  }
}
