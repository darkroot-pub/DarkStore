import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/utils/providers.dart';
import '../../../chat/presentation/widgets/chat_avatar.dart';
import '../../../../theme/palette.dart';

/// Lists the people behind a followers / following count; tap opens their
/// developer profile.
Future<void> showPeopleListSheet(
  BuildContext context, {
  required String title,
  required List<String> uids,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Pal.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (ctx) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.6,
      maxChildSize: 0.9,
      builder: (_, scroll) => Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text('$title (${uids.length})',
                style:
                    const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
          ),
          Expanded(
            child: uids.isEmpty
                ? Center(
                    child: Text('Nobody here yet.',
                        style: TextStyle(color: Pal.mute)),
                  )
                : ListView.builder(
                    controller: scroll,
                    itemCount: uids.length,
                    itemBuilder: (_, i) => _PersonTile(
                      uid: uids[i],
                      onTap: () {
                        Navigator.pop(ctx);
                        context.push('/developer/${uids[i]}');
                      },
                    ),
                  ),
          ),
        ],
      ),
    ),
  );
}

class _PersonTile extends ConsumerWidget {
  final String uid;
  final VoidCallback onTap;
  const _PersonTile({required this.uid, required this.onTap});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ref.watch(userProfileProvider(uid)).valueOrNull;
    final name = p?.bestName ?? '…';
    return ListTile(
      leading: ChatAvatar(url: p?.profilePhotoUrl ?? '', name: name),
      title: Text(name),
      subtitle: (p?.devLocation.isNotEmpty ?? false) ? Text(p!.devLocation) : null,
      onTap: onTap,
    );
  }
}
