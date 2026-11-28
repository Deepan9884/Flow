import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:intl/intl.dart';
import '../providers/ai_chat_provider.dart';
import 'pookie_avatar.dart';

class ChatDrawer extends ConsumerWidget {
  final bool isDark;
  final VoidCallback onOpenSettings;

  const ChatDrawer({
    super.key,
    required this.isDark,
    required this.onOpenSettings,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final aiState = ref.watch(aiChatProvider);
    final sessions = aiState.sessions;
    final activeId = aiState.currentSessionId;

    return Drawer(
      backgroundColor: isDark ? const Color(0xFF16151F) : Colors.white,
      child: SafeArea(
        child: Column(
          children: [
            // Drawer Header
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
              child: Row(
                children: [
                  const PookieAvatar(size: 32, isAnimated: true),
                  const SizedBox(width: 10),
                  Text(
                    'Flow Intelligence',
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: isDark ? Colors.white : const Color(0xFF191C1D),
                    ),
                  ),
                ],
              ),
            ),

            // "+ New Conversation" Button
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: InkWell(
                onTap: () {
                  ref.read(aiChatProvider.notifier).createNewSession();
                  Navigator.of(context).pop();
                },
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF8B5CF6), Color(0xFF6D28D9)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(12),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF8B5CF6).withOpacity(0.3),
                        blurRadius: 8,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  child: const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.add_rounded, color: Colors.white, size: 20),
                      SizedBox(width: 8),
                      Text(
                        'New Conversation',
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),

            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'RECENT BRIEFINGS',
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.8,
                    color: isDark ? Colors.white38 : Colors.black45,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 6),

            // Sessions List
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                itemCount: sessions.length,
                itemBuilder: (context, index) {
                  final s = sessions[index];
                  final isSelected = s.id == activeId;
                  final dateStr = DateFormat('MMM d, h:mm a').format(s.updatedAt);

                  return Container(
                    margin: const EdgeInsets.only(bottom: 6),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? const Color(0xFF8B5CF6).withOpacity(isDark ? 0.22 : 0.12)
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(12),
                      border: isSelected
                          ? Border.all(
                              color: const Color(0xFF8B5CF6).withOpacity(0.4),
                              width: 1,
                            )
                          : null,
                    ),
                    child: ListTile(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
                      leading: Icon(
                        isSelected ? Icons.chat_bubble_rounded : Icons.chat_bubble_outline_rounded,
                        size: 18,
                        color: isSelected
                            ? const Color(0xFF8B5CF6)
                            : (isDark ? Colors.white54 : Colors.black45),
                      ),
                      title: Text(
                        s.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 13.5,
                          fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                          color: isDark ? Colors.white : const Color(0xFF191C1D),
                        ),
                      ),
                      subtitle: Text(
                        dateStr,
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 11,
                          color: isDark ? Colors.white38 : Colors.black38,
                        ),
                      ),
                      trailing: sessions.length > 1
                          ? IconButton(
                              icon: const Icon(Icons.close_rounded, size: 16),
                              color: isDark ? Colors.white38 : Colors.black38,
                              onPressed: () {
                                ref.read(aiChatProvider.notifier).deleteSession(s.id);
                              },
                            )
                          : null,
                      onTap: () {
                        ref.read(aiChatProvider.notifier).selectSession(s.id);
                        Navigator.of(context).pop();
                      },
                    ),
                  );
                },
              ),
            ),

            const Divider(height: 1),

            // Settings & API Configuration Button
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: ListTile(
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                leading: Container(
                  padding: const EdgeInsets.all(7),
                  decoration: BoxDecoration(
                    color: const Color(0xFF8B5CF6).withOpacity(0.12),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(Icons.tune_rounded, size: 18, color: Color(0xFF8B5CF6)),
                ),
                title: Text(
                  'PA Settings & Gemini API',
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: isDark ? Colors.white : const Color(0xFF191C1D),
                  ),
                ),
                trailing: const Icon(Icons.chevron_right_rounded, size: 18, color: Colors.grey),
                onTap: () {
                  Navigator.of(context).pop();
                  onOpenSettings();
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
