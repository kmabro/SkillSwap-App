import 'package:flutter/material.dart';

import '../../domain/enums.dart';
import '../theme/app_theme.dart';

/// Semantic tint for a request lifecycle status — shared by the status chip
/// and the status-tinted request cards so colors never drift apart.
AppTint requestStatusTint(RequestStatus status, Brightness brightness) {
  final onSurface =
      brightness == Brightness.light ? AppTheme.textColor : AppTheme.darkText;
  switch (status) {
    case RequestStatus.pending:
      return AppTints.warning(brightness);
    case RequestStatus.countered:
      return AppTints.danger(brightness);
    case RequestStatus.accepted:
      return AppTints.success(brightness);
    case RequestStatus.awaitingConfirmation:
      return AppTints.info(brightness);
    case RequestStatus.completed:
      return AppTints.brand(brightness);
    case RequestStatus.rejected:
      return AppTints.danger(brightness);
    case RequestStatus.terminated:
      return AppTint(
        color: onSurface.withValues(alpha: 0.55),
        container: onSurface.withValues(alpha: 0.07),
        onContainer: onSurface.withValues(alpha: 0.62),
      );
  }
}

/// Status chip colors/labels matching the web requests page.
class RequestStatusChip extends StatelessWidget {
  const RequestStatusChip({super.key, required this.status});

  final RequestStatus status;

  @override
  Widget build(BuildContext context) {
    final tint = requestStatusTint(status, Theme.of(context).brightness);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: tint.container,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        status.label,
        style: TextStyle(
          color: tint.onContainer,
          fontSize: 11.5,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}
