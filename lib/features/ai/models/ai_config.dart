class AiConfig {
  static const String defaultApiKey = ''; // Users must provide their own key via Settings

  final String apiKey;
  final String userName;
  final String model;
  final String assistantName;

  const AiConfig({
    this.apiKey = defaultApiKey,
    this.userName = '',
    this.model = defaultModel,
    this.assistantName = 'Flow',
  });

  static const String defaultModel = 'gemini-2.5-flash';

  /// Preferred models, best first. Free-tier quotas are per model, so the
  /// service falls back down this list (plus whatever the API reports as
  /// available for the key) when one is rate limited or retired.
  static const List<String> availableModels = [
    'gemini-2.5-flash',
    'gemini-2.5-flash-lite',
    'gemini-flash-latest',
    'gemini-flash-lite-latest',
    'gemini-2.5-pro',
  ];

  AiConfig copyWith({
    String? apiKey,
    String? userName,
    String? model,
    String? assistantName,
  }) {
    return AiConfig(
      apiKey: apiKey ?? this.apiKey,
      userName: userName ?? this.userName,
      model: model ?? this.model,
      assistantName: assistantName ?? this.assistantName,
    );
  }

  Map<String, dynamic> toJson() => {
        'apiKey': apiKey,
        'userName': userName,
        'model': model,
        'assistantName': assistantName,
      };

  factory AiConfig.fromJson(Map<String, dynamic> json) {
    final rawKey = json['apiKey'] as String? ?? '';
    final rawModel = json['model'] as String? ?? '';
    final effectiveModel = availableModels.contains(rawModel) ? rawModel : defaultModel;
    return AiConfig(
      apiKey: rawKey,
      userName: json['userName'] as String? ?? '',
      model: effectiveModel,
      assistantName: json['assistantName'] as String? ?? 'Flow',
    );
  }
}
