import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:nutrisnap/analysis.dart';

void main() {
  final photo = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
  );
  final meal = {
    'name': 'Sushi',
    'kcal': 250,
    'protein': 13,
    'fat': 6,
    'carbs': 35,
    'fiber': 2,
    'items': ['rice'],
  };

  test('backend needs no configuration and never receives a personal key', () async {
    final client = MockClient((request) async {
      expect(request.url, Uri.parse('https://nutrisnap-backend.lin3598197.workers.dev/api/analyze'));
      expect(request.headers.containsKey('x-api-key'), isFalse);
      expect(jsonDecode(request.body), {'image': base64Encode(photo)});
      return http.Response(jsonEncode(meal), 200);
    });
    expect(await analyzePhoto(client, photo, source: AiSource.backend, apiKey: 'unused'), meal);
  });

  test('BYOK uses the selected model at Anthropic only', () async {
    final client = MockClient((request) async {
      expect(request.url, Uri.https('api.anthropic.com', '/v1/messages'));
      expect(request.headers['x-api-key'], 'test-only');
      final body = jsonDecode(request.body);
      expect(body['model'], 'my-model');
      expect(body['messages'][0]['content'][0]['source']['media_type'], 'image/png');
      return http.Response(
        jsonEncode({
          'content': [
            {'type': 'text', 'text': jsonEncode(meal)},
          ],
        }),
        200,
      );
    });
    expect(
      await analyzePhoto(client, photo, source: AiSource.byok, apiKey: 'test-only', model: 'my-model'),
      meal,
    );
  });

  test('missing or rejected BYOK never sends a photo to the shared backend', () async {
    int calls = 0;
    final client = MockClient((request) async {
      calls++;
      expect(request.url.host, 'api.anthropic.com');
      return http.Response('', 401);
    });
    await expectLater(analyzePhoto(client, photo, source: AiSource.byok), throwsA(isA<AnalysisError>()));
    expect(calls, 0);
    await expectLater(
      analyzePhoto(client, photo, source: AiSource.byok, apiKey: 'invalid'),
      throwsA(isA<AnalysisError>()),
    );
    expect(calls, 1);
  });

  test('bad nutrition data is rejected before it can reach the log', () async {
    final client = MockClient((_) async => http.Response(jsonEncode({...meal, 'kcal': 'unknown'}), 200));
    await expectLater(analyzePhoto(client, photo, source: AiSource.backend), throwsFormatException);
  });
}
