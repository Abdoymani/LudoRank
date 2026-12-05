import 'package:flutter/material.dart';

/// Shown when a cancel fails.
const String cancelMatchFailedMessage =
    'حصلت مشكلة في إلغاء المباراة، جرّب تاني.';

/// Asks before cancelling a match for good. True when confirmed.
Future<bool> confirmCancelMatch(
  BuildContext context, {
  required String title,
}) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(
        title,
        textDirection: TextDirection.rtl,
        textAlign: TextAlign.left,
      ),
      content: const Text(
        'المباراة دي مش هتتحسب في ترتيب البطولة، '
        'ومش هتقدر تكمّلها بعد ما تتلغي.',
        textDirection: TextDirection.rtl,
        textAlign: TextAlign.left,
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text(
            'رجوع',
            textDirection: TextDirection.rtl,
            textAlign: TextAlign.left,
          ),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: Theme.of(dialogContext).colorScheme.error,
          ),
          onPressed: () => Navigator.pop(dialogContext, true),
          child: const Text(
            'إلغاء المباراة',
            textDirection: TextDirection.rtl,
            textAlign: TextAlign.left,
          ),
        ),
      ],
    ),
  );
  return confirmed == true;
}
