import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/state/announce_provider.dart';
import '../../../../core/utils/providers.dart';
import '../../../../data/models/site_config.dart';
import '../../../../theme/palette.dart';
import '../../../../widgets/store_scaffold.dart';
import '../../../../widgets/ui_kit.dart';
import '../../data/site_model.dart';
import '../../data/site_repository.dart';
import '../../state/sites_providers.dart';

/// Share a website (or edit one of mine). It goes live at once; DarkStore can suspend it at any time.
class SiteSubmitScreen extends ConsumerStatefulWidget {
  final SiteModel? editing;
  const SiteSubmitScreen({super.key, this.editing});
  @override
  ConsumerState<SiteSubmitScreen> createState() => _SiteSubmitScreenState();
}

class _SiteSubmitScreenState extends ConsumerState<SiteSubmitScreen> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _title;
  late final TextEditingController _url;
  late final TextEditingController _desc;
  late final TextEditingController _thumb;
  late String _category;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final e = widget.editing;
    _title = TextEditingController(text: e?.title ?? '');
    _url = TextEditingController(text: e?.url ?? '');
    _desc = TextEditingController(text: e?.description ?? '');
    _thumb = TextEditingController(text: e?.thumbnail ?? '');
    _category = e?.category ?? kSiteCategories.first;
    if (!kSiteCategories.contains(_category)) _category = 'Other';
  }

  @override
  void dispose() {
    _title.dispose();
    _url.dispose();
    _desc.dispose();
    _thumb.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy || !(_form.currentState?.validate() ?? false)) return;
    final user = ref.read(currentUserProvider);
    if (user == null || user.isAnonymous) return;
    final url = normalizeSiteUrl(_url.text)!;
    final thumb = _thumb.text.trim().isEmpty ? '' : (normalizeSiteUrl(_thumb.text) ?? '');
    final router = GoRouter.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final e = widget.editing;
      if (e == null) {
        await SiteRepository.create(
          uid: user.uid,
          title: _title.text.trim(),
          url: url,
          description: _desc.text.trim(),
          category: _category,
          thumbnail: thumb,
        );
      } else {
        await SiteRepository.update(
          e.id,
          title: _title.text.trim(),
          url: url,
          description: _desc.text.trim(),
          category: _category,
          thumbnail: thumb,
        );
      }
      ref.invalidate(mySitesProvider);
      ref.invalidate(sitesListProvider);
      if (!mounted) return;
      messenger.showSnackBar(SnackBar(content: Text(e == null ? 'Your website is live.' : 'Saved.')));
      if (router.canPop()) {
        router.pop();
      } else {
        router.go('/sites');
      }
    } catch (err) {
      if (mounted) setState(() => _error = SiteRepository.friendlyError(err));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  InputDecoration _dec(String label, {String? hint, String? helper}) => InputDecoration(
        labelText: label,
        hintText: hint,
        helperText: helper,
        helperMaxLines: 2,
        filled: true,
        fillColor: Pal.field,
        border: OutlineInputBorder(borderRadius: Rd.field, borderSide: BorderSide.none),
      );

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(currentUserProvider);
    final cfg = ref.watch(siteConfigProvider).valueOrNull ?? const SiteConfig();
    final editing = widget.editing != null;

    Widget body;
    if (user == null || user.isAnonymous) {
      body = DsEmptyState(
        icon: Icons.lock_outline_rounded,
        title: 'Sign in first',
        message: 'Sign in to share a website.',
        actionLabel: 'Go to Profile',
        onAction: () => context.go('/profile'),
      );
    } else if (!cfg.enabled && !editing) {
      body = const DsEmptyState(
        icon: Icons.pause_circle_outline_rounded,
        title: 'Sharing is paused',
        message: 'New websites cannot be added right now. Please try again later.',
      );
    } else {
      body = Form(
        key: _form,
        autovalidateMode: AutovalidateMode.onUserInteraction,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(Sp.gutter, Sp.sm, Sp.gutter, Sp.xxxl),
          children: [
            TextFormField(
              controller: _title,
              textInputAction: TextInputAction.next,
              textCapitalization: TextCapitalization.sentences,
              maxLength: 60,
              decoration: _dec('Name'),
              validator: (v) => (v ?? '').trim().length < 2 ? 'Enter a name (at least 2 letters).' : null,
            ),
            const SizedBox(height: Sp.sm),
            TextFormField(
              controller: _url,
              textInputAction: TextInputAction.next,
              keyboardType: TextInputType.url,
              autocorrect: false,
              decoration: _dec('Website link', hint: 'https://example.com', helper: 'Only secure (https) links are accepted.'),
              validator: (v) => normalizeSiteUrl(v ?? '') == null ? 'Enter a valid website link, like https://example.com' : null,
            ),
            const SizedBox(height: Sp.lg),
            TextFormField(
              controller: _desc,
              textInputAction: TextInputAction.newline,
              textCapitalization: TextCapitalization.sentences,
              minLines: 3,
              maxLines: 5,
              maxLength: 300,
              decoration: _dec('What is it? (optional)'),
            ),
            const SizedBox(height: Sp.sm),
            Text('Category', style: Ty.label.copyWith(color: Pal.sub)),
            const SizedBox(height: Sp.sm),
            Wrap(spacing: Sp.sm, runSpacing: Sp.xs, children: [
              for (final c in kSiteCategories)
                ChoiceChip(
                  label: Text(c),
                  selected: _category == c,
                  showCheckmark: false,
                  selectedColor: Pal.accentFill,
                  labelStyle: Ty.label.copyWith(color: _category == c ? Colors.white : Pal.ink, fontWeight: FontWeight.w700),
                  onSelected: (_) => setState(() => _category = c),
                ),
            ]),
            const SizedBox(height: Sp.lg),
            TextFormField(
              controller: _thumb,
              textInputAction: TextInputAction.done,
              keyboardType: TextInputType.url,
              autocorrect: false,
              decoration: _dec('Picture link (optional)', hint: 'https://example.com/preview.png', helper: 'A wide image (16:9) works best. Leave empty for a plain tile.'),
              validator: (v) => (v ?? '').trim().isEmpty || normalizeSiteUrl(v!) != null ? null : 'Use a secure (https) image link.',
            ),
            const SizedBox(height: Sp.lg),
            DsCard(
              color: Pal.field,
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(Icons.rule_rounded, size: 20, color: Pal.sub),
                const SizedBox(width: Sp.md),
                Expanded(
                  child: Text(
                    'Share only websites you own or have permission to share. No scams, phishing, malware, or adult or illegal content. '
                    'Your website goes live right away, and DarkStore can suspend it at any time.',
                    style: Ty.small.copyWith(color: Pal.sub, height: 1.4),
                  ),
                ),
              ]),
            ),
            if (_error != null) ...[
              const SizedBox(height: Sp.md),
              Semantics(liveRegion: true, child: Text(_error!, style: Ty.small.copyWith(color: Pal.danger, fontWeight: FontWeight.w700))),
            ],
            const SizedBox(height: Sp.lg),
            FilledButton(
              onPressed: _busy ? null : _save,
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50), shape: RoundedRectangleBorder(borderRadius: Rd.field)),
              child: _busy
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white))
                  : Text(editing ? 'Save changes' : 'Share website'),
            ),
          ],
        ),
      );
    }

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: StoreBackground(
        child: SafeArea(
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, Sp.lg, 0),
              child: Row(children: [
                IconButton(
                  tooltip: 'Back',
                  onPressed: () => context.canPop() ? context.pop() : context.go('/sites'),
                  icon: Icon(Icons.arrow_back_rounded, color: Pal.ink),
                ),
                Expanded(child: Semantics(header: true, child: Text(editing ? 'Edit website' : 'Share a website', style: Ty.title))),
              ]),
            ),
            Expanded(child: body),
          ]),
        ),
      ),
    );
  }
}
