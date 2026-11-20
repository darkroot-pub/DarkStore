import 'dart:async';
import 'dart:typed_data';
import 'package:image_picker/image_picker.dart';
import 'package:flutter/material.dart';
import '../../../../widgets/app_dialog.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../core/services/chat_push_state.dart';
import '../../../../core/services/image_upload_service.dart';
import '../../../../core/services/push_service.dart';
import '../../../../core/utils/providers.dart';
import '../../../../data/models/chat_message_model.dart';
import 'chat_avatar.dart';
import 'chat_image_viewer.dart';
import '../../../../widgets/link_text.dart';
import '../../../../widgets/net_image.dart';
import '../../../../theme/palette.dart';
import '../../../../widgets/tappable.dart';
import '../../../../core/errors/app_error.dart';
import '../../../../core/state/announce_provider.dart';

const List<String> kQuickReactions = ['👍', '❤️', '😂', '😮', '😢', '🙏'];

/// Message list + composer shared by the global room and 1:1 chats.
/// Reply, edit, delete, emoji reactions, photos, day separators, and (1:1 only)
/// typing indicator and "seen" receipt — like the Kotlin chat.
class ChatThread extends ConsumerStatefulWidget {
  /// `globalChat/messages` or `chats/{chatId}/messages`.
  final String path;
  final String myUid;

  /// Null for the global room.
  final String? chatId;
  final String peerUid;
  final String peerName;
  final String peerPhoto;
  final double bottomInset;

  const ChatThread({
    super.key,
    required this.path,
    required this.myUid,
    this.chatId,
    this.peerUid = '',
    this.peerName = '',
    this.peerPhoto = '',
    this.bottomInset = 0,
  });

  bool get isGlobal => chatId == null;

  @override
  ConsumerState<ChatThread> createState() => _ChatThreadState();
}

