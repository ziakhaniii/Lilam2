import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core/supabase_configuration.dart';
import 'features/auth/auth_screen.dart';
import 'features/community/dial_screen.dart';
import 'features/community/ideas_screen.dart';
import 'features/home/home_screen.dart';
import 'features/messages/inbox_screen.dart';
import 'features/messages/message_thread_screen.dart';
import 'features/products/product_detail_screen.dart';
import 'features/products/product_form_screen.dart';
import 'features/profile/profile_screen.dart';
import 'features/profile/seller_profile_screen.dart';

final appRouter = GoRouter(
  initialLocation: '/',
  redirect: (context, state) {
    if (!isSupabaseConfigured) return null;
    final user = Supabase.instance.client.auth.currentUser;
    final protected = state.matchedLocation == '/sell' ||
        state.matchedLocation == '/profile' ||
        state.matchedLocation.startsWith('/messages');
    if (protected && user == null) return '/auth';
    if (state.matchedLocation == '/auth' && user != null) return '/profile';
    return null;
  },
  routes: [
    GoRoute(path: '/', builder: (_, __) => const HomeScreen()),
    GoRoute(path: '/auth', builder: (_, __) => const AuthScreen()),
    GoRoute(path: '/ideas', builder: (_, __) => const IdeasScreen()),
    GoRoute(path: '/dial', builder: (_, __) => const DialScreen()),
    GoRoute(
      path: '/sell',
      builder: (_, state) => ProductFormScreen(
        id: state.uri.queryParameters['id'],
      ),
    ),
    GoRoute(
      path: '/product/:id',
      builder: (_, state) => ProductDetailScreen(id: state.pathParameters['id']!),
    ),
    GoRoute(path: '/profile', builder: (_, __) => const ProfileScreen()),
    GoRoute(
      path: '/seller/:id',
      builder: (_, state) => SellerProfileScreen(
        sellerId: state.pathParameters['id']!,
        excludeProductId: state.uri.queryParameters['exclude'],
      ),
    ),
    GoRoute(path: '/messages', builder: (_, __) => const InboxScreen()),
    GoRoute(
      path: '/messages/:id',
      builder: (_, state) => MessageThreadScreen(
        conversationId: state.pathParameters['id']!,
      ),
    ),
  ],
);

bool get isSupabaseConfigured {
  return SupabaseConfiguration.isConfigured;
}
