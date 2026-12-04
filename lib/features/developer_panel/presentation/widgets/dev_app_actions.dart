import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/errors/app_error.dart';
import '../../../../core/utils/dispose_later.dart';
import '../../../../core/utils/providers.dart';
import '../../../../data/models/app_model.dart';
import '../../../../data/models/submission_model.dart';
import '../../../../widgets/app_dialog.dart';
import '../../../../theme/palette.dart';

/// The things a developer can do to an app or a submission. Each one asks first when it cannot be undone,
/// and tells the person what happened.

Future<void> holdApp(BuildContext context, WidgetRef ref, AppModel a) async {
  final reason = TextEditingController();
  final ok = await showConfirmDialog(
    context,
    icon: Icons.pause_circle_filled_rounded,
    title: 'Put "${a.name}" on hold?',
    message: 'The app is hidden from the store and can no longer be downloaded. Nothing is deleted: your app data, '
        'ratings and reviews stay saved, and you can publish it again whenever you want.',
    confirmText: 'Put on hold',
    content: TextField(
      controller: reason,
      maxLength: 300,
      maxLines: 2,
      style: TextStyle(color: Pal.ink),
      decoration: appFieldDecoration('Reason (optional)'),
    ),
  );
  final text = reason.text;
  disposeLater(reason);
  if (!ok || !context.mounted) return;
  final messenger = ScaffoldMessenger.of(context);
  try {
    await ref.read(extraDatasourceProvider).setAppHold(appId: a.id, hold: true, reason: text);
    messenger.showSnackBar(SnackBar(content: Text('${a.name} is now on hold')));
  } catch (e) {
    messenger.showSnackBar(SnackBar(content: Text('Could not put it on hold: ${friendly(e)}')));
  }
}

Future<void> resumeApp(BuildContext context, WidgetRef ref, AppModel a) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    await ref.read(extraDatasourceProvider).setAppHold(appId: a.id, hold: false);
    messenger.showSnackBar(SnackBar(content: Text('${a.name} is published again')));
  } catch (e) {
    messenger.showSnackBar(SnackBar(content: Text('Could not publish: ${friendly(e)}')));
  }
}

/// Withdraw a submission that is still in review, or delete a rejected one.
Future<void> removeSubmission(BuildContext context, WidgetRef ref, SubmissionModel s) async {
  final withdraw = s.isPending;
  final ok = await showConfirmDialog(
    context,
    icon: Icons.delete_outline_rounded,
    title: withdraw ? 'Withdraw this submission?' : 'Delete this submission?',
    message: withdraw
        ? '"${s.name}" will not be reviewed any more. You can send it again later.'
        : 'This removes "${s.name}" from your list. It does not change any app that is already live.',
    confirmText: withdraw ? 'Withdraw' : 'Delete',
    destructive: true,
  );
  if (!ok || !context.mounted) return;
  final messenger = ScaffoldMessenger.of(context);
  try {
    await ref.read(extraDatasourceProvider).deleteSubmission(s.id);
    messenger.showSnackBar(SnackBar(content: Text(withdraw ? 'Submission withdrawn' : 'Submission deleted')));
  } catch (e) {
    messenger.showSnackBar(SnackBar(content: Text('Could not do that: ${friendly(e)}')));
  }
}
