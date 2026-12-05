import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../core/utils/providers.dart';
import '../../../../data/datasources/supabase_extra_datasource.dart';
import '../../../../data/models/chat_preview_model.dart';
import '../../../../data/models/user_model.dart';
import '../../../../widgets/error_view.dart';
import '../../../../widgets/skeleton.dart';
import '../../../../widgets/feature_off_view.dart';
import '../../../../core/state/announce_provider.dart';
import '../../../../widgets/store_scaffold.dart';
import '../widgets/chat_avatar.dart';
import '../widgets/chat_thread.dart';
import '../../../../theme/palette.dart';
import '../../../../widgets/tappable.dart';

/// Chat hub: Inbox (1:1), Global room, Developers directory.
class ChatScreen extends ConsumerStatefulWidget {
  /// True when opened from Profile as its own page (back button, no bottom bar to leave room for).
  final bool standalone;
  const ChatScreen({super.key, this.standalone = false});
  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  int _tab = 0;
  String _query = '';

  void _openDm({
    required String otherUid,
    required String otherName,
    required String otherPhoto,
  }) {
    final me = ref.read(currentUserProvider);
    if (me == null || me.isAnonymous) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text(L10n.get('chat_sign_in', ref.read(languageProvider)))),
      );
      return;
    }
    if (me.uid == otherUid) return;
    final chatId = SupabaseExtraDatasource.dmChatId(me.uid, otherUid);
    final q = Uri(queryParameters: {
      'uid': otherUid,
      'name': otherName,
      'photo': otherPhoto,
    }).query;
    context.push('/conversation/$chatId?$q');
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(currentUserProvider);
    final unread = ref.watch(unreadChatCountProvider);
    final signedIn = user != null && !user.isAnonymous;
    final flags = ref.watch(featureFlagsProvider).valueOrNull;
    if (flags != null && !flags.allows('chat', user?.uid)) {
      return Scaffold(
        backgroundColor: Colors.transparent,
        body: StoreBackground(
          child: SafeArea(
            child: FeatureOffView(message: flags.offMessage, icon: Icons.chat_bubble_outline),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: StoreBackground(
        child: SafeArea(
          bottom: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (widget.standalone)
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 0, 8, 0),
                  child: Row(children: [
                    IconButton(
                      tooltip: 'Back',
                      onPressed: () => context.canPop() ? context.pop() : context.go('/profile'),
                      icon: Icon(Icons.arrow_back_rounded, color: Pal.ink),
                    ),
                    const Spacer(),
                    IconButton(
                      tooltip: 'Notifications',
                      onPressed: () => context.push('/notifications'),
                      icon: Icon(Icons.notifications_none_rounded, color: Pal.ink),
                    ),
                  ]),
                )
              else
                StoreHeader(
                  onNotifications: () => context.push('/notifications'),
                  onSettings: () => context.push('/settings'),
                  onProfile: () => context.go('/profile'),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: Text(
                  ref.tr('chat_messages'),
                  style: TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.w800,
                    color: Pal.ink,
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                child: Text(
                  ref.tr('chat_sub'),
                  style:
                      TextStyle(fontSize: 13, color: Pal.sub),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: Pal.chatSurface,
                    borderRadius: BorderRadius.circular(28),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.04),
                        blurRadius: 10,
                      ),
                    ],
                  ),
                  child: Row(
                    children: [
                      _seg(ref.tr('chat_inbox'), 0, badge: unread),
                      _seg(ref.tr('chat_global'), 1),
                      _seg(ref.tr('chat_developers'), 2),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Expanded(
                child: !signedIn
                    ? EmptyView(
                        message: ref.tr('chat_sign_in'),
                        icon: Icons.chat_bubble_outline,
                      )
                    : IndexedStack(
                        index: _tab,
                        children: [
                          _inbox(),
                          _tab == 1
                              ? ChatThread(
                                  path: SupabaseExtraDatasource.globalPath,
                                  myUid: user.uid,
                                  bottomInset: widget.standalone ? 8 : 96,
                                )
                              : const SizedBox.shrink(),
                          _developers(),
                        ],
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _seg(String label, int i, {int badge = 0}) {
    final sel = _tab == i;
    return Expanded(
      child: Semantics(
        button: true,
        selected: sel,
        label: label,
        child: Tappable(
          radius: BorderRadius.circular(24), selected: sel,
          onTap: () => setState(() => _tab = i),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(
              color: sel ? Pal.accent : Colors.transparent,
              borderRadius: BorderRadius.circular(24),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: sel ? Colors.white : Pal.sub,
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                    ),
                  ),
                ),
                if (badge > 0) ...[
                  const SizedBox(width: 6),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                    decoration: BoxDecoration(
                      color: Colors.redAccent,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      badge > 99 ? '99+' : '$badge',
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _inbox() {
    final chatsAsync = ref.watch(myChatsProvider);
    final admins = ref.watch(adminUidsProvider);
    return chatsAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => ErrorView.from(e, onRetry: () => ref.invalidate(myChatsProvider)),
      data: (chats) {
        if (chats.isEmpty) {
          return EmptyView(
            message: '${ref.tr('chat_no_convos')}\n${ref.tr('chat_no_convos_sub')}',
            icon: Icons.forum_outlined,
          );
        }
        final sorted = [...chats]
          ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
        return ListView.separated(
          padding: EdgeInsets.fromLTRB(16, 4, 16, widget.standalone ? 24 : 110),
          itemCount: sorted.length,
          separatorBuilder: (_, __) => const SizedBox(height: 10),
          itemBuilder: (_, i) => Consumer(builder: (_, r, __) {
            // Name / photo come live from users/{uid}: the copy stored in the
            // inbox row goes stale when the other person edits their profile.
            final prof =
                r.watch(userProfileProvider(sorted[i].otherUid)).valueOrNull;
            return _inboxTile(sorted[i], admins, prof);
          }),
        );
      },
    );
  }

  Widget _inboxTile(
      ChatPreviewModel stored, Set<String> admins, UserModel? prof) {
    final c = ChatPreviewModel(
      chatId: stored.chatId,
      otherUid: stored.otherUid,
      otherName: (prof != null && prof.bestName.isNotEmpty)
          ? prof.bestName
          : stored.otherName,
      otherPhoto: (prof != null && prof.profilePhotoUrl.isNotEmpty)
          ? prof.profilePhotoUrl
          : stored.otherPhoto,
      lastMessage: stored.lastMessage,
      updatedAt: stored.updatedAt,
      unread: stored.unread,
    );
    final hasUnread = c.unread > 0;
    return Material(
      color: Pal.chatSurface,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => _openDm(
          otherUid: c.otherUid,
          otherName: c.otherName,
          otherPhoto: c.otherPhoto,
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              ChatAvatar(url: c.otherPhoto, name: c.otherName, radius: 24),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            c.otherName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 15,
                            ),
                          ),
                        ),
                        if (admins.contains(c.otherUid)) ...[
                          const SizedBox(width: 4),
                          const Icon(Icons.verified,
                              size: 15, color: Color(0xFF3B82F6)),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      c.lastMessage,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: hasUnread
                            ? Pal.ink
                            : Pal.sub,
                        fontWeight:
                            hasUnread ? FontWeight.w600 : FontWeight.w400,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
              if (hasUnread)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: Pal.accent,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    c.unread > 99 ? '99+' : '${c.unread}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                )
              else
                Icon(Icons.chevron_right, color: Pal.mute),
            ],
          ),
        ),
      ),
    );
  }

  String _devName(UserModel d) {
    if (d.developerName.isNotEmpty) return d.developerName;
    if (d.displayName.isNotEmpty) return d.displayName;
    if (d.userName.isNotEmpty) return d.userName;
    return 'Developer';
  }

  Widget _developers() {
    final devsAsync = ref.watch(developersProvider);
    final admins = ref.watch(adminUidsProvider);
    final me = ref.watch(currentUserProvider)?.uid ?? '';
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: TextField(
            onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
            decoration: InputDecoration(
              hintText: ref.tr('chat_search_dev'),
              prefixIcon: const Icon(Icons.search),
              filled: true,
              fillColor: Pal.chatSurface,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(24),
                borderSide: BorderSide.none,
              ),
              contentPadding: const EdgeInsets.symmetric(vertical: 10),
            ),
          ),
        ),
        Expanded(
          child: devsAsync.when(
            loading: () => SkeletonScope(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(16, 4, 16, widget.standalone ? 24 : 110),
                    child: Column(
                      children: [
                        for (var i = 0; i < 5; i++) ...[
                          const Row(
                            children: [
                              Skeleton.circle(48),
                              SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Skeleton(height: 12),
                                    SizedBox(height: 6),
                                    Skeleton(height: 10),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),
                        ],
                      ],
                    ),
                  ),
                ),
            error: (e, _) => ErrorView.from(e, onRetry: () => ref.invalidate(developersProvider)),
            data: (all) {
              final devs = all.where((d) {
                if (d.uid == me) return false;
                if (_query.isEmpty) return true;
                return _devName(d).toLowerCase().contains(_query) ||
                    d.devLocation.toLowerCase().contains(_query);
              }).toList();
              if (devs.isEmpty) {
                return EmptyView(
                  message: ref.tr('chat_no_devs'),
                  icon: Icons.people_outline,
                );
              }
              return ListView.separated(
                padding: EdgeInsets.fromLTRB(16, 4, 16, widget.standalone ? 24 : 110),
                itemCount: devs.length,
                separatorBuilder: (_, __) => const SizedBox(height: 10),
                itemBuilder: (_, i) {
                  final d = devs[i];
                  final name = _devName(d);
                  return Material(
                    color: Pal.chatSurface,
                    borderRadius: BorderRadius.circular(18),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(18),
                      onTap: () => context.push('/developer/${d.uid}'),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Row(
                          children: [
                            ChatAvatar(
                                url: d.profilePhotoUrl, name: name, radius: 24),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Flexible(
                                        child: Text(
                                          name,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                              fontWeight: FontWeight.w700,
                                              fontSize: 15),
                                        ),
                                      ),
                                      if (admins.contains(d.uid)) ...[
                                        const SizedBox(width: 4),
                                        const Icon(Icons.verified,
                                            size: 15,
                                            color: Color(0xFF3B82F6)),
                                      ],
                                    ],
                                  ),
                                  if (d.devLocation.isNotEmpty)
                                    Text(
                                      d.devLocation,
                                      style: TextStyle(
                                          fontSize: 12,
                                          color: Pal.sub),
                                    ),
                                  if (d.devBio.isNotEmpty)
                                    Text(
                                      d.devBio,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                          fontSize: 12,
                                          color: Pal.mute),
                                    ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            InkWell(
                              borderRadius: BorderRadius.circular(12),
                              onTap: () => _openDm(
                                otherUid: d.uid,
                                otherName: name,
                                otherPhoto: d.profilePhotoUrl,
                              ),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 12, vertical: 8),
                                decoration: BoxDecoration(
                                  color: Pal.accent
                                      .withOpacity(0.12),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Text(
                                  ref.tr('chat_message_btn'),
                                  style: TextStyle(
                                    color: Pal.accentText,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }
}
