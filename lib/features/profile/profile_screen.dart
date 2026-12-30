import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/backend.dart';
import '../../l10n/app_localizations.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  bool _loading = true;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      requireBackend();
      final user = supabase.auth.currentUser!;
      final data = await const MarketplaceRepository().profile(user.id);
      _name.text = data['full_name'] as String? ?? '';
      _phone.text = data['phone'] as String? ?? '';
    } catch (error) {
      _error = error.toString();
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      await const MarketplaceRepository()
          .saveProfile(fullName: _name.text, phone: _phone.text);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Profile saved.')),
        );
      }
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _linkPhoneForLogin() async {
    try {
      final phone = normalizePhone(_phone.text);
      await supabase.auth.updateUser(UserAttributes(phone: phone));
      if (!mounted) return;
      final tokenController = TextEditingController();
      final token = await showDialog<String>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Verify phone number'),
          content: TextField(
            controller: tokenController,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'SMS verification code'),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () =>
                  Navigator.pop(context, tokenController.text.trim()),
              child: const Text('Verify'),
            ),
          ],
        ),
      );
      tokenController.dispose();
      if (token == null || token.isEmpty) return;
      await supabase.auth.verifyOTP(
        phone: phone,
        token: token,
        type: OtpType.phoneChange,
      );
      await const MarketplaceRepository().saveProfile(
        fullName: _name.text,
        phone: phone,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Phone verified. You can now sign in with phone and password.'),
          ),
        );
      }
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.profile),
        actions: [
          IconButton(
            tooltip: l10n.signOut,
            onPressed: () async {
              await Supabase.instance.client.auth.signOut();
              if (context.mounted) context.go('/');
            },
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: Form(
                  key: _form,
                  child: ListView(
                    padding: const EdgeInsets.all(20),
                    children: [
                      if (_error != null)
                        Text(_error!,
                            style: TextStyle(
                                color: Theme.of(context).colorScheme.error)),
                      TextFormField(
                        controller: _name,
                        maxLength: 120,
                        decoration: InputDecoration(labelText: l10n.fullName),
                        validator: (value) => value == null ||
                                value.trim().length < 2
                            ? 'Enter your name'
                            : null,
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _phone,
                        keyboardType: TextInputType.phone,
                        decoration: InputDecoration(
                          labelText: '${l10n.phone} (+country code)',
                          hintText: '+93700123456',
                        ),
                        validator: (value) {
                          if (value == null || value.trim().isEmpty) {
                            return null;
                          }
                          try {
                            normalizePhone(value);
                            return null;
                          } on FormatException catch (error) {
                            return error.message;
                          }
                        },
                      ),
                      const Padding(
                        padding: EdgeInsets.only(top: 6),
                        child: Text(
                          'Your phone number is shown publicly on your seller profile.',
                        ),
                      ),
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        onPressed: _saving ? null : _linkPhoneForLogin,
                        icon: const Icon(Icons.verified_user_outlined),
                        label: const Text('Verify phone for phone login'),
                      ),
                      const Text(
                        'This sends an SMS through Supabase Auth. If SMS is not configured, email login remains available and phone login cannot be enabled.',
                      ),
                      const SizedBox(height: 18),
                      FilledButton(
                        onPressed: _saving ? null : _save,
                        child: _saving
                            ? const CircularProgressIndicator()
                            : Text(l10n.save),
                      ),
                      const SizedBox(height: 24),
                      Text('My listings',
                          style: Theme.of(context).textTheme.titleLarge),
                      const SizedBox(height: 8),
                      FutureBuilder<List<Map<String, dynamic>>>(
                        future: const ProductRepository().myListings(),
                        builder: (context, listings) {
                          if (listings.connectionState !=
                              ConnectionState.done) {
                            return const LinearProgressIndicator();
                          }
                          if (listings.hasError) {
                            return Text(listings.error.toString());
                          }
                          if ((listings.data ?? []).isEmpty) {
                            return const Text('You have not listed anything yet.');
                          }
                          return Column(
                            children: [
                              for (final listing in listings.data!)
                                ListTile(
                                  contentPadding: EdgeInsets.zero,
                                  title: Text(listing['title'].toString()),
                                  subtitle: Text(
                                    listing['status'] == 'published'
                                        ? 'Published'
                                        : 'Draft',
                                  ),
                                  trailing:
                                      const Icon(Icons.chevron_right),
                                  onTap: () => context.push(
                                    listing['status'] == 'published'
                                        ? '/product/${listing['id']}'
                                        : '/sell?id=${listing['id']}',
                                  ),
                                ),
                            ],
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ),
    );
  }
}
