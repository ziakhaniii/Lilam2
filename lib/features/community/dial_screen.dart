import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/backend.dart';

class DialScreen extends StatefulWidget {
  const DialScreen({super.key});

  @override
  State<DialScreen> createState() => _DialScreenState();
}

class _DialScreenState extends State<DialScreen> {
  final _search = TextEditingController();
  late Future<List<Map<String, dynamic>>> _entries =
      const WorkerDirectoryRepository().list();
  Map<String, dynamic>? _mine;
  bool _isStaff = false;
  String? _ownerError;

  @override
  void initState() {
    super.initState();
    _loadMine();
    _loadStaff();
  }

  Future<void> _loadMine() async {
    if (supabase.auth.currentUser == null) return;
    try {
      _mine = await const WorkerDirectoryRepository().mine();
      if (mounted) setState(() {});
    } catch (error) {
      if (mounted) setState(() => _ownerError = error.toString());
    }
  }

  Future<void> _loadStaff() async {
    if (supabase.auth.currentUser == null) return;
    try {
      final staff = await const WorkerDirectoryRepository().isStaff();
      if (mounted) setState(() => _isStaff = staff);
    } catch (error) {
      if (mounted) setState(() => _ownerError = error.toString());
    }
  }

  void _refresh() => setState(
        () => _entries = const WorkerDirectoryRepository().list(
          search: _search.text,
          includeHidden: _isStaff,
        ),
      );

  Future<void> _editEntry() async {
    if (supabase.auth.currentUser == null) {
      if (mounted) context.push('/auth');
      return;
    }
    final name = TextEditingController(
        text: _mine?['worker_name'] as String? ?? '');
    final occupation = TextEditingController(
        text: _mine?['occupation'] as String? ?? '');
    final location =
        TextEditingController(text: _mine?['location'] as String? ?? '');
    final phone =
        TextEditingController(text: _mine?['phone'] as String? ?? '');
    final form = GlobalKey<FormState>();
    final save = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(_mine == null ? 'Join the Dial directory' : 'Edit listing'),
        content: SizedBox(
          width: 440,
          child: Form(
            key: form,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _field(name, 'Name'),
                  _field(occupation, 'Occupation or service'),
                  _field(location, 'City or area'),
                  TextFormField(
                    controller: phone,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(
                      labelText: 'Phone in international format',
                      hintText: '+93700123456',
                    ),
                    validator: (value) {
                      try {
                        normalizePhone(value ?? '');
                        return null;
                      } on FormatException catch (error) {
                        return error.message;
                      }
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (form.currentState!.validate()) {
                Navigator.pop(context, true);
              }
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (save == true) {
      try {
        await const WorkerDirectoryRepository().save(
          name: name.text,
          occupation: occupation.text,
          location: location.text,
          phone: phone.text,
        );
        await _loadMine();
        _refresh();
      } catch (error) {
        _showError(error);
      }
    }
    name.dispose();
    occupation.dispose();
    location.dispose();
    phone.dispose();
  }

  TextFormField _field(TextEditingController controller, String label) =>
      TextFormField(
        controller: controller,
        decoration: InputDecoration(labelText: label),
        validator: (value) =>
            value == null || value.trim().length < 2 ? 'Required' : null,
      );

  Future<void> _removeEntry() async {
    try {
      await const WorkerDirectoryRepository().remove();
      setState(() => _mine = null);
      _refresh();
    } catch (error) {
      _showError(error);
    }
  }

  void _showError(Object error) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(error.toString())));
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: const Text('Dial'),
          actions: [
            IconButton(
              tooltip: _mine == null ? 'List your service' : 'Edit your listing',
              onPressed: _editEntry,
              icon: Icon(_mine == null ? Icons.person_add_alt_1 : Icons.edit),
            ),
            if (_mine != null)
              IconButton(
                tooltip: 'Remove your directory listing',
                onPressed: _removeEntry,
                icon: const Icon(Icons.delete_outline),
              ),
          ],
        ),
        body: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: TextField(
                controller: _search,
                textInputAction: TextInputAction.search,
                onSubmitted: (_) => _refresh(),
                decoration: InputDecoration(
                  hintText: 'Search workers, services, or locations',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: IconButton(
                    onPressed: _refresh,
                    icon: const Icon(Icons.arrow_forward),
                  ),
                ),
              ),
            ),
            Expanded(
              child: FutureBuilder<List<Map<String, dynamic>>>(
                future: _entries,
                builder: (context, snapshot) {
                  if (snapshot.connectionState != ConnectionState.done) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  if (snapshot.hasError) {
                    return Center(child: Text(snapshot.error.toString()));
                  }
                  final rows = snapshot.data ?? [];
                  if (rows.isEmpty) {
                    return const Center(
                      child: Text('No workers found. Add your service to Dial.'),
                    );
                  }
                  return RefreshIndicator(
                    onRefresh: () async => _refresh(),
                    child: ListView.builder(
                      padding: const EdgeInsets.all(16),
                      itemCount: rows.length + (_ownerError == null ? 0 : 1),
                      itemBuilder: (context, index) {
                        if (_ownerError != null && index == 0) {
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: Text(
                              'Your directory account status could not be loaded: $_ownerError',
                            ),
                          );
                        }
                        if (_ownerError != null) index--;
                        final entry = rows[index];
                        return Card(
                          margin: const EdgeInsets.only(bottom: 10),
                          child: ListTile(
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 18,
                              vertical: 8,
                            ),
                            leading: const CircleAvatar(
                              child: Icon(Icons.handyman_outlined),
                            ),
                            title: Text(entry['worker_name'].toString()),
                            subtitle: Text(
                              '${entry['occupation']}\n${entry['location']}',
                            ),
                            isThreeLine: true,
                            trailing: Wrap(
                              spacing: 4,
                              children: [
                                FilledButton.tonalIcon(
                                  onPressed: () async {
                                    try {
                                      await const WorkerDirectoryRepository()
                                          .call(entry['phone'].toString());
                                    } catch (error) {
                                      _showError(error);
                                    }
                                  },
                                  icon: const Icon(Icons.call_outlined),
                                  label: const Text('Call'),
                                ),
                                if (_isStaff)
                                  IconButton(
                                    tooltip: 'Hide entry',
                                    onPressed: () async {
                                      try {
                                        await const WorkerDirectoryRepository()
                                            .moderate(
                                          entry['id'].toString(),
                                          hidden: entry['is_hidden'] != true,
                                        );
                                        _refresh();
                                      } catch (error) {
                                        _showError(error);
                                      }
                                    },
                                    icon: Icon(entry['is_hidden'] == true
                                        ? Icons.visibility
                                        : Icons.visibility_off),
                                  ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  );
                },
              ),
            ),
          ],
        ),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: _editEntry,
          icon: const Icon(Icons.add_business_outlined),
          label: Text(_mine == null ? 'List your service' : 'Edit your service'),
        ),
      );
}
