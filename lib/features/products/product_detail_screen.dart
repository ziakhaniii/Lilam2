import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../../core/backend.dart';
import '../../core/formatters.dart';
import '../../core/widgets/async_state.dart';
import '../../l10n/app_localizations.dart';

class ProductDetailScreen extends StatefulWidget {
  const ProductDetailScreen({required this.id, super.key});
  final String id;

  @override
  State<ProductDetailScreen> createState() => _ProductDetailScreenState();
}

class _ProductDetailScreenState extends State<ProductDetailScreen> {
  late Future<Map<String, dynamic>> _item =
      const ProductRepository().get(widget.id);

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(AppLocalizations.of(context).marketplace)),
        body: FutureBuilder<Map<String, dynamic>>(
          future: _item,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const LoadingView();
            }
            if (snapshot.hasError) {
              return ErrorView(
                message: snapshot.error.toString(),
                onRetry: () =>
                    setState(() => _item = const ProductRepository().get(widget.id)),
              );
            }
            final item = snapshot.data!;
            final isOwner =
                supabase.auth.currentUser?.id == item['seller_id'];
            final photos = (item['photos'] as List?) ?? [];
            return ListView(
              padding: const EdgeInsets.only(bottom: 24),
              children: [
                SizedBox(
                  height: 290,
                  child: photos.isEmpty
                      ? const ColoredBox(
                          color: Color(0xffe6e9e7),
                          child: Center(
                              child: Icon(Icons.image_outlined, size: 64)),
                        )
                      : PageView(
                          children: [
                            for (final url in photos)
                              Image.network(
                                url.toString(),
                                fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) =>
                                    const Icon(Icons.broken_image),
                              )
                          ],
                        ),
                ),
                Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        formatPrice(item['price'],
                            item['currency'] as String? ?? 'AFN'),
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                      const SizedBox(height: 8),
                      Text(item['title'].toString(),
                          style: Theme.of(context).textTheme.titleLarge),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        children: [
                          Chip(label: Text(item['category'].toString())),
                          Chip(label: Text(item['condition'].toString())),
                          if (item['verification_status'] == 'verified_by_lilam')
                            Chip(
                              avatar: const Icon(Icons.verified, size: 18),
                              label: Text(AppLocalizations.of(context).verified),
                            ),
                        ],
                      ),
                      if (item['verification_status'] == 'verified_by_lilam')
                        Text(AppLocalizations.of(context).verificationNote),
                      if (item['source'] == 'lilam')
                        const Chip(
                          avatar: Icon(Icons.storefront_outlined, size: 18),
                          label: Text('Available at Lilam'),
                        ),
                      const SizedBox(height: 20),
                      Text(AppLocalizations.of(context).description,
                          style: Theme.of(context).textTheme.titleMedium),
                      const SizedBox(height: 6),
                      Text(item['description'].toString()),
                      if (item['category'] == 'Real Estate') ...[
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          children: [
                            Chip(
                              label: Text(
                                item['property_type'] as String? ?? 'Property',
                              ),
                            ),
                            Chip(
                              label: Text(
                                item['property_transaction'] as String? ?? '',
                              ),
                            ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 20),
                      FutureBuilder<Map<String, dynamic>>(
                        future: const MarketplaceRepository()
                            .publicSellerProfile(item['seller_id'].toString()),
                        builder: (context, seller) {
                          if (seller.connectionState != ConnectionState.done ||
                              seller.hasError ||
                              !seller.hasData) {
                            return const SizedBox.shrink();
                          }
                          return ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: const CircleAvatar(
                              child: Icon(Icons.person_outline),
                            ),
                            title: Text(seller.data!['full_name'] as String),
                            subtitle: Text(
                              (seller.data!['phone'] as String? ?? '').isNotEmpty
                                  ? 'Seller · ${seller.data!['phone']}'
                                  : 'Seller',
                            ),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () => context.push(
                              '/seller/${item['seller_id']}?exclude=${item['id']}',
                            ),
                          );
                        },
                      ),
                      Text(AppLocalizations.of(context).location,
                          style: Theme.of(context).textTheme.titleMedium),
                      if ((item['location_name'] as String? ?? '').isNotEmpty)
                        Text(item['location_name'] as String),
                      if (item['latitude'] != null && item['longitude'] != null)
                        SizedBox(
                          height: 190,
                          child: GoogleMap(
                            initialCameraPosition: CameraPosition(
                              target: LatLng(
                                (item['latitude'] as num).toDouble(),
                                (item['longitude'] as num).toDouble(),
                              ),
                              zoom: 13,
                            ),
                            markers: {
                              Marker(
                                markerId: const MarkerId('product'),
                                position: LatLng(
                                  (item['latitude'] as num).toDouble(),
                                  (item['longitude'] as num).toDouble(),
                                ),
                              ),
                            },
                            myLocationButtonEnabled: false,
                            zoomControlsEnabled: false,
                          ),
                        ),
                      const SizedBox(height: 20),
                      if (isOwner)
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: () =>
                                    context.push('/sell?id=${item['id']}'),
                                icon: const Icon(Icons.edit_outlined),
                                label: const Text('Edit listing'),
                              ),
                            ),
                            const SizedBox(width: 8),
                            IconButton(
                              tooltip: 'Delete listing',
                              onPressed: () => _deleteListing(item['id'].toString()),
                              icon: const Icon(Icons.delete_outline),
                            ),
                          ],
                        )
                      else
                        FilledButton.icon(
                          onPressed: () => _messageSeller(item),
                          icon: const Icon(Icons.chat_outlined),
                          label: Text(AppLocalizations.of(context).messages),
                        ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      );

  Future<void> _messageSeller(Map<String, dynamic> item) async {
    if (supabase.auth.currentUser == null) {
      if (mounted) context.push('/auth');
      return;
    }
    final controller = TextEditingController();
    final message = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Contact seller'),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLines: 3,
          decoration: const InputDecoration(hintText: 'Write a message'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text),
            child: const Text('Send'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (message == null || message.trim().isEmpty) return;
    try {
      await const MarketplaceRepository().startConversation(
        productId: item['id'].toString(),
        sellerId: item['seller_id'].toString(),
        message: message,
      );
      if (mounted) context.push('/messages');
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.toString())));
      }
    }
  }

  Future<void> _deleteListing(String id) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete listing?'),
        content: const Text('This cannot be undone.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await const ProductRepository().remove(id);
      if (mounted) context.go('/');
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.toString())));
      }
    }
  }
}
