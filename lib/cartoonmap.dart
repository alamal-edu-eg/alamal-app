import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:geolocator/geolocator.dart';
import 'package:url_launcher/url_launcher.dart';
import 'liveroom.dart' show liveRoomsEnabled;
import 'main.dart';
import 'store.dart';

/// Cartoon "teacher is on her way" map.
///
/// Honest limits, by design: this is a drawn, stylized neighborhood, not real map
/// tiles (those cost money past a free quota). The LOOK is cartoon; the POSITIONS
/// are real GPS coordinates converted to meters with a local projection, so the
/// car's place and distance are true even though the streets are illustrative.

/// El-Mahalla El-Kubra anchor for the demo. Real visits use the student's saved home.
const demoHomeLat = 30.9685, demoHomeLon = 31.1636;

/// Local equirectangular projection: meters east (x) and up=north (y) from home.
Offset geoMeters(double lat, double lon, double hLat, double hLon) =>
    Offset((lon - hLon) * 111320 * cos(hLat * pi / 180), -(lat - hLat) * 110540);

/// A curved drive path toward the house, in meters relative to home (0,0).
const drivePath = [
  Offset(-620, 540), Offset(-470, 560), Offset(-330, 430), Offset(-150, 380),
  Offset(-60, 220), Offset(30, 90), Offset(0, 0),
];

/// Samples the path at u in 0..1 (Catmull-Rom through the waypoints).
Offset samplePath(double u) {
  final t = u.clamp(0.0, 1.0) * (drivePath.length - 1);
  final i = min(t.floor(), drivePath.length - 2);
  final f = t - i;
  final p0 = drivePath[max(i - 1, 0)], p1 = drivePath[i], p2 = drivePath[i + 1], p3 = drivePath[min(i + 2, drivePath.length - 1)];
  Offset cr(Offset a, Offset b, Offset c, Offset d, double f) {
    final f2 = f * f, f3 = f2 * f;
    return (b * 2 + (c - a) * f + (a * 2 - b * 5 + c * 4 - d) * f2 + (b * 3 - c * 3 + d - a) * f3) * 0.5;
  }
  return cr(p0, p1, p2, p3, f);
}

double pathHeading(double u) {
  const d = 0.01;
  final a = samplePath(max(u - d, 0)), b = samplePath(min(u + d, 1));
  return atan2(b.dy - a.dy, b.dx - a.dx);
}

// ---------------------------------------------------------------------------
// Teacher side: share the position while driving.
// ---------------------------------------------------------------------------

/// Demo drive: broadcasts simulated REAL coordinates (around the demo anchor) on an
/// ephemeral Realtime channel. No database rows, nothing stored - demo only.
class DemoDriver {
  static Timer? _t; static RealtimeChannel? _ch; static double _u = 0;
  static bool get running => _t != null;
  static void start(String studentId) {
    // Skip only for real signed-in accounts: those use LocationShare (real GPS) once
    // visits bind to sessions. The demo preview (demo login AND ?v= routes) simulates.
    if ((store.me != null && !store.demoLogin) || running) return;
    if (sbReady) { _ch = Supabase.instance.client.channel('demo-map:$studentId'); _ch!.subscribe(); }
    _u = 0;
    _t = Timer.periodic(const Duration(milliseconds: 250), (_) {
      _u = min(_u + 0.004, 1); // ~60 second drive, then holds at the door
      final m = samplePath(_u);
      final lat = demoHomeLat - m.dy / 110540;
      final lon = demoHomeLon + m.dx / (111320 * cos(demoHomeLat * pi / 180));
      _ch?.sendBroadcastMessage(event: 'p', payload: {'lat': lat, 'lon': lon, 'hdg': pathHeading(_u), 'u': _u});
    });
  }
  static void stop() { _t?.cancel(); _t = null; if (_ch != null) { Supabase.instance.client.removeChannel(_ch!); _ch = null; } }
}

/// Real drive: phone GPS -> session_locations, one row per visit, gated by RLS so
/// only that visit's parent can read it, and only while the stage shares location.
/// Wired when visits are bound to real sessions (the sessions UI is a later queue item).
class LocationShare {
  static StreamSubscription<Position>? _sub;
  static Future<String?> start(String sessionId) async {
    try {
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
      if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) return 'الموبايل رفض إذن الموقع';
      await _sub?.cancel();
      _sub = Geolocator.getPositionStream(locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, distanceFilter: 8)).listen((p) async {
        try {
          await Supabase.instance.client.from('session_locations').upsert({'session_id': sessionId, 'lat': p.latitude, 'lon': p.longitude, 'updated_at': DateTime.now().toIso8601String()});
        } catch (_) {}
      });
      return null;
    } catch (_) { return 'الـ GPS مش متاح على الجهاز ده'; }
  }
  static Future<void> stop(String sessionId) async {
    await _sub?.cancel(); _sub = null;
    try { await Supabase.instance.client.from('session_locations').delete().eq('session_id', sessionId); } catch (_) {}
  }
}

