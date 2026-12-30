import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app.dart';

SupabaseClient get supabase => Supabase.instance.client;

class BackendNotConfigured implements Exception {
  const BackendNotConfigured();

  @override
  String toString() => 'Supabase is not configured. Set '
      'SUPABASE_PUBLISHABLE_KEY or SUPABASE_ANON_KEY.';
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
    String? propertyType,
    String? propertyTransaction,
  }) async {
    requireBackend();
    var query = supabase.from('products').select().eq('status', 'published');
    final term = search.trim();
    if (term.isNotEmpty) {
      final safeTerm = term.replaceAll(RegExp(r'[,()]'), ' ');
      final sellers = await supabase.rpc(
        'lilam_bazar_search_sellers',
        params: {'search_term': safeTerm},
      );
      final sellerIds = (sellers as List)
          .map((row) => row['id'].toString())
          .toList();
      final sellerClause =
          sellerIds.isEmpty ? '' : ',seller_id.in.(${sellerIds.join(',')})';
      query = query.or(
        'title.ilike.%$safeTerm%,description.ilike.%$safeTerm%$sellerClause',
      );
    }
    if (category != null && category.isNotEmpty) {
      query = query.eq('category', category);
    }
    if (propertyType != null) {
      query = query.eq('property_type', propertyType);
    }
    if (propertyTransaction != null) {
      query = query.eq('property_transaction', propertyTransaction);
    }
    final result = switch (sort) {
      'price_low' => await query.order('price').limit(100),
      'price_high' => await query.order('price', ascending: false).limit(100),
      _ => await query.order('created_at', ascending: false).limit(100),
    };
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
          'phone': phone.trim().isEmpty ? null : normalizePhone(phone),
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
      'lilam_bazar_public_seller_contact',
      params: {'requested_user_id': id},
    );
    if (rows is! List || rows.isEmpty) {
      throw StateError('Seller profile is not available.');
    }
    return Map<String, dynamic>.from(rows.first as Map);
  }

  Future<String?> sellerPhone(String id) async {
    final seller = await publicSellerProfile(id);
    return seller['phone'] as String?;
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

String normalizePhone(String value) {
  final normalized = value.replaceAll(RegExp(r'[\s().-]'), '');
  if (!RegExp(r'^\+[1-9][0-9]{7,14}$').hasMatch(normalized)) {
    throw const FormatException(
      'Enter a phone number in international format, for example +93700123456.',
    );
  }
  return normalized;
}

class IdeaRepository {
  const IdeaRepository();

  Future<bool> isStaff() async {
    requireBackend();
    return await supabase.rpc('lilam_bazar_is_staff') as bool;
  }

  Future<List<Map<String, dynamic>>> list() async {
    requireBackend();
    final rows = await supabase.rpc('lilam_bazar_idea_feed');
    return List<Map<String, dynamic>>.from(rows);
  }

  Future<List<Map<String, dynamic>>> comments(String ideaId) async {
    requireBackend();
    final rows = await supabase.rpc(
      'lilam_bazar_idea_comments',
      params: {'target_idea': ideaId},
    );
    return List<Map<String, dynamic>>.from(rows);
  }

  Future<void> save(String body, {String? id}) async {
    requireBackend();
    final values = {'body': body.trim()};
    if (id == null) {
      await supabase.from('ideas').insert({
        ...values,
        'author_id': supabase.auth.currentUser!.id,
      });
    } else {
      await supabase.from('ideas').update(values).eq('id', id);
    }
  }

  Future<void> remove(String id) async {
    requireBackend();
    await supabase.from('ideas').delete().eq('id', id);
  }

  Future<void> moderate(String id, {required bool hidden}) async {
    requireBackend();
    await supabase.from('ideas').update({'is_hidden': hidden}).eq('id', id);
  }

  Future<void> comment(String ideaId, String body) async {
    requireBackend();
    await supabase.from('idea_comments').insert({
      'idea_id': ideaId,
      'author_id': supabase.auth.currentUser!.id,
      'body': body.trim(),
    });
  }

  Future<void> moderateComment(String id, {required bool hidden}) async {
    requireBackend();
    await supabase
        .from('idea_comments')
        .update({'is_hidden': hidden})
        .eq('id', id);
  }

  Future<void> toggleLike(String ideaId, bool liked) async {
    requireBackend();
    final userId = supabase.auth.currentUser!.id;
    if (liked) {
      await supabase
          .from('idea_likes')
          .delete()
          .eq('idea_id', ideaId)
          .eq('user_id', userId);
    } else {
      await supabase
          .from('idea_likes')
          .insert({'idea_id': ideaId, 'user_id': userId});
    }
  }
}

class WorkerDirectoryRepository {
  const WorkerDirectoryRepository();

  Future<bool> isStaff() async {
    requireBackend();
    return await supabase.rpc('lilam_bazar_is_staff') as bool;
  }

  Future<List<Map<String, dynamic>>> list({
    String search = '',
    bool includeHidden = false,
  }) async {
    requireBackend();
    var query = supabase.from('worker_directory').select(
      'id, user_id, worker_name, occupation, location, phone, is_hidden',
    );
    if (!includeHidden) query = query.eq('is_hidden', false);
    final term = search.trim();
    if (term.isNotEmpty) {
      final safeTerm = term.replaceAll(RegExp(r'[,()]'), ' ');
      query = query.or(
        'worker_name.ilike.%$safeTerm%,occupation.ilike.%$safeTerm%,location.ilike.%$safeTerm%',
      );
    }
    final rows = await query.order('worker_name').limit(100);
    return List<Map<String, dynamic>>.from(rows);
  }

  Future<Map<String, dynamic>?> mine() async {
    requireBackend();
    return await supabase
        .from('worker_directory')
        .select()
        .eq('user_id', supabase.auth.currentUser!.id)
        .maybeSingle();
  }

  Future<void> save({
    required String name,
    required String occupation,
    required String location,
    required String phone,
  }) async {
    requireBackend();
    await supabase.from('worker_directory').upsert({
      'user_id': supabase.auth.currentUser!.id,
      'worker_name': name.trim(),
      'occupation': occupation.trim(),
      'location': location.trim(),
      'phone': normalizePhone(phone),
    }, onConflict: 'user_id');
  }

  Future<void> remove() async {
    requireBackend();
    await supabase
        .from('worker_directory')
        .delete()
        .eq('user_id', supabase.auth.currentUser!.id);
  }

  Future<void> moderate(String id, {required bool hidden}) async {
    requireBackend();
    await supabase
        .from('worker_directory')
        .update({'is_hidden': hidden})
        .eq('id', id);
  }

  Future<void> call(String phone) async {
    final uri = Uri(scheme: 'tel', path: phone);
    if (!await launchUrl(uri)) {
      throw StateError('Could not open the phone dialer.');
    }
  }
}
