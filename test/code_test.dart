import 'package:flutter_test/flutter_test.dart';
import 'package:alamal/store.dart';

void main() {
  test('normalizeCode accepts any typed shape', () {
    expect(normalizeCode('abcd-efgh-2345'), 'ABCDEFGH2345');
    expect(normalizeCode(' ABC DEF GH2 345 '), 'ABCDEFGH2345');
    expect(normalizeCode('abcd efgh 2345'), 'ABCDEFGH2345');
  });
  test('parseClaim maps server answers to clear Arabic', () {
    expect(parseClaim('ERR:invalid').error, contains('مش صح'));
    expect(parseClaim('ERR:locked').error, contains('ربع ساعة'));
    expect(parseClaim('ERR:not_allowed').error, contains('مش لحسابك'));
    final ok = parseClaim('{"status":"login","email":"sabc@alamal-edu-eg.github.io","name":"كنزي"}');
    expect(ok.status, 'login');
    expect(ok.email, 'sabc@alamal-edu-eg.github.io');
    expect(ok.error, isNull);
    final linked = parseClaim('{"status":"linked","name":"كنزي"}');
    expect(linked.status, 'linked');
    expect(parseClaim('garbage').error, isNotNull);
  });
}
