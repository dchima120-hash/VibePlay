
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vibe_play/main.dart';

void main() {
  testWidgets('home screen appears on the first frame', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});

    await tester.pumpWidget(const VibePlayApp());

    expect(find.text('VibePlay'), findsOneWidget);
    expect(find.text('Your world of music and videos'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('saved theme and dark mode are applied after first frame', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      'selectedTheme': 1,
      'isDarkMode': false,
    });

    await tester.pumpWidget(const VibePlayApp());
    expect(find.text('VibePlay'), findsOneWidget);

    // Let the asynchronous preference read complete after the home is visible.
    await tester.pump(const Duration(milliseconds: 100));

    final home = tester.widget<VibePlayHome>(find.byType(VibePlayHome));
    expect(home.selectedTheme, 1);
    expect(home.isDarkMode, isFalse);
  });
}