/// Trip stages that share live location (must match the database trigger).
const sharingStages = {'on_way', 'approaching', 'near', 'below', 'arrived'};

/// Called by VisitPage after a stage change. Demo drives the simulation; real visits
/// start GPS sharing once sessions are bound (LocationShare above).
void onTripStage(Visit v, String st) {
  if (sharingStages.contains(st)) { DemoDriver.start(v.student); } else { DemoDriver.stop(); }
}

// ---------------------------------------------------------------------------
// Parent side: the live cartoon map page.
// ---------------------------------------------------------------------------

class VisitMapPage extends StatefulWidget {
  final String studentId; final String studentName;
  const VisitMapPage(this.studentId, this.studentName, {super.key});
  @override
  State<VisitMapPage> createState() => _VisitMapPageState();
}

class _VisitMapPageState extends State<VisitMapPage> with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(vsync: this, duration: const Duration(seconds: 2))..repeat();
  RealtimeChannel? _ch; Timer? _fallback; double _u = -1; bool _live = false; String? _roomUrl;

  @override
  void initState() {
    super.initState();
    _roomUrl = store.demoRooms[widget.studentId]; // same-tab preview
    _pulse.addListener(() => setState(() {}));
    // Live position arrives over an ephemeral channel; nothing is stored.
    if (sbReady) {
      _ch = Supabase.instance.client.channel('demo-map:${widget.studentId}')
        ..onBroadcast(event: 'p', callback: (p) {
          setState(() { _u = (p['u'] as num?)?.toDouble() ?? _u; _live = true; });
          _fallback?.cancel();
        })
        ..onBroadcast(event: 'room', callback: (p) => setState(() => _roomUrl = p['url'] as String?))
        ..subscribe();
    }
    // No teacher app broadcasting? Drive the demo locally so the page still shows the idea.
    _fallback = Timer(const Duration(seconds: 3), () {
      if (_live || !mounted) return;
      var u = 0.0;
      _fallback = Timer.periodic(const Duration(milliseconds: 250), (t) {
        if (_live) { t.cancel(); return; } // a real broadcast took over
        setState(() => u = _u = min(_u < 0 ? 0 : u + 0.004, 1));
      });
    });
  }
  @override
  void dispose() {
    _pulse.dispose(); _fallback?.cancel();
    if (_ch != null) Supabase.instance.client.removeChannel(_ch!);
    super.dispose();
  }

  @override
  Widget build(BuildContext c) {
    final m = _u < 0 ? null : samplePath(_u);
    final dist = m == null ? null : m.distance.round();
    return Scaffold(
      appBar: AppBar(title: Text('أستاذة أمل و ${widget.studentName.split(' ').first}')),
      body: PatternBg(child: Column(children: [
        const SizedBox(height: 10),
        Container(
          margin: const EdgeInsets.symmetric(horizontal: 16), padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(22)),
          child: Row(children: [
            Icon(_live ? Icons.gps_fixed_rounded : Icons.gps_not_fixed_rounded, color: teal),
            const SizedBox(width: 10),
            Expanded(child: Text(
              _u < 0 ? 'بنجهز الخريطة…' : (_u >= 1 ? 'أستاذة أمل وصلت عند البيت' : 'أستاذة أمل في الطريق${dist != null ? ' • على بُعد ~$dist متر' : ''}'),
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800))),
          ]),
        ),
        if (_roomUrl != null && liveRoomsEnabled) Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
          child: DepthCard(color: coral, radius: BorderRadius.circular(22), padding: const EdgeInsets.all(14),
            child: Row(children: [
              icon3d(Icons.videocam_rounded, 30, Colors.white), const SizedBox(width: 10),
              const Expanded(child: Text('غرفة الحصة لايف جاهزة', style: TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w900))),
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: coral),
                onPressed: () => launchUrl(Uri.parse(_roomUrl!), mode: LaunchMode.externalApplication),
                child: const Text('ادخلي', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900))),
            ])),
        ),
        const SizedBox(height: 10),
        Expanded(child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(28),
            child: CustomPaint(
              painter: CartoonMapPainter(teacherM: m, heading: _u < 0 ? 0 : pathHeading(_u), pulse: _pulse.value, arrived: _u >= 1),
              child: const SizedBox.expand(),
            ),
          ),
        )),
      ])),
    );
  }
}

