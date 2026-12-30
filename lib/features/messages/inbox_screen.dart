import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/backend.dart';
import '../../core/widgets/async_state.dart';
import '../../l10n/app_localizations.dart';

class InboxScreen extends StatefulWidget {
  const InboxScreen({super.key});

  @override
  State<InboxScreen> createState() => _InboxScreenState();
}

class _InboxScreenState extends State<InboxScreen> {
  late Future<List<Map<String, dynamic>>> _items =
      const MarketplaceRepository().conversations();

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(AppLocalizations.of(context).messages)),
        body: FutureBuilder<List<Map<String, dynamic>>>(
          future: _items,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const LoadingView();
            }
            if (snapshot.hasError) {
              return ErrorView(
                message: snapshot.error.toString(),
                onRetry: () => setState(() =>
                    _items = const MarketplaceRepository().conversations()),
              );
            }
            final items = snapshot.data ?? [];
            if (items.isEmpty) {
              return const EmptyView(message: 'Your conversations will appear here.');
            }
            return ListView.builder(
              itemCount: items.length,
              itemBuilder: (context, index) {
                final item = items[index];
                final uid = supabase.auth.currentUser!.id;
                final other = item['buyer_id'] == uid
                    ? item['seller_id']
                    : item['buyer_id'];
                return ListTile(
                  leading: const CircleAvatar(child: Icon(Icons.person_outline)),
                  title: Text('Conversation with ${other.toString().substring(0, 8)}'),
                  subtitle: Text('Product ${item['product_id']}'),
                  onTap: () => context.push('/messages/${item['id']}'),
                );
              },
            );
          },
        ),
      );
}
