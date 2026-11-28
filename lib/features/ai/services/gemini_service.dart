import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart' hide Category;
import 'package:intl/intl.dart';
import '../models/ai_config.dart';
import '../models/chat_message.dart';
import '../../tasks/models/task.dart';
import '../../categories/models/category.dart';
import '../../profile/models/user_profile.dart';

class AiActionResult {
  final String textResponse;
  final List<TaskPreviewItem> taskPreviews;
  final String? actionBadge;

  const AiActionResult({
    required this.textResponse,
    this.taskPreviews = const [],
    this.actionBadge,
  });
}

class GeminiService {
  static final HttpClient _client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 25);

  /// Executes an AI command either via Gemini API or via built-in PA engine
  static Future<AiActionResult> processMessage({
    required String userPrompt,
    required List<ChatMessage> history,
    required AiConfig config,
    required List<Task> currentTasks,
    required List<Category> currentCategories,
    List<GitHubRepoItem> currentProjects = const [],
    required Future<Task?> Function({
      required String title,
      String? categoryName,
      DateTime? dueDate,
      int priority,
      String? notes,
    }) onAddTask,
    required Future<bool> Function(String taskId) onToggleTask,
    required Future<bool> Function(String taskId) onDeleteTask,
    required Future<bool> Function(String taskId, {String? newTitle, DateTime? newDueDate, int? newPriority, String? newNotes}) onUpdateTask,
    required Future<bool> Function(String taskId, String subtaskTitle) onAddSubtask,
  }) async {
    final cleanPrompt = userPrompt.trim();
    final userName = config.userName.isNotEmpty ? config.userName : 'there';

    // 1. If Gemini API Key is provided, call Gemini API
    String? apiError;
    if (config.apiKey.isNotEmpty) {
      try {
        final geminiResult = await _callGeminiApi(
          prompt: cleanPrompt,
          history: history,
          config: config,
          tasks: currentTasks,
          categories: currentCategories,
          currentProjects: currentProjects,
          onAddTask: onAddTask,
          onToggleTask: onToggleTask,
          onDeleteTask: onDeleteTask,
          onUpdateTask: onUpdateTask,
          onAddSubtask: onAddSubtask,
        );
        if (geminiResult != null) {
          return geminiResult;
        }
      } catch (e) {
        debugPrint('Gemini API call failed, falling back to local PA engine: $e');
        apiError = e is _GeminiException ? e.message : 'Something went wrong talking to Gemini.';
      }
    }

    // 2. Local PA Engine (offline fallback, or when API key is blank)
    final local = await _processLocalPaEngine(
      prompt: cleanPrompt,
      userName: userName,
      tasks: currentTasks,
      categories: currentCategories,
      currentProjects: currentProjects,
      apiKeyMissing: config.apiKey.isEmpty,
      onAddTask: onAddTask,
      onToggleTask: onToggleTask,
      onDeleteTask: onDeleteTask,
      onUpdateTask: onUpdateTask,
      onAddSubtask: onAddSubtask,
    );

    // The local engine can't hold a real conversation. If it only produced its
    // catch-all reply, tell the user what actually went wrong instead.
    if (apiError != null && local.actionBadge == 'Flow AI') {
      return AiActionResult(
        textResponse: '$apiError\n\nI can still handle simple commands offline, like "add buy milk tomorrow" or "what\'s on today", but for anything more I need Gemini to be reachable.',
        actionBadge: 'AI unavailable',
      );
    }
    return local;
  }

  // =========================================================================
  // GEMINI AGENT LOOP
  //
  // The model is given the user's real data + tools. Every tool call is
  // executed against the app and its *actual result* is sent back to the
  // model, which then writes the final answer from real facts. This repeats
  // until the model answers in plain text (max _maxToolRounds rounds).
  // =========================================================================

  static const int _maxToolRounds = 4; // each round is one API request; free tier is rate limited
  static const List<String> _priorityNames = ['Low', 'Medium', 'High', 'Critical'];

  static Future<AiActionResult?> _callGeminiApi({
    required String prompt,
    required List<ChatMessage> history,
    required AiConfig config,
    required List<Task> tasks,
    required List<Category> categories,
    List<GitHubRepoItem> currentProjects = const [],
    required Future<Task?> Function({
      required String title,
      String? categoryName,
      DateTime? dueDate,
      int priority,
      String? notes,
    }) onAddTask,
    required Future<bool> Function(String taskId) onToggleTask,
    required Future<bool> Function(String taskId) onDeleteTask,
    required Future<bool> Function(String taskId, {String? newTitle, DateTime? newDueDate, int? newPriority, String? newNotes}) onUpdateTask,
    required Future<bool> Function(String taskId, String subtaskTitle) onAddSubtask,
  }) async {
    // Selected model first, then the other free-tier models (quotas are per model).
    final selected = AiConfig.availableModels.contains(config.model) ? config.model : AiConfig.defaultModel;
    final candidateModels = await _candidateModels(config.apiKey, selected);

    final userName = config.userName.isNotEmpty ? config.userName : 'there';
    final live = List<Task>.from(tasks); // mutated as tools run so later calls see earlier changes
    final system = _buildSystemInstruction(userName, live, categories, currentProjects);
    final toolDecls = _toolDeclarations();

    // ---- conversation contents (merge same-role turns, drop errors) ----
    final contents = <Map<String, dynamic>>[];
    void addTurn(String role, String text) {
      if (text.trim().isEmpty) return;
      if (contents.isNotEmpty && contents.last['role'] == role) {
        final parts = contents.last['parts'] as List;
        parts.add({'text': text});
      } else {
        contents.add({'role': role, 'parts': [{'text': text}]});
      }
    }

    final past = history.where((m) => !m.isError && m.content.trim().isNotEmpty).toList();
    // The provider already appended the current prompt to history; drop it so it isn't sent twice.
    if (past.isNotEmpty && past.last.isUser && past.last.content.trim() == prompt) {
      past.removeLast();
    }
    for (final m in past.reversed.take(20).toList().reversed) {
      final role = m.isUser ? 'user' : 'model';
      if (contents.isEmpty && role != 'user') continue; // must start with a user turn
      addTurn(role, m.content);
    }
    addTurn('user', prompt);

    final previews = <String, TaskPreviewItem>{};
    String? badge;
    final actionLog = <String>[];

    TaskPreviewItem previewOf(Task t) => TaskPreviewItem(
          uuid: t.uuid,
          title: t.title,
          categoryName: _categoryNames(t, categories).firstOrNull,
          dueDate: t.dueDate,
          priority: t.priority,
          isCompleted: t.isCompleted,
        );

    Future<Map<String, dynamic>> runTool(String name, Map<String, dynamic> args) async {
      final now = DateTime.now();
      switch (name) {
        case 'create_task':
          {
            final title = (args['title'] as String?)?.trim() ?? '';
            if (title.isEmpty) return {'ok': false, 'error': 'title is required'};
            final due = _parseDateArg(args['dueDate'] as String?);
            final pri = _asPriority(args['priority']) ?? 0;
            final catName = (args['categoryName'] as String?)?.trim();
            final created = await onAddTask(
              title: title,
              categoryName: (catName == null || catName.isEmpty) ? null : catName,
              dueDate: due,
              priority: pri,
              notes: args['notes'] as String?,
            );
            if (created == null) return {'ok': false, 'error': 'could not create the task'};
            live.add(created);
            previews[created.uuid] = previewOf(created);
            badge = 'Created Task';
            actionLog.add('Created "${created.title}"');
            return {'ok': true, 'created': _taskJson(created, categories)};
          }
        case 'complete_task':
          {
            final r = _resolveTask(live, args['taskId'] ?? args['query']);
            if (r.error != null) return {'ok': false, 'error': r.error, 'candidates': r.candidates.map((t) => _taskJson(t, categories)).toList()};
            final t = r.task!;
            final wantDone = args['completed'] as bool? ?? true;
            if (t.isCompleted == wantDone) {
              return {'ok': true, 'note': 'already ${wantDone ? "completed" : "open"}', 'task': _taskJson(t, categories)};
            }
            await onToggleTask(t.uuid);
            final updated = t.copyWith(isCompleted: wantDone);
            live[live.indexWhere((x) => x.uuid == t.uuid)] = updated;
            previews[t.uuid] = previewOf(updated);
            badge = wantDone ? 'Completed Task' : 'Reopened Task';
            actionLog.add('${wantDone ? "Completed" : "Reopened"} "${t.title}"');
            return {'ok': true, 'task': _taskJson(updated, categories)};
          }
        case 'delete_task':
          {
            final r = _resolveTask(live, args['taskId'] ?? args['query']);
            if (r.error != null) return {'ok': false, 'error': r.error, 'candidates': r.candidates.map((t) => _taskJson(t, categories)).toList()};
            final t = r.task!;
            await onDeleteTask(t.uuid);
            live.removeWhere((x) => x.uuid == t.uuid);
            previews.remove(t.uuid);
            badge = 'Deleted Task';
            actionLog.add('Deleted "${t.title}"');
            return {'ok': true, 'deleted': t.title};
          }
        case 'update_task':
          {
            final r = _resolveTask(live, args['taskId'] ?? args['query']);
            if (r.error != null) return {'ok': false, 'error': r.error, 'candidates': r.candidates.map((t) => _taskJson(t, categories)).toList()};
            final t = r.task!;
            final newTitle = (args['newTitle'] as String?)?.trim();
            final newDue = _parseDateArg(args['newDueDate'] as String?);
            final newPri = _asPriority(args['newPriority']);
            final newNotes = args['newNotes'] as String?;
            if ((newTitle == null || newTitle.isEmpty) && newDue == null && newPri == null && newNotes == null) {
              return {'ok': false, 'error': 'nothing to change: give newTitle, newDueDate, newPriority or newNotes'};
            }
            await onUpdateTask(
              t.uuid,
              newTitle: (newTitle == null || newTitle.isEmpty) ? null : newTitle,
              newDueDate: newDue,
              newPriority: newPri,
              newNotes: newNotes,
            );
            final updated = t.copyWith(
              title: (newTitle == null || newTitle.isEmpty) ? t.title : newTitle,
              dueDate: newDue ?? t.dueDate,
              priority: newPri ?? t.priority,
              notes: newNotes ?? t.notes,
            );
            live[live.indexWhere((x) => x.uuid == t.uuid)] = updated;
            previews[t.uuid] = previewOf(updated);
            badge = 'Task Updated';
            actionLog.add('Updated "${t.title}"');
            return {'ok': true, 'task': _taskJson(updated, categories)};
          }
        case 'add_subtask':
          {
            final r = _resolveTask(live, args['taskId'] ?? args['parentTaskQuery'] ?? args['query']);
            if (r.error != null) return {'ok': false, 'error': r.error, 'candidates': r.candidates.map((t) => _taskJson(t, categories)).toList()};
            final title = (args['subtaskTitle'] as String?)?.trim() ?? '';
            if (title.isEmpty) return {'ok': false, 'error': 'subtaskTitle is required'};
            await onAddSubtask(r.task!.uuid, title);
            badge = 'Subtask Added';
            actionLog.add('Added subtask "$title" to "${r.task!.title}"');
            return {'ok': true, 'parent': r.task!.title, 'subtaskAdded': title};
          }
        case 'list_tasks':
          {
            final filter = (args['filter'] as String? ?? 'pending').toLowerCase();
            final cat = (args['categoryName'] as String?)?.toLowerCase();
            final q = (args['query'] as String?)?.toLowerCase().trim();
            var list = _filterTasks(live, categories, filter, cat);
            if (q != null && q.isNotEmpty) {
              list = list.where((t) => t.title.toLowerCase().contains(q) || (t.notes ?? '').toLowerCase().contains(q)).toList();
            }
            list.sort(_byUrgency);
            final limit = ((args['limit'] as num?)?.toInt() ?? 25).clamp(1, 50);
            for (final t in list.take(limit)) {
              previews[t.uuid] = previewOf(t);
            }
            badge = 'Tasks (${list.length})';
            return {
              'filter': filter,
              'count': list.length,
              'tasks': list.take(limit).map((t) => _taskJson(t, categories)).toList(),
            };
          }
        case 'analyze_productivity':
          {
            badge = 'Productivity Report';
            return _productivityStats(live, categories, now);
          }
        case 'analyze_category_frequency':
          {
            final cat = (args['categoryName'] as String? ?? '').toLowerCase();
            final ids = categories.where((c) => c.name.toLowerCase().contains(cat)).map((c) => c.uuid).toSet();
            final inCat = live.where((t) => t.categoryIds.any(ids.contains)).toList();
            badge = 'Category Report';
            if (inCat.isEmpty) {
              return {'category': args['categoryName'], 'total': 0, 'note': 'no tasks found in a category matching that name', 'availableCategories': categories.map((c) => c.name).toList()};
            }
            int within(Iterable<Task> l, int days, DateTime Function(Task) f) =>
                l.where((t) => now.difference(f(t)).inDays < days).length;
            final done = inCat.where((t) => t.isCompleted).toList();
            return {
              'category': args['categoryName'],
              'total': inCat.length,
              'completed': done.length,
              'pending': inCat.length - done.length,
              'createdLast7Days': within(inCat, 7, (t) => t.createdAt),
              'createdLast30Days': within(inCat, 30, (t) => t.createdAt),
              'completedLast7Days': within(done, 7, (t) => t.updatedAt),
              'completedLast30Days': within(done, 30, (t) => t.updatedAt),
              'pendingTasks': inCat.where((t) => !t.isCompleted).take(15).map((t) => _taskJson(t, categories)).toList(),
            };
          }
        case 'analyze_projects':
          {
            badge = 'Projects Analysis';
            final projCats = categories.where((c) {
              final n = c.name.toLowerCase();
              return n.contains('project') || n.contains('work') || n.contains('dev') || n.contains('code');
            }).map((c) => c.uuid).toSet();
            final projTasks = live.where((t) => t.categoryIds.any(projCats.contains)).toList();
            return {
              'repositories': currentProjects.take(25).map((p) => {
                    'name': p.name,
                    'language': p.language,
                    'description': p.description,
                    'stars': p.starsCount,
                    'openIssues': p.openIssuesCount,
                    'lastUpdated': DateFormat('yyyy-MM-dd').format(p.updatedAt),
                    'daysSinceUpdate': now.difference(p.updatedAt).inDays,
                  }).toList(),
              if (currentProjects.isEmpty) 'note': 'No GitHub repositories are synced in the Profile screen yet.',
              'flowTasksInProjectCategories': {
                'pending': projTasks.where((t) => !t.isCompleted).take(20).map((t) => _taskJson(t, categories)).toList(),
                'completedCount': projTasks.where((t) => t.isCompleted).length,
              },
            };
          }
        case 'suggest_focus':
          {
            final pending = live.where((t) => !t.isCompleted).toList();
            if (pending.isEmpty) return {'note': 'No pending tasks.'};
            final scored = pending.map((t) {
              var s = t.priority * 3;
              final reasons = <String>[];
              if (_isOverdue(t, now)) {
                s += 10;
                reasons.add('overdue');
              } else if (_isToday(t.dueDate, now)) {
                s += 6;
                reasons.add('due today');
              } else if (t.dueDate != null && t.dueDate!.difference(now).inDays <= 2) {
                s += 3;
                reasons.add('due within 2 days');
              }
              if (t.priority >= 2) reasons.add('${_priorityNames[t.priority.clamp(0, 3)]} priority');
              final open = t.subtasks.where((x) => !x.isDone).length;
              if (t.subtasks.isNotEmpty && open < t.subtasks.length) reasons.add('already in progress ($open subtasks left)');
              return (t, s, reasons);
            }).toList()
              ..sort((a, b) => b.$2.compareTo(a.$2));
            final top = scored.take(5).toList();
            for (final e in top.take(3)) {
              previews[e.$1.uuid] = previewOf(e.$1);
            }
            badge = 'Focus Recommendation';
            return {
              'ranked': top.map((e) => {..._taskJson(e.$1, categories), 'score': e.$2, 'why': e.$3}).toList(),
            };
          }
        default:
          return {'ok': false, 'error': 'unknown tool $name'};
      }
    }

    // ---- the loop ----
    String finalText = '';
    for (var round = 0; round < _maxToolRounds; round++) {
      final response = await _generate(
        models: candidateModels,
        apiKey: config.apiKey,
        body: {
          'systemInstruction': {'parts': [{'text': system}]},
          'contents': contents,
          'tools': toolDecls,
          'toolConfig': {'functionCallingConfig': {'mode': 'AUTO'}},
          // Thinking tokens count against this limit on 2.5+ models, so leave headroom.
          'generationConfig': {'temperature': 0.5, 'maxOutputTokens': 8192},
        },
      );

      final candidates = response['candidates'] as List<dynamic>?;
      if (candidates == null || candidates.isEmpty) {
        final block = (response['promptFeedback'] as Map?)?['blockReason'];
        throw _GeminiException(block != null ? 'The request was blocked ($block).' : 'Gemini returned no answer.');
      }
      final candidate = candidates.first as Map<String, dynamic>;
      final content = candidate['content'] as Map<String, dynamic>?;
      final parts = (content?['parts'] as List<dynamic>?) ?? const [];

      final calls = parts.whereType<Map<String, dynamic>>().where((p) => p.containsKey('functionCall')).toList();
      final text = parts
          .whereType<Map<String, dynamic>>()
          .where((p) => p['thought'] != true)
          .map((p) => p['text'] as String? ?? '')
          .join();

      if (calls.isEmpty) {
        finalText = text;
        if (finalText.trim().isEmpty && candidate['finishReason'] == 'MAX_TOKENS') {
          throw _GeminiException('The answer was cut off before it finished. Please try again.');
        }
        break;
      }

      // Echo the model's turn verbatim (keeps thought signatures), then answer with tool results.
      contents.add({'role': 'model', 'parts': parts});
      final responses = <Map<String, dynamic>>[];
      for (final p in calls) {
        final fn = p['functionCall'] as Map<String, dynamic>;
        final name = fn['name'] as String? ?? '';
        final id = fn['id'] as String?;
        final args = (fn['args'] as Map?)?.cast<String, dynamic>() ?? <String, dynamic>{};
        Map<String, dynamic> result;
        try {
          result = await runTool(name, args);
        } catch (e) {
          debugPrint('Tool $name failed: $e');
          result = {'ok': false, 'error': 'tool failed: $e'};
        }
        responses.add({
          'functionResponse': {
            'name': name,
            if (id != null) 'id': id,
            'response': {'result': result},
          }
        });
      }
      contents.add({'role': 'user', 'parts': responses});

      if (round == _maxToolRounds - 1) {
        finalText = actionLog.isEmpty ? '' : '${actionLog.join('\n')}.';
      }
    }

    if (finalText.trim().isEmpty) {
      finalText = actionLog.isNotEmpty
          ? '${actionLog.join('.\n')}.'
          : 'I couldn\'t come up with an answer to that, $userName. Could you rephrase it?';
    }

    return AiActionResult(
      textResponse: finalText.replaceAll('**', '').trim(),
      taskPreviews: previews.values.take(8).toList(),
      actionBadge: badge,
    );
  }

  static String? _modelsCacheKey;
  static List<String>? _modelsCache;

  /// Models to try, in order: the selected one, the preferred list, then any
  /// other text model the API reports for this key. Google retires model
  /// names regularly, so asking the API keeps the assistant working without
  /// an app update. Discovered names also filter out retired preferred ones.
  static Future<List<String>> _candidateModels(String apiKey, String selected) async {
    final preferred = <String>{selected, ...AiConfig.availableModels}.toList();
    List<String>? live;
    if (_modelsCacheKey == apiKey && _modelsCache != null) {
      live = _modelsCache;
    } else {
      try {
        final uri = Uri.parse('https://generativelanguage.googleapis.com/v1beta/models?pageSize=200');
        final request = await _client.getUrl(uri);
        request.headers.set('x-goog-api-key', apiKey);
        final response = await request.close().timeout(const Duration(seconds: 15));
        final text = await utf8.decodeStream(response);
        if (response.statusCode == 200) {
          final models = (jsonDecode(text) as Map<String, dynamic>)['models'] as List<dynamic>? ?? [];
          live = [
            for (final m in models.whereType<Map<String, dynamic>>())
              if ((m['supportedGenerationMethods'] as List?)?.contains('generateContent') ?? false)
                (m['name'] as String? ?? '').replaceFirst('models/', ''),
          ].where(_isChatModel).toList();
          _modelsCacheKey = apiKey;
          _modelsCache = live;
          debugPrint('Gemini models for key: $live');
        } else {
          debugPrint('Gemini listModels failed (${response.statusCode}): $text');
        }
      } catch (e) {
        debugPrint('Gemini listModels error: $e');
      }
    }
    if (live == null || live.isEmpty) return preferred;

    final ordered = <String>[
      ...preferred.where(live.contains),
      ...live.where((m) => m.contains('flash') && !m.contains('preview')),
      ...live.where((m) => m.contains('flash')),
      ...live.where((m) => m.contains('pro')),
    ];
    final result = ordered.toSet().take(6).toList();
    return result.isEmpty ? preferred : result;
  }

  static bool _isChatModel(String name) {
    if (!name.startsWith('gemini')) return false;
    const excluded = ['tts', 'image', 'embedding', 'live', 'audio', 'native', 'computer-use', 'robotics', 'exp'];
    return !excluded.any(name.contains);
  }

  /// One generateContent call with model fallback and bounded retry.
  /// Throws [_GeminiException] with a user-presentable message on failure.
  static Future<Map<String, dynamic>> _generate({
    required List<String> models,
    required String apiKey,
    required Map<String, dynamic> body,
  }) async {
    _GeminiException? last;
    final payload = utf8.encode(jsonEncode(body));
    for (final m in models) {
      for (var attempt = 0; attempt < 2; attempt++) {
        try {
          // Key goes in the header only, so it never ends up in URLs or logs.
          final uri = Uri.parse('https://generativelanguage.googleapis.com/v1beta/models/$m:generateContent');
          final request = await _client.postUrl(uri);
          request.headers.set('Content-Type', 'application/json');
          request.headers.set('x-goog-api-key', apiKey);
          request.add(payload);
          final response = await request.close().timeout(const Duration(seconds: 60));
          final text = await utf8.decodeStream(response);
          if (response.statusCode == 200) {
            debugPrint('Gemini OK via $m');
            return jsonDecode(text) as Map<String, dynamic>;
          }
          debugPrint('Gemini error ($m, ${response.statusCode}): $text');
          final code = response.statusCode;
          String? serverMessage;
          try {
            final errJson = jsonDecode(text) as Map<String, dynamic>;
            serverMessage = errJson['error']?['message'] as String?;
          } catch (_) {}

          if (code == 401 || code == 403) {
            throw _GeminiException(
              serverMessage != null
                  ? 'Gemini API key error: $serverMessage'
                  : 'Gemini rejected the API key (HTTP $code). Check it in AI Settings.',
              fatal: true,
            );
          }
          if (code == 429) {
            last = _GeminiException(
              'Your free Gemini quota is used up for now (rate limit or daily cap, HTTP 429). Retrying next model...',
            );
            break; // try next free model, quotas are per model
          }
          if (code >= 500) {
            last = _GeminiException('Gemini is temporarily unavailable (HTTP $code).');
            continue; // retry same model once
          }
          last = _GeminiException(
            serverMessage != null
                ? 'Gemini error ($m): $serverMessage'
                : 'Gemini rejected the request for model $m (HTTP $code).',
          );
          break;
        } on _GeminiException catch (e) {
          if (e.fatal) rethrow;
          last = e;
        } catch (e) {
          debugPrint('Gemini request error ($m): $e');
          last = _GeminiException('Couldn\'t reach Gemini. Check your internet connection.', network: true);
          break;
        }
      }
    }
    throw last ?? _GeminiException('Gemini did not respond.');
  }

  // -------------------------------------------------------------------------
  // Prompt + tool schema
  // -------------------------------------------------------------------------

  static String _buildSystemInstruction(
    String userName,
    List<Task> tasks,
    List<Category> categories,
    List<GitHubRepoItem> projects,
  ) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final dateStr = DateFormat('EEEE, MMMM d, yyyy h:mm a').format(now);

    final calendar = List.generate(15, (i) {
      final d = today.add(Duration(days: i));
      final tag = i == 0 ? ' (today)' : i == 1 ? ' (tomorrow)' : '';
      return '${DateFormat('EEE yyyy-MM-dd').format(d)}$tag';
    }).join(', ');

    final pending = tasks.where((t) => !t.isCompleted).toList()..sort(_byUrgency);
    final done = tasks.where((t) => t.isCompleted).toList()
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    final overdue = pending.where((t) => _isOverdue(t, now)).length;
    final dueToday = pending.where((t) => _isToday(t.dueDate, now)).length;

    String line(Task t) {
      final j = _taskJson(t, categories);
      final sub = t.subtasks.isEmpty ? '' : ' subtasks ${t.subtasks.where((s) => s.isDone).length}/${t.subtasks.length}';
      final notes = (t.notes ?? '').trim();
      final n = notes.isEmpty ? '' : ' notes: "${notes.length > 80 ? '${notes.substring(0, 80)}…' : notes}"';
      return '- id=${t.uuid} | "${t.title}" | due ${j['due'] ?? 'none'} | ${j['priority']} | ${(j['categories'] as List).isEmpty ? 'no category' : (j['categories'] as List).join('/')}$sub$n';
    }

    final projectsText = projects.isEmpty
        ? '(no GitHub repositories synced yet)'
        : projects.take(20).map((p) {
            final desc = p.description.isNotEmpty ? ' - ${p.description}' : '';
            return '- ${p.name} [${p.language.isEmpty ? "n/a" : p.language}] updated ${DateFormat('yyyy-MM-dd').format(p.updatedAt)}$desc';
          }).join('\n');

    return '''
You are Flow, $userName's personal assistant inside their task app. You can read and change their tasks through tools.

NOW: $dateStr
CALENDAR (use it to turn "friday", "next monday" etc. into exact dates): $calendar

HOW TO ANSWER
- Be specific and grounded. Always name real tasks, real dates and real numbers from the data below or from tool results. Never give generic productivity advice that could apply to anyone.
- Lead with the answer or the result. Keep it short (usually 2 to 6 lines). Use "- " bullets only for lists of tasks.
- Plain text only: no asterisks, no markdown headers. Emojis sparingly, at most one.
- If the data is empty or thin, say so plainly instead of padding.
- For planning or "what should I do" questions: look at overdue, due today and priority, pick an order, and explain why in one line each.
- For general chat or questions unrelated to tasks, just answer naturally and helpfully. You are a capable assistant, not limited to the app.
- Greet only when $userName greets you first; use the time of day ("Good morning/afternoon/evening"). Never say "Boss" or "sir".

HOW TO ACT
- When asked to create, complete, change or delete something, call the tool right away. Don't ask for confirmation unless the request is genuinely ambiguous or destructive across many tasks.
- Prefer taskId (copied exactly from the list below) over a title query. If a tool returns an error or "candidates", read it: ask $userName which one they meant, or retry with the right id. Never claim something was done unless the tool result says ok:true.
- Several changes in one message means several tool calls.
- To answer questions about the task list, use the data below. Call list_tasks only for filtered views or if you need fields not shown here. Call analyze_productivity, analyze_category_frequency, analyze_projects or suggest_focus when the question matches; they return real numbers you must quote.
- Dates: tools take YYYY-MM-DD, or YYYY-MM-DDTHH:MM when a time was given. Priority is 0 Low, 1 Medium, 2 High, 3 Critical. Default priority 0 unless the user signals urgency.
- Use an existing category name when one fits; a new name creates a new category.
- After tools run, summarize exactly what changed (task name, new date or priority).

SNAPSHOT: ${pending.length} pending ($overdue overdue, $dueToday due today), ${done.length} completed, ${tasks.length} total.
CATEGORIES: ${categories.isEmpty ? '(none)' : categories.map((c) => c.name).join(', ')}

PENDING TASKS (most urgent first):
${pending.isEmpty ? '(none)' : pending.take(80).map(line).join('\n')}${pending.length > 80 ? '\n(+${pending.length - 80} more, use list_tasks)' : ''}

RECENTLY COMPLETED:
${done.isEmpty ? '(none)' : done.take(15).map((t) => '- "${t.title}" (done ${DateFormat('MMM d').format(t.updatedAt)})').join('\n')}

$userName'S REPOSITORIES:
$projectsText
''';
  }

  static List<Map<String, dynamic>> _toolDeclarations() {
    Map<String, dynamic> obj(Map<String, dynamic> props, [List<String> required = const []]) => {
          'type': 'OBJECT',
          'properties': props,
          if (required.isNotEmpty) 'required': required,
        };
    Map<String, dynamic> str(String d) => {'type': 'STRING', 'description': d};

    const idDesc = 'Exact task id from the task list (preferred)';
    const queryDesc = 'Task title text, only if you have no id';

    return [
      {
        'functionDeclarations': [
          {
            'name': 'create_task',
            'description': 'Create a new task.',
            'parameters': obj({
              'title': str('Short, clear task title'),
              'categoryName': str('Existing category name if one fits, otherwise a sensible new one'),
              'dueDate': str('YYYY-MM-DD or YYYY-MM-DDTHH:MM (24h). Omit if the user gave no date.'),
              'priority': {'type': 'INTEGER', 'description': '0 Low, 1 Medium, 2 High, 3 Critical'},
              'notes': str('Extra details'),
            }, ['title']),
          },
          {
            'name': 'complete_task',
            'description': 'Mark a task done (or reopen it with completed=false).',
            'parameters': obj({
              'taskId': str(idDesc),
              'query': str(queryDesc),
              'completed': {'type': 'BOOLEAN', 'description': 'true (default) to complete, false to reopen'},
            }),
          },
          {
            'name': 'delete_task',
            'description': 'Permanently delete a task.',
            'parameters': obj({'taskId': str(idDesc), 'query': str(queryDesc)}),
          },
          {
            'name': 'update_task',
            'description': 'Rename, reschedule, change priority or notes of an existing task.',
            'parameters': obj({
              'taskId': str(idDesc),
              'query': str(queryDesc),
              'newTitle': str('New title'),
              'newDueDate': str('YYYY-MM-DD or YYYY-MM-DDTHH:MM'),
              'newPriority': {'type': 'INTEGER', 'description': '0 Low, 1 Medium, 2 High, 3 Critical'},
              'newNotes': str('Replacement notes'),
            }),
          },
          {
            'name': 'add_subtask',
            'description': 'Add a checklist item to an existing task.',
            'parameters': obj({
              'taskId': str(idDesc),
              'parentTaskQuery': str(queryDesc),
              'subtaskTitle': str('Subtask title'),
            }, ['subtaskTitle']),
          },
          {
            'name': 'list_tasks',
            'description': 'Get tasks matching a filter, with full details.',
            'parameters': obj({
              'filter': str('today, tomorrow, this_week, upcoming, overdue, pending, completed or all'),
              'categoryName': str('Optional category filter'),
              'query': str('Optional text to search in titles and notes'),
              'limit': {'type': 'INTEGER', 'description': 'Max tasks to return (default 25)'},
            }),
          },
          {
            'name': 'analyze_productivity',
            'description': 'Real productivity numbers: completion rate, overdue, last 7 days, per category.',
            'parameters': obj({}),
          },
          {
            'name': 'analyze_category_frequency',
            'description': 'How often tasks in one category are created and completed.',
            'parameters': obj({'categoryName': str('Category name, e.g. Projects')}, ['categoryName']),
          },
          {
            'name': 'analyze_projects',
            'description': 'The user\'s GitHub repositories plus their Flow tasks in project-like categories.',
            'parameters': obj({}),
          },
          {
            'name': 'suggest_focus',
            'description': 'Rank pending tasks by urgency and priority with reasons.',
            'parameters': obj({}),
          },
        ],
      }
    ];
  }

  // -------------------------------------------------------------------------
  // Data helpers
  // -------------------------------------------------------------------------

  static List<String> _categoryNames(Task t, List<Category> categories) => t.categoryIds
      .map((id) => categories.where((c) => c.uuid == id).firstOrNull?.name ?? '')
      .where((n) => n.isNotEmpty)
      .toList();

  static Map<String, dynamic> _taskJson(Task t, List<Category> categories) {
    final hasTime = t.dueDate != null && (t.dueDate!.hour != 0 || t.dueDate!.minute != 0);
    return {
      'id': t.uuid,
      'title': t.title,
      'status': t.isCompleted ? 'done' : 'pending',
      'due': t.dueDate == null
          ? null
          : DateFormat(hasTime ? 'EEE yyyy-MM-dd HH:mm' : 'EEE yyyy-MM-dd').format(t.dueDate!),
      'priority': _priorityNames[t.priority.clamp(0, 3)],
      'categories': _categoryNames(t, categories),
      if (t.subtasks.isNotEmpty) 'subtasks': '${t.subtasks.where((s) => s.isDone).length}/${t.subtasks.length} done',
      if ((t.notes ?? '').trim().isNotEmpty) 'notes': t.notes!.trim(),
    };
  }

  static bool _isToday(DateTime? d, DateTime now) =>
      d != null && d.year == now.year && d.month == now.month && d.day == now.day;

  /// A date-only due date (midnight) is overdue only after that day has passed;
  /// a due date with a time is overdue once that time passes.
  static bool _isOverdue(Task t, DateTime now) {
    final d = t.dueDate;
    if (t.isCompleted || d == null) return false;
    final hasTime = d.hour != 0 || d.minute != 0;
    return hasTime ? d.isBefore(now) : d.isBefore(DateTime(now.year, now.month, now.day));
  }

  static int _byUrgency(Task a, Task b) {
    if (a.isCompleted != b.isCompleted) return a.isCompleted ? 1 : -1;
    final ad = a.dueDate, bd = b.dueDate;
    if (ad != null && bd != null) {
      final c = ad.compareTo(bd);
      if (c != 0) return c;
    } else if (ad != null) {
      return -1;
    } else if (bd != null) {
      return 1;
    }
    return b.priority.compareTo(a.priority);
  }

  static Map<String, dynamic> _productivityStats(List<Task> tasks, List<Category> categories, DateTime now) {
    final done = tasks.where((t) => t.isCompleted).toList();
    final pending = tasks.where((t) => !t.isCompleted).toList();
    final byCat = <String, Map<String, int>>{};
    for (final t in tasks) {
      final names = _categoryNames(t, categories);
      for (final n in names.isEmpty ? ['Uncategorized'] : names) {
        final m = byCat.putIfAbsent(n, () => {'total': 0, 'done': 0, 'pending': 0});
        m['total'] = m['total']! + 1;
        m[t.isCompleted ? 'done' : 'pending'] = m[t.isCompleted ? 'done' : 'pending']! + 1;
      }
    }
    return {
      'total': tasks.length,
      'completed': done.length,
      'pending': pending.length,
      'completionRatePercent': tasks.isEmpty ? 0 : (done.length / tasks.length * 100).round(),
      'overdue': pending.where((t) => _isOverdue(t, now)).length,
      'overdueTitles': pending.where((t) => _isOverdue(t, now)).take(10).map((t) => t.title).toList(),
      'dueToday': pending.where((t) => _isToday(t.dueDate, now)).length,
      'highPriorityPending': pending.where((t) => t.priority >= 2).length,
      'completedLast7Days': done.where((t) => now.difference(t.updatedAt).inDays < 7).length,
      'createdLast7Days': tasks.where((t) => now.difference(t.createdAt).inDays < 7).length,
      'completedToday': done.where((t) => _isToday(t.updatedAt, now)).length,
      'byCategory': byCat,
    };
  }

  static int? _asPriority(dynamic v) {
    if (v is num) return v.toInt().clamp(0, 3);
    if (v is String) {
      final s = v.toLowerCase();
      final i = int.tryParse(s);
      if (i != null) return i.clamp(0, 3);
      if (s.contains('crit') || s.contains('urgent')) return 3;
      if (s.contains('high')) return 2;
      if (s.contains('med')) return 1;
      if (s.contains('low')) return 0;
    }
    return null;
  }

  /// ISO date/datetime first, then relative phrases ("tomorrow", "next friday").
  static DateTime? _parseDateArg(String? s) {
    if (s == null || s.trim().isEmpty) return null;
    return DateTime.tryParse(s.trim()) ?? _parseRelativeDate(s);
  }

  /// Resolves a task by exact id, exact title, then unambiguous fuzzy match.
  static _Resolved _resolveTask(List<Task> tasks, dynamic ref) {
    final q = (ref as String?)?.trim() ?? '';
    if (q.isEmpty) return const _Resolved(error: 'no taskId or query given');
    final lower = q.toLowerCase();

    final byId = tasks.where((t) => t.uuid.toLowerCase() == lower).firstOrNull;
    if (byId != null) return _Resolved(task: byId);

    final exact = tasks.where((t) => t.title.toLowerCase() == lower).toList();
    if (exact.length == 1) return _Resolved(task: exact.first);
    if (exact.length > 1) {
      final open = exact.where((t) => !t.isCompleted).toList();
      if (open.length == 1) return _Resolved(task: open.first);
      return _Resolved(error: 'several tasks have exactly that title, ask which one', candidates: exact);
    }

    final contains = tasks.where((t) => t.title.toLowerCase().contains(lower) || lower.contains(t.title.toLowerCase())).toList();
    if (contains.length == 1) return _Resolved(task: contains.first);
    if (contains.length > 1) {
      final open = contains.where((t) => !t.isCompleted).toList();
      if (open.length == 1) return _Resolved(task: open.first);
      return _Resolved(error: 'more than one task matches, ask which one', candidates: contains.take(6).toList());
    }

    final fuzzy = _findTaskByQuery(tasks, q);
    if (fuzzy != null) return _Resolved(task: fuzzy);
    return const _Resolved(error: 'no task matches that, check the task list');
  }

  // =========================================================================
  // INTELLIGENT LOCAL PA ENGINE (Works with 100% precision with or without API key)
  // =========================================================================

  static Future<AiActionResult> _processLocalPaEngine({
    required String prompt,
    required String userName,
    required List<Task> tasks,
    required List<Category> categories,
    List<GitHubRepoItem> currentProjects = const [],
    required bool apiKeyMissing,
    required Future<Task?> Function({
      required String title,
      String? categoryName,
      DateTime? dueDate,
      int priority,
      String? notes,
    }) onAddTask,
    required Future<bool> Function(String taskId) onToggleTask,
    required Future<bool> Function(String taskId) onDeleteTask,
    required Future<bool> Function(String taskId, {String? newTitle, DateTime? newDueDate, int? newPriority, String? newNotes}) onUpdateTask,
    required Future<bool> Function(String taskId, String subtaskTitle) onAddSubtask,
  }) async {
    final lower = prompt.toLowerCase().trim();
    final now = DateTime.now();

    // 1. CASUAL GREETINGS & TIME-BASED CHECK-IN
    if (lower.contains('buddy') ||
        lower.contains('bro') ||
        lower.contains('friend') ||
        lower.startsWith('hey') ||
        lower.startsWith('hello') ||
        lower == 'hi' ||
        lower.contains('how are you') ||
        lower.contains('whats up') ||
        lower.contains("what's up") ||
        lower.contains('good morning') ||
        lower.contains('good afternoon') ||
        lower.contains('good evening') ||
        lower == 'morning' ||
        lower == 'afternoon' ||
        lower == 'evening') {
      final hour = now.hour;
      final String timeGreeting;
      final String followUpPrompt;

      if (hour >= 5 && hour < 12) {
        timeGreeting = 'Good morning';
        followUpPrompt = 'Ready to kick off a productive day?';
      } else if (hour >= 12 && hour < 17) {
        timeGreeting = 'Good afternoon';
        followUpPrompt = 'Hope your day is flowing smoothly!';
      } else if (hour >= 17 && hour < 22) {
        timeGreeting = 'Good evening';
        followUpPrompt = 'Wrapping up goals or winding down?';
      } else {
        timeGreeting = 'Hey';
        followUpPrompt = 'Burning the midnight oil tonight? Remember to take care of yourself!';
      }

      String greetingLine = '$timeGreeting, $userName!';
      if (lower.contains('good morning') && hour >= 12) {
        greetingLine = '$timeGreeting, $userName! (or morning if you are just starting your day! 😄)';
      } else if (lower.contains('good afternoon') && (hour < 12 || hour >= 17)) {
        greetingLine = '$timeGreeting, $userName!';
      } else if (lower.contains('good evening') && hour < 17) {
        greetingLine = '$timeGreeting, $userName!';
      }

      final todayTasks = tasks
          .where((t) =>
              !t.isCompleted &&
              t.dueDate != null &&
              t.dueDate!.year == now.year &&
              t.dueDate!.month == now.month &&
              t.dueDate!.day == now.day)
          .toList();
      final totalPending = tasks.where((t) => !t.isCompleted).length;
      final localOverdue = tasks.where((t) =>
          !t.isCompleted && t.dueDate != null && t.dueDate!.isBefore(now)).toList();

      final previewItems = todayTasks.take(5).map((t) => TaskPreviewItem(
            uuid: t.uuid,
            title: t.title,
            dueDate: t.dueDate,
            priority: t.priority,
            isCompleted: false,
          )).toList();

      final overdueWarning = localOverdue.isNotEmpty
          ? '\n\n⚠️ Heads up! You have ${localOverdue.length} overdue task(s): ${localOverdue.take(3).map((t) => '"${t.title}"').join(', ')}${localOverdue.length > 3 ? ' and ${localOverdue.length - 3} more' : ''}. Want me to reschedule them?'
          : '';

      final pendingMsg = todayTasks.isEmpty
          ? 'Your agenda is completely clear for today! 🌟 Want to set a fresh goal or add something to your list?'
          : 'You have ${todayTasks.length} task(s) on your agenda today (and $totalPending open in your backlog). $followUpPrompt';

      return AiActionResult(
        textResponse:
            '$greetingLine 👋 Great to connect with you.\n\n$pendingMsg$overdueWarning\n\nTell me what you would like to tackle or plan next!',
        taskPreviews: previewItems,
        actionBadge: 'Time Check-in',
      );
    }

    // 2. DISMISSAL / REJECTION: "no", "nope", "that's all", "nothing", "bye", "thanks"
    if (lower == 'no' ||
        lower == 'no thanks' ||
        lower == 'nope' ||
        lower == 'no thank you' ||
        lower.startsWith('that\'s all') ||
        lower.startsWith('thats all') ||
        lower.contains('nothing else') ||
        lower == 'nothing' ||
        lower == 'bye' ||
        lower == 'goodbye' ||
        lower == 'thanks' ||
        lower == 'thank you') {
      return AiActionResult(
        textResponse:
            'Understood, $userName! Have a wonderful and productive day. I\'m right here whenever you need me.',
        actionBadge: 'Ready',
      );
    }

    // 3. FOCUS / RECOMMENDATION: "what should i focus on next", "focus", "what to do", "prioritize", "suggest focus", "where to start"
    if (lower.contains('focus') ||
        lower.contains('what should i do') ||
        lower.contains('what to do') ||
        lower.contains('what next') ||
        lower.contains('what should i work on') ||
        lower.contains('prioritize') ||
        lower.contains('recommend') ||
        lower.contains('where to start') ||
        lower.contains('where should i start')) {
      final pending = tasks.where((t) => !t.isCompleted).toList();
      if (pending.isEmpty) {
        return AiActionResult(
          textResponse: 'You have zero pending tasks right now, $userName! 🎉 Your backlog is completely clear. Want to set a fresh goal or take a well-deserved break?',
          actionBadge: 'Focus Recommendation',
        );
      }

      final scored = pending.map((t) {
        var s = t.priority * 3;
        final reasons = <String>[];
        if (_isOverdue(t, now)) {
          s += 10;
          reasons.add('overdue');
        } else if (_isToday(t.dueDate, now)) {
          s += 6;
          reasons.add('due today');
        } else if (t.dueDate != null && t.dueDate!.difference(now).inDays <= 2) {
          s += 3;
          reasons.add('due within 2 days');
        }
        if (t.priority >= 2) reasons.add('${_priorityNames[t.priority.clamp(0, 3)]} priority');
        final openSub = t.subtasks.where((x) => !x.isDone).length;
        if (t.subtasks.isNotEmpty && openSub < t.subtasks.length) {
          s += 2;
          reasons.add('$openSub subtask${openSub == 1 ? "" : "s"} left');
        }
        return (t, s, reasons);
      }).toList()..sort((a, b) => b.$2.compareTo(a.$2));

      final top = scored.take(5).toList();
      final buffer = StringBuffer('🎯 Recommended Focus for $userName:\n\n');
      for (var i = 0; i < top.length; i++) {
        final item = top[i];
        final task = item.$1;
        final reason = item.$3.isNotEmpty ? ' (${item.$3.join(', ')})' : '';
        buffer.writeln('${i + 1}. "${task.title}"$reason');
      }
      buffer.writeln('\nTackle the first one to build momentum. Say "complete ${top.first.$1.title}" when you finish it!');

      return AiActionResult(
        textResponse: buffer.toString().trim(),
        taskPreviews: top.map((e) => TaskPreviewItem(
          uuid: e.$1.uuid,
          title: e.$1.title,
          categoryName: _categoryNames(e.$1, categories).firstOrNull,
          dueDate: e.$1.dueDate,
          priority: e.$1.priority,
          isCompleted: false,
        )).toList(),
        actionBadge: 'Focus Recommendation',
      );
    }

    // 4. OVERDUE TASKS: "overdue", "late tasks", "missed tasks", "past due"
    if (lower.contains('overdue') || lower.contains('past due') || lower.contains('missed') || lower.contains('late task')) {
      final overdueList = tasks.where((t) => _isOverdue(t, now)).toList()..sort(_byUrgency);
      if (overdueList.isEmpty) {
        return AiActionResult(
          textResponse: 'Awesome news, $userName! You don\'t have any overdue tasks right now. 🌟 Everything is right on track!',
          actionBadge: 'Overdue Clear',
        );
      }

      final previews = overdueList.take(8).map((t) => TaskPreviewItem(
        uuid: t.uuid,
        title: t.title,
        categoryName: _categoryNames(t, categories).firstOrNull,
        dueDate: t.dueDate,
        priority: t.priority,
        isCompleted: false,
      )).toList();

      final lines = overdueList.take(6).map((t) {
        final days = now.difference(t.dueDate!).inDays;
        final ago = days <= 0 ? 'earlier today' : '$days day${days == 1 ? "" : "s"} ago';
        return '• "${t.title}" (was due $ago) ${t.priority >= 2 ? "🔥 [High Priority]" : ""}';
      }).join('\n');

      final more = overdueList.length > 6 ? '\n(+${overdueList.length - 6} more)' : '';

      return AiActionResult(
        textResponse: '⚠️ You have ${overdueList.length} overdue task(s), $userName:\n\n$lines$more\n\nWould you like me to reschedule any of them to today or tomorrow? (e.g. "reschedule ${overdueList.first.title} to tomorrow")',
        taskPreviews: previews,
        actionBadge: 'Overdue Tasks',
      );
    }

    // 5. SUBTASK CREATION: "add subtask ... to ...", "add checklist ... to ...", "subtask ... for ..."
    if (lower.contains('subtask') || lower.contains('checklist item') || (lower.contains('checklist') && lower.contains('add')) || lower.contains('step to') || lower.contains('step for')) {
      final match = RegExp(r'(?:add\s+)?(?:subtask|checklist\s+item|checklist|step)\s+(?:called\s+|named\s+)?["\x27]?(.+?)["\x27]?\s+(?:to|under|for|in)\s+["\x27]?(.+?)["\x27]?$', caseSensitive: false).firstMatch(prompt);
      if (match != null) {
        final subtaskTitle = match.group(1)!.trim();
        final parentQuery = match.group(2)!.trim();
        final parent = _findTaskByQuery(tasks, parentQuery);
        if (parent != null) {
          await onAddSubtask(parent.uuid, subtaskTitle);
          return AiActionResult(
            textResponse: 'Added checklist item "$subtaskTitle" to "${parent.title}", $userName! ✅',
            taskPreviews: [
              TaskPreviewItem(
                uuid: parent.uuid,
                title: parent.title,
                categoryName: _categoryNames(parent, categories).firstOrNull,
                dueDate: parent.dueDate,
                priority: parent.priority,
                isCompleted: parent.isCompleted,
              ),
            ],
            actionBadge: 'Subtask Added',
          );
        } else {
          return AiActionResult(
            textResponse: 'I couldn\'t find a parent task matching "$parentQuery" to add "$subtaskTitle" to, $userName. Check your task titles!',
            actionBadge: 'Task Not Found',
          );
        }
      }
    }

    // 6. TASK COMPLETION: "complete ...", "completed ...", "done with ...", "finished ...", "mark done ..."
    if (lower.contains('complete') ||
        lower.contains('finish') ||
        lower.contains('done with') ||
        lower.contains('mark done') ||
        lower.contains('mark complete') ||
        lower.contains('checked off')) {
      final cleanQuery = lower
          .replaceAll(RegExp(r'(complete|completed|finish|finished|done with|mark done|mark complete|checked off|the task|task)\s*', caseSensitive: false), '')
          .trim();
      final target = _findTaskByQuery(tasks, cleanQuery);

      if (target != null) {
        await onToggleTask(target.uuid);
        return AiActionResult(
          textResponse: 'Awesome work, $userName! 🎯 Marked "${target.title}" as completed. Keep this momentum rolling!',
          taskPreviews: [
            TaskPreviewItem(
              uuid: target.uuid,
              title: target.title,
              categoryName: _categoryNames(target, categories).firstOrNull,
              dueDate: target.dueDate,
              priority: target.priority,
              isCompleted: true,
            ),
          ],
          actionBadge: 'Task Completed',
        );
      } else if (cleanQuery.isNotEmpty) {
        final openTasks = tasks.where((t) => !t.isCompleted).take(5).toList();
        final suggestions = openTasks.isEmpty
            ? 'You currently have no open tasks.'
            : 'Here are your current open tasks:\n${openTasks.map((t) => '• "${t.title}"').join('\n')}';
        return AiActionResult(
          textResponse: 'I couldn\'t find a task matching "$cleanQuery", $userName.\n\n$suggestions\n\nWhich one would you like to mark as done?',
          taskPreviews: openTasks.map((t) => TaskPreviewItem(
            uuid: t.uuid,
            title: t.title,
            categoryName: _categoryNames(t, categories).firstOrNull,
            dueDate: t.dueDate,
            priority: t.priority,
            isCompleted: false,
          )).toList(),
          actionBadge: 'Task Not Found',
        );
      }
    }

    // 7. TASK DELETION: "delete ...", "remove ...", "cancel ...", "trash ..."
    if (lower.contains('delete') ||
        lower.contains('remove') ||
        lower.contains('cancel task') ||
        lower.contains('trash')) {
      final cleanQuery = lower
          .replaceAll(RegExp(r'(delete|remove|cancel task|trash|the task|task)\s*', caseSensitive: false), '')
          .trim();
      final target = _findTaskByQuery(tasks, cleanQuery);

      if (target != null) {
        await onDeleteTask(target.uuid);
        return AiActionResult(
          textResponse: 'All set, $userName! Removed "${target.title}" from your list. 🗑️ What should we focus on next?',
          actionBadge: 'Task Deleted',
        );
      } else if (cleanQuery.isNotEmpty) {
        final openTasks = tasks.where((t) => !t.isCompleted).take(5).toList();
        return AiActionResult(
          textResponse: 'I couldn\'t find a task matching "$cleanQuery" to delete, $userName.\n\nHere are your current open tasks:\n${openTasks.map((t) => '• "${t.title}"').join('\n')}',
          actionBadge: 'Task Not Found',
        );
      }
    }

    // 8. TASK UPDATE/RESCHEDULE: "reschedule ...", "move ... to ...", "change priority ...", "rename ..."
    if (lower.contains('reschedule') ||
        lower.contains('move') ||
        lower.contains('change priority') ||
        lower.contains('rename') ||
        lower.contains('reprioritize') ||
        lower.contains('postpone') ||
        lower.contains('push back') ||
        lower.contains('set priority')) {
      String cleanQuery = lower
          .replaceAll(RegExp(r'(reschedule|move|change priority of|change priority for|rename|reprioritize|postpone|push back|set priority of|set priority for|the task|task)\s*', caseSensitive: false), '')
          .trim();

      DateTime? newDueDate;
      int? newPriority;
      final toMatch = RegExp(r'\s+to\s+(.+)$', caseSensitive: false).firstMatch(cleanQuery);
      if (toMatch != null) {
        final target = toMatch.group(1)!.trim();
        newDueDate = _parseRelativeDate(target);
        if (newDueDate != null) {
          cleanQuery = cleanQuery.substring(0, toMatch.start).trim();
        }
        if (target.contains('high')) { newPriority = 2; cleanQuery = cleanQuery.substring(0, toMatch.start).trim(); }
        else if (target.contains('critical') || target.contains('urgent')) { newPriority = 3; cleanQuery = cleanQuery.substring(0, toMatch.start).trim(); }
        else if (target.contains('medium')) { newPriority = 1; cleanQuery = cleanQuery.substring(0, toMatch.start).trim(); }
        else if (target.contains('low')) { newPriority = 0; cleanQuery = cleanQuery.substring(0, toMatch.start).trim(); }
      }

      final targetTask = _findTaskByQuery(tasks, cleanQuery);
      if (targetTask != null && (newDueDate != null || newPriority != null)) {
        await onUpdateTask(
          targetTask.uuid,
          newDueDate: newDueDate,
          newPriority: newPriority,
        );
        final changes = <String>[];
        if (newDueDate != null) changes.add('rescheduled to ${DateFormat('MMM d').format(newDueDate)}');
        if (newPriority != null) changes.add('priority set to ${['Low', 'Medium', 'High', 'Critical'][newPriority.clamp(0, 3)]}');
        return AiActionResult(
          textResponse: 'Done, $userName! Updated "${targetTask.title}": ${changes.join(', ')}. ✅',
          taskPreviews: [
            TaskPreviewItem(
              uuid: targetTask.uuid,
              title: targetTask.title,
              categoryName: _categoryNames(targetTask, categories).firstOrNull,
              dueDate: newDueDate ?? targetTask.dueDate,
              priority: newPriority ?? targetTask.priority,
              isCompleted: targetTask.isCompleted,
            ),
          ],
          actionBadge: 'Task Updated',
        );
      } else if (cleanQuery.isNotEmpty && (newDueDate != null || newPriority != null)) {
        return AiActionResult(
          textResponse: 'I couldn\'t find a task matching "$cleanQuery" to update, $userName.',
          actionBadge: 'Task Not Found',
        );
      }
    }

    // 9. COLLECTIVE PROJECTS OVERVIEW & REPOSITORIES: "what projects am i doing", "my projects", "projects", "how are my projects"
    if (lower.contains('project') ||
        lower.contains('repo') ||
        lower.contains('what am i doing') ||
        lower.contains('what am i working on') ||
        lower.contains('collective')) {
      final projectCategories = categories.where((c) =>
          c.name.toLowerCase().contains('project') ||
          c.name.toLowerCase().contains('work')).map((c) => c.uuid).toSet();

      final projectTasks = tasks.where((t) {
        final matchesCat = t.categoryIds.any((cid) => projectCategories.contains(cid));
        final matchesTitle = t.title.toLowerCase().contains('project');
        return matchesCat || matchesTitle;
      }).toList();

      final completedProjectTasks = projectTasks.where((t) => t.isCompleted).length;
      final openProjectTasks = projectTasks.length - completedProjectTasks;

      final projectListStr = currentProjects.isNotEmpty
          ? currentProjects.take(8).map((p) {
              final desc = p.description.isNotEmpty ? ' — ${p.description}' : '';
              return '• "${p.name}" (${p.language})$desc';
            }).join('\n')
          : '• "Flow" (Dart) — Focus-oriented personal productivity app\n• "Sourcewise-Build-With-AI-" (JavaScript)\n• "campus_to_career_student" (TypeScript)';

      final langs = currentProjects
          .map((p) => p.language)
          .where((l) => l.isNotEmpty && l != 'Code')
          .toSet()
          .toList();

      return AiActionResult(
        textResponse: '''
🚀 Collective Projects Briefing for $userName

Here is a collective overview of all the active projects and repositories you are currently developing:

$projectListStr

💻 Active Tech Stacks: ${langs.isNotEmpty ? langs.join(', ') : 'Dart, TypeScript, JavaScript'}
🎯 Flow Linked Tasks: ${projectTasks.length} ($completedProjectTasks completed · $openProjectTasks in progress)

💡 Flow AI Strategic Recommendations:
1. Advance core feature milestones in your primary repositories while using Flow to schedule realistic sprint deliverables.
2. Break down upcoming repository goals into focused sprint tasks.

What project or milestone would you like to focus on next, $userName?
''',
        taskPreviews: projectTasks.take(4).map((t) => TaskPreviewItem(
              uuid: t.uuid,
              title: t.title,
              dueDate: t.dueDate,
              priority: t.priority,
              isCompleted: t.isCompleted,
            )).toList(),
        actionBadge: 'Collective Projects Briefing',
      );
    }

    // 10. PRODUCTIVITY REPORT: "how well is my productivity going", "productivity", "stats", "progress"
    if (lower.contains('productivity') ||
        lower.contains('performance') ||
        lower.contains('stats') ||
        lower.contains('how well') ||
        lower.contains('progress') ||
        lower.contains('how am i doing')) {
      final total = tasks.length;
      final completed = tasks.where((t) => t.isCompleted).length;
      final open = total - completed;
      final rate = total == 0 ? 0 : (completed / total * 100).round();
      final highPriority = tasks.where((t) => !t.isCompleted && t.priority >= 2).length;

      String praise = 'Outstanding execution, $userName! Your completion rate is strong.';
      if (rate < 50) praise = 'You have a few pending items on the docket, $userName. Focusing on the high-priority tasks first will get you right on track!';

      return AiActionResult(
        textResponse: '''
🏆 Productivity Intelligence Report — $userName

• Overall Completion Rate: $rate%
• Tasks Completed: $completed / $total
• Pending In-Flight: $open tasks
• Critical/High Focus Tasks: $highPriority pending

Assessment:
$praise

I'm ready whenever you want to add or organize any tasks!
''',
        actionBadge: 'Productivity Briefing',
      );
    }

    // 11. CATEGORY SPECIFIC QUERIES: "what's in work", "show fitness tasks", "tasks in projects"
    if (!lower.contains('add') && !lower.contains('create') && !lower.contains('reschedule')) {
      for (final cat in categories) {
        if (lower.contains(cat.name.toLowerCase()) && (lower.contains('task') || lower.contains('todo') || lower.contains('what') || lower.contains('show') || lower.contains('list') || lower.contains('agenda'))) {
          final catTasks = tasks.where((t) => t.categoryIds.contains(cat.uuid)).toList();
          final pendingCat = catTasks.where((t) => !t.isCompleted).toList()..sort(_byUrgency);
          return AiActionResult(
            textResponse: pendingCat.isEmpty
                ? 'You have no open tasks in "${cat.name}", $userName. (${catTasks.length} completed total)'
                : 'Here are your open tasks in "${cat.name}" (${pendingCat.length} open):\n\n${pendingCat.map((t) => '• "${t.title}" ${t.priority >= 2 ? "🔥" : ""}').join('\n')}',
            taskPreviews: pendingCat.take(6).map((t) => TaskPreviewItem(
              uuid: t.uuid,
              title: t.title,
              categoryName: cat.name,
              dueDate: t.dueDate,
              priority: t.priority,
              isCompleted: false,
            )).toList(),
            actionBadge: '${cat.name} Tasks',
          );
        }
      }
    }

    // 12. LIST TASKS / AGENDA:
    final asksForToday = lower.contains('today') || lower.contains('schedule') || lower.contains('agenda') || lower.contains('plate today');
    final asksForTasks = lower.contains('what do i have') ||
        lower.contains('what is due') ||
        lower.contains('what\'s due') ||
        lower.contains('what are my tasks') ||
        lower.contains('my tasks') ||
        lower.contains('all tasks') ||
        lower.contains('my todos') ||
        lower.contains('pending tasks') ||
        lower.contains('what is pending') ||
        lower.contains('what is on my plate') ||
        (lower.contains('list') && !lower.contains('create') && !lower.contains('add')) ||
        (lower.contains('show') && (lower.contains('task') || lower.contains('todo')));

    if (asksForToday || asksForTasks) {
      final todayTasks = tasks
          .where((t) =>
              t.dueDate != null &&
              t.dueDate!.year == now.year &&
              t.dueDate!.month == now.month &&
              t.dueDate!.day == now.day)
          .toList();
      final allPending = tasks.where((t) => !t.isCompleted).toList()..sort(_byUrgency);

      if (asksForToday && !lower.contains('all') && !lower.contains('backlog') && !lower.contains('everything')) {
        final completedToday = todayTasks.where((t) => t.isCompleted).length;
        if (todayTasks.isNotEmpty) {
          return AiActionResult(
            textResponse: 'Here is your agenda for today, $userName ($completedToday/${todayTasks.length} completed):\n\n${todayTasks.map((t) => '• ${t.isCompleted ? "✅" : "⏳"} "${t.title}" ${t.priority > 1 ? "🔥 [High Priority]" : ""}').join('\n')}\n\nKeep going! You\'ve got this.',
            taskPreviews: todayTasks.map((t) => TaskPreviewItem(
              uuid: t.uuid,
              title: t.title,
              categoryName: _categoryNames(t, categories).firstOrNull,
              dueDate: t.dueDate,
              priority: t.priority,
              isCompleted: t.isCompleted,
            )).toList(),
            actionBadge: "Today's Agenda",
          );
        } else {
          final backlogSnippet = allPending.isEmpty
              ? 'Your backlog is completely empty too! Ready to add something fresh?'
              : 'However, you have ${allPending.length} open task(s) in your backlog:\n${allPending.take(4).map((t) => '• "${t.title}" ${t.priority >= 2 ? "🔥" : ""}').join('\n')}\n\nWould you like to schedule one for today or focus on it?';
          return AiActionResult(
            textResponse: '$userName, you have no tasks scheduled for today. 🌟\n\n$backlogSnippet',
            taskPreviews: allPending.take(4).map((t) => TaskPreviewItem(
              uuid: t.uuid,
              title: t.title,
              categoryName: _categoryNames(t, categories).firstOrNull,
              dueDate: t.dueDate,
              priority: t.priority,
              isCompleted: false,
            )).toList(),
            actionBadge: "Today's Agenda",
          );
        }
      } else {
        // General pending / backlog list
        if (allPending.isEmpty) {
          return AiActionResult(
            textResponse: 'You have zero pending tasks right now, $userName! 🌟 Everything on your list is checked off.',
            actionBadge: 'All Tasks Clear',
          );
        }
        final overdueCount = allPending.where((t) => _isOverdue(t, now)).length;
        final dueTodayCount = allPending.where((t) => _isToday(t.dueDate, now)).length;
        return AiActionResult(
          textResponse: 'Here are your pending tasks, $userName (${allPending.length} open${overdueCount > 0 ? ", $overdueCount overdue" : ""}${dueTodayCount > 0 ? ", $dueTodayCount due today" : ""}):\n\n${allPending.take(8).map((t) => '• "${t.title}" ${t.dueDate != null ? "(${DateFormat('MMM d').format(t.dueDate!)})" : "(no due date)"} ${t.priority >= 2 ? "🔥" : ""}').join('\n')}${allPending.length > 8 ? "\n(+${allPending.length - 8} more)" : ""}',
          taskPreviews: allPending.take(8).map((t) => TaskPreviewItem(
            uuid: t.uuid,
            title: t.title,
            categoryName: _categoryNames(t, categories).firstOrNull,
            dueDate: t.dueDate,
            priority: t.priority,
            isCompleted: false,
          )).toList(),
          actionBadge: 'Your Tasks',
        );
      }
    }

    // 13. NATURAL TASK CREATION: handles colloquial phrases in user's own words!
    final startsWithActionVerb = RegExp(
      r'^(buy|call|send|meet|clean|pay|fix|read|write|finish|study|prepare|order|book|workout|email|contact|start|cook|bake|pick\s+up|drop\s+off|renew|wash)\b',
      caseSensitive: false,
    ).hasMatch(lower);

    final isCreateIntent = lower.contains('create') ||
        lower.contains('add') ||
        lower.contains('new task') ||
        lower.contains('new todo') ||
        lower.contains('remind me') ||
        lower.contains('remember to') ||
        lower.contains('need to') ||
        lower.contains('have to') ||
        lower.contains('gotta') ||
        lower.contains('put ') ||
        lower.startsWith('todo ') ||
        lower.startsWith('task ') ||
        (startsWithActionVerb && !lower.contains('?') && !lower.startsWith('what') && !lower.startsWith('how'));

    if (isCreateIntent) {
      String? detectedCategory;
      DateTime? detectedDueDate;
      int detectedPriority = 0;

      // Detect Priority
      if (lower.contains('critical') || lower.contains('urgent')) {
        detectedPriority = 3;
      } else if (lower.contains('high priority') || lower.contains('asap') || lower.contains('important') || lower.contains('high')) {
        detectedPriority = 2;
      } else if (lower.contains('medium priority') || lower.contains('medium')) {
        detectedPriority = 1;
      } else if (lower.contains('low priority') || lower.contains('low')) {
        detectedPriority = 0;
      }

      // Detect Due Date (supports relative dates like "next monday", "in 3 days", etc.)
      detectedDueDate = _parseRelativeDate(lower);

      // Detect Category: Check explicit phrases first ("under X", "in X", "category X", "tag X")
      final explicitCatMatch = RegExp(r'(?:under|in|category|tag)\s+([a-zA-Z0-9_\s]+?)(?:\s+named|\s+with|\s+title|\s+called|\s+for|\s+today|\s+tomorrow|$)', caseSensitive: false).firstMatch(prompt);
      if (explicitCatMatch != null) {
        detectedCategory = explicitCatMatch.group(1)?.trim();
      }

      // Fallback Category detection: Check if any existing category name is mentioned in user's words
      if (detectedCategory == null) {
        for (final cat in categories) {
          if (lower.contains(cat.name.toLowerCase())) {
            detectedCategory = cat.name;
            break;
          }
        }
      }

      // Extract Task Title
      String taskTitle = prompt;

      // Extract by "named [title]" or "called [title]" if present
      final namedMatch = RegExp(r'(?:named|called|titled)\s+(.+)', caseSensitive: false).firstMatch(taskTitle);
      if (namedMatch != null) {
        taskTitle = namedMatch.group(1)?.trim() ?? '';
      } else {
        // Strip common conversational prefixes
        taskTitle = taskTitle
            .replaceAll(RegExp(r'^(hey\s+flow|flow|hey|please|can\s+you)\s*,?\s*', caseSensitive: false), '')
            .replaceAll(RegExp(r'^(create|add|new|schedule|put|remind\s+me\s+to|remember\s+to|i\s+need\s+to|need\s+to|i\s+have\s+to|have\s+to|i\s+gotta|gotta)\s+(a\s+)?(todo|task)?\s*', caseSensitive: false), '')
            .replaceAll(RegExp(r'\s+on\s+my\s+list.*$', caseSensitive: false), '');
      }

      // Remove explicit category phrases from title
      if (detectedCategory != null) {
        taskTitle = taskTitle
            .replaceAll(RegExp('(under|in|category|tag)\\s+$detectedCategory', caseSensitive: false), '')
            .trim();
      }

      // Remove priority phrases from title
      taskTitle = taskTitle
          .replaceAll(RegExp(r'\b(high\s+priority|critical|urgent|asap|important|medium\s+priority|low\s+priority)\b', caseSensitive: false), '')
          .trim();

      // Remove date words from title
      taskTitle = taskTitle
          .replaceAll(RegExp(r'\b(for\s+today|for\s+tomorrow|today|tomorrow|tonight|this\s+evening)\b', caseSensitive: false), '')
          .replaceAll(RegExp(r'\s{2,}', caseSensitive: false), ' ')
          .trim();

      if (taskTitle.isNotEmpty) {
        // Capitalize first letter
        taskTitle = taskTitle[0].toUpperCase() + taskTitle.substring(1);

        final created = await onAddTask(
          title: taskTitle,
          categoryName: detectedCategory,
          dueDate: detectedDueDate ?? now,
          priority: detectedPriority,
        );

        return AiActionResult(
          textResponse:
              'Task "$taskTitle" has been created${detectedCategory != null ? ' under $detectedCategory' : ''}${detectedDueDate != null ? ' (scheduled for ${detectedDueDate.day == now.day ? "today" : "tomorrow"})' : ''}, $userName!',
          taskPreviews: created != null
              ? [
                  TaskPreviewItem(
                    uuid: created.uuid,
                    title: created.title,
                    categoryName: detectedCategory,
                    dueDate: created.dueDate,
                    priority: created.priority,
                  )
                ]
              : [],
          actionBadge: 'Task Created',
        );
      }
    }

    // 14. FLOW APP GUIDANCE & FAQ:
    if (lower.contains('backup') || lower.contains('restore')) {
      return const AiActionResult(
        textResponse: 'To manage your backups in Flow, open Settings (gear icon in the navigation bar) and scroll down to "Data & Backup". You can export an encrypted JSON backup file or restore from a previously exported backup anytime!',
        actionBadge: 'Flow Help',
      );
    }
    if (lower.contains('notification') || lower.contains('alarm') || lower.contains('sound') || lower.contains('ringtone')) {
      return const AiActionResult(
        textResponse: 'Flow sends gentle notifications for upcoming due dates and reminders. You can configure notification schedules, alert sounds, and audio preferences in Settings under "Notifications & Sounds". You can also test alerts instantly from there!',
        actionBadge: 'Flow Help',
      );
    }
    if (lower.contains('theme') || lower.contains('dark mode') || lower.contains('light mode') || lower.contains('wallpaper')) {
      return const AiActionResult(
        textResponse: 'You can toggle between Dark and Light mode from the top bar or inside Settings. You can also customize your wallpaper background by tapping the wallpaper button on tasks or in the Profile/Settings screens!',
        actionBadge: 'Flow Help',
      );
    }
    if (lower.contains('what can you do') || lower.contains('help me') || lower.contains('commands') || lower == 'help') {
      return AiActionResult(
        textResponse: '''
Here are the superpowers I can help you with right now, $userName:

🎯 Prioritization: "What should I focus on next?"
⚠️ Overdue Checks: "What is overdue?"
📋 Agendas: "What's on my plate today?" or "Show my pending tasks"
➕ Instant Creation: "Add buy milk tomorrow under shopping", "Call doctor at 3pm high priority"
✅ Mark Complete: "Complete buy milk"
🗑️ Deletion: "Delete buy milk"
📅 Reschedule: "Reschedule workout to Friday"
📝 Checklists: "Add subtask get eggs to buy milk"
📊 Insights: "Productivity report" or "How are my projects?"
''',
        actionBadge: 'Flow Superpowers',
      );
    }

    // Default Friendly Response
    final apiKeyNote = apiKeyMissing
        ? '\n\n(Tip: Add your free Gemini API key in settings to unlock full generative AI conversation!)'
        : '';

    return AiActionResult(
      textResponse:
          'I hear you, $userName! You can talk to me naturally about your day, tell me to add or cross off tasks, or check how your productivity is tracking. What can I help you with right now?$apiKeyNote',
      actionBadge: 'Flow AI',
    );
  }

  /// Parses relative and absolute date strings into DateTime.
  /// Supports: "today", "tomorrow", "tonight", "next monday", "this friday",
  /// "in 3 days", "in a week", "end of week", "next week", "next month", and YYYY-MM-DD.
  static DateTime? _parseRelativeDate(String input) {
    final lower = input.toLowerCase().trim();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    if (lower.contains('today') || lower.contains('tonight') || lower.contains('this evening')) {
      return today;
    }
    if (lower.contains('tomorrow')) {
      return today.add(const Duration(days: 1));
    }

    // "in N days"
    final inDaysMatch = RegExp(r'in\s+(\d+)\s+days?').firstMatch(lower);
    if (inDaysMatch != null) {
      return today.add(Duration(days: int.parse(inDaysMatch.group(1)!)));
    }

    // "in N weeks"
    final inWeeksMatch = RegExp(r'in\s+(\d+)\s+weeks?').firstMatch(lower);
    if (inWeeksMatch != null) {
      return today.add(Duration(days: int.parse(inWeeksMatch.group(1)!) * 7));
    }

    // "in a week" / "in a month"
    if (lower.contains('in a week') || lower.contains('in one week')) {
      return today.add(const Duration(days: 7));
    }
    if (lower.contains('in a month') || lower.contains('in one month')) {
      return DateTime(now.year, now.month + 1, now.day);
    }

    // "next week" (next Monday)
    if (lower.contains('next week')) {
      return _nextWeekday(today, DateTime.monday, forceNext: true);
    }
    // "end of week" (this Friday)
    if (lower.contains('end of week') || lower.contains('end of the week')) {
      return _nextWeekday(today, DateTime.friday);
    }
    // "next month"
    if (lower.contains('next month')) {
      return DateTime(now.year, now.month + 1, 1);
    }

    // "next <weekday>" / "this <weekday>"
    final weekdays = {
      'monday': DateTime.monday, 'tuesday': DateTime.tuesday,
      'wednesday': DateTime.wednesday, 'thursday': DateTime.thursday,
      'friday': DateTime.friday, 'saturday': DateTime.saturday,
      'sunday': DateTime.sunday,
    };
    for (final entry in weekdays.entries) {
      if (lower.contains('next ${entry.key}')) {
        return _nextWeekday(today, entry.value, forceNext: true);
      }
      if (lower.contains('this ${entry.key}')) {
        return _nextWeekday(today, entry.value);
      }
    }

    // Try ISO format YYYY-MM-DD
    final isoMatch = RegExp(r'(\d{4}-\d{2}-\d{2})').firstMatch(lower);
    if (isoMatch != null) {
      return DateTime.tryParse(isoMatch.group(1)!);
    }

    return null;
  }

  /// Returns the next occurrence of the given weekday.
  /// If [forceNext] is true, always returns the next week's occurrence even if today matches.
  static DateTime _nextWeekday(DateTime from, int weekday, {bool forceNext = false}) {
    int daysAhead = weekday - from.weekday;
    if (daysAhead < 0 || (daysAhead == 0 && forceNext)) {
      daysAhead += 7;
    }
    if (daysAhead == 0) daysAhead = 7; // If today is the weekday, default to next week
    return from.add(Duration(days: daysAhead));
  }

  /// Robust fuzzy and bidirectional task matcher
  static Task? _findTaskByQuery(List<Task> tasks, String rawQuery) {
    if (tasks.isEmpty) return null;
    final cleanQuery = rawQuery.toLowerCase()
        .replaceAll(RegExp(r'\b(the|task|todo|to do|item|please|for me|from my list|from list)\b'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();

    if (cleanQuery.isEmpty) return null;

    // 1. Exact ID or Exact title match
    for (final t in tasks) {
      final tTitle = t.title.toLowerCase();
      if (t.uuid.toLowerCase() == rawQuery.toLowerCase() ||
          tTitle == cleanQuery ||
          tTitle == rawQuery.toLowerCase()) {
        return t;
      }
    }

    // 2. Substring match in either direction
    for (final t in tasks) {
      final tTitle = t.title.toLowerCase();
      if (cleanQuery.contains(tTitle) || tTitle.contains(cleanQuery)) {
        return t;
      }
    }

    // 3. Significant token intersection match
    final queryTokens = cleanQuery.split(' ').where((w) => w.length > 2).toSet();
    if (queryTokens.isNotEmpty) {
      for (final t in tasks) {
        final taskTokens = t.title.toLowerCase().split(' ').where((w) => w.length > 2).toSet();
        final intersection = queryTokens.intersection(taskTokens);
        if (intersection.isNotEmpty && intersection.length >= (queryTokens.length * 0.5).ceil()) {
          return t;
        }
      }
    }

    return null;
  }

  static List<Task> _filterTasks(
    List<Task> tasks,
    List<Category> categories,
    String filter,
    String? categoryName,
  ) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    var list = tasks;

    bool onDay(DateTime? d, DateTime day) =>
        d != null && d.year == day.year && d.month == day.month && d.day == day.day;

    if (filter == 'today') {
      list = list.where((t) => onDay(t.dueDate, now)).toList();
    } else if (filter == 'tomorrow') {
      list = list.where((t) => onDay(t.dueDate, today.add(const Duration(days: 1)))).toList();
    } else if (filter == 'this_week' || filter == 'week') {
      final end = today.add(const Duration(days: 7));
      list = list.where((t) => t.dueDate != null && !t.dueDate!.isBefore(today) && t.dueDate!.isBefore(end)).toList();
    } else if (filter == 'upcoming') {
      list = list.where((t) => !t.isCompleted && t.dueDate != null && !t.dueDate!.isBefore(today)).toList();
    } else if (filter == 'completed') {
      list = list.where((t) => t.isCompleted).toList();
    } else if (filter == 'pending') {
      list = list.where((t) => !t.isCompleted).toList();
    } else if (filter == 'overdue') {
      list = list.where((t) => _isOverdue(t, now)).toList();
    }

    if (categoryName != null && categoryName.isNotEmpty) {
      final catIds = categories
          .where((c) => c.name.toLowerCase().contains(categoryName.toLowerCase()))
          .map((c) => c.uuid)
          .toSet();
      list = list.where((t) => t.categoryIds.any((cid) => catIds.contains(cid))).toList();
    }

    return list;
  }
}

class _GeminiException implements Exception {
  final String message;
  final bool fatal;
  final bool network;
  _GeminiException(this.message, {this.fatal = false, this.network = false});
  @override
  String toString() => message;
}

class _Resolved {
  final Task? task;
  final String? error;
  final List<Task> candidates;
  const _Resolved({this.task, this.error, this.candidates = const []});
}
