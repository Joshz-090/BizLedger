import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class NativeSmsItem {
  const NativeSmsItem({
    required this.sender,
    required this.body,
    required this.receivedAt,
    this.providerCode,
  });

  final String sender;
  final String body;
  final DateTime receivedAt;
  final String? providerCode;

  factory NativeSmsItem.fromMap(Map<dynamic, dynamic> map) {
    final ms = (map['received_at_ms'] as num?)?.toInt() ??
        DateTime.now().millisecondsSinceEpoch;
    return NativeSmsItem(
      sender: (map['sender'] ?? 'SMS').toString(),
      body: (map['body'] ?? '').toString(),
      receivedAt: DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true),
      providerCode: map['provider_code']?.toString(),
    );
  }

  Map<String, dynamic> toSyncPayload() => {
    'sender_label': sender,
    'message_text': body,
    'received_at': receivedAt.toIso8601String(),
  };
}

class SmsNativeBridge {
  static const MethodChannel _method = MethodChannel(
    'com.bizledger.bizledger/sms_native',
  );
  static const EventChannel _events = EventChannel(
    'com.bizledger.bizledger/sms_events',
  );

  bool get isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Stream<NativeSmsItem> get incomingStream {
    if (!isAndroid) return const Stream.empty();
    return _events
        .receiveBroadcastStream()
        .where((e) => e is Map)
        .map((e) => NativeSmsItem.fromMap(e as Map));
  }

  Future<bool> hasSmsPermissions() async {
    if (!isAndroid) return false;
    try {
      return await _method.invokeMethod<bool>('hasSmsPermissions') ?? false;
    } on MissingPluginException {
      return false;
    }
  }

  Future<bool> requestSmsPermissions() async {
    if (!isAndroid) return false;
    try {
      return await _method.invokeMethod<bool>('requestSmsPermissions') ?? false;
    } on MissingPluginException {
      return false;
    }
  }

  Future<void> configureWatcher({
    required bool enabled,
    required List<String> providers,
  }) async {
    if (!isAndroid) return;
    try {
      await _method.invokeMethod<void>('configureWatcher', {
        'enabled': enabled,
        'providers': providers,
      });
    } on MissingPluginException {
      // Desktop/test environments don't register the Android channel.
    }
  }

  Future<List<NativeSmsItem>> drainPendingMessages() async {
    if (!isAndroid) return const [];
    try {
      final raw = await _method.invokeMethod<List<dynamic>>(
        'drainPendingMessages',
      );
      return (raw ?? const [])
          .whereType<Map>()
          .map(NativeSmsItem.fromMap)
          .toList();
    } on MissingPluginException {
      return const [];
    }
  }

  Future<List<NativeSmsItem>> scanInbox({
    required List<String> providers,
    required int sinceMs,
    int limit = 40,
  }) async {
    if (!isAndroid) return const [];
    try {
      final raw = await _method.invokeMethod<List<dynamic>>('scanInbox', {
        'providers': providers,
        'sinceMs': sinceMs,
        'limit': limit,
      });
      return (raw ?? const [])
          .whereType<Map>()
          .map(NativeSmsItem.fromMap)
          .toList();
    } on MissingPluginException {
      return const [];
    } on PlatformException {
      return const [];
    }
  }
}
