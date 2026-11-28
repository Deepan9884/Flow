import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import '../models/ai_config.dart';
import '../providers/ai_chat_provider.dart';
import '../../../widgets/flow_toast.dart';

void showAiSettingsDialog(BuildContext context, WidgetRef ref, bool isDark) {
  final currentConfig = ref.read(aiChatProvider).config;
  final apiKeyController = TextEditingController(text: currentConfig.apiKey);
  final userNameController = TextEditingController(text: currentConfig.userName);
  var selectedModel = AiConfig.availableModels.contains(currentConfig.model)
      ? currentConfig.model
      : AiConfig.defaultModel;

  String modelDisplayName(String m) {
    switch (m) {
      case 'gemini-2.5-flash':
        return 'Gemini 2.5 Flash (Recommended · Fast & Free)';
      case 'gemini-2.5-flash-lite':
        return 'Gemini 2.5 Flash Lite (Ultra-Low Latency)';
      case 'gemini-flash-latest':
        return 'Gemini Flash (Latest)';
      case 'gemini-flash-lite-latest':
        return 'Gemini Flash Lite (Latest)';
      case 'gemini-2.5-pro':
        return 'Gemini 2.5 Pro (Deep Reasoning)';
      default:
        return m;
    }
  }

  showDialog(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (context, setState) {
        return AlertDialog(
          backgroundColor: isDark ? const Color(0xFF1E1D2A) : Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFF8B5CF6).withOpacity(0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.psychology_rounded, color: Color(0xFF8B5CF6), size: 22),
              ),
              const SizedBox(width: 10),
              Text(
                'Flow PA Settings',
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.white : const Color(0xFF191C1D),
                ),
              ),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // User Name
                const Text(
                  'Your Name',
                  style: TextStyle(fontFamily: 'Inter', fontSize: 12.5, fontWeight: FontWeight.bold, color: Colors.grey),
                ),
                const SizedBox(height: 6),
                TextField(
                  controller: userNameController,
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 14,
                    color: isDark ? Colors.white : const Color(0xFF191C1D),
                  ),
                  decoration: InputDecoration(
                    hintText: 'Your name',
                    filled: true,
                    fillColor: isDark ? const Color(0xFF272537) : const Color(0xFFF1F3F5),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                  ),
                ),
                const SizedBox(height: 16),

                // Gemini API Key
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Gemini API Key',
                      style: TextStyle(fontFamily: 'Inter', fontSize: 12.5, fontWeight: FontWeight.bold, color: Colors.grey),
                    ),
                    Text(
                      currentConfig.apiKey.isNotEmpty ? 'Key Active ✅' : 'Free Tier',
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: currentConfig.apiKey.isNotEmpty ? const Color(0xFF10B981) : const Color(0xFF8B5CF6),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                TextField(
                  controller: apiKeyController,
                  obscureText: true,
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 14,
                    color: isDark ? Colors.white : const Color(0xFF191C1D),
                  ),
                  decoration: InputDecoration(
                    hintText: 'Paste Google AI Studio API key...',
                    filled: true,
                    fillColor: isDark ? const Color(0xFF272537) : const Color(0xFFF1F3F5),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Get your free Gemini API key from aistudio.google.com to power real-time AI capabilities.',
                  style: TextStyle(fontFamily: 'Inter', fontSize: 11, color: isDark ? Colors.white54 : Colors.black54),
                ),
                const SizedBox(height: 16),

                // Model Selection
                const Text(
                  'Gemini AI Model',
                  style: TextStyle(fontFamily: 'Inter', fontSize: 12.5, fontWeight: FontWeight.bold, color: Colors.grey),
                ),
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF272537) : const Color(0xFFF1F3F5),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      value: selectedModel,
                      isExpanded: true,
                      dropdownColor: isDark ? const Color(0xFF272537) : Colors.white,
                      items: AiConfig.availableModels.map((m) {
                        return DropdownMenuItem<String>(
                          value: m,
                          child: Text(
                            modelDisplayName(m),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 12.5,
                              color: isDark ? Colors.white : const Color(0xFF191C1D),
                            ),
                          ),
                        );
                      }).toList(),
                      onChanged: (val) {
                        if (val != null) setState(() => selectedModel = val);
                      },
                    ),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancel', style: TextStyle(color: Colors.grey)),
            ),
            ElevatedButton(
              onPressed: () async {
                final newCfg = currentConfig.copyWith(
                  apiKey: apiKeyController.text.trim(),
                  userName: userNameController.text.trim().isNotEmpty
                      ? userNameController.text.trim()
                      : 'there',
                  model: selectedModel,
                );
                await ref.read(aiChatProvider.notifier).updateConfig(newCfg);
                if (ctx.mounted) {
                  Navigator.of(ctx).pop();
                  flowToast('Flow PA Settings saved successfully!', type: FlowToastType.success);
                }
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF8B5CF6),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              child: const Text('Save Settings', style: TextStyle(fontWeight: FontWeight.bold)),
            ),
          ],
        );
      },
    ),
  );
}
