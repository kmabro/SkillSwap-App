import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:skillswap_mobile/core/errors/failures.dart';
import 'package:skillswap_mobile/services/repositories/assistant_repository.dart';

void main() {
  setUpAll(() {
    SharedPreferences.setMockInitialValues({});
  });

  Map<String, dynamic> groqBody(http.Request req) =>
      jsonDecode(req.body) as Map<String, dynamic>;

  test('isConfigured only with a non-empty key', () {
    expect(
        GroqAssistantRepository(
                apiKey: '', primaryModel: 'm', httpClient: http.Client())
            .isConfigured,
        isFalse);
    expect(
        GroqAssistantRepository(
                apiKey: 'gsk_x', primaryModel: 'm', httpClient: http.Client())
            .isConfigured,
        isTrue);
  });

  test('sendMessage posts to Groq with the SkillSwap system prompt',
      () async {
    late http.Request captured;
    final repo = GroqAssistantRepository(
      apiKey: 'gsk_test',
      primaryModel: 'llama-3.1-8b-instant',
      httpClient: MockClient((req) async {
        captured = req;
        return http.Response(
          jsonEncode({
            'choices': [
              {
                'message': {'content': ' Matches need both sides. '}
              }
            ]
          }),
          200,
        );
      }),
    );

    final reply = await repo.sendMessage('How do matches work?');
    expect(reply, 'Matches need both sides.');

    expect(captured.url.toString(),
        'https://api.groq.com/openai/v1/chat/completions');
    expect(captured.headers['Authorization'], 'Bearer gsk_test');
    final body = groqBody(captured);
    expect(body['model'], 'llama-3.1-8b-instant');
    final messages = body['messages'] as List;
    expect(messages.first['role'], 'system');
    expect(messages.first['content'],
        contains('You are SkillSwap AI assistant'));
    expect(messages.first['content'], contains('Never invent features'));
    expect(messages.last['role'], 'user');
    expect(messages.last['content'], 'How do matches work?');
  });

  test('falls back to the next model when the primary one fails', () async {
    final called = <String>[];
    final repo = GroqAssistantRepository(
      apiKey: 'gsk_test',
      primaryModel: 'primary-model',
      fallbackModels: const ['fallback-model'],
      httpClient: MockClient((req) async {
        final model = groqBody(req)['model']!;
        called.add(model);
        if (model == 'primary-model') {
          return http.Response('{"error": {"message": "model decommissioned"}}',
              404);
        }
        return http.Response(
          jsonEncode({
            'choices': [
              {
                'message': {'content': 'Reply from fallback.'}
              }
            ]
          }),
          200,
        );
      }),
    );

    expect(await repo.sendMessage('hi'), 'Reply from fallback.');
    expect(called, ['primary-model', 'fallback-model']);
  });

  test('a rejected key surfaces an actionable error', () async {
    final repo = GroqAssistantRepository(
      apiKey: 'gsk_bad',
      primaryModel: 'm',
      httpClient: MockClient(
          (req) async => http.Response('{"error": {}}', 401)),
    );

    await expectLater(repo.sendMessage('hi'),
        throwsA(isA<ValidationFailure>()));
  });
}
