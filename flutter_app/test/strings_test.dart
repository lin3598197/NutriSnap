import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:nutrisnap/main.dart';
import 'package:nutrisnap/strings.dart';

void main() {
  String unescape(String source) => source.replaceAll(r"\'", "'");

  test('every fixed English string in the app has a Chinese translation', () {
    final patterns = [
      RegExp(r"""\btr\('((?:[^'\\]|\\.)*)'"""),
      RegExp(r"""\bsay\('((?:[^'\\]|\\.)*)'"""),
      RegExp(r"""\bAnalysisError\('((?:[^'\\]|\\.)*)'"""),
    ];
    final missing = <String>{};
    var found = 0;
    for (final file in ['lib/main.dart', 'lib/analysis.dart']) {
      final source = File(file).readAsStringSync();
      for (final pattern in patterns) {
        for (final match in pattern.allMatches(source)) {
          final key = unescape(match.group(1)!);
          if (key.isEmpty) continue;
          found++;
          if (!zhStrings.containsKey(key)) missing.add(key);
        }
      }
    }
    expect(found, greaterThan(40), reason: 'the scan should find the app\'s strings');
    expect(missing, isEmpty, reason: 'Add these to zhStrings in lib/strings.dart');
  });

  test('demo meals and meal types are translated', () {
    for (final demo in demos) {
      for (final text in [demo['name'], ...(demo['items'] as List), demo['note']]) {
        expect(zhStrings.containsKey(text), isTrue, reason: '$text');
      }
    }
    for (final type in mealTypes) {
      expect(zhStrings.containsKey(type), isTrue, reason: type);
    }
  });

  test('a Chinese text keeps the same placeholders as its English key', () {
    final placeholder = RegExp(r'\{(\w+)\}');
    Set<String?> names(String text) => placeholder.allMatches(text).map((m) => m.group(1)).toSet();
    zhStrings.forEach((en, zh) {
      expect(names(zh), names(en), reason: en);
    });
  });

  test('translate fills placeholders and falls back to English', () {
    expect(translate(AppLang.en, 'Imported {n} meal(s).', {'n': 3}), 'Imported 3 meal(s).');
    expect(translate(AppLang.zh, 'Imported {n} meal(s).', {'n': 3}), '已匯入 3 筆餐點。');
    expect(translate(AppLang.zh, 'Not in the table {x}', {'x': 1}), 'Not in the table 1');
    expect(translate(AppLang.zh, ''), '');
  });
}
