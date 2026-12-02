import 'package:flutter/material.dart';
import 'package:ludo_rank/shared/widgets/arabic_text.dart';

class AppErrorWidget extends StatelessWidget {
  final String message;
  final VoidCallback? onRetry;

  const AppErrorWidget({super.key, required this.message, this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),

        child: Column(
          mainAxisSize: MainAxisSize.min,

          children: [
            const Icon(Icons.error_outline, size: 72, color: Colors.red),

            const SizedBox(height: 16),

            Text(
              "حصلت مشكلة",
              style: Theme.of(context).textTheme.titleLarge,
              textDirection: TextDirection.rtl,
              textAlign: TextAlign.left,
            ),

            const SizedBox(height: 8),

            Text(
              message,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium,
              textDirection: textDirectionOf(message),
            ),

            if (onRetry != null) ...[
              const SizedBox(height: 24),

              FilledButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh),
                label: const Text(
                  "إعادة المحاولة",
                  textDirection: TextDirection.rtl,
                  textAlign: TextAlign.left,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
