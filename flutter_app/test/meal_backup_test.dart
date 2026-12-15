import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:nutrisnap/meal_backup.dart';

void main() {
  const day = '2026-12-14';
  final oldMeal = <String, dynamic>{
    'id': 1,
    'meal': 'Lunch',
    'name': '雞腿便當',
    'kcal': 510,
    'protein': 30,
    'carbs': 61,
    'fat': 15,
    'fiber': 5,
  };
  final existingMeal = {...oldMeal, 'id': 2, 'name': 'Salad'};

  test('merges legacy meals and avoids duplicates on retry', () {
    final existing = <String, List<Map<String, dynamic>>>{
      day: [existingMeal],
    };
    final backup = jsonEncode({
      day: [oldMeal],
    });
    final result = mergeMealBackup(existing, backup);
    expect(result.added, 1);
    expect(result.log[day], [existingMeal, oldMeal]);
    expect(existing[day], [existingMeal]);
    expect(mergeMealBackup(result.log, backup).added, 0);
  });

  test('rejects malformed history without adding any meals', () {
    final existing = <String, List<Map<String, dynamic>>>{};
    final backup = jsonEncode({
      day: [
        oldMeal,
        {...oldMeal, 'kcal': 'unknown'},
      ],
    });
    expect(() => mergeMealBackup(existing, backup), throwsFormatException);
    expect(existing, isEmpty);
  });
}
