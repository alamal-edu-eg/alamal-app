import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:alamal/board.dart';

void main() {
  test('segment encode/decode roundtrip', () {
    final m = encodeSeg(7, 0xFFFF6F59, 5, false, const [Offset(0.123456, 0.987654), Offset(0.5, 0.25)]);
    final s = decodeSeg(m)!;
    expect(s.id, 7); expect(s.color, 0xFFFF6F59); expect(s.width, 5); expect(s.erase, false); expect(s.guide, false);
    expect(s.pts.length, 2);
    expect(s.pts[0].dx, closeTo(0.1235, 0.0001));
    expect(s.pts[1].dy, 0.25);
  });
  test('erase and guide flags roundtrip', () {
    expect(decodeSeg(encodeSeg(1, 0, 9, true, const [Offset(0, 0)]))!.erase, true);
    expect(decodeSeg(encodeSeg(2, 0, 3, false, const [Offset(0, 0)], guide: true))!.guide, true);
  });
  test('text encode/decode roundtrip including Arabic and font', () {
    final t = decodeText(encodeText(4, 'حرف الباء', const Offset(0.5, 0.375), 0xFF5B8DEF, 96, 'Cairo', false))!;
    expect(t.id, 4); expect(t.text, 'حرف الباء'); expect(t.font, 'Cairo'); expect(t.size, 96); expect(t.guide, false);
    expect(t.pos, const Offset(0.5, 0.375));
    expect(decodeText(encodeText(5, '', const Offset(0, 0), 0, 10, 'Baloo2', false)), isNull);
  });
  test('board applies segments, texts and clear', () {
    final b = Board();
    b.apply(encodeSeg(1, 0xFF000000, 5, false, const [Offset(0.1, 0.1), Offset(0.2, 0.2)]));
    b.apply(encodeSeg(1, 0xFF000000, 5, false, const [Offset(0.3, 0.3)]));
    expect(b.strokes.length, 1);
    expect(b.strokes.single.pts.length, 3);
    b.apply(encodeText(2, 'أهلاً', const Offset(0.5, 0.5), 0xFFFF6F59, 96, 'Baloo2', false));
    expect(b.texts.length, 1);
    b.apply(encodeClear());
    expect(b.strokes, isEmpty); expect(b.texts, isEmpty);
  });
  test('hello and unknown ops are ignored', () {
    final b = Board();
    b.apply(encodeHello());
    b.apply({'op': 'zzz'});
    expect(b.strokes, isEmpty); expect(b.texts, isEmpty);
  });
  test('letter template is outline guide text; shapes are guide strokes', () {
    final lt = templateMsgs('ب', 1);
    expect(lt.length, 1);
    expect(lt.single['op'], 't'); expect(lt.single['g'], 1); expect(lt.single['txt'], 'ب');
    final sh = templateMsgs('نجمة', 1);
    expect(sh.every((m) => m['op'] == 's' && m['g'] == 1), true);
    expect(templateShape('بيت').length, greaterThan(2));
    expect(templateShape('قلب').single.length, greaterThan(30));
    expect(templateMsgs('مش-موجود', 1), isEmpty);
  });
}
