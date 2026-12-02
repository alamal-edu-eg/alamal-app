import 'package:flutter_test/flutter_test.dart';
import 'package:alamal/main.dart';
import 'package:alamal/cartoonmap.dart';
void main() {
  cartoonMapTest();
  testWidgets('boots to login', (t) async {
    await t.pumpWidget(const AlAmalApp());
    await t.pump();
    expect(find.text('أهلاً بيك في الأمل'), findsOneWidget);
    expect(find.text('إدارة المدرسة'), findsNothing);
  });
}

void cartoonMapTest() {
  test('cartoon map path stays sane', () {
    expect(samplePath(0), drivePath.first);
    expect(samplePath(1), const Offset(0, 0)); // ends exactly at the house
    for (var u = 0.0; u <= 1.0; u += 0.05) {
      final m = samplePath(u);
      expect(m.dx.abs() < 1000 && m.dy.abs() < 1000, true); // inside the drawn world
    }
    expect(pathHeading(0.5).isFinite, true);
    // projection: 1 degree of latitude is about 110.5 km, and north is negative y
    final m = geoMeters(30.9785, 31.1636, 30.9685, 31.1636);
    expect(m.dy, closeTo(-1105.4, 60));
    expect(m.dx.abs() < 1, true);
  });
}
