import 'package:flutter_test/flutter_test.dart';
import 'package:alamal/store.dart';
void main() {
  final st = Store();
  final s = st.students.first;
  test('payment edge cases', () async {
    final rem = st.balance(s).remaining; final paid0 = st.balance(s).paid;
    for (final bad in ['', ' ', 'abc', '-5', '0', '0.00', '1.234', '1e3', '99999999', '٥٠', '5,5', '.5']) {
      expect(await st.addPayment(s, bad, 'cash'), isNotNull, reason: bad);
    }
    expect(st.balance(s).remaining, rem);
    expect(await st.addPayment(s, '10.5', 'cash', 't1'), isNull);
    expect(st.balance(s).remaining, rem - 1050);
    expect(await st.addPayment(s, '10.5', 'cash', 't1'), isNull); // double tap, same token
    expect(st.balance(s).remaining, rem - 1050);
    expect(await st.addPayment(s, '99999', 'cash', 't2'), isNotNull); // far above 3 months ahead
    expect(await st.addPayment(s, '0.1', 'cash', 't3'), isNull);
    expect(st.balance(s).paid, paid0 + 1060);
  });
  test('question edge cases', () async {
    final n = st.questions.length;
    expect(await st.addQuestion('ar', '', ['a', 'b'], 0), isNotNull);
    expect(await st.addQuestion('ar', 'سؤال؟', ['a'], 0), isNotNull);
    expect(await st.addQuestion('ar', 'سؤال؟', ['a', 'a'], 0), isNotNull);
    expect(await st.addQuestion('ar', 'سؤال؟', ['a', 'b'], 5), isNotNull);
    expect(await st.addQuestion('ar', 'سؤال؟', ['', 'b', 'c'], 0), isNotNull); // correct one is empty
    expect(st.questions.length, n);
    // empty first option must not shift the correct answer
    expect(await st.addQuestion('ar', 'سؤال؟', ['', 'b', 'c'], 2), isNull);
    final q = st.questions.last;
    expect(q.options[q.correct], 'c');
    await st.removeQuestion(st.questions.first);
    expect(await st.addQuestion('ar', 'سؤال ٢؟', ['x', 'y'], 1), isNull);
    expect(st.questions.map((e) => e.id).toSet().length, st.questions.length); // unique ids
  });
  test('student edge cases', () async {
    expect(await st.addStudent('', 'تأسيس ١', 'x'), isNotNull);
    expect(await st.addStudent(' a ', 'تأسيس ١', 'x'), isNotNull);
    expect(await st.addStudent('a' * 81, 'تأسيس ١', 'x'), isNotNull);
    expect(await st.addStudent('سلمى  محمد', 'تأسيس ١', 'x'), isNull);
    expect(await st.addStudent('سلمى محمد', 'تأسيس ١', 'x'), isNotNull); // duplicate after space collapse
  });
  test('trip stages', () async {
    final v = st.route.first;
    await st.setTrip(v, 'finished');
    final n = st.audit.length;
    await st.setTrip(v, 'on_way'); // cannot reopen finished
    expect(st.audit.length, n);
  });
}
