import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:file_selector/file_selector.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'analysis.dart';
import 'meal_backup.dart';

const keyStore = FlutterSecureStorage();
const fiberGoal = 25.0;
const green = Color(0xFF2F9E6B);

void main() => runApp(const NutriSnapApp());

class NutriSnapApp extends StatelessWidget {
  const NutriSnapApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'NutriSnap',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(colorSchemeSeed: green, useMaterial3: true),
        home: const Home(),
      );
}

final demos = <Map<String, dynamic>>[
  {'name': 'Chicken Drumstick Bento', 'items': ['braised chicken leg', 'white rice', 'stir-fried greens', 'braised egg'], 'kcal': 820, 'protein': 38, 'carbs': 98, 'fat': 28, 'fiber': 4, 'note': 'High in carbs and fat, light on vegetables.'},
  {'name': 'Salmon Salad', 'items': ['grilled salmon', 'lettuce', 'tomato', 'avocado'], 'kcal': 480, 'protein': 31, 'carbs': 16, 'fat': 32, 'fiber': 9, 'note': 'Plenty of protein and healthy fats; good fiber.'},
  {'name': 'Beef Noodle Soup', 'items': ['beef shank', 'noodles', 'greens', 'broth'], 'kcal': 700, 'protein': 32, 'carbs': 92, 'fat': 22, 'fiber': 5, 'note': 'Broth may be high in sodium.'},
];

