import '../error/api_exception.dart';

/// Mensajes por `code` de la API (`problem+json`). Nunca se muestra el `detail` del servidor.
/// Textos tomados de `apps/web/src/lib/i18n/es.errors.ts` (voseo rioplatense).
/// Los de presupuestos, recepción avanzada, mantenimiento y agenda se incorporan con su feature.
const _generic =
    'Ocurrió un error inesperado. Intentá de nuevo en unos minutos.';
const _network =
    'No pudimos conectarnos. Revisá tu conexión e intentá de nuevo.';

const Map<String, String> _codeMessages = {
  'VEHICLE_PLATE_DUPLICATE':
      'Ya existe un vehículo activo con esa patente en este taller.',
  'VEHICLE_HAS_OPEN_WORK_ORDERS': 'No se puede eliminar el vehículo: tiene órdenes de trabajo abiertas. Cerralas o cancelalas primero.',
  'INVALID_CUSTOMER': 'El cliente elegido ya no existe en este taller.',
  'INVALID_VEHICLE': 'El vehículo elegido ya no existe en este taller.',
  'OWNER_MISMATCH': 'El cliente elegido no es el dueño actual del vehículo. Recargá la pantalla e intentá de nuevo.',
  'READING_IN_FUTURE': 'La fecha de la lectura no puede ser futura.',
  'WORK_ORDER_CLOSED': 'La orden está cerrada (entregada o cancelada) y ya no se puede modificar.',
  'PRECONDITION_FAILED': 'La orden cambió mientras la editabas. Recargala para ver la versión actual.',
  'PRECONDITION_REQUIRED':
      'No pudimos verificar la versión de la orden. Recargá la pantalla.',
  'INVALID_TRANSITION':
      'Ese cambio de estado no está permitido desde el estado actual.',
  'APPROVAL_REQUIRED': 'Para pasar a "En reparación" hace falta un presupuesto aprobado o registrar la aprobación presencial.',
  'APPROVAL_OVERRIDE_FORBIDDEN':
      'Tu rol no puede registrar la aprobación del cliente.',
  'INVALID_ASSIGNEE': 'Esa persona ya no es un miembro activo del taller.',
  'INVALID_ITEM': 'Alguno de los trabajos ya no pertenece a esta orden. Recargá la pantalla.',
  'IDEMPOTENCY_IN_PROGRESS': 'La operación se está procesando. Esperá unos segundos y revisá la lista.',
  'IDEMPOTENCY_KEY_REUSED': 'No pudimos completar la operación. Recargá la pantalla e intentá de nuevo.',
  'EVIDENCE_NOT_SHAREABLE':
      'Los PDF son documentos internos: no se pueden compartir con el cliente.',
  'EVIDENCE_NOT_AVAILABLE': 'La foto todavía no está disponible. Esperá unos segundos e intentá de nuevo.',
  'EVIDENCE_DELETE_FORBIDDEN': 'Solo el autor (durante las primeras 24 horas) o un administrador puede eliminar esta foto.',
  'EVIDENCE_NOT_FOUND': 'La foto ya no existe.',
  'PASSWORD_CHANGE_REQUIRED': 'Tu contraseña es temporal. Cambiala desde el panel web (ingresando con tu usuario) y volvé a entrar.',
  'EVIDENCE_ORDER_CLOSED':
      'La orden está cerrada: ya no se pueden eliminar sus fotos.',
  'EVIDENCE_RECEPTION_LOCKED': 'La recepción ya está firmada: no se pueden agregar, mover ni eliminar fotos de Ingreso.',
  'EVIDENCE_ESTIMATE_LOCKED': 'Esta foto está en un presupuesto que ya se envió al cliente: no se puede eliminar ni dejar de compartir.',
  'INSUFFICIENT_STOCK': 'No hay stock suficiente y tu taller no permite existencia negativa. Pedí que registren una entrada o que lo permitan en la configuración del inventario.',
  'ITEM_PART_INVALID': 'Alguno de los repuestos elegidos no existe en este taller o está desactivado.',
  'ORDER_CURRENCY_MISMATCH': 'Los precios de la orden ya están en otra moneda: no se pueden mezclar monedas en una orden.',
  'ORDER_ITEM_LOCKED': 'Ese ítem viene de un presupuesto aprobado y no se puede modificar ni quitar: solo se marca como hecho. Para un cambio, armá un presupuesto nuevo.',
  'ESTIMATE_NOT_ALLOWED_FOR_WARRANTY':
      'Una orden por garantía no lleva presupuesto.',
  'WARRANTY_ORDER_NO_APPROVAL':
      'Una orden por garantía no pide aprobación: pasala directo a reparación.',
  'WORK_ORDER_HAS_ESTIMATES': 'Esta orden ya tiene presupuestos, así que no puede ser un reclamo de garantía. Creá una orden nueva por garantía.',
  'EVIDENCE_MIME_MISMATCH':
      'El archivo no es una imagen válida. Sacá la foto de nuevo.',
  'EVIDENCE_SIZE_MISMATCH': 'El archivo no llegó completo. Probá de nuevo.',
  'EVIDENCE_REJECTED': 'No pudimos procesar la imagen. Sacá la foto de nuevo.',
  'EVIDENCE_NOT_UPLOADED':
      'El archivo todavía no llegó al servidor. Probá de nuevo.',
  'PORTAL_LINK_NOT_FOUND': 'No hay un enlace activo para esta orden.',
  'PORTAL_LINK_SUPERSEDED': 'Ese enlace ya fue reemplazado. Probá de nuevo.',
  'RECEPTION_ALREADY_SIGNED': 'La recepción ya está firmada: es un registro inmutable y no se puede modificar.',
  'RECEPTION_NOT_FOUND': 'La orden todavía no tiene una recepción guardada.',
  'SIGNATURE_NOT_UPLOADED':
      'La imagen de la firma no llegó al servidor. Intentá de nuevo.',
  'SIGNATURE_MIME_MISMATCH':
      'La imagen de la firma no es un PNG válido. Dibujala de nuevo.',
  'SIGNATURE_TOO_LARGE':
      'La imagen de la firma pesa demasiado. Dibujala de nuevo.',
  'SIGNATURE_INVALID':
      'La firma no es válida o quedó en blanco. Dibujala de nuevo.',
  'ESTIMATE_FORBIDDEN': 'Tu rol no tiene acceso a los presupuestos.',
  'ESTIMATE_NOT_FOUND': 'El presupuesto ya no existe.',
  'ESTIMATE_DRAFT_EXISTS': 'Ya hay un borrador abierto en esta orden.',
  'ESTIMATE_NOT_DRAFT': 'El presupuesto ya fue enviado y no se puede modificar. Creá una versión nueva.',
  'ESTIMATE_NOT_PENDING': 'Este presupuesto ya no está esperando respuesta.',
  'ESTIMATE_SUPERSEDED':
      'Hay una versión más nueva de este presupuesto. Recargá para verla.',
  'ESTIMATE_EXPIRED': 'El presupuesto venció. Creá una versión nueva.',
  'ESTIMATE_EMPTY': 'Agregá al menos una línea antes de enviar.',
  'ESTIMATE_ZERO_TOTAL': 'El total no puede ser cero.',
  'ESTIMATE_VALID_UNTIL_PAST':
      'La fecha de vencimiento ya pasó. Corregila antes de enviar.',
  'ESTIMATE_AMOUNT_INVALID': 'Hay un importe inválido en el presupuesto.',
  'ESTIMATE_AMOUNT_OUT_OF_RANGE':
      'Hay un importe demasiado grande en una de las líneas.',
  'ESTIMATE_TOTALS_MISMATCH':
      'Los totales no coinciden. Guardá el borrador de nuevo y reintentá.',
  'ESTIMATE_INTEGRITY_ERROR':
      'El presupuesto no pasó la verificación de integridad. Avisá a soporte.',
  'INVALID_ESTIMATE_SOURCE': 'No se puede copiar ese presupuesto.',
  'WORKSHOP_NOT_FOUND':
      'No encontramos lo que buscabas. Puede que se haya eliminado.',
  'CUSTOMER_NOT_FOUND':
      'No encontramos lo que buscabas. Puede que se haya eliminado.',
  'VEHICLE_NOT_FOUND':
      'No encontramos lo que buscabas. Puede que se haya eliminado.',
  'WORK_ORDER_NOT_FOUND':
      'No encontramos lo que buscabas. Puede que se haya eliminado.',
};

