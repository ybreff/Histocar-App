import 'dart:math';

/// `Idempotency-Key` del intento actual de crear la orden.
///
/// Se genera UNA vez y se reutiliza en los reintentos del MISMO intento (doble toque, error de red,
/// 5xx, 409 `IDEMPOTENCY_IN_PROGRESS`): la API devuelve la orden ya creada en vez de duplicarla. Si
/// el cuerpo cambió desde el último envío (la persona editó datos tras un fallo) la API respondería
/// 422 `IDEMPOTENCY_KEY_REUSED`: se genera una clave nueva. Tras un éxito también se regenera.
class IdempotencyKeys {
  IdempotencyKeys([Random? random]) : _random = random ?? Random.secure() {
    _key = _newKey();
  }

  final Random _random;
  late String _key;
  String? _sent;

  String _newKey() =>
      List.generate(32, (_) => _random.nextInt(16).toRadixString(16)).join();

  /// Clave a usar para este cuerpo (nueva si ya se usó con otro cuerpo).
  String keyFor(Object body) {
    final signature = body.toString();
    if (_sent != null && _sent != signature) {
      _key = _newKey();
    }
    _sent = signature;
    return _key;
  }

  void renew() {
    _key = _newKey();
    _sent = null;
  }
}
