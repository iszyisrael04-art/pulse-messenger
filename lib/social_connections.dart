import 'package:flutter/material.dart';
import 'avatar.dart';
import 'social_common.dart';
import 'social_repository.dart';

class SocialConnectionsPage extends StatefulWidget {
  const SocialConnectionsPage({super.key, required this.store, required this.user, required this.mode});
  final SocialStore store;
  final String user;
  final String mode;
  @override
  State<SocialConnectionsPage> createState() => _SocialConnectionsPageState();
}

class _SocialConnectionsPageState extends State<SocialConnectionsPage> {
  final search = TextEditingController();
  List<SocialRow> people = [];
  bool loading = true;
  String? error;
  final busy = <String>{};

  @override
  void initState() { super.initState(); load(); }
  @override
  void dispose() { search.dispose(); super.dispose(); }

  Future<void> load() async {
    setState(() { loading = true; error = null; });
    try {
      final data = await widget.store.rpc('connections', {
        'p_user': widget.user, 'p_mode': widget.mode,
      });
      if (!mounted) return;
      setState(() => people = (data as List).map((x) => Map<String,dynamic>.from(x as Map)).toList());
    } catch (e) {
      if (mounted) setState(() => error = socialError(e));
    } finally { if (mounted) setState(() => loading = false); }
  }

  Future<void> toggle(SocialRow person) async {
    final id = person['id'].toString();
    if (busy.contains(id)) return;
    setState(() => busy.add(id));
    try {
      final state = person['follow_state']?.toString() ?? 'none';
      final next = await widget.store.follow(id, state == 'none');
      if (!mounted) return;
      setState(() => person['follow_state'] = next);
    } catch (e) {
      if (mounted) socialNotice(context, e);
    } finally { if (mounted) setState(() => busy.remove(id)); }
  }

  @override
  Widget build(BuildContext context) {
    final q = search.text.trim().toLowerCase();
    final filtered = people.where((p) =>
      (p['display_name']?.toString() ?? '').toLowerCase().contains(q) ||
      (p['username']?.toString() ?? '').toLowerCase().contains(q)).toList();
    final title = widget.mode == 'followers' ? 'Followers' : 'Following';
    return Scaffold(
      appBar: AppBar(title: Text('$title · ${people.length}'), actions: [
        IconButton(tooltip: 'Refresh', onPressed: load, icon: const Icon(Icons.refresh)),
      ]),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: TextField(
            controller: search,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: 'Search $title', prefixIcon: const Icon(Icons.search),
              suffixIcon: q.isEmpty ? null : IconButton(
                onPressed: () { search.clear(); setState(() {}); },
                icon: const Icon(Icons.close)),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
            ),
          ),
        ),
        if (loading) const LinearProgressIndicator(),
        if (error != null) Expanded(child: Center(child: Column(
          mainAxisSize: MainAxisSize.min, children: [
            Text(error!, textAlign: TextAlign.center),
            TextButton(onPressed: load, child: const Text('Try again')),
          ],
        ))),
        if (error == null) Expanded(child: filtered.isEmpty
          ? Center(child: Text(people.isEmpty ? 'No $title yet' : 'No people found'))
          : RefreshIndicator(onRefresh: load, child: ListView.separated(
              itemCount: filtered.length,
              separatorBuilder: (_,__) => const Divider(height: 1, indent: 76),
              itemBuilder: (context, index) {
                final p = filtered[index];
                final state = p['follow_state']?.toString() ?? 'none';
                final isBusy = busy.contains(p['id'].toString());
                return ListTile(
                  leading: PulseAvatar(repo: widget.store.repo, path: p['avatar_path'],
                    userId: p['id'].toString(), name: p['display_name'], radius: 24),
                  title: Text(p['display_name']?.toString() ?? 'Pulse user',
                    maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: Text('@${p['username'] ?? 'pulse_user'}'),
                  trailing: p['id'].toString() == widget.store.uid ? null : OutlinedButton(
                    onPressed: isBusy ? null : () => toggle(p),
                    child: isBusy ? const SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2))
                      : Text(state == 'accepted' ? 'Following' : state == 'pending' ? 'Requested' : 'Follow'),
                  ),
                );
              },
            ))),
      ]),
    );
  }
}
