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
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  testWidgets('new users can save without a key and opt into a custom provider', (tester) async {
    await start(tester, {});
    expect(find.text('NutriSnap · No key needed'), findsOneWidget);
    await tap(tester, find.byTooltip('Settings'));
    expect(find.byKey(const ValueKey('apiKey')), findsNothing);
    await tap(tester, find.text('Save'));
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('aiMode'), 'backend');
    await tap(tester, find.byTooltip('Settings'));
    await tap(tester, find.text('NutriSnap (Claude)').last);
    await tap(tester, find.text('Custom provider').last);
    await tap(tester, find.text('Save'));
    expect(find.text('Enter a key or choose NutriSnap.'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('apiKey')), 'test-only');
    await tap(tester, find.text('Save'));
    expect(find.text('Custom provider · claude-sonnet-5-5'), findsOneWidget);
    expect(prefs.getString('aiMode'), 'byok');
    expect(prefs.getString('key'), isNull);
    expect(await keyStore.read(key: 'anthropicKey'), 'test-only');
  });

  testWidgets('an existing key migrates and users can switch back to Cloudflare', (tester) async {
    await start(tester, {'key': 'old-test-key', 'goal': 2200});
    final prefs = await SharedPreferences.getInstance();
    expect(find.text('Custom provider · claude-sonnet-5-5'), findsOneWidget);
    expect(prefs.getString('key'), isNull);
    expect(await keyStore.read(key: 'anthropicKey'), 'old-test-key');
    await tap(tester, find.byTooltip('Settings'));
    await tap(tester, find.text('Custom provider').last);
    await tap(tester, find.text('NutriSnap (Claude)').last);
    await tap(tester, find.text('Forget saved API key'));
    await tap(tester, find.text('Save'));
    expect(find.text('NutriSnap · No key needed'), findsOneWidget);
    expect(await keyStore.read(key: 'anthropicKey'), isNull);
    expect(prefs.getInt('goal'), 2200);
    expect(prefs.getString('aiMode'), 'backend');
  });
}
