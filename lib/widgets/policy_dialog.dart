import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/services/terms_service.dart';
import 'agreement_screen.dart';

/// Settings › Legal: the same agreement page, read-only.
Future<void> showAppPolicyDialog(BuildContext context, WidgetRef ref) async {
  final terms = TermsService();
  final policy = await terms.fetchPolicy();
  final at = await terms.acceptedOn();
  if (!context.mounted) return;
  await showAgreement(context,
      policy: policy, required: false, acceptedOn: at);
}
