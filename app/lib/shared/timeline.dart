import 'package:flutter/material.dart';

import '../core/formatters.dart';
import '../core/strings_fr.dart';
import 'empty_view.dart';

class TimelineEntry {
  const TimelineEntry({
    required this.title,
    required this.timestamp,
    this.subtitle,
    this.actor,
    this.isError = false,
    this.isSuccess = false,
  });

  final String title;
  final DateTime timestamp;
  final String? subtitle;
  final String? actor;
  final bool isError;
  final bool isSuccess;
}

class Timeline extends StatelessWidget {
  const Timeline({
    super.key,
    required this.entries,
  });

  final List<TimelineEntry> entries;

  @override
  Widget build(BuildContext context) {
    if (entries.isEmpty) {
      return const EmptyView(message: StringsFr.noRecords);
    }

    final theme = Theme.of(context);
    return ListView.separated(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: entries.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        final entry = entries[index];
        final dotColor = entry.isError
            ? theme.colorScheme.error
            : entry.isSuccess
                ? theme.colorScheme.secondary
                : theme.colorScheme.primary;

        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsetsDirectional.only(top: 6, end: 12),
              child: Container(
                width: 12,
                height: 12,
                decoration: BoxDecoration(
                  color: dotColor,
                  shape: BoxShape.circle,
                ),
              ),
            ),
            Expanded(
              child: Card(
                child: Padding(
                  padding: const EdgeInsetsDirectional.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        alignment: WrapAlignment.spaceBetween,
                        children: [
                          Text(
                            entry.title,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            AppFormatters.formatDateTime(entry.timestamp),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                      if (entry.actor != null && entry.actor!.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          entry.actor!,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.primary,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                      if (entry.subtitle != null && entry.subtitle!.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text(
                          entry.subtitle!,
                          style: theme.textTheme.bodyMedium,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
