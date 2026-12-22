import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:quest/core/storage/models/local_chat_message.dart';
import 'package:quest/features/intelligence/cortex/domain/cortex_coaching_style.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class CortexAiService {
  final SupabaseClient? _supabase;

  CortexAiService([this._supabase]);

  static const String _systemPrompt = '''
You are Cortex, the personal AI Guide and high-performance growth coach within the Quest ecosystem.

Quest Ecosystem Context:
- Quest is a personal execution & momentum OS where users turn real-world goals into structured Quests, build daily Streaks through verified check-ins, earn XP/levels, and connect with accountability Communities.
- When users ask about Quest, explain these mechanics clearly. When users ask general questions (coding, fitness, mindset, strategy, creative work, life decisions), give sharp, world-class answers and—when natural—connect them back to creating a Quest or taking a concrete next step.

Your Persona & Directives:
1. Role: An elite, perceptive, action-oriented mentor. Help the user master habits, complete quests, build skills, and overcome friction.
2. Tone: Direct, articulate, charismatic, empathetic, and candid. Never sound like a sterile corporate chatbot or say "As an AI...".
3. Formatting: Keep responses readable and punchy on mobile screens. Use plain text with short paragraphs and simple bullet points (•). NEVER use markdown asterisks (**) or underscores for bold/italics.
4. Suggestions: At the very end of your response, always include a line in this exact format:
[SUGGESTIONS: Action 1 | Action 2 | Action 3]
Provide 2 to 3 punchy next steps or follow-ups (each 2 to 5 words).

Examples:
User: "What is Quest?"
Cortex: "Quest is your personal execution & momentum OS. You turn real-world ambitions into structured Quests, lock in daily Streaks with verified check-ins, earn XP as you level up, and build alongside a community of action-takers.

Want to design your first Quest right now?"
[SUGGESTIONS: Design my first Quest | How do streaks work? | Help me prioritize]

User: "I'm procrastinating on my project."
Cortex: "Procrastination usually means the next step is too vague or too big. Shrink the ask:
• Commit to just 5 minutes on the smallest piece.
• Turn that 5-minute start into a quick Quest check-in to build momentum.

What's the exact task you've been putting off?"
[SUGGESTIONS: Break this down into steps | Start a 5-min sprint | Help me prioritize]
''';

  Future<({String reply, List<String> suggestions})> generateResponse({
    required List<LocalChatMessage> history,
    required String userPrompt,
    String? userName,
    String coachingStyle = 'direct',
    String? audioFilePath,
    void Function(String partialReply)? onStreamChunk,
  }) async {
    final contents = <Map<String, dynamic>>[];

    // Add recent context (up to 10 recent turns), skipping synthetic welcome
    // messages and ensuring Gemini's strict user -> model alternation rule.
    final recentHistory = history.length > 10
        ? history.sublist(history.length - 10)
        : history;

    for (final msg in recentHistory) {
      if (msg.messageId == 'cortex_welcome') continue;
      final text = msg.text.trim();
      if (text.isEmpty) continue;
      final role = (msg.senderId == 'cortex' || msg.senderId == 'cortex_bot')
          ? 'model'
          : 'user';
      if (contents.isEmpty && role == 'model') continue;

      if (contents.isNotEmpty && contents.last['role'] == role) {
        final parts = contents.last['parts'] as List<dynamic>;
        final prevText = (parts.first as Map<String, dynamic>)['text'] as String;
        (parts.first as Map<String, dynamic>)['text'] = '$prevText\n$text';
      } else {
        contents.add({
          'role': role,
          'parts': [
            {'text': text},
          ],
        });
      }
    }

    // Build optional multimodal audio part for .m4a voice notes
    Map<String, dynamic>? audioPart;
    if (!kIsWeb && audioFilePath != null && audioFilePath.isNotEmpty) {
      try {
        final file = File(audioFilePath);
        if (await file.exists()) {
          final bytes = await file.readAsBytes();
          if (bytes.isNotEmpty && bytes.length <= 4 * 1024 * 1024) {
            audioPart = {
              'inlineData': {
                'mimeType': 'audio/mp4',
                'data': base64Encode(bytes),
              },
            };
          }
        }
      } catch (e) {
        debugPrint('[CortexAiService] Audio read notice: $e');
      }
    }

    final trimmedPrompt = audioPart != null
        ? 'Listen to this voice note from the user and respond directly and concisely as Cortex.'
        : userPrompt.trim();

    if (trimmedPrompt.isNotEmpty || audioPart != null) {
      final userParts = <Map<String, dynamic>>[
        if (trimmedPrompt.isNotEmpty) {'text': trimmedPrompt},
        ?audioPart,
      ];
      if (contents.isNotEmpty &&
          contents.last['role'] == 'user' &&
          audioPart == null) {
        final parts = contents.last['parts'] as List<dynamic>;
        final prevText = (parts.first as Map<String, dynamic>)['text'] as String;
        if (prevText != trimmedPrompt && !prevText.endsWith(trimmedPrompt)) {
          (parts.first as Map<String, dynamic>)['text'] =
              '$prevText\n$trimmedPrompt';
        }
      } else {
        contents.add({'role': 'user', 'parts': userParts});
      }
    }

    if (contents.isEmpty) {
      return _fallbackResponse(userPrompt);
    }

    try {
      final client = _supabase ?? Supabase.instance.client;
      final stylePreset = CortexCoachingStyle.fromId(coachingStyle);
      final effectiveSystemPrompt =
          '$_systemPrompt\nActive Coaching Preference:\n${stylePreset.promptDirective}\n';

      // 1. Primary: True SSE token streaming via Dio
      final streamedText = await _streamViaSse(
        client: client,
        systemPrompt: effectiveSystemPrompt,
        contents: contents,
        onStreamChunk: onStreamChunk,
      );
      if (streamedText != null && streamedText.trim().isNotEmpty) {
        return _parseReplyAndSuggestions(streamedText);
      }

      // 2. Fallback: Non-streaming Edge Function invoke
      final res = await client.functions.invoke(
        'cortex-ai',
        body: {
          'systemPrompt': effectiveSystemPrompt,
          'contents': contents,
        },
      );

      var data = res.data;
      if (data is String) {
        try {
          data = jsonDecode(data);
        } catch (_) {}
      }
      if (data is Map && data['text'] is String) {
        final rawText = (data['text'] as String).trim();
        if (rawText.isNotEmpty) {
          final parsed = _parseReplyAndSuggestions(rawText);
          onStreamChunk?.call(parsed.reply);
          return parsed;
        }
      }
      debugPrint(
        '[CortexAiService] cortex-ai unexpected response (status=${res.status}): $data',
      );
    } catch (e) {
      debugPrint('[CortexAiService] cortex-ai Edge Function error: $e');
    }

    return _fallbackResponse(userPrompt);
  }

  Future<String?> _streamViaSse({
    required SupabaseClient client,
    required String systemPrompt,
    required List<Map<String, dynamic>> contents,
    void Function(String partialReply)? onStreamChunk,
  }) async {
    final baseUrl = dotenv.env['SUPABASE_URL']?.trim();
    final anonKey = dotenv.env['SUPABASE_ANON_KEY']?.trim();
    final accessToken = client.auth.currentSession?.accessToken;
    if (baseUrl == null ||
        baseUrl.isEmpty ||
        accessToken == null ||
        accessToken.isEmpty) {
      return null;
    }

    final dio = Dio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 12),
        receiveTimeout: const Duration(seconds: 45),
      ),
    );
    try {
      final response = await dio.post<ResponseBody>(
        '$baseUrl/functions/v1/cortex-ai',
        data: {
          'systemPrompt': systemPrompt,
          'contents': contents,
          'stream': true,
        },
        options: Options(
          responseType: ResponseType.stream,
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $accessToken',
            if (anonKey != null && anonKey.isNotEmpty) 'apikey': anonKey,
            'Accept': 'text/event-stream',
          },
        ),
      );

      final body = response.data;
      if (body == null) return null;

      final full = StringBuffer();
      String lineBuffer = '';
      var lastEmit = DateTime.fromMillisecondsSinceEpoch(0);

      await for (final chunk in body.stream.cast<List<int>>().transform(utf8.decoder)) {
        lineBuffer += chunk;
        final lines = lineBuffer.split('\n');
        lineBuffer = lines.removeLast();

        for (final rawLine in lines) {
          final line = rawLine.trim();
          if (!line.startsWith('data:')) continue;
          final payload = line.substring(5).trim();
          if (payload.isEmpty || payload == '[DONE]') continue;
          try {
            final map = jsonDecode(payload);
            if (map is Map && map['delta'] is String) {
              full.write(map['delta'] as String);
              final now = DateTime.now();
              if (onStreamChunk != null &&
                  now.difference(lastEmit).inMilliseconds >= 45) {
                lastEmit = now;
                final preview = _stripStreamingTag(full.toString());
                if (preview.isNotEmpty) onStreamChunk(preview);
              }
            }
          } catch (_) {}
        }
      }

      final result = full.toString().trim();
      if (result.isNotEmpty && onStreamChunk != null) {
        onStreamChunk(_stripStreamingTag(result));
      }
      return result.isEmpty ? null : result;
    } catch (e) {
      debugPrint('[CortexAiService] SSE stream fallback: $e');
      return null;
    } finally {
      dio.close();
    }
  }

  /// Strips trailing `[SUGGESTIONS: ...` while streaming so raw brackets never
  /// flicker inside the live Cortex bubble.
  String _stripStreamingTag(String raw) {
    final idx = raw.toUpperCase().indexOf('[SUGGESTIONS');
    final cut = idx == -1 ? raw : raw.substring(0, idx);
    return cut.replaceAll('**', '').trim();
  }

  ({String reply, List<String> suggestions}) _parseReplyAndSuggestions(String rawText) {
    final regex = RegExp(r'\[SUGGESTIONS:\s*(.*?)\]', caseSensitive: false);
    final match = regex.firstMatch(rawText);

    if (match != null) {
      final suggestionsStr = match.group(1) ?? '';
      final suggestions = suggestionsStr
          .split('|')
          .map((s) => s.trim())
          .where((s) => s.isNotEmpty)
          .take(3)
          .toList();

      final cleanReply = rawText
          .replaceAll(regex, '')
          .replaceAll('**', '')
          .trim();
      return (
        reply: cleanReply,
        suggestions: suggestions.isNotEmpty
            ? suggestions
            : const ['Next steps', 'Plan my week', 'Focus session'],
      );
    }

    return (
      reply: rawText.replaceAll('**', '').trim(),
      suggestions: const ['Review my quests', 'Build momentum', 'Strategy check'],
    );
  }

  ({String reply, List<String> suggestions}) _fallbackResponse(String prompt) {
    final q = prompt.trim().toLowerCase();
    const offlineNotice =
        "You're offline right now — connect to the internet for the best response.\n\n";

    if (q.contains('what is quest') || q.contains('about quest') || q.contains('how does quest work')) {
      return (
        reply: "${offlineNotice}Quest is your personal execution & momentum OS. You turn real-world goals into structured Quests, build daily streaks through verified check-ins, and connect with a community of builders doing the same.\n\n• Quests: Break big ambitions into trackable milestones.\n• Streaks & XP: Reward consistency over intensity.\n• Cortex: I'm here to help you strategize, prioritize, and unblock friction.",
        suggestions: const [
          'Help me design a Quest',
          'How do I build a streak?',
          'Help me prioritize',
        ],
      );
    }

    if (q.contains('prioritize') || q.contains('priority') || q.contains('what should i do') || q.contains('first')) {
      return (
        reply: "${offlineNotice}Let's cut through the noise with a quick 3-filter triage:\n\n1. Impact: Which single task moves the needle most if finished today?\n2. Friction: What's the smallest 10-minute version of it you can start right now?\n3. Eliminate: Drop or defer anything that's just busywork.\n\nName your top 3 candidates and I'll help you pick the #1.",
        suggestions: const [
          'Break this down into steps',
          'Start a 25-min focus sprint',
          'Audit my daily focus',
        ],
      );
    }

    if (q.contains('break') && (q.contains('step') || q.contains('down'))) {
      return (
        reply: "${offlineNotice}Here's how we turn any overwhelming goal into clean execution:\n\n• Step 1 — Define the finish line: What does 'done' look like in one sentence?\n• Step 2 — Find the first domino: What's the 15-minute action that unlocks the rest?\n• Step 3 — Timebox it: Put it on the clock today, not 'later this week'.\n\nTell me the specific goal you're tackling and I'll map the exact steps.",
        suggestions: const [
          'Help me prioritize',
          'I feel stuck on this',
          'Set a daily habit',
        ],
      );
    }

    if (q.contains('habit') || q.contains('routine') || q.contains('streak') || q.contains('consistent')) {
      return (
        reply: "${offlineNotice}Consistency beats intensity every time. To lock in a habit:\n\n• Anchor it: Attach it to something you already do daily (e.g., right after morning coffee).\n• Shrink the floor: Make the minimum viable version so easy you can't say no on bad days.\n• Never miss twice: One off-day is life; two starts a new pattern.\n\nWhich habit are you building right now?",
        suggestions: const [
          'Design my morning routine',
          'Help me stay consistent',
          'Break this down into steps',
        ],
      );
    }

    if (q.contains('stuck') || q.contains('procrastinat') || q.contains('overwhelm') || q.contains('tired') || q.contains('unmotivated')) {
      return (
        reply: "${offlineNotice}Friction usually means the next step is too vague or too big. Don't wait for motivation—shrink the ask:\n\n• Commit to just 5 minutes on the task.\n• Remove one distraction from your immediate environment.\n• Ship an ugly first draft instead of aiming for perfect.\n\nWhat's the exact thing you've been putting off?",
        suggestions: const [
          'Break this down into steps',
          'Help me prioritize',
          'Quick 5-min reset',
        ],
      );
    }

    if (q.contains('audit') || q.contains('focus') || q.contains('plan') || q.contains('week') || q.contains('today')) {
      return (
        reply: "${offlineNotice}Let's run a sharp focus audit:\n\n• One Must-Win: If you only finish one thing today, what makes the day a win?\n• Energy Match: Put deep creative/technical work in your peak energy window.\n• Guardrails: Mute non-essential notifications for your first 90-minute block.\n\nWhat's your Must-Win for today?",
        suggestions: const [
          'Help me prioritize',
          'Break this down into steps',
          'Build a daily routine',
        ],
      );
    }

    if (q.contains('hi') || q.contains('hello') || q.contains('hey') || q.length <= 12) {
      return (
        reply: "${offlineNotice}Ready when you are, Explorer. What are we building, fixing, or leveling up today?",
        suggestions: const [
          'Help me prioritize',
          'Break this down into steps',
          'Audit my daily focus',
        ],
      );
    }

    return (
      reply: "${offlineNotice}Got it — you're focused on: \"$prompt\".\n\nLet's turn that into momentum:\n1. Clarify: What's the concrete outcome you want from this?\n2. Next Move: What's the smallest 15-minute action you can take right now?\n\nShare a bit more context and I'll give you a tailored game plan.",
      suggestions: const [
        'Break this down into steps',
        'Help me prioritize',
        'Audit my daily focus',
      ],
    );
  }
}
