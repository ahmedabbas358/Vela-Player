import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vela_player/features/home/presentation/home_screen.dart';

void main() {
  testWidgets('Vela Player HomeScreen renders subscription-free UI cleanly',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: HomeScreen(),
          ),
        ),
      ),
    );

    expect(find.text('Vela Player'), findsOneWidget);
    expect(find.text('فتح فيديو'), findsOneWidget);
    expect(find.text('استوديو التنسيق'), findsOneWidget);
    expect(find.text('بحث مواقع الترجمة'), findsOneWidget);
    expect(find.text('تحويل لغة الترجمة'), findsOneWidget);
    expect(find.text('PRO AI'), findsNothing);
    expect(find.textContaining('LumaSub'), findsNothing);
  });
}
