import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/backend.dart';
import '../../core/supabase_configuration.dart';
import '../../l10n/app_localizations.dart';

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _confirmPassword = TextEditingController();
  bool _register = false;
  bool _phoneLogin = false;
  bool _busy = false;
  String? _error;
  late Future<SupabaseConnectionResult> _connectionCheck;

  @override
  void initState() {
    super.initState();
    _connectionCheck = checkSupabaseConnection();
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _name.dispose();
    _phone.dispose();
    _confirmPassword.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      requireBackend();
      if (_register) {
        final phone = normalizePhone(_phone.text);
        await supabase.auth.signUp(
          email: _email.text.trim(),
          password: _password.text,
          data: {'full_name': _name.text.trim(), 'phone': phone},
        );
      } else {
        if (_phoneLogin) {
          await supabase.auth.signInWithPassword(
            phone: normalizePhone(_phone.text),
            password: _password.text,
          );
        } else {
          await supabase.auth.signInWithPassword(
            email: _email.text.trim(),
            password: _password.text,
          );
        }
      }
      if (!mounted) return;
      if (_register && supabase.auth.currentUser == null) {
        setState(() => _error =
            'Check your email to confirm your account, then log in.');
      } else {
        context.go('/profile');
      }
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(_register ? l10n.register : l10n.login)),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: ListView(
            padding: const EdgeInsets.all(24),
            shrinkWrap: true,
            children: [
              FutureBuilder<SupabaseConnectionResult>(
                future: _connectionCheck,
                builder: (context, snapshot) {
                  final result = snapshot.data;
                  return Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            snapshot.connectionState ==
                                    ConnectionState.waiting
                                ? 'Checking Supabase connection…'
                                : result?.message ??
                                    'Could not check the Supabase connection.',
                            style: TextStyle(
                              color: result?.isConnected == true
                                  ? Theme.of(context).colorScheme.primary
                                  : Theme.of(context).colorScheme.error,
                            ),
                          ),
                          if (snapshot.connectionState !=
                              ConnectionState.waiting)
                            Align(
                              alignment: AlignmentDirectional.centerEnd,
                              child: TextButton(
                                onPressed: () => setState(
                                  () => _connectionCheck =
                                      checkSupabaseConnection(),
                                ),
                                child: const Text('Check again'),
                              ),
                            ),
                        ],
                      ),
                    ),
                  );
                },
              ),
              Form(
                key: _form,
                child: Column(
                  children: [
                    if (_register) ...[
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
                    ],
                    if (_register || !_phoneLogin)
                      TextFormField(
                        controller: _email,
                        keyboardType: TextInputType.emailAddress,
                        decoration: InputDecoration(labelText: l10n.email),
                        validator: (value) => _phoneLogin && !_register
                            ? null
                            : value != null &&
                                    RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$')
                                        .hasMatch(value.trim())
                                ? null
                                : 'Enter a valid email address',
                      ),
                    if (_register || _phoneLogin) ...[
                      if (_register || !_phoneLogin)
                        const SizedBox(height: 12),
                      TextFormField(
                        controller: _phone,
                        keyboardType: TextInputType.phone,
                        decoration: InputDecoration(
                          labelText: _register ? 'Phone number (required)' : 'Phone number',
                          hintText: '+93700123456',
                        ),
                        validator: (value) {
                          if (!_register && !_phoneLogin) return null;
                          try {
                            normalizePhone(value ?? '');
                            return null;
                          } on FormatException catch (error) {
                            return error.message;
                          }
                        },
                      ),
                      if (_register) ...[
                        const SizedBox(height: 8),
                        const Text(
                          'Your phone number will be visible on your public seller profile. '
                          'Use the full international format including country code.',
                        ),
                      ],
                    ],
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _password,
                      obscureText: true,
                      decoration: InputDecoration(labelText: l10n.password),
                      validator: (value) => value != null && value.length >= 8
                          ? null
                          : 'Use at least 8 characters',
                    ),
                    if (_register) ...[
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _confirmPassword,
                        obscureText: true,
                        decoration: const InputDecoration(
                          labelText: 'Confirm password',
                        ),
                        validator: (value) => value == _password.text
                            ? null
                            : 'Passwords do not match',
                      ),
                    ],
                  ],
                ),
              ),
              if (!_register)
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TextButton.icon(
                    onPressed: () => setState(() {
                      _phoneLogin = !_phoneLogin;
                      _error = null;
                    }),
                    icon: Icon(_phoneLogin ? Icons.email_outlined : Icons.phone),
                    label: Text(_phoneLogin
                        ? 'Use email and password'
                        : 'Use phone and password'),
                  ),
                ),
              if (!_register && _phoneLogin)
                const Padding(
                  padding: EdgeInsets.only(top: 4),
                  child: Text(
                    'Phone login uses Supabase phone/password authentication. '
                    'Your phone must be linked and verified; phone verification '
                    'requires an SMS provider in the Supabase project.',
                  ),
                ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(_error!,
                    style: TextStyle(color: Theme.of(context).colorScheme.error)),
              ],
              const SizedBox(height: 20),
              FilledButton(
                onPressed: _busy ? null : _submit,
                child: _busy
                    ? const SizedBox.square(
                        dimension: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(_register ? l10n.register : l10n.login),
              ),
              TextButton(
                onPressed: () => setState(() {
                  _register = !_register;
                  _error = null;
                }),
                child: Text(_register
                    ? 'Already have an account? Log in'
                    : 'New to Lilam Bazar? Create account'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