/// Mensaje para errores de negocio (pantallas que no son de autenticación).
String apiErrorMessage(Object error) {
  final e = asApiException(error);
  if (e.isNetwork || e.status == 0) {
    return _network;
  }
  final byCode = _codeMessages[e.code];
  if (byCode != null) {
    return byCode;
  }
  if (e.status == 403) {
    return 'Tu rol no tiene permiso para hacer esto.';
  }
  if (e.status == 404) {
    return 'No encontramos lo que buscabas. Puede que se haya eliminado.';
  }
  if (e.status == 429) {
    return 'Hiciste demasiados intentos. Esperá un momento e intentá de nuevo.';
  }
  if (e.status == 400 && e.fieldErrors.isNotEmpty) {
    return 'Revisá los datos: hay campos con errores.';
  }
  return _generic;
}

/// Mensaje para las pantallas de acceso (login, selección de taller).
String authErrorMessage(Object error) {
  final e = asApiException(error);
  if (e.isNetwork || e.status == 0) {
    return _network;
  }
  if (e.status == 429) {
    return 'Hiciste demasiados intentos. Esperá un minuto y volvé a intentar.';
  }
  return switch (e.code) {
    'INVALID_CREDENTIALS' => 'El email o la contraseña no son correctos.',
    'NO_ACTIVE_MEMBERSHIP' => 'Tu usuario no pertenece a ningún taller activo. Contactá al administrador de tu taller.',
    'WORKSHOP_SUSPENDED' => 'El taller está suspendido. Contactá a soporte.',
    'WORKSHOP_NOT_ACCESSIBLE' => 'No tenés acceso a ese taller.',
    'INVALID_SELECTION_TOKEN' =>
      'Pasó demasiado tiempo. Volvé a ingresar tu email y tu contraseña.',
    _ => _generic,
  };
}

const sessionExpiredMessage =
    'Tu sesión expiró. Ingresá de nuevo para continuar.';
const loggedOutMessage = 'Cerraste sesión.';
const mfaUnsupportedMessage =
    'Esta cuenta requiere verificación en dos pasos y no puede usarse en la app.';
