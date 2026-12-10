import 'package:flutter/material.dart';

import '../core/native/app_failure.dart';

/// Jalankan aksi native dan tampilkan error sebagai SnackBar.
Future<T?> runAction<T>(BuildContext context, Future<T> Function() action, {String? success}) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    final result = await action();
    if (success != null) messenger.showSnackBar(SnackBar(content: Text(success)));
    return result;
  } catch (e) {
    final failure = AppFailure.from(e);
    if (!failure.isCancelled) messenger.showSnackBar(SnackBar(content: Text(failure.message)));
    return null;
  }
}

/// Pesan singkat di bawah layar.
void showMessage(BuildContext context, String message) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message), duration: const Duration(seconds: 2)));

/// Pesan galat.
void showError(BuildContext context, String message) => showMessage(context, message);