class _ChatThreadState extends ConsumerState<ChatThread> {
  final _ctrl = TextEditingController();
  ChatMessageModel? _replyTo;
  ChatMessageModel? _editing;
  bool _sending = false;
  bool _uploading = false;
  final List<_Pending> _pending = [];
  List<String> _imageUrls = [];
  int _lastTypingPing = 0;
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    if (!widget.isGlobal) {
      ChatPushState.activeChatId = widget.chatId!;
      // Opening the chat clears its notification from the shade.
      unawaited(PushService.cancelChat(widget.chatId!));
      _markRead();
      // re-evaluate "typing…" every couple of seconds
      _ticker = Timer.periodic(const Duration(seconds: 2), (_) {
        if (mounted) setState(() {});
      });
    }
  }

  @override
  void dispose() {
    if (!widget.isGlobal && ChatPushState.activeChatId == widget.chatId) {
      ChatPushState.activeChatId = '';
    }
    _ticker?.cancel();
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _markRead() async {
    if (widget.isGlobal || widget.myUid.isEmpty) return;
    await ref
        .read(extraDatasourceProvider)
        .markChatRead(widget.myUid, widget.chatId!);
  }

  String _myName() {
    final profile = ref.read(userProfileProvider(widget.myUid)).valueOrNull;
    final u = ref.read(currentUserProvider);
    if (profile != null && profile.bestName.isNotEmpty) return profile.bestName;
    return u?.displayName ?? u?.email ?? 'User';
  }

  String _myPhoto() {
    final profile = ref.read(userProfileProvider(widget.myUid)).valueOrNull;
    final u = ref.read(currentUserProvider);
    return profile != null && profile.profilePhotoUrl.isNotEmpty
        ? profile.profilePhotoUrl
        : (u?.photoURL ?? '');
  }

  void _toast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<bool> _send({String imageUrl = '', String? textOverride}) async {
    final text = (textOverride ?? _ctrl.text).trim();
    if (_sending && imageUrl.isEmpty) return false;
    if (text.isEmpty && imageUrl.isEmpty) return false;
    final ds = ref.read(extraDatasourceProvider);
    final lang = ref.read(languageProvider);
    setState(() => _sending = true);
    try {
      final editing = _editing;
      if (editing != null) {
        await ds.editMessage(widget.path, editing.id, text);
      } else {
        final reply = _replyTo;
        var replyText = '';
        var replyName = '';
        if (reply != null) {
          replyText = reply.text.isNotEmpty ? reply.text : '📷';
          if (reply.senderId == widget.myUid) {
            replyName = _myName();
          } else if (reply.senderName.isNotEmpty) {
            replyName = reply.senderName;
          } else {
            replyName = widget.peerName.isNotEmpty
                ? widget.peerName
                : L10n.get('chat_them', lang);
          }
        }
        if (widget.isGlobal) {
          await ds.sendGlobalMessage(
            text: text,
            imageUrl: imageUrl,
            senderId: widget.myUid,
            senderName: _myName(),
            senderPhoto: _myPhoto(),
            replyToId: reply?.id ?? '',
            replyToText: replyText,
            replyToName: replyName,
          );
        } else {
          await ds.sendDmMessage(
            myUid: widget.myUid,
            myName: _myName(),
            myPhoto: _myPhoto(),
            otherUid: widget.peerUid,
            otherName: widget.peerName,
            otherPhoto: widget.peerPhoto,
            text: text,
            imageUrl: imageUrl,
            replyToId: reply?.id ?? '',
            replyToText: replyText,
            replyToName: replyName,
          );
        }
      }
      if (textOverride == null) _ctrl.clear();
      if (mounted) {
        setState(() {
          _replyTo = null;
          _editing = null;
        });
      }
      HapticFeedback.lightImpact();
      return true;
    } catch (e) {
      _toast(friendly(e));
      return false;
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _attach() async {
    if (_sending || _uploading) return;
    final src = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(leading: const Icon(Icons.photo_camera_outlined), title: const Text('Camera'), onTap: () => Navigator.pop(ctx, 'camera')),
          ListTile(leading: const Icon(Icons.photo_library_outlined), title: const Text('Gallery (up to 6)'), onTap: () => Navigator.pop(ctx, 'gallery')),
        ]),
      ),
    );
    if (src == null) return;
    try {
      final svc = ImageUploadService.instance;
      final files = src == 'camera' ? [if (await svc.pickCamera() case final f?) f] : await svc.pickMany(limit: 6 - _pending.length);
      for (final f in files) {
        if (_pending.length >= 6) break;
        final bytes = await f.readAsBytes();
        if (bytes.length > ImageUploadService.maxBytes) {
          _toast('${f.name}: too large (max 12 MB).');
          continue;
        }
        _pending.add(_Pending(f, bytes));
      }
      if (mounted) setState(() {});
    } catch (e) {
      _toast(friendly(e));
    }
  }

  /// Uploads the tray photos one by one; the typed text becomes the caption of the first photo.
  Future<void> _sendPhotos() async {
    if (_uploading) return;
    setState(() => _uploading = true);
    final caption = _ctrl.text.trim();
    var captionUsed = false;
    for (final p in List<_Pending>.of(_pending)) {
      if (!mounted) return;
      setState(() => p.state = 'uploading');
      try {
        final url = await ImageUploadService.instance.upload(p.file, folder: 'chat');
        final ok = await _send(imageUrl: url, textOverride: captionUsed ? '' : caption);
        if (!ok) throw 'Could not send the photo.';
        captionUsed = true;
        if (mounted) setState(() => _pending.remove(p));
      } catch (e) {
        if (mounted) setState(() => p.state = 'failed');
        _toast(friendly(e));
        break;
      }
    }
    if (captionUsed && mounted) _ctrl.clear();
    if (mounted) setState(() => _uploading = false);
  }

  Widget _tray() {
    return SizedBox(
      height: 76,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(10, 6, 10, 4),
        itemCount: _pending.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (_, i) {
          final p = _pending[i];
          return Stack(clipBehavior: Clip.none, children: [
            ClipRRect(borderRadius: BorderRadius.circular(10), child: Image.memory(p.bytes, width: 64, height: 64, cacheWidth: 128, cacheHeight: 128, fit: BoxFit.cover)),
            if (p.state == 'uploading')
              Positioned.fill(child: Container(decoration: BoxDecoration(color: Colors.black45, borderRadius: BorderRadius.circular(10)), child: const Center(child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))))),
            if (p.state == 'failed')
              Positioned.fill(child: Container(decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(10)), child: const Icon(Icons.refresh, color: Colors.white))),
            if (!_uploading)
              Positioned(
                top: -6,
                right: -6,
                child: Tappable(
                  radius: BorderRadius.circular(10), label: 'Remove photo',
                  onTap: () => setState(() => _pending.remove(p)),
                  child: const CircleAvatar(radius: 10, backgroundColor: Colors.black87, child: Icon(Icons.close, size: 13, color: Colors.white)),
                ),
              ),
          ]);
        },
      ),
    );
  }

  void _onChanged(String _) {
    if (widget.isGlobal || widget.myUid.isEmpty) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    if (now - _lastTypingPing < 3000) return;
    _lastTypingPing = now;
    ref.read(extraDatasourceProvider).pingTyping(widget.chatId!, widget.myUid);
  }

  Future<void> _react(ChatMessageModel m, String emoji) async {
    final current = m.reactions[widget.myUid];
    try {
      await ref.read(extraDatasourceProvider).reactToMessage(
            widget.path,
            m.id,
            widget.myUid,
            current == emoji ? null : emoji,
          );
      HapticFeedback.selectionClick();
    } catch (e) {
      _toast(friendly(e));
    }
  }

  Future<void> _confirmDelete(ChatMessageModel m) async {
    final lang = ref.read(languageProvider);
    final ok = await showConfirmDialog(
      context,
      icon: Icons.delete_outline_rounded,
      title: L10n.get('chat_delete_title', lang),
      message: L10n.get('chat_delete_body', lang),
      confirmText: L10n.get('chat_act_delete', lang),
      cancelText: L10n.get('vid_close', lang),
      destructive: true,
    );
    if (!ok) return;
    try {
      await ref.read(extraDatasourceProvider).deleteMessage(widget.path, m.id);
    } catch (e) {
      _toast(friendly(e));
    }
  }

  void _showActions(ChatMessageModel m) {
    if (m.deleted) return;
    final lang = ref.read(languageProvider);
    final mine = m.senderId == widget.myUid;
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Pal.chatSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                for (final e in kQuickReactions)
                  InkWell(
                    borderRadius: BorderRadius.circular(24),
                    onTap: () {
                      Navigator.pop(ctx);
                      _react(m, e);
                    },
                    child: Padding(
                      padding: const EdgeInsets.all(8),
                      child: Text(e, style: const TextStyle(fontSize: 26)),
                    ),
                  ),
              ],
            ),
            const Divider(height: 8),
            ListTile(
              leading: const Icon(Icons.reply_rounded),
              title: Text(L10n.get('chat_act_reply', lang)),
              onTap: () {
                Navigator.pop(ctx);
                setState(() {
                  _replyTo = m;
                  _editing = null;
                });
              },
            ),
            if (m.text.isNotEmpty)
              ListTile(
                leading: const Icon(Icons.copy_rounded),
                title: Text(L10n.get('chat_act_copy', lang)),
                onTap: () async {
                  Navigator.pop(ctx);
                  await Clipboard.setData(ClipboardData(text: m.text));
                  _toast(L10n.get('chat_copied', lang));
                },
              ),
            if (mine && m.text.isNotEmpty && m.imageUrl.isEmpty)
              ListTile(
                leading: const Icon(Icons.edit_outlined),
                title: Text(L10n.get('chat_act_edit', lang)),
                onTap: () {
                  Navigator.pop(ctx);
                  setState(() {
                    _editing = m;
                    _replyTo = null;
                    _ctrl.text = m.text;
                    _ctrl.selection =
                        TextSelection.collapsed(offset: _ctrl.text.length);
                  });
                },
              ),
            if (mine)
              ListTile(
                leading:
                    const Icon(Icons.delete_outline, color: Colors.redAccent),
                title: Text(
                  L10n.get('chat_act_delete', lang),
                  style: const TextStyle(color: Colors.redAccent),
                ),
                onTap: () {
                  Navigator.pop(ctx);
                  _confirmDelete(m);
                },
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  void _openImage(String url) {
    final urls = _imageUrls.isEmpty ? [url] : _imageUrls;
    final i = urls.indexOf(url);
    showChatImageViewer(context, urls, i < 0 ? 0 : i);
  }

  String _dayLabel(int ms, String lang) {
    final d = DateTime.fromMillisecondsSinceEpoch(ms);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(d.year, d.month, d.day);
    final diff = today.difference(day).inDays;
    if (diff == 0) return L10n.get('chat_today', lang);
    if (diff == 1) return L10n.get('chat_yesterday', lang);
    return DateFormat('d MMM yyyy').format(d);
  }

  /// Newest first (the list is reversed so it sticks to the bottom).
  List<Object> _entries(List<ChatMessageModel> msgs, String lang) {
    final out = <Object>[];
    String? lastDay;
    for (final m in msgs) {
      final d = DateTime.fromMillisecondsSinceEpoch(m.timestamp);
      final key = '${d.year}-${d.month}-${d.day}';
      if (key != lastDay) {
        out.add(_dayLabel(m.timestamp, lang));
        lastDay = key;
      }
      out.add(m);
    }
    return out.reversed.toList();
  }

  @override
  Widget build(BuildContext context) {
    final lang = ref.watch(languageProvider);
    final msgsAsync = ref.watch(chatMessagesProvider(widget.path));
    final adminUids = ref.watch(adminUidsProvider);
    final peerKey = widget.isGlobal ? '' : '${widget.chatId}|${widget.peerUid}';
    final typingAt = widget.isGlobal
        ? 0
        : (ref.watch(peerTypingAtProvider(peerKey)).valueOrNull ?? 0);
    final readAt = widget.isGlobal
        ? 0
        : (ref.watch(peerReadAtProvider(peerKey)).valueOrNull ?? 0);
    final peerTyping =
        typingAt > 0 && DateTime.now().millisecondsSinceEpoch - typingAt < 6000;

    return Column(
      children: [
        Expanded(
          child: msgsAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(friendly(e), textAlign: TextAlign.center),
              ),
            ),
            data: (msgs) {
              if (!widget.isGlobal && msgs.isNotEmpty) {
                // a new message arrived while this chat is open
                final last = msgs.last;
                if (last.senderId != widget.myUid) {
                  WidgetsBinding.instance
                      .addPostFrameCallback((_) => _markRead());
                }
              }
              if (msgs.isEmpty) {
                return Center(
                  child: Text(
                    widget.isGlobal
                        ? L10n.get('chat_empty_global', lang)
                        : L10n.get('chat_empty_thread', lang),
                    style: TextStyle(color: Pal.mute),
                  ),
                );
              }
              _imageUrls = [
                for (final m in msgs)
                  if (m.imageUrl.startsWith('http')) m.imageUrl else if (imageLinkOf(m.text) != null) imageLinkOf(m.text)!,
              ];
              final entries = _entries(msgs, lang);
              final lastMine =
                  msgs.last.senderId == widget.myUid ? msgs.last.id : '';
              return ListView.builder(
                reverse: true,
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                itemCount: entries.length,
                itemBuilder: (_, i) {
                  final e = entries[i];
                  if (e is String) return _DaySeparator(label: e);
                  final m = e as ChatMessageModel;
                  final mine = m.senderId == widget.myUid;
                  return _MessageBubble(
                    key: ValueKey(m.id),
                    message: m,
                    mine: mine,
                    showSender: widget.isGlobal && !mine,
                    isAdmin: adminUids.contains(m.senderId),
                    myUid: widget.myUid,
                    lang: lang,
                    seenLabel: !widget.isGlobal &&
                            m.id == lastMine &&
                            readAt >= m.timestamp
                        ? 'Seen'
                        : '',
                    onLongPress: () => _showActions(m),
                    onReact: (emoji) => _react(m, emoji),
                    onImage: _openImage,
                    // Swipe right on a message = reply to it.
                    onReply: () => setState(() {
                      _replyTo = m;
                      _editing = null;
                    }),
                    // Name / avatar open that person's profile.
                    onOpenProfile: m.senderId.isEmpty
                        ? null
                        : () => context.push('/developer/${m.senderId}'),
                  );
                },
              );
            },
          ),
        ),
        if (peerTyping)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                '${widget.peerName} ${L10n.get('chat_typing', lang)}',
                style: TextStyle(
                  fontSize: 12,
                  fontStyle: FontStyle.italic,
                  color: Pal.sub,
                ),
              ),
            ),
          ),
        _composer(lang),
        SizedBox(height: widget.bottomInset),
      ],
    );
  }

  Widget _composer(String lang) {
    String banner = '';
    final editing = _editing;
    final reply = _replyTo;
    if (editing != null) {
      banner = L10n.get('chat_editing', lang);
    } else if (reply != null) {
      final who = reply.senderId == widget.myUid
          ? L10n.get('chat_you', lang)
          : (reply.senderName.isNotEmpty
              ? reply.senderName
              : (widget.peerName.isNotEmpty
                  ? widget.peerName
                  : L10n.get('chat_them', lang)));
      banner = L10n.format(L10n.get('chat_replying', lang), [who]);
    }
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 8),
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: Pal.chatSurface,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 10,
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (banner.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 4, 4, 4),
              child: Row(
                children: [
                  Icon(
                    editing != null ? Icons.edit : Icons.reply_rounded,
                    size: 16,
                    color: Pal.accent,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      banner,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: Pal.accent,
                      ),
                    ),
                  ),
                  IconButton(tooltip: 'Cancel edit', 
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.close, size: 18),
                    onPressed: () => setState(() {
                      if (_editing != null) _ctrl.clear();
                      _editing = null;
                      _replyTo = null;
                    }),
                  ),
                ],
              ),
            ),
          if (_pending.isNotEmpty) _tray(),
          Row(
            children: [
              if (editing == null)
                IconButton(tooltip: 'Attach photo', 
                  onPressed: (_sending || _uploading) ? null : _attach,
                  icon: Icon(Icons.add_photo_alternate_outlined,
                      color: Pal.sub),
                ),
              Expanded(
                child: TextField(
                  controller: _ctrl,
                  minLines: 1,
                  maxLines: 4,
                  textCapitalization: TextCapitalization.sentences,
                  // the admin's maximum message length (no counter shown, typing just stops)
                  maxLength: (() {
                    final r = ref.watch(chatRulesProvider).valueOrNull;
                    return (r != null && r.enabled && r.maxLength > 0) ? r.maxLength : null;
                  })(),
                  buildCounter: (_, {required currentLength, required isFocused, maxLength}) => null,
                  onChanged: _onChanged,
                  decoration: InputDecoration(
                    hintText: L10n.get('chat_hint', lang),
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    filled: false,
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  ),
                ),
              ),
              (_sending || _uploading)
                  ? const Padding(
                      padding: EdgeInsets.all(12),
                      child: SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    )
                  : IconButton(tooltip: editing != null ? 'Save edit' : 'Send', 
                      onPressed: _pending.isNotEmpty ? _sendPhotos : _send,
                      icon: Icon(
                        editing != null
                            ? Icons.check_rounded
                            : Icons.send_rounded,
                        color: Pal.accent,
                      ),
                    ),
            ],
          ),
        ],
      ),
    );
  }
}

