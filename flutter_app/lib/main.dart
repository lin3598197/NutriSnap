import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';

const model = 'claude-sonnet-5-5';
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
  {'name': '雞腿便當', 'items': ['滷雞腿', '白飯', '炒青菜', '滷蛋'], 'kcal': 820, 'protein': 38, 'carbs': 98, 'fat': 28, 'fiber': 4, 'note': '碳水與油脂偏高，蔬菜偏少。'},
  {'name': '鮭魚沙拉', 'items': ['烤鮭魚', '生菜', '番茄', '酪梨'], 'kcal': 480, 'protein': 31, 'carbs': 16, 'fat': 32, 'fiber': 9, 'note': '蛋白質與好油脂充足，纖維佳。'},
  {'name': '牛肉麵', 'items': ['牛腱', '麵條', '青菜', '湯'], 'kcal': 700, 'protein': 32, 'carbs': 92, 'fat': 22, 'fiber': 5, 'note': '湯頭鈉含量可能偏高。'},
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
  Map<String, List<Map<String, dynamic>>> log = {};
  String apiKey = '';
  int goal = 2000;
  File? picked;
  Map<String, dynamic>? current;
  double scale = 1;
  String meal = '午餐';
  bool busy = false;
  String status = '';

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((p) {
      prefs = p;
      apiKey = p.getString('key') ?? '';
      goal = p.getInt('goal') ?? 2000;
      final raw = p.getString('log');
      if (raw != null) {
        final m = jsonDecode(raw) as Map<String, dynamic>;
        log = m.map((k, v) => MapEntry(k, (v as List).map((e) => Map<String, dynamic>.from(e)).toList()));
      }
      setState(() => ready = true);
    });
  }

  void save() => prefs.setString('log', jsonEncode(log));
  List<Map<String, dynamic>> get todayEntries => log[dayKey(DateTime.now())] ?? [];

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
    final x = await ImagePicker().pickImage(source: src, maxWidth: 1024, imageQuality: 80);
    if (x == null) return;
    setState(() {
      picked = File(x.path);
      current = null;
      status = '';
    });
  }

  Future<void> analyze() async {
    if (apiKey.isEmpty) {
      setState(() => status = '請先到設定填入 API Key，或按「試用範例」');
      return;
    }
    setState(() {
      busy = true;
      status = '分析中…';
    });
    try {
      final b64 = base64Encode(await picked!.readAsBytes());
      const prompt = '你是營養師。分析這張食物照片，估計「一份」的營養。只輸出 JSON，不要其他文字：'
          '{"name":"料理名稱(繁體中文)","items":["食材1"],"kcal":數字,"protein":克,"carbs":克,"fat":克,"fiber":克,"note":"一句話營養評語(繁體中文)"}'
          '若照片不是食物，回傳 {"error":"不是食物"}。';
      final r = await http.post(
        Uri.parse('https://api.anthropic.com/v1/messages'),
        headers: {'content-type': 'application/json', 'x-api-key': apiKey, 'anthropic-version': '2023-06-01'},
        body: jsonEncode({
          'model': model,
          'max_tokens': 600,
          'messages': [
            {
              'role': 'user',
              'content': [
                {'type': 'image', 'source': {'type': 'base64', 'media_type': 'image/jpeg', 'data': b64}},
                {'type': 'text', 'text': prompt},
              ]
            }
          ],
        }),
      );
      if (r.statusCode != 200) throw 'API 錯誤 ${r.statusCode}';
      final text = (jsonDecode(utf8.decode(r.bodyBytes))['content'] as List).map((b) => b['text'] ?? '').join();
      final m = RegExp(r'\{[\s\S]*\}').firstMatch(text);
      if (m == null) throw '無法解析回應';
      final j = jsonDecode(m.group(0)!) as Map<String, dynamic>;
      if (j['error'] != null) throw j['error'];
      setState(() {
        current = j;
        scale = 1;
        status = '完成，可調整份量後加入紀錄';
      });
    } catch (e) {
      setState(() => status = '$e');
    } finally {
      setState(() => busy = false);
    }
  }

  void demo() => setState(() {
        picked = null;
        current = (demos..shuffle()).first;
        scale = 1;
        status = '示範模式：以下為範例資料';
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
      status = '已加入今日紀錄 ✅';
    });
    save();
  }

  (int?, List<String>) balance(Map<String, double> t) {
    if (t['kcal']! == 0) return (null, ['先記錄第一餐吧！']);
    final e = {'p': t['protein']! * 4, 'c': t['carbs']! * 4, 'f': t['fat']! * 9};
    final sum = e.values.fold(0.0, (a, b) => a + b);
    final range = {'p': [15.0, 25.0], 'c': [45.0, 60.0], 'f': [20.0, 35.0]};
    const names = {'p': '蛋白質', 'c': '碳水', 'f': '脂肪'};
    double score = 100;
    final tips = <String>[];
    for (final k in ['p', 'c', 'f']) {
      final pct = e[k]! / sum * 100;
      final lo = range[k]![0], hi = range[k]![1];
      final off = pct < lo ? lo - pct : (pct > hi ? pct - hi : 0.0);
      score -= off * 1.2;
      if (off > 0) tips.add('${names[k]}佔 ${pct.round()}%，${pct < lo ? '偏低' : '偏高'}（建議 ${lo.round()}-${hi.round()}%）');
    }
    if (t['fiber']! < fiberGoal * 0.6) {
      score -= 10;
      tips.add('纖維僅 ${t['fiber']!.round()}g，多吃蔬菜、全穀');
    }
    final r = t['kcal']! / goal;
    if (r > 1.1) {
      score -= ((r - 1.1) * 50).clamp(0, 20).toDouble();
      tips.add('熱量已超過目標');
    }
    if (tips.isEmpty) tips.add('目前很均衡，繼續保持 👍');
    return (score.clamp(0, 100).round(), tips);
  }

  Future<void> settings() async {
    final kc = TextEditingController(text: apiKey);
    final gc = TextEditingController(text: '$goal');
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('設定'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: kc, obscureText: true, decoration: const InputDecoration(labelText: 'Anthropic API Key（只存在本機）')),
          TextField(controller: gc, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: '每日熱量目標 (kcal)')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('取消')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('儲存')),
        ],
      ),
    );
    if (ok == true) {
      apiKey = kc.text.trim();
      goal = int.tryParse(gc.text) ?? 2000;
      prefs.setString('key', apiKey);
      prefs.setInt('goal', goal);
      setState(() {});
    }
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
        actions: [IconButton(onPressed: settings, icon: const Icon(Icons.settings))],
      ),
      body: ListView(padding: const EdgeInsets.all(12), children: [
        card([
          const Text('今日營養', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Text.rich(TextSpan(children: [
            TextSpan(text: '${t['kcal']!.round()}', style: const TextStyle(fontSize: 34, fontWeight: FontWeight.bold)),
            TextSpan(text: ' / $goal kcal', style: const TextStyle(color: Colors.grey)),
          ])),
          bar(t['kcal']! / goal, t['kcal']! > goal ? Colors.red : green),
          const SizedBox(height: 12),
          macro('蛋白質', t['protein']!, goals['protein']!, Colors.red),
          macro('碳水', t['carbs']!, goals['carbs']!, Colors.amber),
          macro('脂肪', t['fat']!, goals['fat']!, Colors.blue),
          macro('纖維', t['fiber']!, goals['fiber']!, Colors.purple),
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
                const Text('營養均衡分數', style: TextStyle(fontWeight: FontWeight.bold)),
                for (final s in tips) Text('• $s', style: const TextStyle(color: Colors.grey, fontSize: 13)),
              ]),
            ),
          ]),
        ]),
        card([
          const Text('拍照分析', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          if (picked != null) ClipRRect(borderRadius: BorderRadius.circular(12), child: Image.file(picked!, height: 220, width: double.infinity, fit: BoxFit.cover)),
          Wrap(spacing: 8, children: [
            OutlinedButton.icon(onPressed: () => pick(ImageSource.camera), icon: const Icon(Icons.photo_camera), label: const Text('拍照')),
            OutlinedButton.icon(onPressed: () => pick(ImageSource.gallery), icon: const Icon(Icons.photo_library), label: const Text('相簿')),
            TextButton(onPressed: demo, child: const Text('試用範例')),
          ]),
          const SizedBox(height: 8),
          FilledButton(onPressed: picked == null || busy ? null : analyze, child: const Text('分析這張照片')),
          if (status.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(status, style: const TextStyle(color: Colors.grey))),
          if (current != null) ...resultView(),
        ]),
        card([
          const Text('今天吃了什麼', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
          if (todayEntries.isEmpty) const Padding(padding: EdgeInsets.all(12), child: Center(child: Text('還沒有紀錄', style: TextStyle(color: Colors.grey)))),
          for (final e in todayEntries)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text('${e['meal']}｜${e['name']}'),
              subtitle: Text('${e['kcal']} kcal · 蛋白 ${e['protein']}g · 碳水 ${e['carbs']}g · 脂 ${e['fat']}g'),
              trailing: IconButton(
                icon: const Icon(Icons.close, color: Colors.red),
                onPressed: () {
                  setState(() => log[dayKey(DateTime.now())]!.removeWhere((x) => x['id'] == e['id']));
                  save();
                },
              ),
            ),
        ]),
        card([
          const Text('近 7 天熱量', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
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
        const Text('份量 '),
        IconButton(onPressed: () => setState(() => scale = (scale - 0.25).clamp(0.25, 5.0).toDouble()), icon: const Icon(Icons.remove_circle_outline)),
        Text('$scale'),
        IconButton(onPressed: () => setState(() => scale = (scale + 0.25).clamp(0.25, 5.0).toDouble()), icon: const Icon(Icons.add_circle_outline)),
        const Spacer(),
        DropdownButton<String>(
          value: meal,
          items: ['早餐', '午餐', '晚餐', '點心'].map((m) => DropdownMenuItem(value: m, child: Text(m))).toList(),
          onChanged: (v) => setState(() => meal = v!),
        ),
      ]),
      Text('熱量 ${(n(c['kcal']) * s).round()} kcal　蛋白質 ${(n(c['protein']) * s).toStringAsFixed(1)} g\n'
          '碳水 ${(n(c['carbs']) * s).toStringAsFixed(1)} g　脂肪 ${(n(c['fat']) * s).toStringAsFixed(1)} g　纖維 ${(n(c['fiber']) * s).toStringAsFixed(1)} g'),
      const SizedBox(height: 4),
      Text('${(c['items'] as List?)?.isNotEmpty == true ? '食材：${(c['items'] as List).join('、')}。 ' : ''}${c['note'] ?? ''}', style: const TextStyle(color: Colors.grey, fontSize: 13)),
      const SizedBox(height: 8),
      FilledButton.icon(onPressed: addEntry, icon: const Icon(Icons.add), label: const Text('加入今日紀錄')),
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
