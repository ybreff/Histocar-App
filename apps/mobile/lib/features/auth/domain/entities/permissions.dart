/// Permisos usados por la app (strings del contrato `permissionSchema`). La app solo consulta
/// `permissions[]` de `/auth/me`: nunca decide por rol. La API sigue siendo la autoridad.
abstract final class Perm {
  static const workOrdersRead = 'work_orders.read';
  static const workOrdersCreate = 'work_orders.create';
  static const workOrdersUpdate = 'work_orders.update';
  static const workOrdersChangeStatus = 'work_orders.change_status';
  static const workOrdersEditItems = 'work_orders.edit_items';
  static const workOrdersAssign = 'work_orders.assign';
  static const workOrdersPrices = 'work_orders.prices';
  static const inventoryRead = 'inventory.read';
  static const membersRead = 'members.read';
  static const workOrdersApprovalOverride = 'work_orders.approval_override';
  static const evidenceUpload = 'evidence.upload';
  static const receptionRead = 'reception.read';
  static const receptionWrite = 'reception.write';
  static const estimatesRead = 'estimates.read';
  static const estimatesWrite = 'estimates.write';
  static const estimatesDecide = 'estimates.decide';
  static const portalLinkManage = 'portal_link.manage';
  static const documentsRead = 'documents.read';
  static const vehiclesMileageCreate = 'vehicles.mileage_create';
}

/// Módulos opcionales del taller (`modules` de `/auth/me`).
abstract final class ModuleKeys {
  static const inventory = 'INVENTORY';
}
