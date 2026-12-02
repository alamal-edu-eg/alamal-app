import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:alamal/main.dart';
import 'package:alamal/home.dart';
import 'package:alamal/store.dart';
void main() {
  test('login rules', () {
    final s = Store();
    expect(s.login('', ''), isNotNull);
    expect(s.login('amal@demo', 'wrong'), isNotNull);
    expect(s.me, isNull);
    for (var i = 0; i < 5; i++) { s.login('amal@demo', 'x$i'); }
    expect(s.login('amal@demo', '1234'), 'حاول بعد شوية'); // lockout after 5 wrong tries
  });
  testWidgets('teacher login lands on her home, parent does not see manager screens', (t) async {
    store.logout(); store.loginFails = 0; store.lockUntil = null;
    await t.pumpWidget(const AlAmalApp()); await t.pump();
    await t.tap(find.text('أستاذة أمل').first); await t.pumpAndSettle(); // email tab
    await t.enterText(find.byType(TextField).first, ' AMAL@demo ');
    await t.enterText(find.byType(TextField).last, '1234');
    await t.ensureVisible(find.text('دخول')); await t.pumpAndSettle();
    await t.tap(find.text('دخول')); await t.pumpAndSettle();
    expect(find.textContaining('يا أستاذة أمل'), findsOneWidget);
    expect(find.textContaining('أستاذة أمل'), findsWidgets); // rename applied
    expect(find.text('المصاريف'), findsOneWidget);
    store.logout(); store.login('parent@demo', '1234');
    await t.pumpWidget(const MaterialApp(home: RoleHome())); await t.pumpAndSettle();
    expect(find.textContaining('الاشتراك الشهري'), findsOneWidget);
    expect(find.text('بنك الأسئلة'), findsNothing);
  });
}
