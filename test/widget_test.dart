import 'package:flutter_test/flutter_test.dart';
import 'package:alamal/main.dart';
void main() {
  testWidgets('boots to login', (t) async {
    await t.pumpWidget(const AlAmalApp());
    await t.pump();
    expect(find.text('أهلاً بيك في الأمل'), findsOneWidget);
    expect(find.text('إدارة المدرسة'), findsNothing);
  });
}
