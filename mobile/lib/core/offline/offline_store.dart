import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// Explicit lifecycle states for offline-capable operations (never faking server confirmation).
enum OfflineSyncStatus {
  localDraft('local_draft'),
  pendingSync('pending_sync'),
  synced('synced'),
  failed('failed'),
  conflict('conflict');

  const OfflineSyncStatus(this.value);
  final String value;

  static OfflineSyncStatus fromValue(String raw) {
    return OfflineSyncStatus.values.firstWhere(
      (e) => e.value == raw,
      orElse: () => OfflineSyncStatus.pendingSync,
    );
  }
}

class OfflineQueuedOperation {
  const OfflineQueuedOperation({
    required this.id,
    required this.businessId,
    required this.operationType,
    required this.title,
    required this.payloadJson,
    required this.idempotencyKey,
    required this.status,
    this.errorMessage,
    this.serverRecordId,
    required this.retryCount,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String businessId;
  final String operationType;
  final String title;
  final String payloadJson;
  final String idempotencyKey;
  final OfflineSyncStatus status;
  final String? errorMessage;
  final String? serverRecordId;
  final int retryCount;
  final DateTime createdAt;
  final DateTime updatedAt;

  Map<String, dynamic> get payload =>
      jsonDecode(payloadJson) as Map<String, dynamic>;

  OfflineQueuedOperation copyWith({
    OfflineSyncStatus? status,
    String? errorMessage,
    bool clearError = false,
    String? serverRecordId,
    int? retryCount,
    DateTime? updatedAt,
  }) {
    return OfflineQueuedOperation(
      id: id,
      businessId: businessId,
      operationType: operationType,
      title: title,
      payloadJson: payloadJson,
      idempotencyKey: idempotencyKey,
      status: status ?? this.status,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      serverRecordId: serverRecordId ?? this.serverRecordId,
      retryCount: retryCount ?? this.retryCount,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toRow() => {
    'id': id,
    'business_id': businessId,
    'operation_type': operationType,
    'title': title,
    'payload_json': payloadJson,
    'idempotency_key': idempotencyKey,
    'status': status.value,
    'error_message': errorMessage,
    'server_record_id': serverRecordId,
    'retry_count': retryCount,
    'created_at': createdAt.toIso8601String(),
    'updated_at': updatedAt.toIso8601String(),
  };

  factory OfflineQueuedOperation.fromRow(Map<String, dynamic> row) {
    return OfflineQueuedOperation(
      id: row['id'] as String,
      businessId: row['business_id'] as String,
      operationType: row['operation_type'] as String,
      title: row['title'] as String,
      payloadJson: row['payload_json'] as String,
      idempotencyKey: row['idempotency_key'] as String,
      status: OfflineSyncStatus.fromValue(row['status'] as String),
      errorMessage: row['error_message'] as String?,
      serverRecordId: row['server_record_id'] as String?,
      retryCount: (row['retry_count'] as num?)?.toInt() ?? 0,
      createdAt: DateTime.parse(row['created_at'] as String),
      updatedAt: DateTime.parse(row['updated_at'] as String),
    );
  }
}

class CachedCatalogSnapshot {
  const CachedCatalogSnapshot({
    required this.businessId,
    required this.key,
    required this.payloadJson,
    required this.syncedAt,
  });

  final String businessId;
  final String key;
  final String payloadJson;
  final DateTime syncedAt;
}

/// Persistent offline storage abstraction backed by SQLite (Android/iOS) or in-memory store (desktop/tests).
abstract class OfflineStore {
  Future<void> saveSnapshot(
    String businessId,
    String key,
    String payloadJson,
  );
  Future<CachedCatalogSnapshot?> readSnapshot(String businessId, String key);
  Future<void> upsertOperation(OfflineQueuedOperation op);
  Future<List<OfflineQueuedOperation>> listOperations(String businessId);
  Future<void> deleteOperation(String businessId, String id);
}

class SqfliteOfflineStore implements OfflineStore {
  Database? _db;

  Future<Database> _open() async {
    if (_db != null) return _db!;
    final dir = await getDatabasesPath();
    final dbPath = p.join(dir, 'bizledger_offline.db');
    _db = await openDatabase(
      dbPath,
      version: 1,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE offline_snapshots (
            business_id TEXT NOT NULL,
            cache_key TEXT NOT NULL,
            payload_json TEXT NOT NULL,
            synced_at TEXT NOT NULL,
            PRIMARY KEY (business_id, cache_key)
          )
        ''');
        await db.execute('''
          CREATE TABLE offline_operations (
            id TEXT PRIMARY KEY,
            business_id TEXT NOT NULL,
            operation_type TEXT NOT NULL,
            title TEXT NOT NULL,
            payload_json TEXT NOT NULL,
            idempotency_key TEXT NOT NULL,
            status TEXT NOT NULL,
            error_message TEXT,
            server_record_id TEXT,
            retry_count INTEGER NOT NULL DEFAULT 0,
            created_at TEXT NOT NULL,
            updated_at TEXT NOT NULL
          )
        ''');
      },
    );
    return _db!;
  }

  @override
  Future<void> saveSnapshot(
    String businessId,
    String key,
    String payloadJson,
  ) async {
    final db = await _open();
    await db.insert(
      'offline_snapshots',
      {
        'business_id': businessId,
        'cache_key': key,
        'payload_json': payloadJson,
        'synced_at': DateTime.now().toUtc().toIso8601String(),
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  @override
  Future<CachedCatalogSnapshot?> readSnapshot(
    String businessId,
    String key,
  ) async {
    final db = await _open();
    final rows = await db.query(
      'offline_snapshots',
      where: 'business_id = ? AND cache_key = ?',
      whereArgs: [businessId, key],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    final r = rows.first;
    return CachedCatalogSnapshot(
      businessId: r['business_id'] as String,
      key: r['cache_key'] as String,
      payloadJson: r['payload_json'] as String,
      syncedAt: DateTime.parse(r['synced_at'] as String),
    );
  }

  @override
  Future<void> upsertOperation(OfflineQueuedOperation op) async {
    final db = await _open();
    await db.insert(
      'offline_operations',
      op.toRow(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  @override
  Future<List<OfflineQueuedOperation>> listOperations(String businessId) async {
    final db = await _open();
    final rows = await db.query(
      'offline_operations',
      where: 'business_id = ?',
      whereArgs: [businessId],
      orderBy: 'created_at DESC',
    );
    return rows.map(OfflineQueuedOperation.fromRow).toList();
  }

  @override
  Future<void> deleteOperation(String businessId, String id) async {
    final db = await _open();
    await db.delete(
      'offline_operations',
      where: 'business_id = ? AND id = ?',
      whereArgs: [businessId, id],
    );
  }
}

class InMemoryOfflineStore implements OfflineStore {
  final Map<String, CachedCatalogSnapshot> _snapshots = {};
  final Map<String, OfflineQueuedOperation> _ops = {};

  @override
  Future<void> saveSnapshot(
    String businessId,
    String key,
    String payloadJson,
  ) async {
    _snapshots['$businessId::$key'] = CachedCatalogSnapshot(
      businessId: businessId,
      key: key,
      payloadJson: payloadJson,
      syncedAt: DateTime.now().toUtc(),
    );
  }

  @override
  Future<CachedCatalogSnapshot?> readSnapshot(
    String businessId,
    String key,
  ) async =>
      _snapshots['$businessId::$key'];

  @override
  Future<void> upsertOperation(OfflineQueuedOperation op) async {
    _ops[op.id] = op;
  }

  @override
  Future<List<OfflineQueuedOperation>> listOperations(String businessId) async {
    final list =
        _ops.values.where((o) => o.businessId == businessId).toList();
    list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return list;
  }

  @override
  Future<void> deleteOperation(String businessId, String id) async {
    _ops.remove(id);
  }
}

final offlineStoreProvider = Provider<OfflineStore>((ref) {
  if (!kIsWeb && (Platform.isAndroid || Platform.isIOS)) {
    return SqfliteOfflineStore();
  }
  return InMemoryOfflineStore();
});
