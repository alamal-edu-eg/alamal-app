import 'package:flutter_test/flutter_test.dart';
import 'package:alamal/store.dart';
void main() {
  test('subscription status on fixed dates', () async {
    final st = Store(); final s = st.students.first;
    st.plans[s.id] = const Plan(40000, 5, 2026, 9); // 400 EGP/month, due day 5, from Sep 2026
    st.payments.removeWhere((p) => p.student == s.id);
    // Dec 2: Sep, Oct, Nov are due = 1200
    var b = st.balance(s, now: DateTime(2026, 12, 2));
    expect([b.total, b.paid, b.remaining, b.state, b.lateMonths], [120000, 0, 120000, 'late', 3]);
    st.payments.add(Payment(s.id, 80000, 'cash'));
    b = st.balance(s, now: DateTime(2026, 12, 2));
    expect([b.remaining, b.state, b.lateMonths], [40000, 'late', 1]);
    st.payments.add(Payment(s.id, 40000, 'cash'));
    b = st.balance(s, now: DateTime(2026, 12, 2));
    expect([b.remaining, b.state], [0, 'soon']); // Dec 5 is 3 days away
    expect(b.nextDue, DateTime(2026, 12, 5));
    b = st.balance(s, now: DateTime(2026, 12, 6)); // Dec 5 passed, unpaid -> late
    expect([b.state, b.lateMonths], ['late', 1]);
    st.payments.add(Payment(s.id, 40000, 'cash'));
    b = st.balance(s, now: DateTime(2026, 12, 6));
    expect([b.state, b.remaining], ['ok', 0]);
    expect(b.nextDue, DateTime(2027, 1, 5));
    st.payments.add(Payment(s.id, 40000, 'cash')); // paid ahead
    b = st.balance(s, now: DateTime(2026, 12, 6));
    expect(b.remaining, -40000);
  });
  test('plan edits and limits', () async {
    final st = Store(); final s = st.students.first;
    expect(await st.setPlan(s, '', 5), isNotNull);
    expect(await st.setPlan(s, 'abc', 5), isNotNull);
    expect(await st.setPlan(s, '0', 5), isNotNull);
    expect(await st.setPlan(s, '999999', 5), isNotNull);
    expect(await st.setPlan(s, '400', 0), isNotNull);
    expect(await st.setPlan(s, '400', 29), isNotNull);
    expect(await st.setPlan(s, '450', 10), isNull);
    expect(st.balance(s).monthly, 45000);
    final noPlan = st.students.last; st.plans.remove(noPlan.id);
    expect(await st.addPayment(noPlan, '100', 'cash'), isNotNull); // no plan yet
  });
}
