import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:provider/provider.dart';
import '../models/masti_models.dart';
import '../state/app_state.dart';

void showSocialListsSheet(BuildContext context, AppState app, {int initialTab = 0}) {
  app.refreshSocial();
  int activeTab = initialTab.clamp(0, 2);

  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setSheetState) {
        final state = ctx.watch<AppState>();
        final lists = [state.followingUsers, state.followerUsers, state.friendUsers];
        final titles = [
          'Following (${state.followingUsers.length})',
          'Followers (${state.followerUsers.length})',
          'Friends (${state.friendUsers.length})',
        ];
        final items = lists[activeTab];

        return SizedBox(
          height: MediaQuery.of(ctx).size.height * 0.72,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: List.generate(3, (i) {
                    final sel = activeTab == i;
                    return Expanded(
                      child: Padding(
                        padding: EdgeInsets.only(right: i < 2 ? 6 : 0),
                        child: ChoiceChip(
                          label: Center(
                            child: Text(titles[i], style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                          ),
                          selected: sel,
                          onSelected: (_) => setSheetState(() => activeTab = i),
                        ),
                      ),
                    );
                  }),
                ),
                const SizedBox(height: 8),
                Text(
                  activeTab == 2
                      ? 'Mutual Friends can exchange Unlimited DM messages, photos & audio!'
                      : 'Non-friends / 1-way followers have a 3-message Inbox limit until mutual Friends.',
                  style: const TextStyle(color: Colors.white70, fontSize: 11),
                ),
                const SizedBox(height: 8),
                Expanded(
                  child: items.isEmpty
                      ? const Center(
                          child: Text(
                            'No users in this list yet — search in Discover or tap someone in a Room!',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: Colors.white60),
                          ),
                        )
                      : ListView.builder(
                          itemCount: items.length,
                          itemBuilder: (_, idx) {
                            final u = items[idx];
                            final uid = u['id']?.toString() ?? '';
                            final iFollow = state.isFollowingUser(uid) || (u['iFollow'] == true);
                            final isFriend = state.isFriendUser(uid) || (u['isFriend'] == true);
                            final avatarUrl = u['avatarUrl']?.toString() ?? '';
                            final avatarProv = safeAvatarProvider(avatarUrl);
                            final name = u['displayName']?.toString() ?? 'User';
                            return ListTile(
                              leading: CircleAvatar(
                                backgroundImage: avatarProv,
                                child: avatarProv == null ? Text(name.characters.first.toUpperCase()) : null,
                              ),
                              title: Text('$name (${u['mastiId'] ?? uid})', style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.bold)),
                              subtitle: Text(
                                isFriend ? 'Mutual Friend • Unlimited Chat' : (iFollow ? 'Following • 3 msg DM limit' : 'Follower • Follow back for Friends'),
                                style: TextStyle(fontSize: 11, color: isFriend ? Colors.greenAccent : Colors.amberAccent),
                              ),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(
                                    tooltip: 'Direct Message (Inbox)',
                                    icon: const Icon(Icons.mail_outline_rounded, color: Colors.amber),
                                    onPressed: () {
                                      Navigator.pop(ctx);
                                      showDirectChatSheet(context, state, u);
                                    },
                                  ),
                                  FilledButton.tonal(
                                    onPressed: () async {
                                      final msg = await state.toggleFollowUser(uid);
                                      if (ctx.mounted && msg != null) {
                                        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
                                      }
                                    },
                                    child: Text(isFriend ? 'Friend' : (iFollow ? 'Following' : 'Follow Back'), style: const TextStyle(fontSize: 11)),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}

void showInboxThreadsSheet(BuildContext context, AppState app, {GlobalKey? screenCaptureKey}) {
  app.refreshInbox();
  app.refreshSocial();

  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setSheetState) {
        final state = ctx.watch<AppState>();
        return SizedBox(
          height: MediaQuery.of(ctx).size.height * 0.72,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Inbox (Messages & Media)', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                    TextButton.icon(
                      icon: const Icon(Icons.people_alt_outlined, size: 18),
                      label: const Text('Friends / Followers'),
                      onPressed: () {
                        Navigator.pop(ctx);
                        showSocialListsSheet(context, state, initialTab: 2);
                      },
                    ),
                  ],
                ),
                const Text(
                  'Friends: Unlimited Chat | Followers: Max 3 Messages • Safety Filter Active',
                  style: TextStyle(color: Colors.amberAccent, fontSize: 11),
                ),
                const SizedBox(height: 8),
                Expanded(
                  child: state.inboxThreads.isEmpty
                      ? Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.mail_outline_rounded, size: 42, color: Colors.white54),
                              const SizedBox(height: 8),
                              const Text('No direct messages yet.', style: TextStyle(color: Colors.white70)),
                              const SizedBox(height: 10),
                              FilledButton.tonalIcon(
                                icon: const Icon(Icons.search),
                                label: const Text('Message a Friend or Follower'),
                                onPressed: () {
                                  Navigator.pop(ctx);
                                  showSocialListsSheet(context, state, initialTab: 1);
                                },
                              ),
                            ],
                          ),
                        )
                      : ListView.builder(
                          itemCount: state.inboxThreads.length,
                          itemBuilder: (_, idx) {
                            final t = state.inboxThreads[idx];
                            final partner = Map<String, dynamic>.from((t['partner'] as Map?) ?? {});
                            final last = (t['lastMessage'] as Map?) ?? {};
                            final isFriend = t['isFriend'] == true;
                            final rem = t['remaining'];
                            final type = last['type']?.toString() ?? 'text';
                            final preview = type == 'image'
                                ? '📷 Photo'
                                : (type == 'screenshot'
                                    ? '📸 Screenshot'
                                    : (type == 'audio' ? '🎤 Voice Audio' : (last['text']?.toString() ?? '')));
                            final avatar = partner['avatarUrl']?.toString() ?? '';
                            final avatarProv = safeAvatarProvider(avatar);
                            final name = partner['displayName']?.toString() ?? 'User';
                            return ListTile(
                              leading: CircleAvatar(
                                backgroundImage: avatarProv,
                                child: avatarProv == null ? Text(name.characters.first.toUpperCase()) : null,
                              ),
                              title: Text(name, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                              subtitle: Text(preview, maxLines: 1, overflow: TextOverflow.ellipsis),
                              trailing: Chip(
                                label: Text(
                                  isFriend ? 'Unlimited' : '${rem ?? 3}/3 left',
                                  style: const TextStyle(fontSize: 10),
                                ),
                                backgroundColor: isFriend
                                    ? Colors.green.withValues(alpha: 0.25)
                                    : Colors.amber.withValues(alpha: 0.25),
                              ),
                              onTap: () {
                                Navigator.pop(ctx);
                                showDirectChatSheet(context, state, partner, screenCaptureKey: screenCaptureKey);
                              },
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}

void showDirectChatSheet(
  BuildContext context,
  AppState app,
  Map<String, dynamic> partner, {
  GlobalKey? screenCaptureKey,
}) {
  final partnerId = partner['id']?.toString() ?? '';
  final partnerName = partner['displayName']?.toString() ?? 'User';
  final msgCtrl = TextEditingController();
  bool loaded = false;
  int lastSeenTick = -1;
  bool isFriend = partner['isFriend'] == true;
  int? remaining = isFriend ? null : 3;
  List<Map<String, dynamic>> messages = [];
  bool recordingAudio = false;
  bool sending = false;
  DateTime lastPoll = DateTime.fromMillisecondsSinceEpoch(0);

  Future<void> reloadThread(StateSetter setSheetState) async {
    final data = await app.fetchDirectThread(partnerId);
    if (data != null && context.mounted) {
      setSheetState(() {
        isFriend = data['isFriend'] == true;
        remaining = data['remaining'] as int?;
        messages = ((data['messages'] as List?) ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      });
    }
  }

  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setSheetState) {
        final tick = ctx.watch<AppState>().inboxUpdateTick;
        if (!loaded || tick != lastSeenTick || DateTime.now().difference(lastPoll).inSeconds >= 4) {
          loaded = true;
          lastSeenTick = tick;
          lastPoll = DateTime.now();
          reloadThread(setSheetState);
        }
        final limitBlocked = !isFriend && (remaining ?? 3) <= 0;

        Future<void> sendPayload({
          String type = 'text',
          String text = '',
          String mediaBase64 = '',
          String mediaName = '',
          int durationSec = 0,
          double skinRatio = 0.0,
        }) async {
          setSheetState(() => sending = true);
          final res = await app.sendDirectMessage(
            toUserId: partnerId,
            type: type,
            text: text,
            mediaBase64: mediaBase64,
            mediaName: mediaName,
            durationSec: durationSec,
            skinRatio: skinRatio,
          );
          if (!ctx.mounted) return;
          setSheetState(() => sending = false);
          if (res['ok'] == true) {
            if (type == 'text') msgCtrl.clear();
            setSheetState(() {
              isFriend = res['isFriend'] == true;
              remaining = res['remaining'] as int?;
              if (res['message'] is Map) {
                messages.add(Map<String, dynamic>.from(res['message'] as Map));
              }
            });
          } else {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text(res['error']?.toString() ?? 'Message could not be sent')),
            );
          }
        }

        return Padding(
          padding: EdgeInsets.fromLTRB(14, 12, 14, MediaQuery.of(ctx).viewInsets.bottom + 12),
          child: SizedBox(
            height: MediaQuery.of(ctx).size.height * 0.72,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(partnerName, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                          Text(
                            isFriend
                                ? 'Mutual Friends • Unlimited Messages'
                                : 'Follower / Non-Friend • ${remaining ?? 3} of 3 messages left',
                            style: TextStyle(fontSize: 11, color: isFriend ? Colors.greenAccent : Colors.amberAccent),
                          ),
                        ],
                      ),
                    ),
                    FilledButton.tonal(
                      onPressed: () async {
                        final msg = await app.toggleFollowUser(partnerId);
                        await reloadThread(setSheetState);
                        if (ctx.mounted && msg != null) {
                          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
                        }
                      },
                      child: Text(
                        isFriend ? 'Friends ✓' : (app.isFollowingUser(partnerId) ? 'Following' : 'Follow Back'),
                        style: const TextStyle(fontSize: 11),
                      ),
                    ),
                  ],
                ),
                const Divider(),
                Expanded(
                  child: messages.isEmpty
                      ? const Center(
                          child: Text(
                            'Send text, screenshot, photo or audio note.\nVulgar content is blocked automatically.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: Colors.white60, fontSize: 12),
                          ),
                        )
                      : ListView.builder(
                          itemCount: messages.length,
                          itemBuilder: (_, i) {
                            final m = messages[i];
                            final isMe = m['fromUserId'] == app.user?.id;
                            final type = m['type']?.toString() ?? 'text';
                            final mediaB64 = m['mediaBase64']?.toString() ?? '';
                            Uint8List? imgBytes;
                            if ((type == 'image' || type == 'screenshot') && mediaB64.isNotEmpty) {
                              try {
                                imgBytes = base64Decode(mediaB64);
                              } catch (_) {}
                            }
                            return Align(
                              alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
                              child: Container(
                                margin: const EdgeInsets.symmetric(vertical: 4),
                                padding: const EdgeInsets.all(10),
                                constraints: const BoxConstraints(maxWidth: 260),
                                decoration: BoxDecoration(
                                  color: isMe ? Colors.deepPurple.shade600 : Colors.grey.shade800,
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    if (imgBytes != null)
                                      Padding(
                                        padding: const EdgeInsets.only(bottom: 6),
                                        child: ClipRRect(
                                          borderRadius: BorderRadius.circular(10),
                                          child: Image.memory(imgBytes, width: 210, fit: BoxFit.cover),
                                        ),
                                      ),
                                    if (type == 'audio' && mediaB64.isNotEmpty)
                                      InkWell(
                                        onTap: () => app.native.playAudioBase64(mediaB64),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            const Icon(Icons.play_circle_fill, color: Colors.amberAccent, size: 24),
                                            const SizedBox(width: 6),
                                            Text('Play Voice Note (${m['durationSec'] ?? 2}s)',
                                                style: const TextStyle(color: Colors.white, fontSize: 12)),
                                          ],
                                        ),
                                      ),
                                    if ((m['text']?.toString() ?? '').isNotEmpty)
                                      Text(m['text'].toString(), style: const TextStyle(color: Colors.white, fontSize: 13)),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                ),
                if (limitBlocked)
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Colors.red.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Text(
                      '3-message follower limit reached! Follow each other as Friends for unlimited chat.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.amberAccent, fontSize: 12),
                    ),
                  )
                else
                  Row(
                    children: [
                      IconButton(
                        tooltip: 'Attach Photo',
                        icon: const Icon(Icons.photo_library_rounded, color: Colors.lightBlueAccent),
                        onPressed: sending
                            ? null
                            : () async {
                                final path = await app.native.pickLocalImagePath();
                                if (path == null) return;
                                final enc = await app.native.encodeSafeImageBase64(path);
                                if (enc['safe'] == false) {
                                  if (ctx.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(content: Text(enc['reason']?.toString() ?? 'Blocked by Photo Safety Filter')),
                                    );
                                  }
                                  return;
                                }
                                await sendPayload(
                                  type: 'image',
                                  mediaBase64: enc['base64']?.toString() ?? '',
                                  mediaName: enc['name']?.toString() ?? 'photo.jpg',
                                  skinRatio: (enc['skinRatio'] as num?)?.toDouble() ?? 0.0,
                                  text: '📷 Photo',
                                );
                              },
                      ),
                      IconButton(
                        tooltip: 'Send Screenshot',
                        icon: const Icon(Icons.screenshot_rounded, color: Colors.tealAccent),
                        onPressed: sending
                            ? null
                            : () async {
                                final boundary = screenCaptureKey?.currentContext?.findRenderObject() as RenderRepaintBoundary?;
                                if (boundary != null) {
                                  final img = await boundary.toImage(pixelRatio: 0.75);
                                  final byteData = await img.toByteData(format: ui.ImageByteFormat.png);
                                  if (byteData != null) {
                                    final b64 = base64Encode(byteData.buffer.asUint8List());
                                    await sendPayload(
                                      type: 'screenshot',
                                      mediaBase64: b64,
                                      mediaName: 'room_screenshot.png',
                                      text: '📸 Room Screenshot',
                                    );
                                    return;
                                  }
                                }
                                final path = await app.native.pickLocalImagePath();
                                if (path == null) return;
                                final enc = await app.native.encodeSafeImageBase64(path);
                                if (enc['safe'] == false) {
                                  if (ctx.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(content: Text(enc['reason']?.toString() ?? 'Blocked by Safety Filter')),
                                    );
                                  }
                                  return;
                                }
                                await sendPayload(
                                  type: 'screenshot',
                                  mediaBase64: enc['base64']?.toString() ?? '',
                                  mediaName: enc['name']?.toString() ?? 'screenshot.jpg',
                                  skinRatio: (enc['skinRatio'] as num?)?.toDouble() ?? 0.0,
                                  text: '📸 Screenshot',
                                );
                              },
                      ),
                      IconButton(
                        tooltip: recordingAudio ? 'Tap to Stop & Send Audio' : 'Record Audio Message',
                        icon: Icon(
                          recordingAudio ? Icons.stop_circle : Icons.mic_rounded,
                          color: recordingAudio ? Colors.redAccent : Colors.amberAccent,
                        ),
                        onPressed: sending
                            ? null
                            : () async {
                                if (!recordingAudio) {
                                  final started = await app.native.startVoiceNoteRecord();
                                  if (started['ok'] == true) {
                                    setSheetState(() => recordingAudio = true);
                                  } else if (ctx.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(content: Text(started['error']?.toString() ?? 'Allow microphone permission')),
                                    );
                                  }
                                } else {
                                  setSheetState(() => recordingAudio = false);
                                  final stopped = await app.native.stopVoiceNoteRecord();
                                  if (stopped['ok'] == true) {
                                    await sendPayload(
                                      type: 'audio',
                                      mediaBase64: stopped['base64']?.toString() ?? '',
                                      mediaName: 'voice_note.m4a',
                                      durationSec: (stopped['durationSec'] as num?)?.toInt() ?? 2,
                                      text: '🎤 Voice Note',
                                    );
                                  }
                                }
                              },
                      ),
                      Expanded(
                        child: TextField(
                          controller: msgCtrl,
                          decoration: const InputDecoration(
                            hintText: 'Type message...',
                            isDense: true,
                          ),
                          onSubmitted: (val) => sendPayload(type: 'text', text: val),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.send, color: Colors.amber),
                        onPressed: sending ? null : () => sendPayload(type: 'text', text: msgCtrl.text),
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
}
