import 'dart:async';
import 'dart:convert';
import 'dart:io';

class SupabaseConfiguration {
  static const url = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'https://vjxihbculclzquubgkve.supabase.co',
  );
  static const publishableKey = String.fromEnvironment(
    'SUPABASE_PUBLISHABLE_KEY',
    defaultValue: String.fromEnvironment('SUPABASE_ANON_KEY'),
  );

  static bool get isConfigured {
    final parsedUrl = Uri.tryParse(url);
    return publishableKey.isNotEmpty &&
        (publicKeyFormat == 'publishable' || publicKeyFormat == 'legacy anon') &&
        parsedUrl != null &&
        (parsedUrl.scheme == 'https' || parsedUrl.scheme == 'http') &&
        parsedUrl.host.isNotEmpty;
  }

  static String get publicKeyFormat {
    if (publishableKey.startsWith('sb_publishable_')) return 'publishable';
    if (publishableKey.startsWith('sb_secret_')) return 'secret';
    if (publishableKey.startsWith('eyJ')) {
      try {
        final sections = publishableKey.split('.');
        if (sections.length == 3) {
          final payload = jsonDecode(
            utf8.decode(base64Url.decode(base64Url.normalize(sections[1]))),
          );
          if (payload is Map) {
            if (payload['role'] == 'service_role') return 'service role';
            if (payload['role'] == 'anon') return 'legacy anon';
            return 'unknown';
          }
        }
      } on FormatException {
        return 'unknown';
      } on ArgumentError {
        return 'unknown';
      }
      return 'unknown';
    }
    return 'unknown';
  }
}

class SupabaseConnectionResult {
  const SupabaseConnectionResult({
    required this.isConnected,
    required this.message,
  });

  final bool isConnected;
  final String message;
}

Future<SupabaseConnectionResult> checkSupabaseConnection() async {
  if (SupabaseConfiguration.publicKeyFormat == 'secret' ||
      SupabaseConfiguration.publicKeyFormat == 'service role') {
    return const SupabaseConnectionResult(
      isConnected: false,
      message: 'A Supabase privileged key cannot be used in the app. Use a '
          'publishable key or legacy anon key.',
    );
  }
  if (!SupabaseConfiguration.isConfigured) {
    return const SupabaseConnectionResult(
      isConnected: false,
      message: 'Supabase is not configured. Provide a public publishable or '
          'anon key using SUPABASE_PUBLISHABLE_KEY or SUPABASE_ANON_KEY.',
    );
  }
  if (SupabaseConfiguration.publicKeyFormat == 'unknown') {
    return const SupabaseConnectionResult(
      isConnected: false,
      message: 'The configured key format is not recognized. Use a Supabase '
          'publishable key (sb_publishable_…) or legacy anon JWT.',
    );
  }

  final httpClient = HttpClient()
    ..connectionTimeout = const Duration(seconds: 8);
  try {
    final baseUrl = SupabaseConfiguration.url.replaceFirst(RegExp(r'/+$'), '');
    final request = await httpClient
        .getUrl(Uri.parse('$baseUrl/rest/v1/'))
        .timeout(const Duration(seconds: 10));
    request.headers
      ..set('apikey', SupabaseConfiguration.publishableKey)
      ..set(HttpHeaders.acceptHeader, 'application/openapi+json');
    if (SupabaseConfiguration.publicKeyFormat == 'legacy anon') {
      request.headers.set(
        HttpHeaders.authorizationHeader,
        'Bearer ${SupabaseConfiguration.publishableKey}',
      );
    }
    final response = await request.close().timeout(const Duration(seconds: 10));
    final body = await response.transform(utf8.decoder).join();
    if (response.statusCode >= 200 && response.statusCode < 300) {
      return const SupabaseConnectionResult(
        isConnected: true,
        message: 'Connected to the Supabase REST API.',
      );
    }
    if (response.statusCode == HttpStatus.unauthorized) {
      final responseText = body.toLowerCase();
      final detail = responseText.contains('invalid api key') ||
              responseText.contains('invalid jwt') ||
              responseText.contains('missing authorization')
          ? 'Supabase rejected the API key or authorization headers.'
          : 'Supabase returned an authentication error.';
      return SupabaseConnectionResult(
        isConnected: false,
        message: '$detail Verify that the configured ${SupabaseConfiguration.publicKeyFormat} '
            'key belongs to project vjxihbculclzquubgkve.',
      );
    }
    return SupabaseConnectionResult(
      isConnected: false,
      message: 'Supabase REST API returned HTTP ${response.statusCode}. '
          'Check the project URL and public key.',
    );
  } on TimeoutException {
    return const SupabaseConnectionResult(
      isConnected: false,
      message: 'The Supabase connection check timed out.',
    );
  } on HandshakeException catch (error) {
    return SupabaseConnectionResult(
      isConnected: false,
      message: 'Secure connection to Supabase failed: ${error.message}',
    );
  } on SocketException catch (error) {
    return SupabaseConnectionResult(
      isConnected: false,
      message: 'Could not reach Supabase: ${error.message}',
    );
  } on HttpException catch (error) {
    return SupabaseConnectionResult(
      isConnected: false,
      message: 'Supabase connection check failed: ${error.message}',
    );
  } finally {
    httpClient.close(force: true);
  }
}
