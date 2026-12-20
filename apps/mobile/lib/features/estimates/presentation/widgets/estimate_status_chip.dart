import 'package:material_ui/material_ui.dart';

import '../../domain/entities/estimate_entities.dart';

/// Etiqueta de estado del presupuesto.
class EstimateStatusChip extends StatelessWidget {
  const EstimateStatusChip(this.status, {super.key});

  final EstimateStatus status;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = switch (status) {
      EstimateStatus.draft => (
        const Color(0xFFE2E8F0),
        const Color(0xFF1E293B),
      ),
      EstimateStatus.sent => (const Color(0xFFDBEAFE), const Color(0xFF1E3A8A)),
      EstimateStatus.approved => (
        const Color(0xFFDCFCE7),
        const Color(0xFF14532D),
      ),
      EstimateStatus.rejected => (
        const Color(0xFFFEE2E2),
        const Color(0xFF7F1D1D),
      ),
      EstimateStatus.superseded => (
        const Color(0xFFF1F5F9),
        const Color(0xFF475569),
      ),
      EstimateStatus.expired => (
        const Color(0xFFFEF3C7),
        const Color(0xFF78350F),
      ),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        status.label,
        style: TextStyle(color: fg, fontWeight: FontWeight.w600, fontSize: 12),
      ),
    );
  }
}