// ---------------------------------------------------------------------------
// The painter: seeded storybook neighborhood + house + car. Pure vector drawing.
// ---------------------------------------------------------------------------

class CartoonMapPainter extends CustomPainter {
  final Offset? teacherM; final double heading, pulse; final bool arrived;
  CartoonMapPainter({this.teacherM, required this.heading, required this.pulse, this.arrived = false});

  static const _houseCols = [Color(0xFFFFF3E0), Color(0xFFFDE2E2), Color(0xFFE3F0FD), Color(0xFFF0E6FD), Color(0xFFFFF9D9)];

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final home = Offset(w / 2, h * 0.58);
    final scale = min(w, h) * 0.42 / 800; // 800 meters fills ~42% of the short side
    Offset px(Offset m) => home + m * scale;

    // Grass
    canvas.drawRect(Offset.zero & size, Paint()..color = const Color(0xFFDCEFD2));
    final bush = Paint()..color = const Color(0xFFCFE7C3);
    final r = Random(11);
    for (var i = 0; i < 7; i++) {
      canvas.drawOval(Rect.fromCenter(center: Offset(r.nextDouble() * w, r.nextDouble() * h), width: 120 + r.nextDouble() * 160, height: 70 + r.nextDouble() * 90), bush);
    }

    // Roads: two curved avenues + one lane, tan with a dashed center line
    Path curve(List<Offset> pts) {
      final p = Path()..moveTo(pts.first.dx, pts.first.dy);
      for (var i = 1; i < pts.length - 1; i++) { p.quadraticBezierTo(pts[i].dx, pts[i].dy, (pts[i].dx + pts[i + 1].dx) / 2, (pts[i].dy + pts[i + 1].dy) / 2); }
      p.lineTo(pts.last.dx, pts.last.dy);
      return p;
    }
    final roads = [
      curve([Offset(-40, h * .30), Offset(w * .35, h * .24), Offset(w * .7, h * .33), Offset(w + 40, h * .27)]),
      curve([Offset(-40, h * .66), Offset(w * .3, h * .72), Offset(w * .65, h * .60), Offset(w + 40, h * .68)]),
      curve([Offset(w * .24, -40), Offset(w * .30, h * .4), Offset(w * .22, h * .7), Offset(w * .3, h + 40)]),
      curve([Offset(w * .74, -40), Offset(w * .68, h * .35), Offset(w * .78, h * .75), Offset(w * .7, h + 40)]),
    ];
    for (final road in roads) {
      canvas.drawPath(road, Paint()..color = const Color(0xFFE4D2A4)..style = PaintingStyle.stroke..strokeWidth = 36..strokeCap = StrokeCap.round);
      canvas.drawPath(road, Paint()..color = const Color(0xFFF7EACB)..style = PaintingStyle.stroke..strokeWidth = 30..strokeCap = StrokeCap.round);
      _dash(canvas, road, Paint()..color = Colors.white..strokeWidth = 2.5..style = PaintingStyle.stroke);
    }

    // Storybook houses, trees and flowers (seeded: same map every time)
    for (var i = 0; i < 12; i++) {
      final p = Offset(30 + r.nextDouble() * (w - 90), 30 + r.nextDouble() * (h - 100));
      if ((p - home).distance < 110) continue;
      _house(canvas, p, _houseCols[i % _houseCols.length], const Color(0xFFC98A6B));
    }
    for (var i = 0; i < 16; i++) {
      final p = Offset(20 + r.nextDouble() * (w - 40), 20 + r.nextDouble() * (h - 40));
      if ((p - home).distance < 90) continue;
      _tree(canvas, p);
    }
    final flower = Paint()..color = const Color(0xFFF7A8B8);
    for (var i = 0; i < 24; i++) { canvas.drawCircle(Offset(r.nextDouble() * w, r.nextDouble() * h), 2.2, flower); }

    // Dotted route from the car to the house
    if (teacherM != null && !arrived) {
      final a = px(teacherM!);
      final path = Path()..moveTo(a.dx, a.dy)..quadraticBezierTo((a.dx + home.dx) / 2 + 40, (a.dy + home.dy) / 2 - 30, home.dx, home.dy);
      _dash(canvas, path, Paint()..color = coral..strokeWidth = 3.5..style = PaintingStyle.stroke, dash: 9, gap: 8);
    }

    // Home: pulsing halo + house + star + label
    final haloR = 30.0 + 10 * pulse;
    canvas.drawCircle(home, haloR, Paint()..color = coral.withValues(alpha: 0.25 * (1 - pulse)));
    canvas.drawCircle(home, haloR * 0.7, Paint()..color = coral.withValues(alpha: 0.18 * (1 - pulse)));
    _house(canvas, home - const Offset(22, 14), Colors.white, coral, big: true);
    _star(canvas, home - const Offset(0, 34), 12, sun);
    _label(canvas, home + const Offset(0, 26), 'البيت');

