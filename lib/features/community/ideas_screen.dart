import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/backend.dart';

class IdeasScreen extends StatefulWidget {
  const IdeasScreen({super.key});

  @override
  State<IdeasScreen> createState() => _IdeasScreenState();
}

class _IdeasScreenState extends State<IdeasScreen> {
  late Future<List<Map<String, dynamic>>> _ideas =
      const IdeaRepository().list();
  bool _isStaff = false;
  String? _staffError;

  @override
  void initState() {
    super.initState();
    _loadStaff();
  }

  void _refresh() => setState(() => _ideas = const IdeaRepository().list());

  Future<void> _loadStaff() async {
    if (supabase.auth.currentUser == null) return;
    try {
      final staff = await const IdeaRepository().isStaff();
      if (mounted) setState(() => _isStaff = staff);
    } catch (error) {
      if (mounted) setState(() => _staffError = error.toString());
    }
  }

  Future<void> _editIdea({String? id, String initial = ''}) async {
    if (supabase.auth.currentUser == null) {
      if (mounted) context.push('/auth');
      return;
    }
    final controller = TextEditingController(text: initial);
    final body = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(id == null ? 'Share an idea' : 'Edit idea'),
        content: TextField(
          controller: controller,
          autofocus: true,
          minLines: 3,
          maxLines: 7,
          maxLength: 4000,
          decoration: const InputDecoration(
            hintText: 'Share a suggestion, question, opportunity, or useful thought',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            child: const Text('Publish'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (body == null || body.isEmpty) return;
    try {
      await const IdeaRepository().save(body, id: id);
      _refresh();
    } catch (error) {
      _showError(error);
    }
  }

  Future<void> _showComments(String ideaId) async {
    final controller = TextEditingController();
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: Padding(
          padding: EdgeInsets.only(
            left: 20,
            right: 20,
            top: 16,
            bottom: MediaQuery.viewInsetsOf(context).bottom + 20,
          ),
          child: SizedBox(
            height: MediaQuery.sizeOf(context).height * .7,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Comments', style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 8),
                Expanded(
                  child: FutureBuilder<List<Map<String, dynamic>>>(
                    future: const IdeaRepository().comments(ideaId),
                    builder: (context, snapshot) {
                      if (snapshot.connectionState != ConnectionState.done) {
                        return const Center(child: CircularProgressIndicator());
                      }
                      if (snapshot.hasError) {
                        return Center(child: Text(snapshot.error.toString()));
                      }
                      final rows = snapshot.data ?? [];
                      if (rows.isEmpty) {
                        return const Center(child: Text('Be the first to comment.'));
                      }
                      return ListView(
                        children: [
                          for (final row in rows)
                            ListTile(
                              contentPadding: EdgeInsets.zero,
                              title: Text(
                                row['author_name'] as String? ??
                                    'Lilam Bazar member',
                              ),
                              subtitle: Text(row['body'].toString()),
                              trailing: _isStaff
                                  ? IconButton(
                                      tooltip: row['is_hidden'] == true
                                          ? 'Restore comment'
                                          : 'Hide comment',
                                      icon: Icon(row['is_hidden'] == true
                                          ? Icons.visibility
                                          : Icons.visibility_off),
                                      onPressed: () async {
                                        try {
                                          await const IdeaRepository()
                                              .moderateComment(
                                            row['id'].toString(),
                                            hidden: row['is_hidden'] != true,
                                          );
                                          if (context.mounted) {
                                            Navigator.pop(context);
                                          }
                                        } catch (error) {
                                          _showError(error);
                                        }
                                      },
                                    )
                                  : null,
                            ),
                        ],
                      );
                    },
                  ),
                ),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: controller,
                        maxLength: 2000,
                        decoration: const InputDecoration(
                          hintText: 'Write a comment',
                        ),
                      ),
                    ),
                    IconButton.filled(
                      tooltip: 'Post comment',
                      onPressed: () async {
                        final body = controller.text.trim();
                        if (body.isEmpty) return;
                        try {
                          await const IdeaRepository().comment(ideaId, body);
                          if (context.mounted) Navigator.pop(context);
                          if (mounted) _showComments(ideaId);
                        } catch (error) {
                          _showError(error);
                        }
                      },
                      icon: const Icon(Icons.send),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
    controller.dispose();
  }

  void _showError(Object error) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(error.toString())));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: const Text('Ideas 💡'),
          actions: [
            IconButton(
              tooltip: 'Share an idea',
              onPressed: _editIdea,
              icon: const Icon(Icons.add_comment_outlined),
            ),
          ],
        ),
        body: FutureBuilder<List<Map<String, dynamic>>>(
          future: _ideas,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError) {
              return Center(
                child: TextButton.icon(
                  onPressed: _refresh,
                  icon: const Icon(Icons.refresh),
                  label: Text(snapshot.error.toString()),
                ),
              );
            }
            final ideas = snapshot.data ?? [];
            if (ideas.isEmpty) {
              return const Center(
                child: Text('No ideas yet. Be the first to share one.'),
              );
            }
            final userId = supabase.auth.currentUser?.id;
            return RefreshIndicator(
              onRefresh: () async => _refresh(),
              child: ListView.builder(
                padding: const EdgeInsets.all(16),
                itemCount: ideas.length + (_staffError == null ? 0 : 1),
                itemBuilder: (context, index) {
                  if (_staffError != null && index == 0) {
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Text(
                        'Moderation status unavailable: $_staffError',
                      ),
                    );
                  }
                  if (_staffError != null) index--;
                  final idea = ideas[index];
                  final isOwner = idea['author_id'] == userId;
                  final author = idea['author_name'] as String?;
                  return Card(
                    margin: const EdgeInsets.only(bottom: 12),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const CircleAvatar(
                                child: Icon(Icons.lightbulb_outline),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(author?.isNotEmpty == true
                                        ? author!
                                        : 'Lilam Bazar member'),
                                    Text(
                                      _date(idea['created_at']),
                                      style:
                                          Theme.of(context).textTheme.bodySmall,
                                    ),
                                  ],
                                ),
                              ),
                              if (isOwner || _isStaff)
                                PopupMenuButton<String>(
                                  onSelected: (action) async {
                                    try {
                                      if (action == 'edit') {
                                        await _editIdea(
                                          id: idea['id'].toString(),
                                          initial: idea['body'].toString(),
                                        );
                                      } else if (action == 'delete') {
                                        await const IdeaRepository()
                                            .remove(idea['id'].toString());
                                        _refresh();
                                      } else {
                                        await const IdeaRepository().moderate(
                                          idea['id'].toString(),
                                          hidden: idea['is_hidden'] != true,
                                        );
                                        _refresh();
                                      }
                                    } catch (error) {
                                      _showError(error);
                                    }
                                  },
                                  itemBuilder: (_) => [
                                    if (isOwner)
                                      const PopupMenuItem(
                                        value: 'edit',
                                        child: Text('Edit'),
                                      ),
                                    if (isOwner)
                                      const PopupMenuItem(
                                        value: 'delete',
                                        child: Text('Delete'),
                                      ),
                                    if (_isStaff)
                                      const PopupMenuItem(
                                        value: 'moderate',
                                        child: Text(
                                          idea['is_hidden'] == true
                                              ? 'Restore'
                                              : 'Hide for moderation',
                                        ),
                                      ),
                                  ],
                                ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          Text(
                            idea['body'].toString(),
                            style: Theme.of(context).textTheme.bodyLarge,
                          ),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              TextButton.icon(
                                onPressed: () async {
                                  try {
                                    await const IdeaRepository().toggleLike(
                                      idea['id'].toString(),
                                      idea['liked_by_me'] == true,
                                    );
                                    _refresh();
                                  } catch (error) {
                                    _showError(error);
                                  }
                                },
                                icon: Icon(idea['liked_by_me'] == true
                                    ? Icons.favorite
                                    : Icons.favorite_border),
                                label: Text('${idea['like_count'] ?? 0}'),
                              ),
                              TextButton.icon(
                                onPressed: () =>
                                    _showComments(idea['id'].toString()),
                                icon: const Icon(Icons.mode_comment_outlined),
                                label: const Text('Comment'),
                              ),
                            ],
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
        floatingActionButton: FloatingActionButton.extended(
          onPressed: _editIdea,
          icon: const Icon(Icons.add),
          label: const Text('Share idea'),
        ),
      );

  String _date(dynamic value) {
    final date = DateTime.tryParse(value?.toString() ?? '');
    if (date == null) return '';
    final local = date.toLocal();
    return '${local.year}-${local.month.toString().padLeft(2, '0')}-'
        '${local.day.toString().padLeft(2, '0')}';
  }
}
