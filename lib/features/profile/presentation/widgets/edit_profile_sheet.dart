import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/services/image_upload_service.dart';
import '../../../../core/services/user_service.dart';
import '../../../../data/models/user_model.dart';
import '../../../../theme/palette.dart';

/// Bottom sheet to edit the public profile (name, bio ≤ 200, location,
/// website, GitHub, photo). Only the changed fields are patched, so tokens
/// and flags on `users/{uid}` are never overwritten.
Future<void> showEditProfileSheet(
  BuildContext context,
  WidgetRef ref, {
  required String uid,
  required UserModel? profile,
  required String fallbackName,
  required String fallbackPhoto,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Pal.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (ctx) => _EditProfileBody(
      uid: uid,
      profile: profile,
      fallbackName: fallbackName,
      fallbackPhoto: fallbackPhoto,
    ),
  );
}

class _EditProfileBody extends StatefulWidget {
  final String uid;
  final UserModel? profile;
  final String fallbackName;
  final String fallbackPhoto;
  const _EditProfileBody({
    required this.uid,
    required this.profile,
    required this.fallbackName,
    required this.fallbackPhoto,
  });

  @override
  State<_EditProfileBody> createState() => _EditProfileBodyState();
}

class _EditProfileBodyState extends State<_EditProfileBody> {
  late final TextEditingController _name;
  late final TextEditingController _bio;
  late final TextEditingController _location;
  late final TextEditingController _website;
  late final TextEditingController _github;
  late String _photo;
  bool _saving = false;
  bool _uploading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final p = widget.profile;
    _name = TextEditingController(
        text: p != null && p.bestName.isNotEmpty ? p.bestName : widget.fallbackName);
    _bio = TextEditingController(text: p?.devBio ?? '');
    _location = TextEditingController(text: p?.devLocation ?? '');
    _website = TextEditingController(text: p?.devWebsite ?? '');
    _github = TextEditingController(text: p?.devGithub ?? '');
    _photo = (p?.profilePhotoUrl.isNotEmpty ?? false)
        ? p!.profilePhotoUrl
        : widget.fallbackPhoto;
  }

  @override
  void dispose() {
    _name.dispose();
    _bio.dispose();
    _location.dispose();
    _website.dispose();
    _github.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto() async {
    if (_uploading) return;
    setState(() {
      _uploading = true;
      _error = null;
    });
    try {
      final url =
          await ImageUploadService.instance.pickAndUpload(folder: 'submissions');
      if (!mounted) return;
      if (url != null) setState(() => _photo = url);
    } on ImageUploadException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Name cannot be empty.');
      return;
    }
    if (_bio.text.trim().length > 200) {
      setState(() => _error = 'Bio is limited to 200 characters.');
      return;
    }
    final site = _website.text.trim();
    if (site.isNotEmpty && !site.startsWith('http')) {
      setState(() => _error = 'Website must start with http(s)://');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final nav = Navigator.of(context);
    try {
      await UserService.instance.patch(widget.uid, {
        'displayName': name,
        'userName': name,
        'developerName': name,
        'devName': name,
        'developer': name,
        'devBio': _bio.text.trim(),
        'devLocation': _location.text.trim(),
        'devWebsite': site,
        'devGithub': _github.text.trim(),
        'profilePhotoUrl': _photo,
      });
      nav.pop();
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = '$e';
        });
      }
    }
  }

  InputDecoration _deco(String label) => InputDecoration(
        labelText: label,
        filled: true,
        fillColor: Pal.field,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        top: 16,
        bottom: MediaQuery.viewInsetsOf(context).bottom + 16,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Edit profile',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            const SizedBox(height: 12),
            Center(
              child: InkWell(
                borderRadius: BorderRadius.circular(48),
                onTap: _pickPhoto,
                child: Stack(
                  alignment: Alignment.bottomRight,
                  children: [
                    CircleAvatar(
                      radius: 44,
                      backgroundColor: Pal.tint,
                      backgroundImage:
                          _photo.startsWith('http') ? CachedNetworkImageProvider(_photo) : null,
                      child: _uploading
                          ? const CircularProgressIndicator(strokeWidth: 2)
                          : (_photo.startsWith('http')
                              ? null
                              : Icon(Icons.person,
                                  size: 40, color: Pal.accent)),
                    ),
                    CircleAvatar(
                      radius: 14,
                      backgroundColor: Pal.accentFill,
                      child:
                          Icon(Icons.camera_alt, size: 14, color: Colors.white),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            TextField(controller: _name, decoration: _deco('Name')),
            const SizedBox(height: 10),
            TextField(
              controller: _bio,
              maxLines: 3,
              maxLength: 200,
              decoration: _deco('About you'),
            ),
            const SizedBox(height: 4),
            TextField(controller: _location, decoration: _deco('Location')),
            const SizedBox(height: 10),
            TextField(
              controller: _website,
              keyboardType: TextInputType.url,
              decoration: _deco('Website'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _github,
              decoration: _deco('GitHub (username or link)'),
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(_error!, style: const TextStyle(color: Colors.redAccent)),
            ],
            const SizedBox(height: 14),
            FilledButton(
              onPressed: _saving || _uploading ? null : _save,
              style: FilledButton.styleFrom(
                backgroundColor: Pal.accentFill,
                minimumSize: const Size.fromHeight(48),
              ),
              child: Text(_saving ? 'Saving…' : 'Save'),
            ),
          ],
        ),
      ),
    );
  }
}
