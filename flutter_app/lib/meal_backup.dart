import 'dart:convert';

typedef MealLog = Map<String, List<Map<String, dynamic>>>;

/// Imports the meal data saved by the original Android app.
({MealLog log, int added}) mergeMealBackup(MealLog existing, String backup) {
  final decoded = jsonDecode(backup);
  if (decoded is! Map<String, dynamic>) throw const FormatException();
  final merged = existing.map((date, meals) => MapEntry(date, [...meals]));
  var added = 0;
  for (final entry in decoded.entries) {
    final date = DateTime.tryParse(entry.key);
    if (date == null || date.toIso8601String().split('T').first != entry.key || entry.value is! List) {
      throw const FormatException();
    }
    final meals = merged.putIfAbsent(entry.key, () => []);
    final ids = meals.map((meal) => meal['id']).toSet();
    for (final meal in entry.value as List) {
      if (meal is! Map<String, dynamic> ||
          meal['id'] is! int ||
          meal['meal'] is! String ||
          meal['name'] is! String) {
        throw const FormatException();
      }
      for (final nutrient in ['kcal', 'protein', 'carbs', 'fat', 'fiber']) {
        final value = meal[nutrient];
        if (value is! num || !value.isFinite || value < 0) {
          throw const FormatException();
        }
      }
      if (ids.add(meal['id'])) {
        meals.add(meal);
        added++;
      }
    }
  }
  return (log: merged, added: added);
}
