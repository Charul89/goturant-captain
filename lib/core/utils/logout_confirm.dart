import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

Future<void> confirmCaptainLogout(
  BuildContext context,
  Future<void> Function() onConfirm,
) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Logout of GoTurant Captain?'),
      content: const Text(
          'Are you sure you want to logout from your Captain account?'),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: AppTheme.dangerRed,
            foregroundColor: Colors.white,
          ),
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('Yes, Logout'),
        ),
      ],
    ),
  );
  if (ok == true) {
    await onConfirm();
  }
}
