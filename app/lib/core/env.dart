import 'package:flutter/foundation.dart';

class Env {
  const Env._();

  static const String supabaseUrl = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'http://127.0.0.1:54321',
  );

  static const String supabaseAnonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
    defaultValue: '',
  );

  static const String publicBaseUrl = String.fromEnvironment(
    'PUBLIC_BASE_URL',
    defaultValue: 'http://127.0.0.1:8080',
  );

  static String get effectivePublicBaseUrl {
    if (kIsWeb) {
      final host = Uri.base.host;
      if (host.isNotEmpty && host != 'localhost' && host != '127.0.0.1') {
        return Uri.base.origin;
      }
      if (Uri.base.hasPort && (host == 'localhost' || host == '127.0.0.1')) {
        return Uri.base.origin;
      }
    }
    return publicBaseUrl.replaceAll(RegExp(r'/$'), '');
  }

  static const bool isDemo = bool.fromEnvironment(
    'DEMO',
    defaultValue: false,
  );
}
