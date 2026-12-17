import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../domain/entities/download_task.dart';

class StatusChip extends StatelessWidget {
  const StatusChip({super.key, required this.status, required this.label});

  final DownloadStatus status;
  final String label;

  @override
  Widget build(BuildContext context) {
    final Color color = switch (status) {
      DownloadStatus.completed => AppColors.success,
      DownloadStatus.failed => AppColors.danger,
      DownloadStatus.canceled => AppColors.silver,
      DownloadStatus.paused => AppColors.warning,
      DownloadStatus.merging => AppColors.orangeBright,
      DownloadStatus.running => AppColors.orange,
      DownloadStatus.queued => AppColors.silver,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: 0.5)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(
            switch (status) {
              DownloadStatus.completed => Icons.check_circle_outline,
              DownloadStatus.failed => Icons.error_outline,
              DownloadStatus.canceled => Icons.block,
              DownloadStatus.paused => Icons.pause_circle_outline,
              DownloadStatus.merging => Icons.merge,
              DownloadStatus.running => Icons.downloading,
              DownloadStatus.queued => Icons.schedule,
            },
            size: 13,
            color: color,
          ),
          const SizedBox(width: 4),
          Text(label, style: Theme.of(context).textTheme.labelSmall?.copyWith(color: color)),
        ],
      ),
    );
  }
}