class _DaySeparator extends StatelessWidget {
  final String label;
  const _DaySeparator({required this.label});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          decoration: BoxDecoration(
            color: Colors.black.withOpacity(0.06),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            label,
            style: TextStyle(fontSize: 11, color: Pal.sub),
          ),
        ),
      ),
    );
  }
}

class _MessageBubble extends StatelessWidget {
  final ChatMessageModel message;
  final bool mine;
  final bool showSender;
  final bool isAdmin;
  final String myUid;
  final String lang;
  final String seenLabel;
  final VoidCallback onLongPress;
  final void Function(String emoji) onReact;
  final void Function(String url) onImage;
  final VoidCallback onReply;
  final VoidCallback? onOpenProfile;

  const _MessageBubble({
    super.key,
    required this.message,
    required this.mine,
    required this.showSender,
    required this.isAdmin,
    required this.myUid,
    required this.lang,
    required this.seenLabel,
    required this.onLongPress,
    required this.onReact,
    required this.onImage,
    required this.onReply,
    this.onOpenProfile,
  });

  Widget _replyBox(ChatMessageModel m, Color fg) {
    final accent = mine ? Colors.white : Pal.accent;
    return Container(
      margin: const EdgeInsets.only(top: 2, bottom: 6),
      padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
      decoration: BoxDecoration(
        color: accent.withOpacity(0.18),
        borderRadius: BorderRadius.circular(8),
        border: Border(left: BorderSide(color: accent, width: 3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            m.replyToName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
                fontWeight: FontWeight.w700, fontSize: 11, color: fg),
          ),
          Text(
            m.replyToText,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 12, color: fg),
          ),
        ],
      ),
    );
  }

  Widget _image(String url) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Tappable(
        radius: BorderRadius.circular(12), label: 'Open photo',
        onTap: () => onImage(url),
        child: Hero(
          tag: 'chatimg_${message.id}_$url',
          child: NetImage(url, width: 230, height: 230, radius: 12, memCacheHeight: 700),
        ),
      ),
    );
  }

  Widget _content(ChatMessageModel m, Color fg, Color sub, String time) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (showSender && m.senderName.isNotEmpty)
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onOpenProfile,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 2),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text(
                      m.senderName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 12,
                        color: Pal.accent,
                      ),
                    ),
                  ),
                  if (isAdmin) ...[
                    const SizedBox(width: 3),
                    const Icon(Icons.verified,
                        size: 14, color: Color(0xFF3B82F6)),
                  ],
                ],
              ),
            ),
          ),
        if (m.hasReply) _replyBox(m, fg),
        if (m.imageUrl.startsWith('http')) _image(m.imageUrl) else if (imageLinkOf(m.text) != null) _image(imageLinkOf(m.text)!),
        if (m.text.isNotEmpty && !(m.imageUrl.isEmpty && imageLinkOf(m.text) != null))
          LinkText(m.text, style: TextStyle(color: fg, fontSize: 14), linkColor: mine ? Colors.white : Pal.accent),
        const SizedBox(height: 2),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (m.edited) ...[
              Text(
                L10n.get('chat_edited', lang),
                style: TextStyle(
                    fontSize: 10, fontStyle: FontStyle.italic, color: sub),
              ),
              const SizedBox(width: 6),
            ],
            Text(time, style: TextStyle(fontSize: 10, color: sub)),
          ],
        ),
      ],
    );
  }

  Widget _reactions(ChatMessageModel m, Map<String, int> counts) {
    return Padding(
      padding: const EdgeInsets.only(top: 3),
      child: Wrap(
        spacing: 4,
        children: [
          for (final e in counts.entries)
            Tappable(
              radius: BorderRadius.circular(12), label: 'Reaction',
              onTap: () => onReact(e.key),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: m.reactions[myUid] == e.key
                      ? Pal.tint
                      : Pal.chatSurface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Pal.line),
                ),
                child: Text(
                  e.value > 1 ? '${e.key} ${e.value}' : e.key,
                  style: const TextStyle(fontSize: 12),
                ),
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final m = message;
    final fg = mine ? Colors.white : Pal.ink;
    final sub = mine ? Colors.white70 : Pal.mute;
    final time = DateFormat('HH:mm')
        .format(DateTime.fromMillisecondsSinceEpoch(m.timestamp));

    final counts = <String, int>{};
    m.reactions.forEach((_, e) => counts[e] = (counts[e] ?? 0) + 1);

    final bubbleColor =
        m.deleted ? Pal.chatGone : (mine ? Pal.chatMine : Pal.chatOther);

    return _SwipeToReply(
      enabled: !m.deleted,
      onReply: onReply,
      child: Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        mainAxisAlignment:
            mine ? MainAxisAlignment.end : MainAxisAlignment.start,
        children: [
          if (showSender) ...[
            Tappable(
              radius: BorderRadius.circular(15), label: 'Open profile',
              onTap: onOpenProfile,
              child: ChatAvatar(
                  url: m.senderPhoto, name: m.senderName, radius: 15),
            ),
            const SizedBox(width: 8),
          ],
          Flexible(
            child: GestureDetector(
              onLongPress: onLongPress,
              child: Column(
                crossAxisAlignment:
                    mine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
                children: [
                  Container(
                    constraints: BoxConstraints(
                      maxWidth: MediaQuery.of(context).size.width * 0.74,
                    ),
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
                    decoration: BoxDecoration(
                      color: bubbleColor,
                      // soft edge instead of a bright white block (Light mode)
                      border: (!mine && !m.deleted && !Pal.dark)
                          ? Border.all(color: Pal.line)
                          : null,
                      borderRadius: BorderRadius.only(
                        topLeft: const Radius.circular(16),
                        topRight: const Radius.circular(16),
                        bottomLeft: Radius.circular(mine ? 16 : 4),
                        bottomRight: Radius.circular(mine ? 4 : 16),
                      ),
                    ),
                    child: m.deleted
                        ? Text(
                            L10n.get('chat_deleted', lang),
                            style: TextStyle(
                              fontStyle: FontStyle.italic,
                              color: Pal.mute,
                              fontSize: 13,
                            ),
                          )
                        : _content(m, fg, sub, time),
                  ),
                  if (counts.isNotEmpty && !m.deleted) _reactions(m, counts),
                  if (seenLabel.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 2, right: 4),
                      child: Text(
                        seenLabel,
                        style: TextStyle(
                            fontSize: 10, color: Pal.mute),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
      ),
    );
  }
}

/// Drag a message to the right to reply (like WhatsApp / Telegram).
class _SwipeToReply extends StatefulWidget {
  final Widget child;
  final VoidCallback onReply;
  final bool enabled;
  const _SwipeToReply(
      {required this.child, required this.onReply, this.enabled = true});

  @override
  State<_SwipeToReply> createState() => _SwipeToReplyState();
}

class _SwipeToReplyState extends State<_SwipeToReply> {
  static const _trigger = 56.0;
  double _dx = 0;
  bool _armed = false;
  bool _dragging = false;

  void _end({required bool fire}) {
    if (fire && _armed) widget.onReply();
    setState(() {
      _armed = false;
      _dragging = false;
      _dx = 0;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) return widget.child;
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onHorizontalDragStart: (_) => setState(() => _dragging = true),
      onHorizontalDragUpdate: (d) {
        final n = (_dx + d.delta.dx).clamp(0.0, 84.0);
        if (!_armed && n >= _trigger) {
          _armed = true;
          HapticFeedback.lightImpact();
        } else if (_armed && n < _trigger) {
          _armed = false;
        }
        setState(() => _dx = n);
      },
      onHorizontalDragEnd: (_) => _end(fire: true),
      onHorizontalDragCancel: () => _end(fire: false),
      child: Stack(
        alignment: Alignment.centerLeft,
        children: [
          Positioned(
            left: 6,
            child: Opacity(
              opacity: (_dx / _trigger).clamp(0.0, 1.0),
              child: Icon(Icons.reply_rounded,
                  color: _armed ? Pal.accent : Pal.mute, size: 22),
            ),
          ),
          AnimatedContainer(
            duration:
                _dragging ? Duration.zero : const Duration(milliseconds: 160),
            transform: Matrix4.translationValues(_dx, 0, 0),
            child: widget.child,
          ),
        ],
      ),
    );
  }
}

/// A photo waiting in the composer tray.
class _Pending {
  final XFile file;
  final Uint8List bytes;
  String state = 'ready';
  _Pending(this.file, this.bytes);
}