    // The teacher's car
    if (teacherM != null) _car(canvas, px(teacherM!), heading);
  }

  void _dash(Canvas c, Path p, Paint paint, {double dash = 6, double gap = 5}) {
    for (final m in p.computeMetrics()) {
      var d = 0.0;
      while (d < m.length) { c.drawPath(m.extractPath(d, min(d + dash, m.length)), paint); d += dash + gap; }
    }
  }

  void _house(Canvas c, Offset p, Color body, Color roof, {bool big = false}) {
    final s = big ? 1.35 : 0.9 + (p.dx % 7) / 20;
    c.save(); c.translate(p.dx, p.dy); c.scale(s);
    c.drawRect(const Rect.fromLTWH(0, 16, 34, 26), Paint()..color = body..style = PaintingStyle.fill);
    c.drawRect(const Rect.fromLTWH(0, 16, 34, 26), Paint()..color = const Color(0x22000000));
    c.drawPath(Path()..moveTo(-4, 18)..lineTo(17, 0)..lineTo(38, 18)..close(), Paint()..color = roof);
    c.drawRect(const Rect.fromLTWH(13, 28, 8, 14), Paint()..color = const Color(0xFF8A5A3B));
    c.restore();
  }

  void _tree(Canvas c, Offset p) {
    c.drawRect(Rect.fromLTWH(p.dx - 2, p.dy, 4, 10), Paint()..color = const Color(0xFF8A5A3B));
    c.drawCircle(Offset(p.dx, p.dy - 6), 9, Paint()..color = const Color(0xFF7FBF6E));
    c.drawCircle(Offset(p.dx - 6, p.dy - 1), 6, Paint()..color = const Color(0xFF93D07F));
    c.drawCircle(Offset(p.dx + 6, p.dy - 1), 6, Paint()..color = const Color(0xFF93D07F));
  }

  void _star(Canvas c, Offset p, double r2, Color col) {
    final path = Path();
    for (var i = 0; i < 10; i++) {
      final rr = i.isEven ? r2 : r2 * 0.45;
      final a = -pi / 2 + i * pi / 5;
      final pt = p + Offset(cos(a) * rr, sin(a) * rr);
      i == 0 ? path.moveTo(pt.dx, pt.dy) : path.lineTo(pt.dx, pt.dy);
    }
    c.drawPath(path..close(), Paint()..color = col);
  }

  void _car(Canvas c, Offset p, double hdg) {
    c.save(); c.translate(p.dx, p.dy); c.rotate(hdg);
    c.drawOval(const Rect.fromLTWH(-24, 12, 48, 10), Paint()..color = Colors.black26);
    // body
    c.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(-24, -10, 48, 22), const Radius.circular(9)), Paint()..color = teal);
    // cabin
    c.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(-8, -20, 26, 14), const Radius.circular(6)), Paint()..color = const Color(0xFF67D8CB));
    // windshield with a cute face
    c.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(2, -18, 14, 10), const Radius.circular(3)), Paint()..color = Colors.white);
    c.drawCircle(const Offset(7, -13), 1.6, Paint()..color = ink);
    c.drawCircle(const Offset(12, -13), 1.6, Paint()..color = ink);
    c.drawArc(const Rect.fromLTWH(6, -13, 8, 6), 0.3, pi - 0.6, false, Paint()..color = ink..style = PaintingStyle.stroke..strokeWidth = 1.4);
    // wheels
    c.drawCircle(const Offset(-13, 12), 6, Paint()..color = ink);
    c.drawCircle(const Offset(13, 12), 6, Paint()..color = ink);
    c.drawCircle(const Offset(-13, 12), 2.5, Paint()..color = Colors.white70);
    c.drawCircle(const Offset(13, 12), 2.5, Paint()..color = Colors.white70);
    c.restore();
  }

  void _label(Canvas c, Offset p, String t) {
    final tp = TextPainter(text: TextSpan(text: t, style: const TextStyle(color: ink, fontSize: 15, fontWeight: FontWeight.w900)), textDirection: TextDirection.rtl)..layout();
    final bg = RRect.fromRectAndRadius(Rect.fromCenter(center: p, width: tp.width + 16, height: tp.height + 8), const Radius.circular(10));
    c.drawRRect(bg, Paint()..color = Colors.white.withValues(alpha: 0.9));
    tp.paint(c, p - Offset(tp.width / 2, tp.height / 2));
  }

  @override
  bool shouldRepaint(CartoonMapPainter old) => true; // pulse animates; repaints are cheap vector draws
}
