import '../../../../core/i18n/formatters.dart';
import '../../../estimates/domain/entities/estimate_entities.dart'
    show formatEstimateNumber;
import '../entities/order_document.dart';
import '../repositories/documents_repository.dart';
import '../repositories/file_launcher.dart';

/// Descarga el PDF de una orden y lo abre o lo comparte con el sistema.
class PdfService {
  PdfService({required this.repository, required this.launcher});

  final DocumentsRepository repository;
  final FileLauncher launcher;

  /// `OT-000123.pdf` o `OT-000123-ingreso.pdf`.
  static String fileName(int orderNumber, OrderDocument type) =>
      '${formatWorkOrderNumber(orderNumber)}${type.fileSuffix}.pdf';

  /// Descarga y guarda; devuelve la ruta del archivo.
  Future<String> download(
    String orderId,
    int orderNumber,
    OrderDocument type,
  ) async {
    final bytes = await repository.orderPdf(orderId, type);
    if (bytes.isEmpty) throw StateError('PDF vacío');
    return launcher.saveTemp(fileName(orderNumber, type), bytes);
  }

  Future<void> view(
    String orderId,
    int orderNumber,
    OrderDocument type,
  ) async => launcher.open(await download(orderId, orderNumber, type));

  Future<void> share(
    String orderId,
    int orderNumber,
    OrderDocument type,
  ) async {
    final path = await download(orderId, orderNumber, type);
    await launcher.shareFile(
      path,
      subject: '${type.label} ${formatWorkOrderNumber(orderNumber)}',
    );
  }

  /// `PRE-000123-v2.pdf`.
  static String estimateFileName(int number, int version) =>
      '${formatEstimateNumber(number)}-v$version.pdf';

  Future<String> downloadEstimate(
    String estimateId,
    int number,
    int version,
  ) async {
    final bytes = await repository.estimatePdf(estimateId);
    if (bytes.isEmpty) throw StateError('PDF vacío');
    return launcher.saveTemp(estimateFileName(number, version), bytes);
  }

  Future<void> viewEstimate(String estimateId, int number, int version) async =>
      launcher.open(await downloadEstimate(estimateId, number, version));

  Future<void> shareEstimate(String estimateId, int number, int version) async {
    final path = await downloadEstimate(estimateId, number, version);
    await launcher.shareFile(
      path,
      subject: 'Presupuesto ${formatEstimateNumber(number)} (versión $version)',
    );
  }
}
