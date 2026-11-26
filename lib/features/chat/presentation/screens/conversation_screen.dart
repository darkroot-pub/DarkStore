import 'package:flutter/material.dart';
import '../../../../core/utils/safe_back.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../core/utils/providers.dart';
import '../../../../data/datasources/supabase_extra_datasource.dart';
import '../../../../widgets/store_scaffold.dart';
import '../widgets/chat_avatar.dart';
import '../widgets/chat_thread.dart';
import '../../../../theme/palette.dart';
import '../../../../core/state/premium_providers.dart';

/// One-to-one conversation. All message behaviour lives in [ChatThread].
class ConversationScreen extends ConsumerWidget {
  final String chatId;
  final String otherUid;
  final String otherName;
  final String otherPhoto;

  const ConversationScreen({
    super.key,
    required this.chatId,
    required this.otherUid,
    this.otherName = 'User',
    this.otherPhoto = '',
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserProvider);
    final lang = ref.watch(languageProvider);
    final admins = ref.watch(adminUidsProvider);
    final premiumUids = ref.watch(premiumUidsProvider);
    final typingAt =
        ref.watch(peerTypingAtProvider('$chatId|$otherUid')).valueOrNull ?? 0;
    final typing =
        typingAt > 0 && DateTime.now().millisecondsSinceEpoch - typingAt < 6000;

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: StoreBackground(
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 4, 12, 8),
                child: Row(
                  children: [
                    IconButton(
                      tooltip: MaterialLocalizations.of(context)
                          .backButtonTooltip,
                      onPressed: () => context.safeBack(),
                      icon: const Icon(Icons.arrow_back_ios_new, size: 20),
                    ),
                    InkWell(
                      borderRadius: BorderRadius.circular(24),
                      onTap: () => context.push('/developer/$otherUid'),
                      child: ChatAvatar(
                          url: otherPhoto, name: otherName, radius: 18),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: InkWell(
                        onTap: () => context.push('/developer/$otherUid'),
                        child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  otherName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              if (premiumUids.contains(otherUid)) ...[
                                const SizedBox(width: 4),
                                Icon(Icons.star_rounded,
                                    size: 16, color: Pal.gold),
                              ],
                              if (admins.contains(otherUid)) ...[
                                const SizedBox(width: 4),
                                const Icon(Icons.verified,
                                    size: 16, color: Color(0xFF3B82F6)),
                              ],
                            ],
                          ),
                          if (typing)
                            Text(
                              L10n.get('chat_typing', lang),
                              style: TextStyle(
                                fontSize: 12,
                                color: Pal.accentText,
                              ),
                            ),
                        ],
                      ),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: user == null || user.isAnonymous
                    ? Center(
                        child: Text(
                          L10n.get('chat_sign_in', lang),
                          style: TextStyle(color: Pal.mute),
                        ),
                      )
                    : ChatThread(
                        key: ValueKey(chatId),
                        path: SupabaseExtraDatasource.messagesPath(chatId),
                        myUid: user.uid,
                        chatId: chatId,
                        peerUid: otherUid,
                        peerName: otherName,
                        peerPhoto: otherPhoto,
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
