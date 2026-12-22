import 'package:flutter/foundation.dart';

class AppConfig {
  AppConfig._();

  /// Override per build: flutter run --dart-define=API_URL=https://api.example.com/api/v1/app
  /// Defaults: the Android emulator reaches the host machine at 10.0.2.2; web and iOS use localhost.
  static String get apiUrl {
    const fromEnv = String.fromEnvironment('API_URL');
    if (fromEnv.isNotEmpty) return fromEnv;
    final host = !kIsWeb && defaultTargetPlatform == TargetPlatform.android ? '10.0.2.2' : 'localhost';
    return 'http://$host:4000/api/v1/app';
  }
}
