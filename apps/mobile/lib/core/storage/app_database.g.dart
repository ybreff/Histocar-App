// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'app_database.dart';

// ignore_for_file: type=lint
class $UploadJobsTable extends UploadJobs
    with TableInfo<$UploadJobsTable, UploadJobRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $UploadJobsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _identityMeta = const VerificationMeta(
    'identity',
  );
  @override
  late final GeneratedColumn<String> identity = GeneratedColumn<String>(
    'identity',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _orderIdMeta = const VerificationMeta(
    'orderId',
  );
  @override
  late final GeneratedColumn<String> orderId = GeneratedColumn<String>(
    'order_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _pathMeta = const VerificationMeta('path');
  @override
  late final GeneratedColumn<String> path = GeneratedColumn<String>(
    'path',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _fileNameMeta = const VerificationMeta(
    'fileName',
  );
  @override
  late final GeneratedColumn<String> fileName = GeneratedColumn<String>(
    'file_name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _mimeTypeMeta = const VerificationMeta(
    'mimeType',
  );
  @override
  late final GeneratedColumn<String> mimeType = GeneratedColumn<String>(
    'mime_type',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _sizeBytesMeta = const VerificationMeta(
    'sizeBytes',
  );
  @override
  late final GeneratedColumn<int> sizeBytes = GeneratedColumn<int>(
    'size_bytes',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _stageMeta = const VerificationMeta('stage');
  @override
  late final GeneratedColumn<String> stage = GeneratedColumn<String>(
    'stage',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _visibilityMeta = const VerificationMeta(
    'visibility',
  );
  @override
  late final GeneratedColumn<String> visibility = GeneratedColumn<String>(
    'visibility',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<DateTime> createdAt = GeneratedColumn<DateTime>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _statusMeta = const VerificationMeta('status');
  @override
  late final GeneratedColumn<String> status = GeneratedColumn<String>(
    'status',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _attemptsMeta = const VerificationMeta(
    'attempts',
  );
  @override
  late final GeneratedColumn<int> attempts = GeneratedColumn<int>(
    'attempts',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _urlAttemptMeta = const VerificationMeta(
    'urlAttempt',
  );
  @override
  late final GeneratedColumn<int> urlAttempt = GeneratedColumn<int>(
    'url_attempt',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(1),
  );
  static const VerificationMeta _preparedMeta = const VerificationMeta(
    'prepared',
  );
  @override
  late final GeneratedColumn<bool> prepared = GeneratedColumn<bool>(
    'prepared',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("prepared" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _evidenceIdMeta = const VerificationMeta(
    'evidenceId',
  );
  @override
  late final GeneratedColumn<String> evidenceId = GeneratedColumn<String>(
    'evidence_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _errorCodeMeta = const VerificationMeta(
    'errorCode',
  );
  @override
  late final GeneratedColumn<String> errorCode = GeneratedColumn<String>(
    'error_code',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _errorMessageMeta = const VerificationMeta(
    'errorMessage',
  );
  @override
  late final GeneratedColumn<String> errorMessage = GeneratedColumn<String>(
    'error_message',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    identity,
    orderId,
    path,
    fileName,
    mimeType,
    sizeBytes,
    stage,
    visibility,
    createdAt,
    status,
    attempts,
    urlAttempt,
    prepared,
    evidenceId,
    errorCode,
    errorMessage,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'upload_jobs';
  @override
  VerificationContext validateIntegrity(
    Insertable<UploadJobRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('identity')) {
      context.handle(
        _identityMeta,
        identity.isAcceptableOrUnknown(data['identity']!, _identityMeta),
      );
    } else if (isInserting) {
      context.missing(_identityMeta);
    }
    if (data.containsKey('order_id')) {
      context.handle(
        _orderIdMeta,
        orderId.isAcceptableOrUnknown(data['order_id']!, _orderIdMeta),
      );
    } else if (isInserting) {
      context.missing(_orderIdMeta);
    }
    if (data.containsKey('path')) {
      context.handle(
        _pathMeta,
        path.isAcceptableOrUnknown(data['path']!, _pathMeta),
      );
    } else if (isInserting) {
      context.missing(_pathMeta);
    }
    if (data.containsKey('file_name')) {
      context.handle(
        _fileNameMeta,
        fileName.isAcceptableOrUnknown(data['file_name']!, _fileNameMeta),
      );
    } else if (isInserting) {
      context.missing(_fileNameMeta);
    }
    if (data.containsKey('mime_type')) {
      context.handle(
        _mimeTypeMeta,
        mimeType.isAcceptableOrUnknown(data['mime_type']!, _mimeTypeMeta),
      );
    } else if (isInserting) {
      context.missing(_mimeTypeMeta);
    }
    if (data.containsKey('size_bytes')) {
      context.handle(
        _sizeBytesMeta,
        sizeBytes.isAcceptableOrUnknown(data['size_bytes']!, _sizeBytesMeta),
      );
    } else if (isInserting) {
      context.missing(_sizeBytesMeta);
    }
    if (data.containsKey('stage')) {
      context.handle(
        _stageMeta,
        stage.isAcceptableOrUnknown(data['stage']!, _stageMeta),
      );
    } else if (isInserting) {
      context.missing(_stageMeta);
    }
    if (data.containsKey('visibility')) {
      context.handle(
        _visibilityMeta,
        visibility.isAcceptableOrUnknown(data['visibility']!, _visibilityMeta),
      );
    } else if (isInserting) {
      context.missing(_visibilityMeta);
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('status')) {
      context.handle(
        _statusMeta,
        status.isAcceptableOrUnknown(data['status']!, _statusMeta),
      );
    } else if (isInserting) {
      context.missing(_statusMeta);
    }
    if (data.containsKey('attempts')) {
      context.handle(
        _attemptsMeta,
        attempts.isAcceptableOrUnknown(data['attempts']!, _attemptsMeta),
      );
    }
    if (data.containsKey('url_attempt')) {
      context.handle(
        _urlAttemptMeta,
        urlAttempt.isAcceptableOrUnknown(data['url_attempt']!, _urlAttemptMeta),
      );
    }
    if (data.containsKey('prepared')) {
      context.handle(
        _preparedMeta,
        prepared.isAcceptableOrUnknown(data['prepared']!, _preparedMeta),
      );
    }
    if (data.containsKey('evidence_id')) {
      context.handle(
        _evidenceIdMeta,
        evidenceId.isAcceptableOrUnknown(data['evidence_id']!, _evidenceIdMeta),
      );
    }
    if (data.containsKey('error_code')) {
      context.handle(
        _errorCodeMeta,
        errorCode.isAcceptableOrUnknown(data['error_code']!, _errorCodeMeta),
      );
    }
    if (data.containsKey('error_message')) {
      context.handle(
        _errorMessageMeta,
        errorMessage.isAcceptableOrUnknown(
          data['error_message']!,
          _errorMessageMeta,
        ),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  UploadJobRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return UploadJobRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      identity: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}identity'],
      )!,
      orderId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}order_id'],
      )!,
      path: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}path'],
      )!,
      fileName: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}file_name'],
      )!,
      mimeType: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}mime_type'],
      )!,
      sizeBytes: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}size_bytes'],
      )!,
      stage: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}stage'],
      )!,
      visibility: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}visibility'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}created_at'],
      )!,
      status: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}status'],
      )!,
      attempts: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}attempts'],
      )!,
      urlAttempt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}url_attempt'],
      )!,
      prepared: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}prepared'],
      )!,
      evidenceId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}evidence_id'],
      ),
      errorCode: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}error_code'],
      ),
      errorMessage: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}error_message'],
      ),
    );
  }

  @override
  $UploadJobsTable createAlias(String alias) {
    return $UploadJobsTable(attachedDatabase, alias);
  }
}

