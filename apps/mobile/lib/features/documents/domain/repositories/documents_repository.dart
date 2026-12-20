import 'dart:typed_data';

import '../entities/order_document.dart';

abstract interface class DocumentsRepository {
  /// Descarga el PDF (la API lo genera al momento y exige Bearer).
  Future<Uint8List> orderPdf(String orderId, OrderDocument type);

  /// PDF de un presupuesto (con precios; solo roles con `estimates.read`).
  Future<Uint8List> estimatePdf(String estimateId);
}
