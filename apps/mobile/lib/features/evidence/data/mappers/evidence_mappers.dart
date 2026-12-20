import '../../domain/entities/evidence_entities.dart';

EvidenceItem evidenceItemFromJson(Map<String, dynamic> j) {
  final by = j['uploadedBy'] as Map<String, dynamic>? ?? const {};
  return EvidenceItem(
    id: j['id'] as String,
    stage: EvidenceStage.parse(j['stage'] as String?),
    visibility: EvidenceVisibility.parse(j['visibility'] as String?),
    status: EvidenceStatus.parse(j['status'] as String?),
    caption: j['caption'] as String?,
    fileName: j['fileName'] as String?,
    mimeType: j['mimeType'] as String?,
    sizeBytes: j['sizeBytes'] as int?,
    createdAt: j['createdAt'] as String,
    uploadedByUserId: by['userId'] as String? ?? '',
    uploadedByName: by['fullName'] as String?,
    previewUrl: j['previewUrl'] as String? ?? '',
    isThumbnail: j['isThumbnail'] as bool? ?? false,
  );
}

UploadTicket uploadTicketFromJson(Map<String, dynamic> j) => UploadTicket(
  evidenceId: j['evidenceId'] as String,
  uploadUrl: j['uploadUrl'] as String,
  headers: {
    for (final e in (j['headers'] as Map).entries)
      e.key as String: '${e.value}',
  },
  expiresAt: DateTime.parse(j['expiresAt'] as String),
);
