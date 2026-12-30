import 'dart:async';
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
        parsedUrl != null &&
        (parsedUrl.scheme == 'https' || parsedUrl.scheme == 'http') &&
        parsedUrl.host.isNotEmpty;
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
  if (!SupabaseConfiguration.isConfigured) {
    return const SupabaseConnectionResult(
      isConnected: false,
      message: 'Supabase is not configured. Provide a public publishable or '
          'anon key using SUPABASE_PUBLISHABLE_KEY or SUPABASE_ANON_KEY.',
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
      ..set(HttpHeaders.authorizationHeader,
          'Bearer ${SupabaseConfiguration.publishableKey}')
      ..set(HttpHeaders.acceptHeader, 'application/openapi+json');
    final response =
        await request.close().timeout(const Duration(seconds: 10));
    await response.drain<void>();
    if (response.statusCode >= 200 && response.statusCode < 300) {
      return const SupabaseConnectionResult(
        isConnected: true,
        message: 'Connected to the Supabase REST API.',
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
