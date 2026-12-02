import 'package:flutter_test/flutter_test.dart';
import 'package:alamal/store.dart';
void main(){test('12h rotation',(){
  final s=store.subjects[1];
  final a=store.questionsFor(s,win:100).map((q)=>q.prompt+q.visual).join('|');
  final a2=store.questionsFor(s,win:100).map((q)=>q.prompt+q.visual).join('|');
  final b=store.questionsFor(s,win:101).map((q)=>q.prompt+q.visual).join('|');
  expect(a,a2); expect(a==b,false);
  for(final q in store.questionsFor(s,win:101)){expect(q.correct<q.options.length,true);expect(q.options.toSet().length,q.options.length);}
});}
