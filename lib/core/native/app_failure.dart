import 'package:flutter/services.dart';

/// Error dari native, dengan pesan yang siap ditampilkan ke user.
class AppFailure implements Exception {
  const AppFailure(this.code, this.message);

  final String code;
  final String message;

  bool get isCancelled => code == 'CANCELLED';
  bool get isFirebaseMissing => code == 'FIREBASE_NOT_CONFIGURED';
  bool get needsPermission => code == 'PERMISSION_REQUIRED';

  factory AppFailure.from(Object error) {
    if (error is AppFailure) return error;
    if (error is PlatformException) {
      return AppFailure(error.code, error.message ?? error.code);
    }
    return AppFailure('UNKNOWN', error.toString());
  }

  @override
  String toString() => message;
}
