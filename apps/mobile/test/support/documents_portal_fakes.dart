import 'dart:typed_data';

import 'package:gestiontm_mobile/features/documents/domain/entities/order_document.dart';
import 'package:gestiontm_mobile/features/portal_link/domain/entities/portal_link_entities.dart';
import 'package:gestiontm_mobile/features/documents/domain/repositories/documents_repository.dart';
import 'package:gestiontm_mobile/features/documents/domain/repositories/file_launcher.dart';
import 'package:gestiontm_mobile/features/portal_link/domain/repositories/portal_link_repository.dart';

class FakeDocumentsRepository implements DocumentsRepository {
  final List<(String, OrderDocument)> calls = [];
  Object? error;
  Uint8List bytes = Uint8List.fromList([0x25, 0x50, 0x44, 0x46]); // %PDF

  final List<String> estimateCalls = [];

  @override
  Future<Uint8List> estimatePdf(String estimateId) async {
    estimateCalls.add(estimateId);
    if (error != null) throw error!;
    return bytes;
  }

  @override
  Future<Uint8List> orderPdf(String orderId, OrderDocument type) async {
    calls.add((orderId, type));
    if (error != null) throw error!;
    return bytes;
  }
}

/// Sistema falso: registra qué se guardó, abrió, compartió y qué URL se abrió.
class FakeFileLauncher implements FileLauncher {
  final List<String> saved = [];
  final List<String> opened = [];
  final List<({String path, String? subject})> sharedFiles = [];
  final List<String> sharedTexts = [];
  final List<String> urls = [];
  bool openUrlResult = true;
  Object? openError;

  @override
  Future<String> saveTemp(String name, Uint8List bytes) async {
    saved.add(name);
    return '/tmp/pdf/$name';
  }

  @override
  Future<void> open(String path) async {
    if (openError != null) throw openError!;
    opened.add(path);
  }

  @override
  Future<void> shareFile(String path, {String? subject, String? text}) async =>
      sharedFiles.add((path: path, subject: subject));

  @override
  Future<void> shareText(String text, {String? subject}) async =>
      sharedTexts.add(text);

  @override
  Future<bool> openUrl(String url) async {
    urls.add(url);
    return openUrlResult;
  }
}

/// Enlace de seguimiento en memoria: al crear uno, el anterior deja de estar activo.
class FakePortalLinkRepository implements PortalLinkRepository {
  FakePortalLinkRepository({this.active = false});

  bool active;
  String? expiresAt;
  int created = 0;
  final List<String> keys = [];
  final List<String> calls = [];
  Object? createError;
  Object? statusError;

  @override
  Future<PortalLinkStatus> status(String orderId) async {
    calls.add('status');
    if (statusError != null) throw statusError!;
    return PortalLinkStatus(
      active: active,
      expiresAt: expiresAt,
      lastAccessAt: null,
      accessCount: active ? 3 : 0,
    );
  }

  @override
  Future<PortalLinkCreated> create(
    String orderId, {
    required String idempotencyKey,
  }) async {
    calls.add('create');
    keys.add(idempotencyKey);
    if (createError != null) {
      final e = createError!;
      createError = null;
      throw e;
    }
    created++;
    active = true;
    expiresAt = '2027-01-04T15:00:00.000Z';
    return PortalLinkCreated(
      url: 'https://seguimiento.test/#token$created',
      expiresAt: expiresAt!,
      whatsappText:
          'Seguí tu vehículo: https://seguimiento.test/#token$created',
      whatsappUrl: 'https://wa.me/59899123456?text=hola',
    );
  }

  @override
  Future<void> revoke(String orderId) async {
    calls.add('revoke');
    active = false;
  }
}
