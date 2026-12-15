import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nutrisnap/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  Future<void> start(WidgetTester tester, Map<String, Object> preferences) async {
    SharedPreferences.setMockInitialValues(preferences);
    FlutterSecureStorage.setMockInitialValues({});
    await tester.pumpWidget(const NutriSnapApp());
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle(); // let the list re-layout after scrolling before tapping
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Brightness brightness(WidgetTester tester) => Theme.of(tester.element(find.byType(Home))).brightness;

  testWidgets('the language button switches the whole screen and remembers the choice', (tester) async {
    await start(tester, {});
    expect(find.text('Today\'s nutrition'), findsOneWidget);
    expect(find.text('中'), findsOneWidget);
    await tap(tester, find.byTooltip('Switch language'));
    expect(find.text('今日營養'), findsOneWidget);
    expect(find.text('Today\'s nutrition'), findsNothing);
    expect(find.text('EN'), findsOneWidget);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('lang'), 'zh');
    await tap(tester, find.byTooltip('切換語言'));
    expect(find.text('Today\'s nutrition'), findsOneWidget);
    expect(prefs.getString('lang'), 'en');
  });

  testWidgets('a message already on screen changes language too', (tester) async {
    await start(tester, {});
    await tap(tester, find.text('Try demo'));
    expect(find.text('Demo mode: sample data below'), findsOneWidget);
    await tap(tester, find.byTooltip('Switch language'));
    expect(find.text('範例模式:以下是範例資料'), findsOneWidget);
    const dishes = ['雞腿便當', '鮭魚沙拉', '牛肉麵'];
    expect(dishes.where((name) => find.text(name).evaluate().isNotEmpty), hasLength(1));
  });

  testWidgets('the settings dialog follows the chosen language', (tester) async {
    await start(tester, {'lang': 'zh'});
    await tap(tester, find.byTooltip('設定'));
    expect(find.text('AI 來源'), findsOneWidget);
    expect(find.text('每日熱量目標(kcal)'), findsOneWidget);
    expect(find.text('儲存'), findsOneWidget);
  });

  testWidgets('the theme button switches between light and dark and remembers the choice', (tester) async {
    await start(tester, {});
    expect(brightness(tester), Brightness.light);
    await tap(tester, find.byTooltip('Switch to dark mode'));
    expect(brightness(tester), Brightness.dark);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('theme'), 'dark');
    await tap(tester, find.byTooltip('Switch to light mode'));
    expect(brightness(tester), Brightness.light);
    expect(prefs.getString('theme'), 'light');
  });

  testWidgets('saved choices are restored when the app starts', (tester) async {
    await start(tester, {'lang': 'zh', 'theme': 'dark'});
    expect(find.text('今日營養'), findsOneWidget);
    expect(brightness(tester), Brightness.dark);
    expect(find.byTooltip('切換為淺色模式'), findsOneWidget);
  });

  testWidgets('without a saved choice the app follows the device language and theme', (tester) async {
    tester.platformDispatcher.localeTestValue = const Locale('zh', 'TW');
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await start(tester, {});
    expect(find.text('今日營養'), findsOneWidget);
    expect(brightness(tester), Brightness.dark);
  });

  testWidgets('a chosen language wins over the device language', (tester) async {
    tester.platformDispatcher.localeTestValue = const Locale('zh', 'TW');
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await start(tester, {'lang': 'en'});
    expect(find.text('Today\'s nutrition'), findsOneWidget);
  });
}
