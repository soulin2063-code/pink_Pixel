import 'package:flutter/material.dart';

import '../core/strings_fr.dart';

class StatusChip extends StatelessWidget {
  const StatusChip({
    super.key,
    required this.status,
    this.customLabel,
  });

  final String status;
  final String? customLabel;

  @override
  Widget build(BuildContext context) {
    final style = _styleFor(status);
    return Container(
      padding: const EdgeInsetsDirectional.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: style.background,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: style.border),
      ),
      child: Text(
        customLabel ?? style.label,
        style: Theme.of(context).textTheme.labelMedium?.copyWith(
              color: style.foreground,
              fontWeight: FontWeight.w600,
            ),
      ),
    );
  }

  static _StatusStyle _styleFor(String status) {
    switch (status) {
      case 'draft':
        return const _StatusStyle(
          label: StringsFr.statusDraft,
          background: Color(0xFFF1F5F9),
          foreground: Color(0xFF334155),
          border: Color(0xFFCBD5E1),
        );
      case 'submitted':
      case 'pending_payment':
        return const _StatusStyle(
          label: StringsFr.statusSubmitted,
          background: Color(0xFFFEF3C7),
          foreground: Color(0xFF78350F),
          border: Color(0xFFF59E0B),
        );
      case 'n2_approved':
      case 'under_review':
        return const _StatusStyle(
          label: StringsFr.statusN2Approved,
          background: Color(0xFFDBEAFE),
          foreground: Color(0xFF1E3A8A),
          border: Color(0xFF60A5FA),
        );
      case 'approved':
      case 'accepted':
      case 'paid':
      case 'open':
        return _StatusStyle(
          label: status == 'accepted'
              ? StringsFr.statusAccepted
              : status == 'paid'
                  ? StringsFr.statusPaid
                  : status == 'open'
                      ? StringsFr.statusOpen
                      : StringsFr.statusApproved,
          background: const Color(0xFFDCFCE7),
          foreground: const Color(0xFF14532D),
          border: const Color(0xFF4ADE80),
        );
      case 'returned':
      case 'minor_revision':
      case 'needs_manual_assignment':
        return _StatusStyle(
          label: status == 'minor_revision'
              ? StringsFr.statusMinorRevision
              : status == 'needs_manual_assignment'
                  ? StringsFr.statusNeedsManual
                  : StringsFr.statusReturned,
          background: const Color(0xFFFFEDD5),
          foreground: const Color(0xFF7C2D12),
          border: const Color(0xFFFB923C),
        );
      case 'rejected':
      case 'cancelled':
      case 'failed':
        return _StatusStyle(
          label: status == 'cancelled'
              ? StringsFr.statusCancelled
              : StringsFr.statusRejected,
          background: const Color(0xFFFEE2E2),
          foreground: const Color(0xFF7F1D1D),
          border: const Color(0xFFF87171),
        );
      case 'closed':
      case 'ended':
      case 'not_open':
        return _StatusStyle(
          label: status == 'ended'
              ? StringsFr.statusEnded
              : status == 'not_open'
                  ? StringsFr.statusNotOpen
                  : StringsFr.statusClosed,
          background: const Color(0xFFE2E8F0),
          foreground: const Color(0xFF1E293B),
          border: const Color(0xFF94A3B8),
        );
      default:
        return _StatusStyle(
          label: status,
          background: const Color(0xFFF1F5F9),
          foreground: const Color(0xFF1E293B),
          border: const Color(0xFFCBD5E1),
        );
    }
  }
}

class _StatusStyle {
  const _StatusStyle({
    required this.label,
    required this.background,
    required this.foreground,
    required this.border,
  });

  final String label;
  final Color background;
  final Color foreground;
  final Color border;
}