class UploadJobRow extends DataClass implements Insertable<UploadJobRow> {
  final String id;
  final String identity;
  final String orderId;
  final String path;
  final String fileName;
  final String mimeType;
  final int sizeBytes;
  final String stage;
  final String visibility;
  final DateTime createdAt;
  final String status;
  final int attempts;
  final int urlAttempt;
  final bool prepared;
  final String? evidenceId;
  final String? errorCode;
  final String? errorMessage;
  const UploadJobRow({
    required this.id,
    required this.identity,
    required this.orderId,
    required this.path,
    required this.fileName,
    required this.mimeType,
    required this.sizeBytes,
    required this.stage,
    required this.visibility,
    required this.createdAt,
    required this.status,
    required this.attempts,
    required this.urlAttempt,
    required this.prepared,
    this.evidenceId,
    this.errorCode,
    this.errorMessage,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['identity'] = Variable<String>(identity);
    map['order_id'] = Variable<String>(orderId);
    map['path'] = Variable<String>(path);
    map['file_name'] = Variable<String>(fileName);
    map['mime_type'] = Variable<String>(mimeType);
    map['size_bytes'] = Variable<int>(sizeBytes);
    map['stage'] = Variable<String>(stage);
    map['visibility'] = Variable<String>(visibility);
    map['created_at'] = Variable<DateTime>(createdAt);
    map['status'] = Variable<String>(status);
    map['attempts'] = Variable<int>(attempts);
    map['url_attempt'] = Variable<int>(urlAttempt);
    map['prepared'] = Variable<bool>(prepared);
    if (!nullToAbsent || evidenceId != null) {
      map['evidence_id'] = Variable<String>(evidenceId);
    }
    if (!nullToAbsent || errorCode != null) {
      map['error_code'] = Variable<String>(errorCode);
    }
    if (!nullToAbsent || errorMessage != null) {
      map['error_message'] = Variable<String>(errorMessage);
    }
    return map;
  }

  UploadJobsCompanion toCompanion(bool nullToAbsent) {
    return UploadJobsCompanion(
      id: Value(id),
      identity: Value(identity),
      orderId: Value(orderId),
      path: Value(path),
      fileName: Value(fileName),
      mimeType: Value(mimeType),
      sizeBytes: Value(sizeBytes),
      stage: Value(stage),
      visibility: Value(visibility),
      createdAt: Value(createdAt),
      status: Value(status),
      attempts: Value(attempts),
      urlAttempt: Value(urlAttempt),
      prepared: Value(prepared),
      evidenceId: evidenceId == null && nullToAbsent
          ? const Value.absent()
          : Value(evidenceId),
      errorCode: errorCode == null && nullToAbsent
          ? const Value.absent()
          : Value(errorCode),
      errorMessage: errorMessage == null && nullToAbsent
          ? const Value.absent()
          : Value(errorMessage),
    );
  }

  factory uploadJobRowFromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return UploadJobRow(
      id: serializer.fromJson<String>(json['id']),
      identity: serializer.fromJson<String>(json['identity']),
      orderId: serializer.fromJson<String>(json['orderId']),
      path: serializer.fromJson<String>(json['path']),
      fileName: serializer.fromJson<String>(json['fileName']),
      mimeType: serializer.fromJson<String>(json['mimeType']),
      sizeBytes: serializer.fromJson<int>(json['sizeBytes']),
      stage: serializer.fromJson<String>(json['stage']),
      visibility: serializer.fromJson<String>(json['visibility']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
      status: serializer.fromJson<String>(json['status']),
      attempts: serializer.fromJson<int>(json['attempts']),
      urlAttempt: serializer.fromJson<int>(json['urlAttempt']),
      prepared: serializer.fromJson<bool>(json['prepared']),
      evidenceId: serializer.fromJson<String?>(json['evidenceId']),
      errorCode: serializer.fromJson<String?>(json['errorCode']),
      errorMessage: serializer.fromJson<String?>(json['errorMessage']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'identity': serializer.toJson<String>(identity),
      'orderId': serializer.toJson<String>(orderId),
      'path': serializer.toJson<String>(path),
      'fileName': serializer.toJson<String>(fileName),
      'mimeType': serializer.toJson<String>(mimeType),
      'sizeBytes': serializer.toJson<int>(sizeBytes),
      'stage': serializer.toJson<String>(stage),
      'visibility': serializer.toJson<String>(visibility),
      'createdAt': serializer.toJson<DateTime>(createdAt),
      'status': serializer.toJson<String>(status),
      'attempts': serializer.toJson<int>(attempts),
      'urlAttempt': serializer.toJson<int>(urlAttempt),
      'prepared': serializer.toJson<bool>(prepared),
      'evidenceId': serializer.toJson<String?>(evidenceId),
      'errorCode': serializer.toJson<String?>(errorCode),
      'errorMessage': serializer.toJson<String?>(errorMessage),
    };
  }

  UploadJobRow copyWith({
    String? id,
    String? identity,
    String? orderId,
    String? path,
    String? fileName,
    String? mimeType,
    int? sizeBytes,
    String? stage,
    String? visibility,
    DateTime? createdAt,
    String? status,
    int? attempts,
    int? urlAttempt,
    bool? prepared,
    Value<String?> evidenceId = const Value.absent(),
    Value<String?> errorCode = const Value.absent(),
    Value<String?> errorMessage = const Value.absent(),
  }) => UploadJobRow(
    id: id ?? this.id,
    identity: identity ?? this.identity,
    orderId: orderId ?? this.orderId,
    path: path ?? this.path,
    fileName: fileName ?? this.fileName,
    mimeType: mimeType ?? this.mimeType,
    sizeBytes: sizeBytes ?? this.sizeBytes,
    stage: stage ?? this.stage,
    visibility: visibility ?? this.visibility,
    createdAt: createdAt ?? this.createdAt,
    status: status ?? this.status,
    attempts: attempts ?? this.attempts,
    urlAttempt: urlAttempt ?? this.urlAttempt,
    prepared: prepared ?? this.prepared,
    evidenceId: evidenceId.present ? evidenceId.value : this.evidenceId,
    errorCode: errorCode.present ? errorCode.value : this.errorCode,
    errorMessage: errorMessage.present ? errorMessage.value : this.errorMessage,
  );
  UploadJobRow copyWithCompanion(UploadJobsCompanion data) {
    return UploadJobRow(
      id: data.id.present ? data.id.value : this.id,
      identity: data.identity.present ? data.identity.value : this.identity,
      orderId: data.orderId.present ? data.orderId.value : this.orderId,
      path: data.path.present ? data.path.value : this.path,
      fileName: data.fileName.present ? data.fileName.value : this.fileName,
      mimeType: data.mimeType.present ? data.mimeType.value : this.mimeType,
      sizeBytes: data.sizeBytes.present ? data.sizeBytes.value : this.sizeBytes,
      stage: data.stage.present ? data.stage.value : this.stage,
      visibility: data.visibility.present
          ? data.visibility.value
          : this.visibility,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      status: data.status.present ? data.status.value : this.status,
      attempts: data.attempts.present ? data.attempts.value : this.attempts,
      urlAttempt: data.urlAttempt.present
          ? data.urlAttempt.value
          : this.urlAttempt,
      prepared: data.prepared.present ? data.prepared.value : this.prepared,
      evidenceId: data.evidenceId.present
          ? data.evidenceId.value
          : this.evidenceId,
      errorCode: data.errorCode.present ? data.errorCode.value : this.errorCode,
      errorMessage: data.errorMessage.present
          ? data.errorMessage.value
          : this.errorMessage,
    );
  }

  @override
  String toString() {
    return (StringBuffer('UploadJobRow(')
          ..write('id: $id, ')
          ..write('identity: $identity, ')
          ..write('orderId: $orderId, ')
          ..write('path: $path, ')
          ..write('fileName: $fileName, ')
          ..write('mimeType: $mimeType, ')
          ..write('sizeBytes: $sizeBytes, ')
          ..write('stage: $stage, ')
          ..write('visibility: $visibility, ')
          ..write('createdAt: $createdAt, ')
          ..write('status: $status, ')
          ..write('attempts: $attempts, ')
          ..write('urlAttempt: $urlAttempt, ')
          ..write('prepared: $prepared, ')
          ..write('evidenceId: $evidenceId, ')
          ..write('errorCode: $errorCode, ')
          ..write('errorMessage: $errorMessage')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    identity,
    orderId,
    path,
    fileName,
    mimeType,
    sizeBytes,
    stage,
    visibility,
    createdAt,
    status,
    attempts,
    urlAttempt,
    prepared,
    evidenceId,
    errorCode,
    errorMessage,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is UploadJobRow &&
          other.id == this.id &&
          other.identity == this.identity &&
          other.orderId == this.orderId &&
          other.path == this.path &&
          other.fileName == this.fileName &&
          other.mimeType == this.mimeType &&
          other.sizeBytes == this.sizeBytes &&
          other.stage == this.stage &&
          other.visibility == this.visibility &&
          other.createdAt == this.createdAt &&
          other.status == this.status &&
          other.attempts == this.attempts &&
          other.urlAttempt == this.urlAttempt &&
          other.prepared == this.prepared &&
          other.evidenceId == this.evidenceId &&
          other.errorCode == this.errorCode &&
          other.errorMessage == this.errorMessage);
}

class UploadJobsCompanion extends UpdateCompanion<UploadJobRow> {
  final Value<String> id;
  final Value<String> identity;
  final Value<String> orderId;
  final Value<String> path;
  final Value<String> fileName;
  final Value<String> mimeType;
  final Value<int> sizeBytes;
  final Value<String> stage;
  final Value<String> visibility;
  final Value<DateTime> createdAt;
  final Value<String> status;
  final Value<int> attempts;
  final Value<int> urlAttempt;
  final Value<bool> prepared;
  final Value<String?> evidenceId;
  final Value<String?> errorCode;
  final Value<String?> errorMessage;
  final Value<int> rowid;
  const UploadJobsCompanion({
    this.id = const Value.absent(),
    this.identity = const Value.absent(),
    this.orderId = const Value.absent(),
    this.path = const Value.absent(),
    this.fileName = const Value.absent(),
    this.mimeType = const Value.absent(),
    this.sizeBytes = const Value.absent(),
    this.stage = const Value.absent(),
    this.visibility = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.status = const Value.absent(),
    this.attempts = const Value.absent(),
    this.urlAttempt = const Value.absent(),
    this.prepared = const Value.absent(),
    this.evidenceId = const Value.absent(),
    this.errorCode = const Value.absent(),
    this.errorMessage = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  UploadJobsCompanion.insert({
    required String id,
    required String identity,
    required String orderId,
    required String path,
    required String fileName,
    required String mimeType,
    required int sizeBytes,
    required String stage,
    required String visibility,
    required DateTime createdAt,
    required String status,
    this.attempts = const Value.absent(),
    this.urlAttempt = const Value.absent(),
    this.prepared = const Value.absent(),
    this.evidenceId = const Value.absent(),
    this.errorCode = const Value.absent(),
    this.errorMessage = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       identity = Value(identity),
       orderId = Value(orderId),
       path = Value(path),
       fileName = Value(fileName),
       mimeType = Value(mimeType),
       sizeBytes = Value(sizeBytes),
       stage = Value(stage),
       visibility = Value(visibility),
       createdAt = Value(createdAt),
       status = Value(status);
  static Insertable<UploadJobRow> custom({
    Expression<String>? id,
    Expression<String>? identity,
    Expression<String>? orderId,
    Expression<String>? path,
    Expression<String>? fileName,
    Expression<String>? mimeType,
    Expression<int>? sizeBytes,
    Expression<String>? stage,
    Expression<String>? visibility,
    Expression<DateTime>? createdAt,
    Expression<String>? status,
    Expression<int>? attempts,
    Expression<int>? urlAttempt,
    Expression<bool>? prepared,
    Expression<String>? evidenceId,
    Expression<String>? errorCode,
    Expression<String>? errorMessage,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (identity != null) 'identity': identity,
      if (orderId != null) 'order_id': orderId,
      if (path != null) 'path': path,
      if (fileName != null) 'file_name': fileName,
      if (mimeType != null) 'mime_type': mimeType,
      if (sizeBytes != null) 'size_bytes': sizeBytes,
      if (stage != null) 'stage': stage,
      if (visibility != null) 'visibility': visibility,
      if (createdAt != null) 'created_at': createdAt,
      if (status != null) 'status': status,
      if (attempts != null) 'attempts': attempts,
      if (urlAttempt != null) 'url_attempt': urlAttempt,
      if (prepared != null) 'prepared': prepared,
      if (evidenceId != null) 'evidence_id': evidenceId,
      if (errorCode != null) 'error_code': errorCode,
      if (errorMessage != null) 'error_message': errorMessage,
      if (rowid != null) 'rowid': rowid,
    });
  }

  UploadJobsCompanion copyWith({
    Value<String>? id,
    Value<String>? identity,
    Value<String>? orderId,
    Value<String>? path,
    Value<String>? fileName,
    Value<String>? mimeType,
    Value<int>? sizeBytes,
    Value<String>? stage,
    Value<String>? visibility,
    Value<DateTime>? createdAt,
    Value<String>? status,
    Value<int>? attempts,
    Value<int>? urlAttempt,
    Value<bool>? prepared,
    Value<String?>? evidenceId,
    Value<String?>? errorCode,
    Value<String?>? errorMessage,
    Value<int>? rowid,
  }) {
    return UploadJobsCompanion(
      id: id ?? this.id,
      identity: identity ?? this.identity,
      orderId: orderId ?? this.orderId,
      path: path ?? this.path,
      fileName: fileName ?? this.fileName,
      mimeType: mimeType ?? this.mimeType,
      sizeBytes: sizeBytes ?? this.sizeBytes,
      stage: stage ?? this.stage,
      visibility: visibility ?? this.visibility,
      createdAt: createdAt ?? this.createdAt,
      status: status ?? this.status,
      attempts: attempts ?? this.attempts,
      urlAttempt: urlAttempt ?? this.urlAttempt,
      prepared: prepared ?? this.prepared,
      evidenceId: evidenceId ?? this.evidenceId,
      errorCode: errorCode ?? this.errorCode,
      errorMessage: errorMessage ?? this.errorMessage,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (identity.present) {
      map['identity'] = Variable<String>(identity.value);
    }
    if (orderId.present) {
      map['order_id'] = Variable<String>(orderId.value);
    }
    if (path.present) {
      map['path'] = Variable<String>(path.value);
    }
    if (fileName.present) {
      map['file_name'] = Variable<String>(fileName.value);
    }
    if (mimeType.present) {
      map['mime_type'] = Variable<String>(mimeType.value);
    }
    if (sizeBytes.present) {
      map['size_bytes'] = Variable<int>(sizeBytes.value);
    }
    if (stage.present) {
      map['stage'] = Variable<String>(stage.value);
    }
    if (visibility.present) {
      map['visibility'] = Variable<String>(visibility.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    if (status.present) {
      map['status'] = Variable<String>(status.value);
    }
    if (attempts.present) {
      map['attempts'] = Variable<int>(attempts.value);
    }
    if (urlAttempt.present) {
      map['url_attempt'] = Variable<int>(urlAttempt.value);
    }
    if (prepared.present) {
      map['prepared'] = Variable<bool>(prepared.value);
    }
    if (evidenceId.present) {
      map['evidence_id'] = Variable<String>(evidenceId.value);
    }
    if (errorCode.present) {
      map['error_code'] = Variable<String>(errorCode.value);
    }
    if (errorMessage.present) {
      map['error_message'] = Variable<String>(errorMessage.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('UploadJobsCompanion(')
          ..write('id: $id, ')
          ..write('identity: $identity, ')
          ..write('orderId: $orderId, ')
          ..write('path: $path, ')
          ..write('fileName: $fileName, ')
          ..write('mimeType: $mimeType, ')
          ..write('sizeBytes: $sizeBytes, ')
          ..write('stage: $stage, ')
          ..write('visibility: $visibility, ')
          ..write('createdAt: $createdAt, ')
          ..write('status: $status, ')
          ..write('attempts: $attempts, ')
          ..write('urlAttempt: $urlAttempt, ')
          ..write('prepared: $prepared, ')
          ..write('evidenceId: $evidenceId, ')
          ..write('errorCode: $errorCode, ')
          ..write('errorMessage: $errorMessage, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $ReceptionDraftsTable extends ReceptionDrafts
    with TableInfo<$ReceptionDraftsTable, ReceptionDraftRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ReceptionDraftsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _identityMeta = const VerificationMeta(
    'identity',
  );
  @override
  late final GeneratedColumn<String> identity = GeneratedColumn<String>(
    'identity',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _orderIdMeta = const VerificationMeta(
    'orderId',
  );
  @override
  late final GeneratedColumn<String> orderId = GeneratedColumn<String>(
    'order_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _draftJsonMeta = const VerificationMeta(
    'draftJson',
  );
  @override
  late final GeneratedColumn<String> draftJson = GeneratedColumn<String>(
    'draft_json',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _baselineJsonMeta = const VerificationMeta(
    'baselineJson',
  );
  @override
  late final GeneratedColumn<String> baselineJson = GeneratedColumn<String>(
    'baseline_json',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _baseVersionMeta = const VerificationMeta(
    'baseVersion',
  );
  @override
  late final GeneratedColumn<int> baseVersion = GeneratedColumn<int>(
    'base_version',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<DateTime> updatedAt = GeneratedColumn<DateTime>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    identity,
    orderId,
    draftJson,
    baselineJson,
    baseVersion,
    updatedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'reception_drafts';
  @override
  VerificationContext validateIntegrity(
    Insertable<ReceptionDraftRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('identity')) {
      context.handle(
        _identityMeta,
        identity.isAcceptableOrUnknown(data['identity']!, _identityMeta),
      );
    } else if (isInserting) {
      context.missing(_identityMeta);
    }
    if (data.containsKey('order_id')) {
      context.handle(
        _orderIdMeta,
        orderId.isAcceptableOrUnknown(data['order_id']!, _orderIdMeta),
      );
    } else if (isInserting) {
      context.missing(_orderIdMeta);
    }
    if (data.containsKey('draft_json')) {
      context.handle(
        _draftJsonMeta,
        draftJson.isAcceptableOrUnknown(data['draft_json']!, _draftJsonMeta),
      );
    } else if (isInserting) {
      context.missing(_draftJsonMeta);
    }
    if (data.containsKey('baseline_json')) {
      context.handle(
        _baselineJsonMeta,
        baselineJson.isAcceptableOrUnknown(
          data['baseline_json']!,
          _baselineJsonMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_baselineJsonMeta);
    }
    if (data.containsKey('base_version')) {
      context.handle(
        _baseVersionMeta,
        baseVersion.isAcceptableOrUnknown(
          data['base_version']!,
          _baseVersionMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_baseVersionMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {identity, orderId};
  @override
  ReceptionDraftRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ReceptionDraftRow(
      identity: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}identity'],
      )!,
      orderId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}order_id'],
      )!,
      draftJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}draft_json'],
      )!,
      baselineJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}baseline_json'],
      )!,
      baseVersion: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}base_version'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}updated_at'],
      )!,
    );
  }

  @override
  $ReceptionDraftsTable createAlias(String alias) {
    return $ReceptionDraftsTable(attachedDatabase, alias);
  }
}

class ReceptionDraftRow extends DataClass
    implements Insertable<ReceptionDraftRow> {
  final String identity;
  final String orderId;
  final String draftJson;
  final String baselineJson;
  final int baseVersion;
  final DateTime updatedAt;
  const ReceptionDraftRow({
    required this.identity,
    required this.orderId,
    required this.draftJson,
    required this.baselineJson,
    required this.baseVersion,
    required this.updatedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['identity'] = Variable<String>(identity);
    map['order_id'] = Variable<String>(orderId);
    map['draft_json'] = Variable<String>(draftJson);
    map['baseline_json'] = Variable<String>(baselineJson);
    map['base_version'] = Variable<int>(baseVersion);
    map['updated_at'] = Variable<DateTime>(updatedAt);
    return map;
  }

  ReceptionDraftsCompanion toCompanion(bool nullToAbsent) {
    return ReceptionDraftsCompanion(
      identity: Value(identity),
      orderId: Value(orderId),
      draftJson: Value(draftJson),
      baselineJson: Value(baselineJson),
      baseVersion: Value(baseVersion),
      updatedAt: Value(updatedAt),
    );
  }

  factory receptionDraftRowFromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ReceptionDraftRow(
      identity: serializer.fromJson<String>(json['identity']),
      orderId: serializer.fromJson<String>(json['orderId']),
      draftJson: serializer.fromJson<String>(json['draftJson']),
      baselineJson: serializer.fromJson<String>(json['baselineJson']),
      baseVersion: serializer.fromJson<int>(json['baseVersion']),
      updatedAt: serializer.fromJson<DateTime>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'identity': serializer.toJson<String>(identity),
      'orderId': serializer.toJson<String>(orderId),
      'draftJson': serializer.toJson<String>(draftJson),
      'baselineJson': serializer.toJson<String>(baselineJson),
      'baseVersion': serializer.toJson<int>(baseVersion),
      'updatedAt': serializer.toJson<DateTime>(updatedAt),
    };
  }

  ReceptionDraftRow copyWith({
    String? identity,
    String? orderId,
    String? draftJson,
    String? baselineJson,
    int? baseVersion,
    DateTime? updatedAt,
  }) => ReceptionDraftRow(
    identity: identity ?? this.identity,
    orderId: orderId ?? this.orderId,
    draftJson: draftJson ?? this.draftJson,
    baselineJson: baselineJson ?? this.baselineJson,
    baseVersion: baseVersion ?? this.baseVersion,
    updatedAt: updatedAt ?? this.updatedAt,
  );
  ReceptionDraftRow copyWithCompanion(ReceptionDraftsCompanion data) {
    return ReceptionDraftRow(
      identity: data.identity.present ? data.identity.value : this.identity,
      orderId: data.orderId.present ? data.orderId.value : this.orderId,
      draftJson: data.draftJson.present ? data.draftJson.value : this.draftJson,
      baselineJson: data.baselineJson.present
          ? data.baselineJson.value
          : this.baselineJson,
      baseVersion: data.baseVersion.present
          ? data.baseVersion.value
          : this.baseVersion,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ReceptionDraftRow(')
          ..write('identity: $identity, ')
          ..write('orderId: $orderId, ')
          ..write('draftJson: $draftJson, ')
          ..write('baselineJson: $baselineJson, ')
          ..write('baseVersion: $baseVersion, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    identity,
    orderId,
    draftJson,
    baselineJson,
    baseVersion,
    updatedAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ReceptionDraftRow &&
          other.identity == this.identity &&
          other.orderId == this.orderId &&
          other.draftJson == this.draftJson &&
          other.baselineJson == this.baselineJson &&
          other.baseVersion == this.baseVersion &&
          other.updatedAt == this.updatedAt);
}

class ReceptionDraftsCompanion extends UpdateCompanion<ReceptionDraftRow> {
  final Value<String> identity;
  final Value<String> orderId;
  final Value<String> draftJson;
  final Value<String> baselineJson;
  final Value<int> baseVersion;
  final Value<DateTime> updatedAt;
  final Value<int> rowid;
  const ReceptionDraftsCompanion({
    this.identity = const Value.absent(),
    this.orderId = const Value.absent(),
    this.draftJson = const Value.absent(),
    this.baselineJson = const Value.absent(),
    this.baseVersion = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  ReceptionDraftsCompanion.insert({
    required String identity,
    required String orderId,
    required String draftJson,
    required String baselineJson,
    required int baseVersion,
    required DateTime updatedAt,
    this.rowid = const Value.absent(),
  }) : identity = Value(identity),
       orderId = Value(orderId),
       draftJson = Value(draftJson),
       baselineJson = Value(baselineJson),
       baseVersion = Value(baseVersion),
       updatedAt = Value(updatedAt);
  static Insertable<ReceptionDraftRow> custom({
    Expression<String>? identity,
    Expression<String>? orderId,
    Expression<String>? draftJson,
    Expression<String>? baselineJson,
    Expression<int>? baseVersion,
    Expression<DateTime>? updatedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (identity != null) 'identity': identity,
      if (orderId != null) 'order_id': orderId,
      if (draftJson != null) 'draft_json': draftJson,
      if (baselineJson != null) 'baseline_json': baselineJson,
      if (baseVersion != null) 'base_version': baseVersion,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  ReceptionDraftsCompanion copyWith({
    Value<String>? identity,
    Value<String>? orderId,
    Value<String>? draftJson,
    Value<String>? baselineJson,
    Value<int>? baseVersion,
    Value<DateTime>? updatedAt,
    Value<int>? rowid,
  }) {
    return ReceptionDraftsCompanion(
      identity: identity ?? this.identity,
      orderId: orderId ?? this.orderId,
      draftJson: draftJson ?? this.draftJson,
      baselineJson: baselineJson ?? this.baselineJson,
      baseVersion: baseVersion ?? this.baseVersion,
      updatedAt: updatedAt ?? this.updatedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (identity.present) {
      map['identity'] = Variable<String>(identity.value);
    }
    if (orderId.present) {
      map['order_id'] = Variable<String>(orderId.value);
    }
    if (draftJson.present) {
      map['draft_json'] = Variable<String>(draftJson.value);
    }
    if (baselineJson.present) {
      map['baseline_json'] = Variable<String>(baselineJson.value);
    }
    if (baseVersion.present) {
      map['base_version'] = Variable<int>(baseVersion.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<DateTime>(updatedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ReceptionDraftsCompanion(')
          ..write('identity: $identity, ')
          ..write('orderId: $orderId, ')
          ..write('draftJson: $draftJson, ')
          ..write('baselineJson: $baselineJson, ')
          ..write('baseVersion: $baseVersion, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

abstract class _$AppDatabase extends GeneratedDatabase {
  _$AppDatabase(QueryExecutor e) : super(e);
  $AppDatabaseManager get managers => $AppDatabaseManager(this);
  late final $UploadJobsTable uploadJobs = $UploadJobsTable(this);
  late final $ReceptionDraftsTable receptionDrafts = $ReceptionDraftsTable(
    this,
  );
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
    uploadJobs,
    receptionDrafts,
  ];
}

typedef $$UploadJobsTableCreateCompanionBuilder = UploadJobsCompanion Function({
  required String id,
  required String identity,
  required String orderId,
  required String path,
  required String fileName,
  required String mimeType,
  required int sizeBytes,
  required String stage,
  required String visibility,
  required DateTime createdAt,
  required String status,
  Value<int> attempts,
  Value<int> urlAttempt,
  Value<bool> prepared,
  Value<String?> evidenceId,
  Value<String?> errorCode,
  Value<String?> errorMessage,
  Value<int> rowid,
});
typedef $$UploadJobsTableUpdateCompanionBuilder = UploadJobsCompanion Function({
  Value<String> id,
  Value<String> identity,
  Value<String> orderId,
  Value<String> path,
  Value<String> fileName,
  Value<String> mimeType,
  Value<int> sizeBytes,
  Value<String> stage,
  Value<String> visibility,
  Value<DateTime> createdAt,
  Value<String> status,
  Value<int> attempts,
  Value<int> urlAttempt,
  Value<bool> prepared,
  Value<String?> evidenceId,
  Value<String?> errorCode,
  Value<String?> errorMessage,
  Value<int> rowid,
});

class $$UploadJobsTableFilterComposer
    extends Composer<_$AppDatabase, $UploadJobsTable> {
  $$UploadJobsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get identity => $composableBuilder(
    column: $table.identity,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get orderId => $composableBuilder(
    column: $table.orderId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get path => $composableBuilder(
    column: $table.path,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get fileName => $composableBuilder(
    column: $table.fileName,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get mimeType => $composableBuilder(
    column: $table.mimeType,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get sizeBytes => $composableBuilder(
    column: $table.sizeBytes,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get stage => $composableBuilder(
    column: $table.stage,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get visibility => $composableBuilder(
    column: $table.visibility,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get attempts => $composableBuilder(
    column: $table.attempts,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get urlAttempt => $composableBuilder(
    column: $table.urlAttempt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get prepared => $composableBuilder(
    column: $table.prepared,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get evidenceId => $composableBuilder(
    column: $table.evidenceId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get errorCode => $composableBuilder(
    column: $table.errorCode,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get errorMessage => $composableBuilder(
    column: $table.errorMessage,
    builder: (column) => ColumnFilters(column),
  );
}

class $$UploadJobsTableOrderingComposer
    extends Composer<_$AppDatabase, $UploadJobsTable> {
  $$UploadJobsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get identity => $composableBuilder(
    column: $table.identity,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get orderId => $composableBuilder(
    column: $table.orderId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get path => $composableBuilder(
    column: $table.path,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get fileName => $composableBuilder(
    column: $table.fileName,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get mimeType => $composableBuilder(
    column: $table.mimeType,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get sizeBytes => $composableBuilder(
    column: $table.sizeBytes,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get stage => $composableBuilder(
    column: $table.stage,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get visibility => $composableBuilder(
    column: $table.visibility,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get attempts => $composableBuilder(
    column: $table.attempts,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get urlAttempt => $composableBuilder(
    column: $table.urlAttempt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get prepared => $composableBuilder(
    column: $table.prepared,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get evidenceId => $composableBuilder(
    column: $table.evidenceId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get errorCode => $composableBuilder(
    column: $table.errorCode,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get errorMessage => $composableBuilder(
    column: $table.errorMessage,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$UploadJobsTableAnnotationComposer
    extends Composer<_$AppDatabase, $UploadJobsTable> {
  $$UploadJobsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get identity =>
      $composableBuilder(column: $table.identity, builder: (column) => column);

  GeneratedColumn<String> get orderId =>
      $composableBuilder(column: $table.orderId, builder: (column) => column);

  GeneratedColumn<String> get path =>
      $composableBuilder(column: $table.path, builder: (column) => column);

  GeneratedColumn<String> get fileName =>
      $composableBuilder(column: $table.fileName, builder: (column) => column);

  GeneratedColumn<String> get mimeType =>
      $composableBuilder(column: $table.mimeType, builder: (column) => column);

  GeneratedColumn<int> get sizeBytes =>
      $composableBuilder(column: $table.sizeBytes, builder: (column) => column);

  GeneratedColumn<String> get stage =>
      $composableBuilder(column: $table.stage, builder: (column) => column);

  GeneratedColumn<String> get visibility => $composableBuilder(
    column: $table.visibility,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<String> get status =>
      $composableBuilder(column: $table.status, builder: (column) => column);

  GeneratedColumn<int> get attempts =>
      $composableBuilder(column: $table.attempts, builder: (column) => column);

  GeneratedColumn<int> get urlAttempt => $composableBuilder(
    column: $table.urlAttempt,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get prepared =>
      $composableBuilder(column: $table.prepared, builder: (column) => column);

  GeneratedColumn<String> get evidenceId => $composableBuilder(
    column: $table.evidenceId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get errorCode =>
      $composableBuilder(column: $table.errorCode, builder: (column) => column);

  GeneratedColumn<String> get errorMessage => $composableBuilder(
    column: $table.errorMessage,
    builder: (column) => column,
  );
}

class $$UploadJobsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $UploadJobsTable,
          UploadJobRow,
          $$UploadJobsTableFilterComposer,
          $$UploadJobsTableOrderingComposer,
          $$UploadJobsTableAnnotationComposer,
          $$UploadJobsTableCreateCompanionBuilder,
          $$UploadJobsTableUpdateCompanionBuilder,
          (
            UploadJobRow,
            BaseReferences<_$AppDatabase, $UploadJobsTable, UploadJobRow>,
          ),
          UploadJobRow,
          PrefetchHooks Function()
        > {
  $$UploadJobsTableTableManager(_$AppDatabase db, $UploadJobsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$UploadJobsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$UploadJobsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$UploadJobsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> identity = const Value.absent(),
                Value<String> orderId = const Value.absent(),
                Value<String> path = const Value.absent(),
                Value<String> fileName = const Value.absent(),
                Value<String> mimeType = const Value.absent(),
                Value<int> sizeBytes = const Value.absent(),
                Value<String> stage = const Value.absent(),
                Value<String> visibility = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<String> status = const Value.absent(),
                Value<int> attempts = const Value.absent(),
                Value<int> urlAttempt = const Value.absent(),
                Value<bool> prepared = const Value.absent(),
                Value<String?> evidenceId = const Value.absent(),
                Value<String?> errorCode = const Value.absent(),
                Value<String?> errorMessage = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => UploadJobsCompanion(
                id: id,
                identity: identity,
                orderId: orderId,
                path: path,
                fileName: fileName,
                mimeType: mimeType,
                sizeBytes: sizeBytes,
                stage: stage,
                visibility: visibility,
                createdAt: createdAt,
                status: status,
                attempts: attempts,
                urlAttempt: urlAttempt,
                prepared: prepared,
                evidenceId: evidenceId,
                errorCode: errorCode,
                errorMessage: errorMessage,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String identity,
                required String orderId,
                required String path,
                required String fileName,
                required String mimeType,
                required int sizeBytes,
                required String stage,
                required String visibility,
                required DateTime createdAt,
                required String status,
                Value<int> attempts = const Value.absent(),
                Value<int> urlAttempt = const Value.absent(),
                Value<bool> prepared = const Value.absent(),
                Value<String?> evidenceId = const Value.absent(),
                Value<String?> errorCode = const Value.absent(),
                Value<String?> errorMessage = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => UploadJobsCompanion.insert(
                id: id,
                identity: identity,
                orderId: orderId,
                path: path,
                fileName: fileName,
                mimeType: mimeType,
                sizeBytes: sizeBytes,
                stage: stage,
                visibility: visibility,
                createdAt: createdAt,
                status: status,
                attempts: attempts,
                urlAttempt: urlAttempt,
                prepared: prepared,
                evidenceId: evidenceId,
                errorCode: errorCode,
                errorMessage: errorMessage,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$UploadJobsTable, UploadJobRow>(table),
                  BaseReferences<_$AppDatabase, $UploadJobsTable, UploadJobRow>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$UploadJobsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $UploadJobsTable,
      UploadJobRow,
      $$UploadJobsTableFilterComposer,
      $$UploadJobsTableOrderingComposer,
      $$UploadJobsTableAnnotationComposer,
      $$UploadJobsTableCreateCompanionBuilder,
      $$UploadJobsTableUpdateCompanionBuilder,
      (
        UploadJobRow,
        BaseReferences<_$AppDatabase, $UploadJobsTable, UploadJobRow>,
      ),
      UploadJobRow,
      PrefetchHooks Function()
    >;
typedef $$ReceptionDraftsTableCreateCompanionBuilder =
    ReceptionDraftsCompanion Function({
      required String identity,
      required String orderId,
      required String draftJson,
      required String baselineJson,
      required int baseVersion,
      required DateTime updatedAt,
      Value<int> rowid,
    });
typedef $$ReceptionDraftsTableUpdateCompanionBuilder =
    ReceptionDraftsCompanion Function({
      Value<String> identity,
      Value<String> orderId,
      Value<String> draftJson,
      Value<String> baselineJson,
      Value<int> baseVersion,
      Value<DateTime> updatedAt,
      Value<int> rowid,
    });

class $$ReceptionDraftsTableFilterComposer
    extends Composer<_$AppDatabase, $ReceptionDraftsTable> {
  $$ReceptionDraftsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get identity => $composableBuilder(
    column: $table.identity,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get orderId => $composableBuilder(
    column: $table.orderId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get draftJson => $composableBuilder(
    column: $table.draftJson,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get baselineJson => $composableBuilder(
    column: $table.baselineJson,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get baseVersion => $composableBuilder(
    column: $table.baseVersion,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$ReceptionDraftsTableOrderingComposer
    extends Composer<_$AppDatabase, $ReceptionDraftsTable> {
  $$ReceptionDraftsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get identity => $composableBuilder(
    column: $table.identity,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get orderId => $composableBuilder(
    column: $table.orderId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get draftJson => $composableBuilder(
    column: $table.draftJson,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get baselineJson => $composableBuilder(
    column: $table.baselineJson,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get baseVersion => $composableBuilder(
    column: $table.baseVersion,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$ReceptionDraftsTableAnnotationComposer
    extends Composer<_$AppDatabase, $ReceptionDraftsTable> {
  $$ReceptionDraftsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get identity =>
      $composableBuilder(column: $table.identity, builder: (column) => column);

  GeneratedColumn<String> get orderId =>
      $composableBuilder(column: $table.orderId, builder: (column) => column);

  GeneratedColumn<String> get draftJson =>
      $composableBuilder(column: $table.draftJson, builder: (column) => column);

  GeneratedColumn<String> get baselineJson => $composableBuilder(
    column: $table.baselineJson,
    builder: (column) => column,
  );

  GeneratedColumn<int> get baseVersion => $composableBuilder(
    column: $table.baseVersion,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);
}

class $$ReceptionDraftsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $ReceptionDraftsTable,
          ReceptionDraftRow,
          $$ReceptionDraftsTableFilterComposer,
          $$ReceptionDraftsTableOrderingComposer,
          $$ReceptionDraftsTableAnnotationComposer,
          $$ReceptionDraftsTableCreateCompanionBuilder,
          $$ReceptionDraftsTableUpdateCompanionBuilder,
          (
            ReceptionDraftRow,
            BaseReferences<
              _$AppDatabase,
              $ReceptionDraftsTable,
              ReceptionDraftRow
            >,
          ),
          ReceptionDraftRow,
          PrefetchHooks Function()
        > {
  $$ReceptionDraftsTableTableManager(
    _$AppDatabase db,
    $ReceptionDraftsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ReceptionDraftsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ReceptionDraftsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$ReceptionDraftsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> identity = const Value.absent(),
                Value<String> orderId = const Value.absent(),
                Value<String> draftJson = const Value.absent(),
                Value<String> baselineJson = const Value.absent(),
                Value<int> baseVersion = const Value.absent(),
                Value<DateTime> updatedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ReceptionDraftsCompanion(
                identity: identity,
                orderId: orderId,
                draftJson: draftJson,
                baselineJson: baselineJson,
                baseVersion: baseVersion,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String identity,
                required String orderId,
                required String draftJson,
                required String baselineJson,
                required int baseVersion,
                required DateTime updatedAt,
                Value<int> rowid = const Value.absent(),
              }) => ReceptionDraftsCompanion.insert(
                identity: identity,
                orderId: orderId,
                draftJson: draftJson,
                baselineJson: baselineJson,
                baseVersion: baseVersion,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$ReceptionDraftsTable, ReceptionDraftRow>(table),
                  BaseReferences<
                    _$AppDatabase,
                    $ReceptionDraftsTable,
                    ReceptionDraftRow
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$ReceptionDraftsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $ReceptionDraftsTable,
      ReceptionDraftRow,
      $$ReceptionDraftsTableFilterComposer,
      $$ReceptionDraftsTableOrderingComposer,
      $$ReceptionDraftsTableAnnotationComposer,
      $$ReceptionDraftsTableCreateCompanionBuilder,
      $$ReceptionDraftsTableUpdateCompanionBuilder,
      (
        ReceptionDraftRow,
        BaseReferences<_$AppDatabase, $ReceptionDraftsTable, ReceptionDraftRow>,
      ),
      ReceptionDraftRow,
      PrefetchHooks Function()
    >;

class $AppDatabaseManager {
  final _$AppDatabase _db;
  $AppDatabaseManager(this._db);
  $$UploadJobsTableTableManager get uploadJobs =>
      $$UploadJobsTableTableManager(_db, _db.uploadJobs);
  $$ReceptionDraftsTableTableManager get receptionDrafts =>
      $$ReceptionDraftsTableTableManager(_db, _db.receptionDrafts);
}
