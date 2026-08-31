import 'package:google_generative_ai/google_generative_ai.dart';

import '../../core/errors/app_exception.dart';
import '../../core/utils/app_logger.dart';
import '../../core/utils/gemini_error_mapper.dart';
import 'ai_provider.dart';
import 'gemini_config.dart';

/// Google Gemini provider, used to word the coach's notes.
class GeminiAiProvider implements AiProvider {
  GeminiAiProvider({String? apiKey, String? model})
      : _apiKey = apiKey,
        _modelOverride = model;

  final String? _apiKey;
  final String? _modelOverride;

  Future<String> _key() async {
    final key = _apiKey ?? await GeminiConfig.getApiKey();
    if (key == null || key.isEmpty) {
      AppLogger.warning('Gemini', 'API key not found — ensure config/secrets.json exists with GEMINI_API_KEY');
      throw const AiServiceException(
        'AI service is temporarily unavailable.',
        code: 'missing_api_key',
      );
    }
    return key;
  }

  Future<List<String>> _modelsToTry() async {
    final primary = _modelOverride ?? await GeminiConfig.getModel();
    return [
      primary,
      ...GeminiConfig.fallbackModels.where((m) => m != primary),
    ];
  }

  bool _shouldTryNextModel(Object error) {
    final lower = error.toString().toLowerCase();
    return lower.contains('not found') ||
        lower.contains('not_found') ||
        lower.contains('is not supported') ||
        lower.contains('no longer available') ||
        lower.contains('404') ||
        (lower.contains('quota') && lower.contains('limit: 0'));
  }

  Future<String> _generateText({
    required String apiKey,
    required String systemPrompt,
    required String userPrompt,
    double temperature = 0.7,
  }) async {
    final models = await _modelsToTry();
    final errors = <Object>[];
    StackTrace? lastStack;

    for (final modelName in models) {
      AppLogger.debug('Gemini', 'Trying model=$modelName');
      try {
        final generativeModel = GenerativeModel(
          model: modelName,
          apiKey: apiKey,
          systemInstruction: Content.system(systemPrompt),
          generationConfig: GenerationConfig(temperature: temperature),
        );
        final response = await generativeModel.generateContent([
          Content.text(userPrompt),
        ]);
        if (modelName != models.first) {
          AppLogger.info('Gemini', 'Using fallback model=$modelName');
        }
        return response.text?.trim() ?? '';
      } catch (e, stack) {
        errors.add(e);
        lastStack = stack;
        AppLogger.warning('Gemini', 'Model $modelName failed: $e');

        final retrySeconds = _parseRetrySeconds(e.toString());
        if (retrySeconds != null && retrySeconds <= 15) {
          AppLogger.info('Gemini', 'Rate limited — retrying $modelName in ${retrySeconds}s');
          await Future<void>.delayed(Duration(seconds: retrySeconds));
          try {
            final retryModel = GenerativeModel(
              model: modelName,
              apiKey: apiKey,
              systemInstruction: Content.system(systemPrompt),
              generationConfig: GenerationConfig(temperature: temperature),
            );
            final response = await retryModel.generateContent([
              Content.text(userPrompt),
            ]);
            return response.text?.trim() ?? '';
          } catch (retryError, retryStack) {
            errors.add(retryError);
            lastStack = retryStack;
            AppLogger.warning('Gemini', 'Retry for $modelName failed: $retryError');
          }
        }

        if (_shouldTryNextModel(e) && modelName != models.last) {
          continue;
        }
        break;
      }
    }

    final bestError = _pickBestError(errors);
    final mapped = mapGeminiError(bestError);
    AppLogger.error(
      'Gemini',
      'All models failed (${mapped.code ?? 'unknown'})',
      bestError,
      lastStack,
    );
    throw mapped;
  }

  Object _pickBestError(List<Object> errors) {
    if (errors.isEmpty) return 'Unknown Gemini error';
    for (final e in errors) {
      if (isQuotaExceededError(e)) return e;
    }
    return errors.last;
  }

  int? _parseRetrySeconds(String text) {
    final match = RegExp(r'retry in ([\d.]+)s', caseSensitive: false).firstMatch(text);
    if (match == null) return null;
    return double.tryParse(match.group(1) ?? '')?.ceil();
  }

  @override
  String get name => 'gemini';

  @override
  Future<String> complete({
    required String systemPrompt,
    required String userPrompt,
    double temperature = 0.7,
  }) async {
    final apiKey = await _key();
    return _generateText(
      apiKey: apiKey,
      systemPrompt: systemPrompt,
      userPrompt: userPrompt,
      temperature: temperature,
    );
  }

  @override
  Future<String> chat({
    required List<Map<String, String>> messages,
    double temperature = 0.7,
  }) async {
    final apiKey = await _key();
    final models = await _modelsToTry();
    final system = messages.firstWhere(
      (m) => m['role'] == 'system',
      orElse: () => {'content': 'You are a helpful AI coach.'},
    )['content'];

    Object? lastError;
    StackTrace? lastStack;

    for (final modelName in models) {
      try {
        final generativeModel = GenerativeModel(
          model: modelName,
          apiKey: apiKey,
          systemInstruction: Content.system(system ?? ''),
          generationConfig: GenerationConfig(temperature: temperature),
        );

        final history = <Content>[];
        for (final msg in messages) {
          if (msg['role'] == 'system') continue;
          final role = msg['role'] == 'user' ? 'user' : 'model';
          history.add(Content(role, [TextPart(msg['content'] ?? '')]));
        }

        final chat = generativeModel.startChat(
          history: history.take(history.length - 1).toList(),
        );
        final last = history.isNotEmpty ? history.last : Content.text('');
        final response = await chat.sendMessage(last);
        return response.text?.trim() ?? '';
      } catch (e, stack) {
        lastError = e;
        lastStack = stack;
        if (_shouldTryNextModel(e) && modelName != models.last) continue;
        break;
      }
    }

    final mapped = mapGeminiError(lastError ?? 'Unknown Gemini error');
    AppLogger.error('Gemini', 'Chat failed (${mapped.code})', lastError, lastStack);
    throw mapped;
  }
}