String dayKey(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
double n(dynamic v) => (v as num).toDouble();

class Home extends StatefulWidget {
  const Home({super.key});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  late SharedPreferences prefs;
  bool ready = false;
  MealLog log = {};
  bool importing = false;
  String apiKey = '';
  AiSource source = AiSource.backend;
  String aiModel = defaultModel;
  String baseUrl = defaultBaseUrl;
  ApiFormat apiFormat = ApiFormat.anthropic;
  int goal = 2000;
  File? picked;
  Map<String, dynamic>? current;
  double scale = 1;
  String meal = 'Lunch';
  bool busy = false;
  String status = '';

  @override
  void initState() {
    super.initState();
    loadSettings();
  }

  Future<void> loadSettings() async {
    prefs = await SharedPreferences.getInstance();
    final legacyKey = prefs.getString('key')?.trim() ?? '';
    final savedSource = prefs.getString('aiMode');
    try {
      apiKey = await keyStore.read(key: 'anthropicKey') ?? legacyKey;
      if (legacyKey.isNotEmpty) {
        await keyStore.write(key: 'anthropicKey', value: apiKey);
        await prefs.remove('key');
      }
    } catch (_) {
      apiKey = legacyKey;
      if (savedSource == 'byok' || legacyKey.isNotEmpty) {
        status = 'Could not open secure storage. Check AI settings before analyzing.';
      }
    }
    source = savedSource == 'byok' || (savedSource == null && apiKey.isNotEmpty)
        ? AiSource.byok : AiSource.backend;
    aiModel = prefs.getString('aiModel') ?? defaultModel;
    baseUrl = prefs.getString('aiBaseUrl') ?? defaultBaseUrl;
    apiFormat = prefs.getString('aiFormat') == 'openai' ? ApiFormat.openai : ApiFormat.anthropic;
    final storedGoal = prefs.getInt('goal') ?? 2000;
    goal = storedGoal > 0 ? storedGoal : 2000;
    final raw = prefs.getString('log');
    if (raw != null) {
      final m = jsonDecode(raw) as Map<String, dynamic>;
      log = m.map((k, v) => MapEntry(k, (v as List).map((e) => Map<String, dynamic>.from(e)).toList()));
    }
    if (mounted) setState(() => ready = true);
  }

  void save() => prefs.setString('log', jsonEncode(log));
  List<Map<String, dynamic>> get todayEntries => log[dayKey(DateTime.now())] ?? [];

  Future<void> importMeals() async {
    setState(() => importing = true);
    String? message;
    try {
      final file = await openFile();
      if (file == null || !mounted) return;
      if (await file.length() > 20 * 1024 * 1024) {
        throw const FormatException();
      }
      final backup = await file.readAsString();
      if (!mounted) return;
      final result = mergeMealBackup(log, backup);
      if (result.added == 0) {
        message = 'No new meals to import.';
      } else {
        if (!await prefs.setString('log', jsonEncode(result.log))) {
          message = 'Could not save the meal backup.';
        } else if (mounted) {
          setState(() => log = result.log);
          message = 'Imported ${result.added} meal(s).';
        }
      }
    } on FormatException {
      message = 'Choose a valid NutriSnap meal backup.';
    } catch (_) {
      message = 'Could not read the meal backup.';
    } finally {
      if (mounted) {
        setState(() => importing = false);
        if (message != null) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
        }
      }
    }
  }

  Map<String, double> totals(List<Map<String, dynamic>> es) {
    final t = {'kcal': 0.0, 'protein': 0.0, 'carbs': 0.0, 'fat': 0.0, 'fiber': 0.0};
    for (final e in es) {
      for (final k in t.keys) {
        t[k] = t[k]! + n(e[k]);
      }
    }
    return t;
  }

  Future<void> pick(ImageSource src) async {
    final x = await ImagePicker().pickImage(source: src, maxWidth: 1024, maxHeight: 1024, imageQuality: 80);
    if (x == null || !mounted) return;
    setState(() {
      picked = File(x.path);
      current = null;
      status = '';
    });
  }

  Future<void> analyze() async {
    if (source == AiSource.byok && apiKey.isEmpty) {
      await settings();
      return;
    }
    setState(() {
      busy = true;
      current = null;
      status = 'Analyzing…';
    });
    final client = http.Client();
    try {
      final result = await analyzePhoto(client, await picked!.readAsBytes(),
        source: source, apiKey: source == AiSource.byok ? apiKey : '', model: aiModel,
        baseUrl: baseUrl, format: apiFormat,
      ).timeout(const Duration(seconds: 60));
      if (!mounted) return;
      setState(() {
        current = result;
        scale = 1;
        status = 'Done. Adjust the portion, then add to your log';
      });
    } on AnalysisError catch (error) {
      status = error.message;
    } on TimeoutException {
      status = 'Analysis timed out. Try again.';
    } on http.ClientException {
      status = 'Could not connect. Check your internet connection.';
    } catch (_) {
      status = 'Could not analyze this photo. Try another image.';
    } finally {
      client.close();
      if (mounted) setState(() => busy = false);
    }
  }

  void demo() => setState(() {
        picked = null;
        current = (demos..shuffle()).first;
        scale = 1;
        status = 'Demo mode: sample data below';
      });

  void addEntry() {
    final c = current!;
    final e = <String, dynamic>{
      'id': DateTime.now().millisecondsSinceEpoch,
      'meal': meal,
      'name': c['name'],
      'kcal': (n(c['kcal']) * scale).round(),
      'protein': double.parse((n(c['protein']) * scale).toStringAsFixed(1)),
      'carbs': double.parse((n(c['carbs']) * scale).toStringAsFixed(1)),
      'fat': double.parse((n(c['fat']) * scale).toStringAsFixed(1)),
      'fiber': double.parse((n(c['fiber']) * scale).toStringAsFixed(1)),
    };
    setState(() {
      (log[dayKey(DateTime.now())] ??= []).add(e);
      current = null;
      picked = null;
      status = 'Added to today\'s log ✅';
    });
    save();
  }

  (int?, List<String>) balance(Map<String, double> t) {
    if (t['kcal']! == 0) return (null, ['Log your first meal to get started!']);
    final e = {'p': t['protein']! * 4, 'c': t['carbs']! * 4, 'f': t['fat']! * 9};
    final sum = e.values.fold(0.0, (a, b) => a + b);
    if (sum == 0) return (null, ['No macronutrients recorded yet.']);
    final range = {'p': [15.0, 25.0], 'c': [45.0, 60.0], 'f': [20.0, 35.0]};
    const names = {'p': 'Protein', 'c': 'Carbs', 'f': 'Fat'};
    double score = 100;
    final tips = <String>[];
    for (final k in ['p', 'c', 'f']) {
      final pct = e[k]! / sum * 100;
      final lo = range[k]![0], hi = range[k]![1];
      final off = pct < lo ? lo - pct : (pct > hi ? pct - hi : 0.0);
      score -= off * 1.2;
      if (off > 0) tips.add('${names[k]} is ${pct.round()}% of calories, ${pct < lo ? 'low' : 'high'} (aim for ${lo.round()}-${hi.round()}%)');
    }
    if (t['fiber']! < fiberGoal * 0.6) {
      score -= 10;
      tips.add('Only ${t['fiber']!.round()}g fiber; eat more vegetables and whole grains');
    }
    final r = t['kcal']! / goal;
    if (r > 1.1) {
      score -= ((r - 1.1) * 50).clamp(0, 20).toDouble();
      tips.add('Calories are over your goal');
    }
    if (tips.isEmpty) tips.add('Well balanced so far, keep it up 👍');
    return (score.clamp(0, 100).round(), tips);
  }

  Future<void> settings() async {
    final form = GlobalKey<FormState>();
    var selected = source;
    var key = apiKey;
    var model = aiModel;
    var url = baseUrl;
    var format = apiFormat;
    var dailyGoal = goal;
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => StatefulBuilder(builder: (context, update) => AlertDialog(
        title: const Text('Settings'),
        scrollable: true,
        content: Form(
          key: form,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            DropdownButtonFormField<AiSource>(
              initialValue: selected, isExpanded: true,
              decoration: const InputDecoration(labelText: 'AI source'),
              items: const [
                DropdownMenuItem(value: AiSource.backend, child: Text('NutriSnap (Claude)')),
                DropdownMenuItem(value: AiSource.byok, child: Text('Custom provider')),
              ],
              onChanged: (v) => update(() => selected = v!),
            ),
            const SizedBox(height: 12),
            if (selected == AiSource.backend) ...[
              const Text('Photos go to the NutriSnap server, which asks Claude to estimate nutrition. No API key needed.'),
              if (key.isNotEmpty) TextButton(
                onPressed: () => update(() => key = ''),
                child: const Text('Forget saved API key'),
              ),
            ] else ...[
              DropdownButtonFormField<ApiFormat>(
                initialValue: format, isExpanded: true,
                decoration: const InputDecoration(labelText: 'API format'),
                items: const [
                  DropdownMenuItem(value: ApiFormat.anthropic, child: Text('Anthropic Messages')),
                  DropdownMenuItem(value: ApiFormat.openai, child: Text('OpenAI-compatible')),
                ],
                onChanged: (v) => update(() => format = v!),
              ),
              TextFormField(
                key: const ValueKey('baseUrl'), initialValue: url, autocorrect: false,
                keyboardType: TextInputType.url,
                decoration: const InputDecoration(labelText: 'Base URL', hintText: defaultBaseUrl),
                validator: (v) {
                  try {
                    providerEndpoint(v ?? '', format);
                    return null;
                  } on AnalysisError catch (e) {
                    return e.message;
                  }
                },
                onChanged: (v) => url = v.trim(),
              ),
              TextFormField(
                key: const ValueKey('apiKey'), initialValue: key, obscureText: true,
                autocorrect: false, enableSuggestions: false,
                decoration: const InputDecoration(labelText: 'API key'),
                validator: (v) => (v ?? '').trim().isEmpty ? 'Enter a key or choose NutriSnap.' : null,
                onChanged: (v) => key = v.trim(),
              ),
              TextFormField(
                key: const ValueKey('model'), initialValue: model, autocorrect: false,
                decoration: const InputDecoration(labelText: 'Model ID', hintText: defaultModel),
                onChanged: (v) => model = v.trim(),
              ),
              const SizedBox(height: 8),
              const Text('Photos go directly to this provider and use your account. The model must accept image input. Your key is stored securely on this device.'),
            ],
            TextFormField(
              key: const ValueKey('goal'), initialValue: '$goal',
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Daily calorie goal (kcal)'),
              validator: (v) => (int.tryParse(v ?? '') ?? 0) > 0 ? null : 'Enter a positive number.',
              onSaved: (v) => dailyGoal = int.parse(v!),
            ),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(
            onPressed: () {
              if (!form.currentState!.validate()) return;
              form.currentState!.save();
              Navigator.pop(context, true);
            },
            child: const Text('Save'),
          ),
        ],
      )),
    );
    if (ok != true || !mounted) return;
    try {
      if (key != apiKey) {
        if (key.isEmpty) {
          await keyStore.delete(key: 'anthropicKey');
        } else {
          await keyStore.write(key: 'anthropicKey', value: key);
        }
        await prefs.remove('key');
      }
      apiKey = key;
      source = selected;
      aiModel = model.isEmpty ? defaultModel : model;
      baseUrl = url.isEmpty ? defaultBaseUrl : url;
      apiFormat = format;
      goal = dailyGoal;
      await prefs.setString('aiMode', source.name);
      await prefs.setString('aiModel', aiModel);
      await prefs.setString('aiBaseUrl', baseUrl);
      await prefs.setString('aiFormat', apiFormat.name);
      await prefs.setInt('goal', goal);
      status = '';
    } catch (_) {
      status = 'Could not save your AI settings. Please try again.';
    }
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    if (!ready) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    final t = totals(todayEntries);
    final (score, tips) = balance(t);
    final goals = {
      'protein': goal * 0.2 / 4,
      'carbs': goal * 0.5 / 4,
      'fat': goal * 0.3 / 9,
      'fiber': fiberGoal,
    };
    return Scaffold(
      appBar: AppBar(
        backgroundColor: green,
        foregroundColor: Colors.white,
        title: const Text('🍽️ NutriSnap'),
        actions: [IconButton(onPressed: busy ? null : settings, tooltip: 'Settings', icon: const Icon(Icons.settings))],
      ),
      body: ListView(padding: const EdgeInsets.all(12), children: [
        card([
          const Text('Today\'s nutrition', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Text.rich(TextSpan(children: [
            TextSpan(text: '${t['kcal']!.round()}', style: const TextStyle(fontSize: 34, fontWeight: FontWeight.bold)),
            TextSpan(text: ' / $goal kcal', style: const TextStyle(color: Colors.grey)),
          ])),
          bar(t['kcal']! / goal, t['kcal']! > goal ? Colors.red : green),
          const SizedBox(height: 12),
          macro('Protein', t['protein']!, goals['protein']!, Colors.red),
          macro('Carbs', t['carbs']!, goals['carbs']!, Colors.amber),
          macro('Fat', t['fat']!, goals['fat']!, Colors.blue),
          macro('Fiber', t['fiber']!, goals['fiber']!, Colors.purple),
          const Divider(height: 24),
          Row(children: [
            CircleAvatar(
              radius: 36,
              backgroundColor: score == null || score >= 75 ? const Color(0xFFD9F1E4) : (score < 50 ? Colors.red.shade100 : Colors.amber.shade100),
              child: Text(score?.toString() ?? '--', style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Balance score', style: TextStyle(fontWeight: FontWeight.bold)),
                for (final s in tips) Text('• $s', style: const TextStyle(color: Colors.grey, fontSize: 13)),
              ]),
            ),
          ]),
        ]),
        card([
          const Text('Analyze a photo', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: busy ? null : settings,
              icon: const Icon(Icons.tune, size: 18),
              label: Text(source == AiSource.backend ? 'NutriSnap · No key needed' : 'Custom provider · $aiModel'),
            ),
          ),
          const SizedBox(height: 8),
          if (picked != null) ClipRRect(borderRadius: BorderRadius.circular(12), child: Image.file(picked!, height: 220, width: double.infinity, fit: BoxFit.cover)),
          Wrap(spacing: 8, children: [
            OutlinedButton.icon(onPressed: busy ? null : () => pick(ImageSource.camera), icon: const Icon(Icons.photo_camera), label: const Text('Camera')),
            OutlinedButton.icon(onPressed: busy ? null : () => pick(ImageSource.gallery), icon: const Icon(Icons.photo_library), label: const Text('Gallery')),
            TextButton(onPressed: busy ? null : demo, child: const Text('Try demo')),
          ]),
          const SizedBox(height: 8),
          FilledButton(onPressed: picked == null || busy ? null : analyze, child: const Text('Analyze photo')),
          if (status.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(status, style: const TextStyle(color: Colors.grey))),
          if (current != null) ...resultView(),
        ]),
        card([
          const Text('What I ate today', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
          if (todayEntries.isEmpty) const Padding(padding: EdgeInsets.all(12), child: Center(child: Text('No entries yet', style: TextStyle(color: Colors.grey)))),
          for (final e in todayEntries)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text('${e['meal']} | ${e['name']}'),
              subtitle: Text('${e['kcal']} kcal · P ${e['protein']}g · C ${e['carbs']}g · F ${e['fat']}g'),
              trailing: IconButton(
                icon: const Icon(Icons.close, color: Colors.red),
                onPressed: importing ? null : () {
                  setState(() => log[dayKey(DateTime.now())]!.removeWhere((x) => x['id'] == e['id']));
                  save();
                },
              ),
            ),
          TextButton(
            onPressed: importing ? null : importMeals,
            child: const Text('Import meal backup'),
          ),
        ]),
        card([
          const Text('Last 7 days (kcal)', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          weekChart(),
        ]),
      ]),
    );
  }

  List<Widget> resultView() {
    final c = current!;
    final s = scale;
    return [
      const Divider(height: 24),
      Text(c['name'], style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
      Row(children: [
        const Text('Servings '),
        IconButton(onPressed: () => setState(() => scale = (scale - 0.25).clamp(0.25, 5.0).toDouble()), icon: const Icon(Icons.remove_circle_outline)),
        Text('$scale'),
        IconButton(onPressed: () => setState(() => scale = (scale + 0.25).clamp(0.25, 5.0).toDouble()), icon: const Icon(Icons.add_circle_outline)),
        const Spacer(),
        DropdownButton<String>(
          value: meal,
          items: ['Breakfast', 'Lunch', 'Dinner', 'Snack'].map((m) => DropdownMenuItem(value: m, child: Text(m))).toList(),
          onChanged: (v) => setState(() => meal = v!),
        ),
      ]),
      Text('Calories ${(n(c['kcal']) * s).round()} kcal   Protein ${(n(c['protein']) * s).toStringAsFixed(1)} g\n'
          'Carbs ${(n(c['carbs']) * s).toStringAsFixed(1)} g   Fat ${(n(c['fat']) * s).toStringAsFixed(1)} g   Fiber ${(n(c['fiber']) * s).toStringAsFixed(1)} g'),
      const SizedBox(height: 4),
      Text('${(c['items'] as List?)?.isNotEmpty == true ? 'Ingredients: ${(c['items'] as List).join(', ')}. ' : ''}${c['note'] ?? ''}', style: const TextStyle(color: Colors.grey, fontSize: 13)),
      const SizedBox(height: 8),
      FilledButton.icon(onPressed: importing ? null : addEntry, icon: const Icon(Icons.add), label: const Text('Add to today\'s log')),
    ];
  }

  Widget weekChart() {
    final days = List.generate(7, (i) => DateTime.now().subtract(Duration(days: 6 - i)));
    final vals = days.map((d) => totals(log[dayKey(d)] ?? [])['kcal']!).toList();
    final mx = vals.fold<double>(goal.toDouble(), (a, b) => b > a ? b : a);
    return SizedBox(
      height: 140,
      child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        for (var i = 0; i < 7; i++)
          Expanded(
            child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
              Text('${vals[i].round()}', style: const TextStyle(fontSize: 10, color: Colors.grey)),
              Container(
                margin: const EdgeInsets.symmetric(horizontal: 4),
                height: (vals[i] / mx * 90).clamp(2, 90).toDouble(),
                decoration: BoxDecoration(color: green, borderRadius: BorderRadius.circular(4)),
              ),
              Text('${days[i].month}/${days[i].day}', style: const TextStyle(fontSize: 10, color: Colors.grey)),
            ]),
          ),
      ]),
    );
  }

  Widget card(List<Widget> children) => Card(
        margin: const EdgeInsets.only(bottom: 12),
        child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: children)),
      );

  Widget bar(double v, Color c) => Padding(
        padding: const EdgeInsets.only(top: 6),
        child: ClipRRect(borderRadius: BorderRadius.circular(99), child: LinearProgressIndicator(value: v.clamp(0, 1).toDouble(), minHeight: 10, color: c, backgroundColor: const Color(0xFFD9F1E4))),
      );

  Widget macro(String label, double v, double g, Color c) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(children: [
          SizedBox(width: 56, child: Text(label)),
          Expanded(child: ClipRRect(borderRadius: BorderRadius.circular(99), child: LinearProgressIndicator(value: (v / g).clamp(0, 1).toDouble(), minHeight: 8, color: c, backgroundColor: const Color(0xFFD9F1E4)))),
          SizedBox(width: 84, child: Text('${v.round()} / ${g.round()} g', textAlign: TextAlign.right, style: const TextStyle(color: Colors.grey, fontSize: 12))),
        ]),
      );
}
