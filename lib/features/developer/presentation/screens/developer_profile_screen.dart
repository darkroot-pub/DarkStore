import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../../../../core/utils/safe_back.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/utils/providers.dart';
import '../../../../data/datasources/supabase_extra_datasource.dart';
import '../../../../data/models/app_model.dart';
import '../../../../widgets/app_card.dart';
import '../../../app_details/presentation/widgets/app_extras.dart' show DeveloperIdChip;
import '../../../../widgets/store_scaffold.dart';
import '../../../../widgets/error_view.dart';
import '../../../../widgets/link_chip.dart';
import '../../../../theme/palette.dart';

class DeveloperProfileScreen extends ConsumerWidget {
  final String uid;
  const DeveloperProfileScreen({super.key, required this.uid});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profileAsync = ref.watch(userProfileProvider(uid));
    final followingAsync = ref.watch(isFollowingProvider(uid));
    final countAsync = ref.watch(followerCountProvider(uid));
    final me = ref.watch(currentUserProvider);

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: StoreBackground(
        child: SafeArea(
          child: profileAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => ErrorView(message: '$e'),
            data: (u) {
              if (u == null) {
                return const ErrorView(message: 'Developer not found');
              }
              final name = u.developerName.isNotEmpty
                  ? u.developerName
                  : (u.displayName.isNotEmpty ? u.displayName : u.userName);
              final following = followingAsync.valueOrNull ?? false;
              final count = countAsync.valueOrNull ?? 0;

              return Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 4, 12, 0),
                    child: Row(
                      children: [
                        IconButton(tooltip: 'Back', 
                          onPressed: () => context.safeBack(),
                          icon: const Icon(Icons.arrow_back_ios_new, size: 20),
                        ),
                        const Text('Developer',
                            style: TextStyle(
                                fontSize: 18, fontWeight: FontWeight.w700)),
                      ],
                    ),
                  ),
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
                      children: [
                        Center(
                          child: CircleAvatar(
                            radius: 44,
                            backgroundColor: Pal.tint,
                            backgroundImage:
                                u.profilePhotoUrl.startsWith('http')
                                    ? CachedNetworkImageProvider(u.profilePhotoUrl)
                                    : null,
                            child: u.profilePhotoUrl.startsWith('http')
                                ? null
                                : Text(
                                    name.isNotEmpty ? name[0].toUpperCase() : 'D',
                                    style: TextStyle(
                                        fontSize: 32,
                                        fontWeight: FontWeight.w800,
                                        color: Pal.accent),
                                  ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(name,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                                fontSize: 22, fontWeight: FontWeight.w800)),
                        if (u.devLocation.isNotEmpty)
                          Text(u.devLocation,
                              textAlign: TextAlign.center,
                              style: TextStyle(color: Pal.sub)),
                        const SizedBox(height: 6),
                        Text('$count followers',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                                color: Pal.accent,
                                fontWeight: FontWeight.w600)),
                        const SizedBox(height: 2),
                        Center(child: DeveloperIdChip(uid: uid)),
                        const SizedBox(height: 14),
                        if (me != null && me.uid != uid)
                          FilledButton(
                            onPressed: () async {
                              final ds = ref.read(extraDatasourceProvider);
                              if (following) {
                                await ds.unfollow(me.uid, uid);
                              } else {
                                await ds.follow(me.uid, uid);
                              }
                            },
                            style: FilledButton.styleFrom(
                              backgroundColor: following
                                  ? Pal.ink
                                  : Pal.accent,
                            ),
                            child: Text(following ? 'Following' : 'Follow'),
                          ),
                        if (me != null && me.uid != uid) ...[
                          const SizedBox(height: 8),
                          OutlinedButton(
                            onPressed: () {
                              final chatId =
                                  SupabaseExtraDatasource.dmChatId(me.uid, uid);
                              final q = Uri(queryParameters: {
                                'uid': uid,
                                'name': name,
                                'photo': u.profilePhotoUrl,
                              }).query;
                              context.push('/conversation/$chatId?$q');
                            },
                            child: const Text('Message'),
                          ),
                        ],
                        const SizedBox(height: 20),
                        if (u.devBio.isNotEmpty) _card('About', u.devBio),
                        if (u.devWebsite.isNotEmpty || u.devGithub.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: LinkChipRow(
                              chips: [
                                if (u.devWebsite.isNotEmpty)
                                  LinkChip(
                                      url: u.devWebsite, kind: LinkKind.website),
                                if (u.devGithub.isNotEmpty)
                                  LinkChip(
                                      url: u.devGithub,
                                      kind: LinkKind.github,
                                      githubHandle: true),
                              ],
                            ),
                          ),
                        _PublishedApps(
                            uid: uid, email: u.email, developerName: name),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _card(String title, String body) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Pal.surface,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title,
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
          const SizedBox(height: 6),
          Text(body, style: TextStyle(height: 1.4, color: Pal.sub)),
        ],
      ),
    );
  }
}

/// Public list of a developer's approved apps (matched by owner uid, or by
/// submitter e-mail / developer name as a fallback for older records).
class _PublishedApps extends ConsumerWidget {
  final String uid;
  final String email;
  final String developerName;
  const _PublishedApps({
    required this.uid,
    required this.email,
    required this.developerName,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(appsProvider);
    final all = async.valueOrNull ?? const <AppModel>[];
    final mail = email.trim().toLowerCase();

    final apps = all.where((a) {
      if (a.isFdroid) return false;
      if (a.ownerUid.isNotEmpty && a.ownerUid == uid) return true;
      if (mail.isNotEmpty && a.submittedBy.trim().toLowerCase() == mail) {
        return true;
      }
      return false;
    }).toList();

    if (apps.isEmpty && async.isLoading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 24),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Apps by $developerName',
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
        const SizedBox(height: 10),
        if (apps.isEmpty)
          Text('No published apps yet.', style: TextStyle(color: Pal.sub))
        else
          for (final a in apps)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: AppCard(
                app: a,
                onTap: () => context.push('/app/${a.id}'),
              ),
            ),
      ],
    );
  }
}
