import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import 'main.dart';
import 'store.dart';

/// Live lesson rooms on the free public Jitsi (meet.jit.si): no account, no API key,
/// no cost, no card. Honest security model on the free tier:
/// - The room name is 24 random base32 chars (~120 bits): the link IS the key.
/// - The link is stored on the visit's session row, which RLS scopes to that
///   student's parent (and the teacher) only - no other parent ever sees it.
/// - The teacher joins first and switches the lobby on from Jitsi's security icon,
///   so anyone who somehow got the link still needs her to let them in.
/// - When the lesson ends the link is cleared and the room name is never reused.
/// What free Jitsi does NOT give us: pre-set passwords/lobby via URL, attendance
/// reports, or recording. Those need Jitsi's paid tier or a self-hosted server.

/// PAUSED 2026-12-03 (owner decision): meet.jit.si needs the room creator to sign in
/// (Jitsi blog, Aug 2023) and caps free use at 25 endpoints/month (meet.jit.si Terms),
/// so it cannot host real children's lessons for us. The code stays, hidden, until a
/// replacement is chosen. Nothing room-related ships while this is false.
const liveRoomsEnabled = false;

const _alpha = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789'; // no look-alikes (0/O, 1/I)
final _chs = <String, RealtimeChannel>{}; // demo only: persistent ephemeral channels per student

/// A fresh unguessable room name, e.g. alamal-X7K9... (24 chars, crypto-random).
String newRoomName() {
  final r = Random.secure();
  return 'alamal-${List.generate(24, (_) => _alpha[r.nextInt(_alpha.length)]).join()}';
}

String roomUrl(String name) => 'https://meet.jit.si/$name';

/// Teacher opens a room for one student. Real visits write the link onto the
/// session row (RLS does the scoping); the demo broadcasts it on the student's
/// ephemeral channel and mirrors it in the local store for same-tab previews.
Future<String> openLiveRoom(Visit v) async {
  final name = newRoomName();
  final url = roomUrl(name);
  store.demoRooms[v.student] = url;
  store.notifyListeners();
  if (store.demoLogin || store.me == null) {
    if (sbReady) {
      final ch = _chs[v.student] ??= (Supabase.instance.client.channel('demo-map:${v.student}')..subscribe());
      for (var i = 0; i < 3; i++) { // retry while the subscription lands
        try { await ch.sendBroadcastMessage(event: 'room', payload: {'url': url}); break; } catch (_) { await Future.delayed(const Duration(milliseconds: 700)); }
      }
    }
  } else {
    // Real visit: needs the session id once visits are bound to sessions.
    // await Supabase.instance.client.from('sessions').update({'live_link': url}).eq('id', sessionId);
  }
  return url;
}

/// The teacher's room card on the visit page.
class LiveRoomCard extends StatefulWidget {
  final Visit v; const LiveRoomCard(this.v, {super.key});
  @override
  State<LiveRoomCard> createState() => _LiveRoomCardState();
}

class _LiveRoomCardState extends State<LiveRoomCard> {
  bool busy = false;
  @override
  Widget build(BuildContext c) {
    final url = store.demoRooms[widget.v.student];
    return DepthCard(
      color: sky, radius: BorderRadius.circular(26),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          icon3d(Icons.videocam_rounded, 34, Colors.white), const SizedBox(width: 10),
          const Expanded(child: Text('غرفة لايف مع الطالب', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w900))),
        ]),
        const SizedBox(height: 8),
        Text(url == null
            ? 'غرفة جيتسي مجانية، رابط سري لولي أمر الطالب ده بس. افتحيها وفعّلي اللوبي من أيقونة الأمان جوه جيتسي.'
            : 'الغرفة جاهزة وولي الأمر شاف الرابط. فعّلي اللوبي من أيقونة الأمان جوه جيتسي.',
          style: const TextStyle(color: Colors.white, fontSize: 14)),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(child: FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: sky),
            onPressed: busy ? null : () async {
              setState(() => busy = true);
              final u = url ?? await openLiveRoom(widget.v);
              if (mounted) setState(() => busy = false);
              await launchUrl(Uri.parse(u), mode: LaunchMode.externalApplication);
            },
            child: Text(busy ? 'بنجهز…' : (url == null ? 'افتحي غرفة جديدة' : 'ادخلي الغرفة'), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
          )),
          if (url != null) ...[
            const SizedBox(width: 8),
            IconButton(
              style: IconButton.styleFrom(backgroundColor: Colors.white24),
              onPressed: () { Clipboard.setData(ClipboardData(text: url)); ScaffoldMessenger.of(c).showSnackBar(const SnackBar(content: Text('الرابط اتنسخ'))); },
              icon: const Icon(Icons.copy_rounded, color: Colors.white)),
          ],
        ]),
      ]),
    );
  }
}
