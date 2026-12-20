import '../../../../domain/money.dart';
import '../../../../domain/item_kind.dart';

enum EstimateStatus {
  draft('DRAFT', 'Borrador'),
  sent('SENT', 'Enviado'),
  approved('APPROVED', 'Aprobado'),
  rejected('REJECTED', 'Rechazado'),
  superseded('SUPERSEDED', 'Reemplazado'),
  expired('EXPIRED', 'Vencido');

  const EstimateStatus(this.wire, this.label);

  final String wire;
  final String label;

  static EstimateStatus parse(String? wire) =>
      values.firstWhere((s) => s.wire == wire, orElse: () => sent);
}

enum DecisionChannel {
  ownerPortal('OWNER_PORTAL', 'Portal del cliente'),
  inPerson('IN_PERSON', 'En persona'),
  phone('PHONE', 'Por teléfono'),
  other('OTHER', 'Otro medio');

  const DecisionChannel(this.wire, this.label);

  final String wire;
  final String label;

  /// Canales que el personal puede registrar (`OWNER_PORTAL` solo lo escribe el portal).
  static const staff = [inPerson, phone, other];

  static DecisionChannel parse(String? wire) =>
      values.firstWhere((c) => c.wire == wire, orElse: () => other);
}

/// Importe de la API (número con a lo sumo 2 decimales) → centavos, sin pasar por coma flotante al
/// operar: se redondea una sola vez.
BigInt centsOf(num amount) => BigInt.from((amount * 100).round());

String _two(int n) => n.toString().padLeft(2, '0');

/// `PRE-000123`.
String formatEstimateNumber(int n) => 'PRE-${n.toString().padLeft(6, '0')}';

class EstimateSummary {
  const EstimateSummary({
    required this.id,
    required this.number,
    required this.version,
    required this.status,
    required this.currency,
    required this.total,
    required this.validUntil,
    required this.sentAt,
    required this.rowVersion,
  });

  final String id;
  final int number;

  /// 1, 2, 3… dentro de la orden.
  final int version;

  /// Estado EFECTIVO: un `SENT` con la vigencia vencida llega como `EXPIRED`.
  final EstimateStatus status;
  final Currency currency;
  final BigInt total;
  final String? validUntil;
  final String? sentAt;

  /// Control optimista: va como `If-Match` al editar, eliminar o enviar.
  final int rowVersion;

  String get numberLabel => formatEstimateNumber(number);

  /// `PRE-000004 · v2 · Enviado · $ 1.234,00`.
  String get optionLabel =>
      '$numberLabel · v$version · ${status.label} · ${formatMoney(total, currency)}';
}

class EstimateItem {
  const EstimateItem({
    required this.id,
    required this.kind,
    required this.description,
    required this.quantity,
    required this.unitPrice,
    required this.discountPct,
    required this.taxRate,
    required this.lineTotal,
    required this.optional,
  });

  final String id;
  final ItemKind kind;
  final String description;
  final num quantity;
  final num unitPrice;

  /// Fracción 0..1.
  final num discountPct;
  final num taxRate;
  final BigInt lineTotal;
  final bool optional;
}

class EstimateDecision {
  const EstimateDecision({
    required this.approved,
    required this.channel,
    required this.decidedByName,
    required this.reason,
    required this.acceptedTotal,
    required this.acceptedCurrency,
    required this.decidedAt,
  });

  final bool approved;
  final DecisionChannel channel;
  final String decidedByName;
  final String? reason;
  final BigInt acceptedTotal;
  final Currency acceptedCurrency;
  final String decidedAt;
}

class Estimate extends EstimateSummary {
  const Estimate({
    required super.id,
    required super.number,
    required super.version,
    required super.status,
    required super.currency,
    required super.total,
    required super.validUntil,
    required super.sentAt,
    required super.rowVersion,
    required this.subtotal,
    required this.taxTotal,
    required this.notes,
    required this.contentHash,
    required this.items,
    required this.decision,
  });

  final BigInt subtotal;
  final BigInt taxTotal;

  /// Visibles para el cliente.
  final String? notes;
  final String? contentHash;
  final List<EstimateItem> items;
  final EstimateDecision? decision;

  String? get shortHash {
    final h = contentHash;
    return h == null || h.length < 16
        ? h
        : '${h.substring(0, 8)}…${h.substring(h.length - 8)}';
  }
}

/// Respuesta de `POST /estimates/:id/send`.
class SendResult {
  const SendResult({
    required this.estimate,
    required this.orderStatusChanged,
    required this.orderNotMovedMessage,
  });

  final Estimate estimate;

  /// La orden pasó sola a "Esperando aprobación".
  final bool orderStatusChanged;

  /// Por qué la orden NO cambió de estado (si no cambió).
  final String? orderNotMovedMessage;
}

/// Respuesta de `POST /estimates/:id/decision`.
class DecideResult {
  const DecideResult({required this.estimate, required this.copiedItems});

  final Estimate estimate;

  /// Trabajos que pasaron a la orden (solo al aprobar).
  final int copiedItems;
}

/// Fecha `dd/MM/yyyy` de un instante, en hora de Montevideo (ver `formatters.dart`).
String dayLabel(DateTime d) => '${_two(d.day)}/${_two(d.month)}/${d.year}';
