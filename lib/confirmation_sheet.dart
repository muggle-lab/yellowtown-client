import 'package:flutter/material.dart';

Future<bool?> showConfirmationSheet({
  required BuildContext context,
  required String title,
  required String action,
  String? message,
}) => showModalBottomSheet<bool>(
  context: context,
  showDragHandle: true,
  useSafeArea: true,
  builder: (ctx) => SafeArea(
    top: false,
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: Theme.of(ctx).textTheme.titleLarge),
          if (message != null) ...[const SizedBox(height: 8), Text(message)],
          const SizedBox(height: 24),
          Row(
            children: [
              Expanded(
                child: FilledButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: const Text('괜찮아요'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFFF0F1F3),
                    foregroundColor: Theme.of(ctx).colorScheme.onSurface,
                    side: BorderSide.none,
                  ),
                  onPressed: () => Navigator.pop(ctx, true),
                  child: Text(action),
                ),
              ),
            ],
          ),
        ],
      ),
    ),
  ),
);
