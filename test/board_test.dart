import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:alamal/board.dart';

void main() {
  test('segment encode/decode roundtrip', () {
    final m = encodeSeg(7, 0xFFFF6F59, 5, false, const [Offset(0.123456, 0.987654), Offset(0.5, 0.25)]);
    final s = decodeSeg(m)!;
    expect(s.id, 7); expect(s.color, 0xFFFF6F59); expect(s.width, 5); expect(s.erase, false);
    expect(s.pts.length, 2);
    expect(s.pts[0].dx, closeTo(0.1235, 0.0001));
    expect(s.pts[1].dy, 0.25);
  });
  test('erase flag roundtrips', () {
    final s = decodeSeg(encodeSeg(1, 0, 9, true, const [Offset(0, 0)]))!;
    expect(s.erase, true);
  });
  test('applyMsg appends segments of the same stroke and applies clear', () {
    final strokes = <LiveStroke>[];
    applyMsg(strokes, encodeSeg(1, 0xFF000000, 5, false, const [Offset(0.1, 0.1), Offset(0.2, 0.2)]));
    applyMsg(strokes, encodeSeg(1, 0xFF000000, 5, false, const [Offset(0.3, 0.3)]));
    expect(strokes.length, 1);
    expect(strokes.single.pts.length, 3);
    applyMsg(strokes, encodeSeg(2, 0xFF1FB5A8, 3, false, const [Offset(0.5, 0.5)]));
    expect(strokes.length, 2);
    applyMsg(strokes, encodeClear());
    expect(strokes, isEmpty);
  });
  test('hello and unknown ops are ignored by applyMsg', () {
    final strokes = <LiveStroke>[];
    applyMsg(strokes, encodeHello());
    applyMsg(strokes, {'op': 'zzz'});
    expect(strokes, isEmpty);
  });
}
