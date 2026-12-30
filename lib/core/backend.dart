import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../app.dart';

SupabaseClient get supabase => Supabase.instance.client;

class BackendNotConfigured implements Exception {
  const BackendNotConfigured();

  @override
  String toString() =>
      'Supabase is not configured. Set SUPABASE_URL and SUPABASE_ANON_KEY.';
}

void requireBackend() {
  if (!isSupabaseConfigured) throw const BackendNotConfigured();
}

class ProductRepository {
  const ProductRepository();

  Future<List<Map<String, dynamic>>> browse({
    String search = '',
    String? category,
    String sort = 'newest',
  }) async {
    requireBackend();
    var query = supabase.from('products').select().eq('status', 'published');
    final term = search.trim();
    if (term.isNotEmpty) query = query.ilike('title', '%$term%');
    if (category != null && category.isNotEmpty) {
      query = query.eq('category', category);
    }
    if (sort == 'price_low') {
      query = query.order('price', ascending: true);
    } else if (sort == 'price_high') {
      query = query.order('price', ascending: false);
    } else {
      query = query.order('created_at', ascending: false);
    }
    final result = await query.limit(100);
    final items = List<Map<String, dynamic>>.from(result);
    return items;
  }

  Future<Map<String, dynamic>> get(String id) async {
    requireBackend();
    return await supabase.from('products').select().eq('id', id).single();
  }

  Future<List<Map<String, dynamic>>> sellerListings(
    String sellerId, {
    String? excludeId,
  }) async {
    requireBackend();
    var query = supabase
        .from('products')
        .select()
        .eq('seller_id', sellerId)
        .eq('status', 'published');
    if (excludeId != null) query = query.neq('id', excludeId);
    final rows =
        await query.order('created_at', ascending: false).limit(100);
    return List<Map<String, dynamic>>.from(rows);
  }

  Future<List<Map<String, dynamic>>> myListings() async {
    requireBackend();
    final rows = await supabase
        .from('products')
        .select()
        .eq('seller_id', supabase.auth.currentUser!.id)
        .order('updated_at', ascending: false)
        .limit(100);
    return List<Map<String, dynamic>>.from(rows);
  }

  Future<void> save(Map<String, dynamic> values, {String? id}) async {
    requireBackend();
    if (id == null) {
      await supabase.from('products').insert({
        ...values,
        'seller_id': supabase.auth.currentUser!.id,
      });
    } else {
      await supabase
          .from('products')
          .update(values)
          .eq('id', id)
          .select('id')
          .single();
    }
  }

  Future<void> remove(String id) async {
    requireBackend();
    final product = await supabase
        .from('products')
        .select('photos')
        .eq('id', id)
        .single();
    await supabase.from('products').delete().eq('id', id).select('id').single();
    final uid = supabase.auth.currentUser!.id;
    final paths = <String>[];
    for (final url in (product['photos'] as List? ?? const []).cast<String>()) {
      final segments = Uri.tryParse(url)?.pathSegments;
      if (segments == null) continue;
      final bucketIndex = segments.indexOf('product-images');
      if (bucketIndex < 0 || bucketIndex + 1 >= segments.length) continue;
      final path = segments.sublist(bucketIndex + 1);
      if (path.first == uid) paths.add(path.join('/'));
    }
    if (paths.isNotEmpty) {
      await supabase.storage.from('product-images').remove(paths);
    }
  }

  Future<String> uploadImage(Uint8List bytes, String fileName) async {
    requireBackend();
    final uid = supabase.auth.currentUser!.id;
    final path = '$uid/${DateTime.now().microsecondsSinceEpoch}_$fileName';
    await supabase.storage.from('product-images').uploadBinary(path, bytes);
    return supabase.storage.from('product-images').getPublicUrl(path);
  }
}

class MarketplaceRepository {
  const MarketplaceRepository();

  Future<void> saveProfile({
    required String fullName,
    required String phone,
  }) async {
    requireBackend();
    await supabase
        .from('profiles')
        .update({
          'full_name': fullName.trim(),
          'phone': phone.trim().isEmpty ? null : phone.trim(),
        })
        .eq('id', supabase.auth.currentUser!.id)
        .select('id')
        .single();
  }

  Future<Map<String, dynamic>> profile(String id) async {
    requireBackend();
    return await supabase
        .from('profiles')
        .select('id, full_name, phone, created_at')
        .eq('id', id)
        .single();
  }

  Future<Map<String, dynamic>> publicSellerProfile(String id) async {
    requireBackend();
    final rows = await supabase.rpc(
      'lilam_bazar_public_seller_profile',
      params: {'requested_user_id': id},
    );
    if (rows is! List || rows.isEmpty) {
      throw StateError('Seller profile is not available.');
    }
    return Map<String, dynamic>.from(rows.first as Map);
  }

  Future<String> startConversation({
    required String productId,
    required String sellerId,
    required String message,
  }) async {
    requireBackend();
    final buyerId = supabase.auth.currentUser!.id;
    final existing = await supabase
        .from('conversations')
        .select('id')
        .eq('product_id', productId)
        .eq('buyer_id', buyerId)
        .maybeSingle();
    final conversation = existing ??
        await supabase
            .from('conversations')
            .insert({
              'product_id': productId,
              'buyer_id': buyerId,
              'seller_id': sellerId,
            })
            .select('id')
            .single();
    await supabase.from('messages').insert({
      'conversation_id': conversation['id'],
      'sender_id': buyerId,
      'body': message.trim(),
    });
    return conversation['id'] as String;
  }

  Future<List<Map<String, dynamic>>> conversations() async {
    requireBackend();
    final rows = await supabase
        .from('conversations')
        .select('id, product_id, buyer_id, seller_id, updated_at')
        .order('updated_at', ascending: false)
        .limit(100);
    return List<Map<String, dynamic>>.from(rows);
  }

  Future<List<Map<String, dynamic>>> messages(String conversationId) async {
    requireBackend();
    final rows = await supabase
        .from('messages')
        .select('id, sender_id, body, created_at')
        .eq('conversation_id', conversationId)
        .order('created_at');
    return List<Map<String, dynamic>>.from(rows);
  }

  Future<void> sendMessage(String conversationId, String body) async {
    requireBackend();
    await supabase.from('messages').insert({
      'conversation_id': conversationId,
      'sender_id': supabase.auth.currentUser!.id,
      'body': body.trim(),
    });
  }
}
