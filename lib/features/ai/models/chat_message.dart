class TaskPreviewItem {
  final String uuid;
  final String title;
  final String? categoryName;
  final DateTime? dueDate;
  final int priority;
  final bool isCompleted;

  const TaskPreviewItem({
    required this.uuid,
    required this.title,
    this.categoryName,
    this.dueDate,
    this.priority = 0,
    this.isCompleted = false,
  });

  Map<String, dynamic> toJson() => {
        'uuid': uuid,
        'title': title,
        'categoryName': categoryName,
        'dueDate': dueDate?.toIso8601String(),
        'priority': priority,
        'isCompleted': isCompleted,
      };

  factory TaskPreviewItem.fromJson(Map<String, dynamic> json) {
    return TaskPreviewItem(
      uuid: json['uuid'] as String? ?? '',
      title: json['title'] as String? ?? '',
      categoryName: json['categoryName'] as String?,
      dueDate: json['dueDate'] != null ? DateTime.tryParse(json['dueDate']) : null,
      priority: json['priority'] as int? ?? 0,
      isCompleted: json['isCompleted'] as bool? ?? false,
    );
  }
}

class ChatMessage {
  final String id;
  final String role; // 'user' or 'assistant'
  final String content;
  final DateTime timestamp;
  final List<TaskPreviewItem> taskPreviews;
  final String? actionBadge;
  final bool isError;

  const ChatMessage({
    required this.id,
    required this.role,
    required this.content,
    required this.timestamp,
    this.taskPreviews = const [],
    this.actionBadge,
    this.isError = false,
  });

  bool get isUser => role == 'user';
  bool get isAssistant => role == 'assistant';

  Map<String, dynamic> toJson() => {
        'id': id,
        'role': role,
        'content': content,
        'timestamp': timestamp.toIso8601String(),
        'taskPreviews': taskPreviews.map((e) => e.toJson()).toList(),
        'actionBadge': actionBadge,
        'isError': isError,
      };

  factory ChatMessage.fromJson(Map<String, dynamic> json) {
    return ChatMessage(
      id: json['id'] as String? ?? '',
      role: json['role'] as String? ?? 'assistant',
      content: json['content'] as String? ?? '',
      timestamp: json['timestamp'] != null
          ? DateTime.tryParse(json['timestamp']) ?? DateTime.now()
          : DateTime.now(),
      taskPreviews: (json['taskPreviews'] as List<dynamic>?)
              ?.map((e) => TaskPreviewItem.fromJson(e as Map<String, dynamic>))
              .toList() ??
          const [],
      actionBadge: json['actionBadge'] as String?,
      isError: json['isError'] as bool? ?? false,
    );
  }
}
