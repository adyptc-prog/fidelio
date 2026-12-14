import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';

import '../../domain/services/birthday_sms.dart';

/// Talks to the native birthday SMS bot (Android only). Every call is
/// best-effort: elsewhere, or if the native side fails, it does nothing.
class BirthdaySmsService {
  static const _channel = MethodChannel('fidelio/birthday_sms');

  bool get _supported => Platform.isAndroid;

  /// Hands the bot the current settings and recipients; it re-arms its
  /// daily alarm and sends right away anything due today.
  Future<void> sync(Map<String, Object?> config) async {
    if (!_supported) {
      return;
    }
    try {
      await _channel.invokeMethod<void>('sync', {'config': jsonEncode(config)});
    } on Object {
      // The bot keeps its last settings; the next sync will catch up.
    }
  }

  /// The last attempt per customer id.
  Future<Map<String, BirthdaySmsLogEntry>> sentLog() async {
    if (!_supported) {
      return const {};
    }
    try {
      final raw = await _channel.invokeMethod<String>('sentLog');
      final decoded = jsonDecode(raw ?? '{}') as Map<String, Object?>;
      final entries = <String, BirthdaySmsLogEntry>{};
      decoded.forEach((customerId, value) {
        if (value is! Map) {
          return;
        }
        final date = DateTime.tryParse(value['date'] as String? ?? '');
        if (date == null) {
          return;
        }
        entries[customerId] = BirthdaySmsLogEntry(
          date: date,
          status: value['status'] as String? ?? '',
          error: value['error'] as String?,
        );
      });
      return entries;
    } on Object {
      return const {};
    }
  }

  Future<bool> hasSmsPermission() => _bool('hasSmsPermission');

  /// Shows the system request; true when granted.
  Future<bool> requestSmsPermission() => _bool('requestSmsPermission');

  /// Xiaomi "Autostart": allowed, denied, unknown, or notApplicable.
  Future<String> autostartState() async {
    if (!_supported) {
      return 'notApplicable';
    }
    try {
      return await _channel.invokeMethod<String>('autostartState') ?? 'unknown';
    } on Object {
      return 'unknown';
    }
  }

  Future<void> openAutostartSettings() async {
    if (!_supported) {
      return;
    }
    try {
      await _channel.invokeMethod<bool>('openAutostartSettings');
    } on Object {
      // Nothing more we can do; the screen explains where to find it.
    }
  }

  Future<bool> _bool(String method) async {
    if (!_supported) {
      return false;
    }
    try {
      return await _channel.invokeMethod<bool>(method) ?? false;
    } on Object {
      return false;
    }
  }
}
