import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/masti_models.dart';
import '../state/app_state.dart';

typedef MastiJoinRoomCallback = Future<void> Function(String roomId);
typedef MastiPlayTrackCallback = Future<void> Function(Map<String, dynamic> track);

Future<void> showMastiAiSheet(
  BuildContext context, {
  int initialTab = 0,
  String? initialQuery,
  MastiJoinRoomCallback? onJoinRoom,
  MastiPlayTrackCallback? onPlayTrack,
}) async {
  final app = context.read<AppState>();
  app.refreshAssistantState();
  await showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _MastiAiSheet(
      initialTab: initialTab,
      initialQuery: initialQuery,
      onJoinRoom: onJoinRoom,
      onPlayTrack: onPlayTrack,
    ),
  );
}

class _MastiAiSheet extends StatefulWidget {
  final int initialTab;
  final String? initialQuery;
  final MastiJoinRoomCallback? onJoinRoom;
  final MastiPlayTrackCallback? onPlayTrack;

  const _MastiAiSheet({
    required this.initialTab,
    this.initialQuery,
    this.onJoinRoom,
    this.onPlayTrack,
  });

  @override
  State<_MastiAiSheet> createState() => _MastiAiSheetState();
}

class _MastiAiSheetState extends State<_MastiAiSheet> with SingleTickerProviderStateMixin {
  late final TabController _tabCtrl;
  final _queryCtrl = TextEditingController();
  final _taskCtrl = TextEditingController();
  final _dueCtrl = TextEditingController(text: 'Today');
  final _noteCtrl = TextEditingController();
  String _taskPriority = 'normal';
  bool _busy = false;
  Map<String, dynamic>? _devInfo;

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 4, vsync: this, initialIndex: widget.initialTab);
    _loadDevInfo();
    if (widget.initialQuery != null && widget.initialQuery!.trim().isNotEmpty) {
      _queryCtrl.text = widget.initialQuery!;
      WidgetsBinding.instance.addPostFrameCallback((_) => _runQuery(widget.initialQuery!));
    }
  }

  Future<void> _loadDevInfo() async {
    try {
      final info = await context.read<AppState>().native.getDeviceBuildInfo();
      if (mounted) setState(() => _devInfo = info);
    } catch (_) {}
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    _queryCtrl.dispose();
    _taskCtrl.dispose();
    _dueCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _runQuery(String raw) async {
    final q = raw.trim();
    if (q.isEmpty || _busy) return;
    setState(() => _busy = true);
    try {
      await context.read<AppState>().askAssistant(q);
      _queryCtrl.clear();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final theme = app.activeTheme;

    return DraggableScrollableSheet(
      initialChildSize: 0.84,
      minChildSize: 0.55,
      maxChildSize: 0.95,
      builder: (ctx, scrollCtrl) => Container(
        decoration: BoxDecoration(
          color: theme.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          border: Border.all(color: theme.accent.withValues(alpha: 0.35)),
        ),
        child: Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 42,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.white24,
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 12, 4),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 17,
                    backgroundColor: theme.primary.withValues(alpha: 0.25),
                    child: Icon(Icons.auto_awesome, color: theme.accent, size: 19),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Masti AI Framework',
                          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
                        ),
                        Text(
                          'Mode: ${app.aiResponseMode.toUpperCase()} • Shield ${app.aiPrivacyMask ? "ON" : "OFF"} • ${app.aiPendingTasksCount} Tasks',
                          style: TextStyle(color: theme.accent, fontSize: 11),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, color: Colors.white70),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),
            TabBar(
              controller: _tabCtrl,
              indicatorColor: theme.accent,
              labelColor: theme.accent,
              unselectedLabelColor: Colors.white60,
              labelStyle: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
              tabs: [
                const Tab(icon: Icon(Icons.chat_bubble_outline, size: 16), text: 'AI Ask'),
                Tab(
                  icon: Badge(
                    isLabelVisible: app.aiPendingTasksCount > 0,
                    label: Text('${app.aiPendingTasksCount}'),
                    child: const Icon(Icons.task_alt, size: 16),
                  ),
                  text: 'Tasks',
                ),
                const Tab(icon: Icon(Icons.shield_outlined, size: 16), text: 'Memory'),
                const Tab(icon: Icon(Icons.devices_other, size: 16), text: 'Device'),
              ],
            ),
            Expanded(
              child: TabBarView(
                controller: _tabCtrl,
                children: [
                  _buildAskTab(app, theme),
                  _buildTasksTab(app, theme),
                  _buildMemoryTab(app, theme),
                  _buildDeviceTab(app, theme),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAskTab(AppState app, MastiTheme theme) {
    final quickPrompts = [
      'Live rooms',
      'Play Mewati hits',
      'Royal gifts & car entry',
      'Device status',
      'What is WebRTC?',
      'Add task: Night room stream 9pm',
    ];

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
          child: Row(
            children: ['compact', 'standard', 'comprehensive'].map((m) {
              final active = app.aiResponseMode == m;
              return Padding(
                padding: const EdgeInsets.only(right: 6),
                child: ChoiceChip(
                  label: Text(m[0].toUpperCase() + m.substring(1), style: const TextStyle(fontSize: 11)),
                  selected: active,
                  selectedColor: theme.primary.withValues(alpha: 0.35),
                  onSelected: (_) => app.updateAiPreferences(responseMode: m),
                ),
              );
            }).toList(),
          ),
        ),
        SizedBox(
          height: 36,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            itemCount: quickPrompts.length,
            separatorBuilder: (_, _) => const SizedBox(width: 6),
            itemBuilder: (_, idx) => ActionChip(
              label: Text(quickPrompts[idx], style: const TextStyle(fontSize: 11)),
              onPressed: () => _runQuery(quickPrompts[idx]),
            ),
          ),
        ),
        const SizedBox(height: 6),
        Expanded(
          child: app.aiHistory.isEmpty
              ? const Center(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: Text(
                      'Ask Masti AI for live rooms, songs, real-time web info, gifts/royal entry details, scheduled tasks, or launching permitted device apps.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.white60, fontSize: 13),
                    ),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  itemCount: app.aiHistory.length,
                  itemBuilder: (_, idx) => _buildHistoryCard(app, theme, app.aiHistory[idx]),
                ),
        ),
        if (_busy) const LinearProgressIndicator(minHeight: 2),
        Padding(
          padding: EdgeInsets.fromLTRB(12, 8, 12, MediaQuery.of(context).viewInsets.bottom + 12),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _queryCtrl,
                  style: const TextStyle(color: Colors.white, fontSize: 13),
                  textInputAction: TextInputAction.send,
                  onSubmitted: _runQuery,
                  decoration: InputDecoration(
                    hintText: 'Search web, live rooms, songs, tasks or apps...',
                    hintStyle: const TextStyle(color: Colors.white54, fontSize: 12),
                    filled: true,
                    fillColor: theme.background,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(24),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: _busy ? null : () => _runQuery(_queryCtrl.text),
                style: FilledButton.styleFrom(shape: const CircleBorder(), padding: const EdgeInsets.all(12)),
                child: const Icon(Icons.send_rounded, size: 18),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildHistoryCard(AppState app, MastiTheme theme, Map<String, dynamic> item) {
    final actions = (item['actions'] is List) ? (item['actions'] as List) : const [];
    final sections = (item['sections'] is List) ? (item['sections'] as List) : const [];
    return Card(
      color: theme.background,
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: theme.accent.withValues(alpha: 0.22)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  item['needsClarification'] == true ? Icons.help_outline : Icons.auto_awesome,
                  size: 14,
                  color: theme.accent,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    item['query']?.toString() ?? 'Query',
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(
                    color: theme.primary.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '${item['intent'] ?? 'ai'} • ${item['mode'] ?? 'standard'}',
                    style: TextStyle(color: theme.accent, fontSize: 9, fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              item['summary']?.toString() ?? '',
              style: const TextStyle(color: Colors.white70, fontSize: 12, height: 1.35),
            ),
            if (sections.isNotEmpty) ...[
              const SizedBox(height: 8),
              ...sections.map((s) {
                final sec = Map<String, dynamic>.from(s as Map);
                final items = (sec['items'] is List) ? (sec['items'] as List) : const [];
                return Container(
                  width: double.infinity,
                  margin: const EdgeInsets.only(top: 4),
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.04),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        sec['title']?.toString() ?? 'Details',
                        style: TextStyle(color: theme.accent, fontSize: 10, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 3),
                      ...items.map((x) => Text('• $x', style: const TextStyle(color: Colors.white60, fontSize: 10))),
                    ],
                  ),
                );
              }),
            ],
            if (actions.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: actions.map((rawAct) {
                  final act = Map<String, dynamic>.from(rawAct as Map);
                  final type = act['type']?.toString() ?? '';
                  final label = act['label']?.toString() ?? 'Action';
                  return ActionChip(
                    avatar: Icon(
                      type == 'join_room'
                          ? Icons.meeting_room
                          : type == 'play_track'
                              ? Icons.play_arrow
                              : type == 'launch_app'
                                  ? Icons.open_in_new
                                  : Icons.bolt,
                      size: 14,
                    ),
                    label: Text(label, style: const TextStyle(fontSize: 11)),
                    onPressed: () async {
                      if (type == 'prompt') {
                        await _runQuery(act['payload']?.toString() ?? label);
                      } else if (type == 'open_tab') {
                        _tabCtrl.animateTo(1);
                      } else if (type == 'launch_app') {
                        final pkg = act['payload']?.toString() ?? '';
                        final ok = await app.native.launchApk(pkg);
                        _snack(ok ? 'Launched $label' : 'Could not launch $label');
                      } else if (type == 'join_room') {
                        final rid = act['payload']?.toString() ?? '';
                        if (widget.onJoinRoom != null) {
                          if (mounted) Navigator.pop(context);
                          await widget.onJoinRoom!(rid);
                        } else {
                          _snack('Open Discover tab to join room $rid');
                        }
                      } else if (type == 'play_track' && act['payload'] is Map) {
                        final tr = Map<String, dynamic>.from(act['payload'] as Map);
                        if (widget.onPlayTrack != null) {
                          if (mounted) Navigator.pop(context);
                          await widget.onPlayTrack!(tr);
                        } else {
                          _snack('Enter any Room -> Audio tab to play "${tr['title']}"');
                        }
                      }
                    },
                  );
                }).toList(),
              ),
            ],
            const SizedBox(height: 6),
            Text(
              'Source: ${item['verifiedSource'] ?? 'MastiPlay'}',
              style: const TextStyle(color: Colors.white38, fontSize: 10),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTasksTab(AppState app, MastiTheme theme) {
    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        Card(
          color: theme.background,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('New Task / Schedule Reminder', style: TextStyle(color: theme.accent, fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                TextField(
                  controller: _taskCtrl,
                  style: const TextStyle(color: Colors.white, fontSize: 13),
                  decoration: const InputDecoration(
                    labelText: 'Task or Event Reminder',
                    hintText: 'e.g. Go Live at 9 PM Mehfil Room',
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _dueCtrl,
                        style: const TextStyle(color: Colors.white, fontSize: 12),
                        decoration: const InputDecoration(labelText: 'Schedule / Due'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    DropdownButton<String>(
                      value: _taskPriority,
                      dropdownColor: theme.surface,
                      items: const [
                        DropdownMenuItem(value: 'low', child: Text('Low', style: TextStyle(color: Colors.white))),
                        DropdownMenuItem(value: 'normal', child: Text('Normal', style: TextStyle(color: Colors.white))),
                        DropdownMenuItem(value: 'high', child: Text('High', style: TextStyle(color: Colors.amber))),
                      ],
                      onChanged: (v) {
                        if (v != null) setState(() => _taskPriority = v);
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    icon: const Icon(Icons.add_task),
                    label: const Text('Save Task & Schedule'),
                    onPressed: () async {
                      final t = _taskCtrl.text.trim();
                      if (t.isEmpty) return;
                      await app.addAiTask(t, dueAtLabel: _dueCtrl.text.trim(), priority: _taskPriority);
                      _taskCtrl.clear();
                      _snack('Task saved cleanly');
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        ...app.aiTasks.map((t) {
          final done = t['status'] == 'done';
          final priority = t['priority']?.toString() ?? 'normal';
          return Card(
            color: theme.background,
            child: ListTile(
              leading: Checkbox(
                value: done,
                onChanged: (_) => app.toggleAiTask(t['id'].toString()),
              ),
              title: Text(
                t['title']?.toString() ?? '',
                style: TextStyle(
                  color: done ? Colors.white38 : Colors.white,
                  decoration: done ? TextDecoration.lineThrough : null,
                  fontSize: 13,
                ),
              ),
              subtitle: Text(
                'Due: ${t['dueAtLabel'] ?? 'Today'} • ${priority.toUpperCase()}',
                style: TextStyle(
                  color: priority == 'high' ? Colors.amber : Colors.white54,
                  fontSize: 11,
                ),
              ),
              trailing: IconButton(
                icon: const Icon(Icons.delete_outline, color: Colors.redAccent, size: 18),
                onPressed: () => app.deleteAiTask(t['id'].toString()),
              ),
            ),
          );
        }),
      ],
    );
  }

  Widget _buildMemoryTab(AppState app, MastiTheme theme) {
    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        SwitchListTile(
          value: app.aiPrivacyMask,
          title: const Text('Privacy & Security Redaction Shield', style: TextStyle(color: Colors.white, fontSize: 14)),
          subtitle: const Text(
            'Automatically masks OTPs, phone numbers, card IDs & secrets from AI logs.',
            style: TextStyle(color: Colors.white60, fontSize: 11),
          ),
          onChanged: (val) => app.updateAiPreferences(privacyMask: val),
        ),
        const Divider(color: Colors.white12),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            children: [
              const Expanded(
                child: Text('Response Modularity', style: TextStyle(color: Colors.white, fontSize: 13)),
              ),
              DropdownButton<String>(
                value: app.aiResponseMode,
                dropdownColor: theme.surface,
                items: const [
                  DropdownMenuItem(value: 'compact', child: Text('Compact', style: TextStyle(color: Colors.white))),
                  DropdownMenuItem(value: 'standard', child: Text('Standard', style: TextStyle(color: Colors.white))),
                  DropdownMenuItem(value: 'comprehensive', child: Text('Comprehensive', style: TextStyle(color: Colors.white))),
                ],
                onChanged: (v) {
                  if (v != null) app.updateAiPreferences(responseMode: v);
                },
              ),
            ],
          ),
        ),
        Row(
          children: [
            const Expanded(
              child: Text('Preferred Assistant Language', style: TextStyle(color: Colors.white, fontSize: 13)),
            ),
            DropdownButton<String>(
              value: app.aiLanguage,
              dropdownColor: theme.surface,
              items: const [
                DropdownMenuItem(value: 'hi', child: Text('Hindi (हिंदी)', style: TextStyle(color: Colors.white))),
                DropdownMenuItem(value: 'hinglish', child: Text('Hinglish', style: TextStyle(color: Colors.white))),
                DropdownMenuItem(value: 'en', child: Text('English', style: TextStyle(color: Colors.white))),
              ],
              onChanged: (v) {
                if (v != null) app.updateAiPreferences(language: v);
              },
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _noteCtrl,
                style: const TextStyle(color: Colors.white, fontSize: 13),
                decoration: const InputDecoration(
                  labelText: 'Save Memory Preference / Note',
                  hintText: 'e.g. Prefer Mewati songs at 9 PM',
                ),
              ),
            ),
            const SizedBox(width: 8),
            FilledButton(
              onPressed: () async {
                final txt = _noteCtrl.text.trim();
                if (txt.isEmpty) return;
                try {
                  await app.updateAiPreferences(addNote: txt);
                  _noteCtrl.clear();
                  _snack('Saved to Memory Vault');
                } catch (e) {
                  _snack('$e');
                }
              },
              child: const Text('Save'),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (app.aiSavedNotes.isNotEmpty) ...[
          Text('Saved Memory Vault', style: TextStyle(color: theme.accent, fontWeight: FontWeight.bold, fontSize: 12)),
          const SizedBox(height: 6),
          ...app.aiSavedNotes.map(
            (n) => Card(
              color: theme.background,
              child: ListTile(
                dense: true,
                leading: Icon(Icons.bookmark_added_outlined, color: theme.accent, size: 16),
                title: Text(n['text']?.toString() ?? '', style: const TextStyle(color: Colors.white, fontSize: 12)),
              ),
            ),
          ),
        ],
        const SizedBox(height: 12),
        OutlinedButton.icon(
          icon: const Icon(Icons.cleaning_services_outlined, size: 16),
          label: const Text('Clear Assistant Session History'),
          onPressed: () async {
            await app.clearAiHistory();
            _snack('Assistant history cleared');
          },
        ),
      ],
    );
  }

  Widget _buildDeviceTab(AppState app, MastiTheme theme) {
    final allowed = app.visibleAllowedApps;
    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        Card(
          color: theme.background,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Device State & Network Diagnostics', style: TextStyle(color: theme.accent, fontWeight: FontWeight.bold)),
                const SizedBox(height: 6),
                Text(
                  'App Version: v${_devInfo?['versionName'] ?? '1.0.10'} (Code ${_devInfo?['versionCode'] ?? '7012'})',
                  style: const TextStyle(color: Colors.white70, fontSize: 12),
                ),
                Text(
                  'ABI / SDK: ${_devInfo?['abi'] ?? 'arm64-v8a'} • Android SDK ${_devInfo?['sdkInt'] ?? '-'}',
                  style: const TextStyle(color: Colors.white70, fontSize: 12),
                ),
                Text(
                  'Server: ${app.backendOnline ? "Connected" : "Offline"} (${app.api.baseUrl})',
                  style: TextStyle(color: app.backendOnline ? Colors.greenAccent : Colors.amber, fontSize: 11),
                ),
                Text(
                  'Active Voice Room: ${app.activeRealtime != null ? "Live WebRTC + DSP" : "Standby"}',
                  style: const TextStyle(color: Colors.white70, fontSize: 12),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        Text(
          'Permitted App Launcher (${allowed.length})',
          style: TextStyle(color: theme.accent, fontWeight: FontWeight.bold, fontSize: 13),
        ),
        const SizedBox(height: 6),
        if (allowed.isEmpty)
          const Text(
            'No permitted apps enabled yet. Select apps in Me -> Device Permitted Apps to launch them from anywhere.',
            style: TextStyle(color: Colors.white54, fontSize: 12),
          )
        else
          ...allowed.map(
            (a) => Card(
              color: theme.background,
              child: ListTile(
                dense: true,
                leading: const Icon(Icons.apps_rounded, color: Colors.cyanAccent),
                title: Text(a['label']?.toString() ?? 'App', style: const TextStyle(color: Colors.white, fontSize: 13)),
                subtitle: Text(a['packageName']?.toString() ?? '', style: const TextStyle(color: Colors.white54, fontSize: 10)),
                trailing: FilledButton.tonal(
                  onPressed: () async {
                    final ok = await app.native.launchApk(a['packageName']?.toString() ?? '');
                    _snack(ok ? 'Opening ${a['label']}' : 'Launch failed');
                  },
                  child: const Text('Launch'),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
