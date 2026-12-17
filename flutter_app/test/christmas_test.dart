import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nutrisnap/christmas.dart';
import 'package:nutrisnap/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final december = DateTime(2026, 12, 18);
  final june = DateTime(2026, 6, 18);

  Future<void> start(WidgetTester tester, Map<String, Object> preferences, DateTime now) async {
    SharedPreferences.setMockInitialValues(preferences);
    FlutterSecureStorage.setMockInitialValues({});
    await tester.pumpWidget(NutriSnapApp(now: now));
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  testWidgets('the theme is on in December and off the rest of the year', (tester) async {
    await start(tester, {}, december);
    expect(find.byType(ChristmasLights), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await start(tester, {}, june);
    expect(find.byType(ChristmasLights), findsNothing);
  });

  testWidgets('a saved choice wins over the date', (tester) async {
    await start(tester, {'christmas': false}, december);
    expect(find.byType(ChristmasLights), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await start(tester, {'christmas': true}, june);
    expect(find.byType(ChristmasLights), findsOneWidget);
  });

  testWidgets('Settings turns the theme off, and only a change is remembered', (tester) async {
    await start(tester, {}, december);
    final prefs = await SharedPreferences.getInstance();
    await tap(tester, find.byTooltip('Settings'));
    await tap(tester, find.text('Save'));
    expect(prefs.getBool('christmas'), isNull);
    await tap(tester, find.byTooltip('Settings'));
    await tap(tester, find.byKey(const ValueKey('christmas')));
    await tap(tester, find.text('Save'));
    expect(find.byType(ChristmasLights), findsNothing);
    expect(prefs.getBool('christmas'), isFalse);
  });

  testWidgets('the theme works in dark mode', (tester) async {
    await start(tester, {'theme': 'dark'}, december);
    expect(Theme.of(tester.element(find.byType(Home))).brightness, Brightness.dark);
    expect(find.byType(ChristmasLights), findsOneWidget);
  });
}
