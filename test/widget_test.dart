import 'package:flutter_test/flutter_test.dart';
import 'package:alamal/main.dart';
void main(){testWidgets('boots',(t) async{await t.pumpWidget(const AlAmalApp());expect(find.text('الأمل'),findsOneWidget);});}
