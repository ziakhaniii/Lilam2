import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/backend.dart';
import '../../core/formatters.dart';
import '../../core/widgets/async_state.dart';

class SellerProfileScreen extends StatefulWidget {
  const SellerProfileScreen({
    required this.sellerId,
    this.excludeProductId,
    super.key,
  });
  final String sellerId;
  final String? excludeProductId;

  @override
  State<SellerProfileScreen> createState() => _SellerProfileScreenState();
}

class _SellerProfileScreenState extends State<SellerProfileScreen> {
  late Future<Map<String, dynamic>> _seller =
      const MarketplaceRepository().publicSellerProfile(widget.sellerId);
  late final Future<List<Map<String, dynamic>>> _listings =
      const ProductRepository().sellerListings(
        widget.sellerId,
        excludeId: widget.excludeProductId,
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Seller')),
        body: FutureBuilder<Map<String, dynamic>>(
          future: _seller,
          builder: (context, seller) {
            if (seller.connectionState != ConnectionState.done) {
              return const LoadingView();
            }
            if (seller.hasError) {
              return ErrorView(
                message: seller.error.toString(),
                onRetry: () => setState(() => _seller = const MarketplaceRepository()
                    .publicSellerProfile(widget.sellerId)),
              );
            }
            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Card(
                  child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                children: [
                  ListTile(
                    leading: const CircleAvatar(
                      child: Icon(Icons.person_outline),
                    ),
                    title: Text(seller.data!['full_name'] as String),
                    subtitle: const Text('Lilam Bazar seller'),
                  ),
                  if ((seller.data!['phone'] as String? ?? '').isNotEmpty)
                    ListTile(
                      leading: const Icon(Icons.phone_outlined),
                      title: Text(seller.data!['phone'] as String),
                      subtitle: const Text('Public seller contact'),
                      trailing: FilledButton.tonalIcon(
                        onPressed: () async {
                          try {
                            await const WorkerDirectoryRepository().call(
                              seller.data!['phone'] as String,
                            );
                          } catch (error) {
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text(error.toString())),
                              );
                            }
                          }
                        },
                        icon: const Icon(Icons.call_outlined),
                        label: const Text('Call'),
                      ),
                    ),
                ],
              ),
                  ),
                ),
                const SizedBox(height: 18),
                Text('Other listings',
                    style: Theme.of(context).textTheme.titleLarge),
                FutureBuilder<List<Map<String, dynamic>>>(
                  future: _listings,
                  builder: (context, listings) {
                    if (listings.connectionState != ConnectionState.done) {
                      return const Padding(
                        padding: EdgeInsets.all(24),
                        child: Center(child: CircularProgressIndicator()),
                      );
                    }
                    if (listings.hasError) {
                      return Text(listings.error.toString());
                    }
                    final items = listings.data ?? [];
                    if (items.isEmpty) {
                      return const Padding(
                        padding: EdgeInsets.only(top: 16),
                        child: Text('No other published listings.'),
                      );
                    }
                    return Column(
                      children: [
                        for (final item in items)
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: const Icon(Icons.sell_outlined),
                            title: Text(item['title'].toString()),
                            subtitle: Text(formatPrice(
                              item['price'],
                              item['currency'] as String? ?? 'AFN',
                            )),
                            onTap: () =>
                                context.push('/product/${item['id']}'),
                          ),
                      ],
                    );
                  },
                ),
              ],
            );
          },
        ),
      );
}
