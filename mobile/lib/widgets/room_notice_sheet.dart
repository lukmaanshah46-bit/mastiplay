import 'package:flutter/material.dart';

/// Resolves safe, unclipped typography for Room Notices across all styles, scripts & emojis.
TextStyle buildRoomNoticeTextStyle(
  String fontKey, {
  double fontSize = 14,
  Color color = Colors.white,
}) {
  const shadows = [Shadow(color: Colors.black54, blurRadius: 4)];
  const double safeHeight = 1.55;
  switch (fontKey) {
    case 'royal_serif':
      return TextStyle(
        fontFamily: 'serif',
        fontSize: fontSize,
        fontWeight: FontWeight.w600,
        height: safeHeight,
        letterSpacing: 0.35,
        color: color,
        shadows: shadows,
      );
    case 'neon_mono':
      return TextStyle(
        fontFamily: 'monospace',
        fontSize: fontSize - 0.5,
        fontWeight: FontWeight.w600,
        height: safeHeight,
        letterSpacing: 0.4,
        color: color,
        shadows: shadows,
      );
    case 'script':
      return TextStyle(
        fontFamily: 'serif',
        fontStyle: FontStyle.italic,
        fontSize: fontSize + 0.5,
        fontWeight: FontWeight.w600,
        height: safeHeight,
        letterSpacing: 0.3,
        color: color,
        shadows: shadows,
      );
    case 'bold_poster':
      return TextStyle(
        fontSize: fontSize + 0.5,
        fontWeight: FontWeight.w800,
        height: safeHeight,
        letterSpacing: 0.45,
        color: color,
        shadows: shadows,
      );
    case 'classic':
    default:
      return TextStyle(
        fontSize: fontSize,
        fontWeight: FontWeight.w500,
        height: safeHeight,
        letterSpacing: 0.2,
        color: color,
        shadows: shadows,
      );
  }
}

const List<Map<String, String>> kNoticeFontOptions = [
  {'id': 'classic', 'label': 'Classic Sans'},
  {'id': 'royal_serif', 'label': 'Royal Serif'},
  {'id': 'neon_mono', 'label': 'Neon Mono'},
  {'id': 'script', 'label': 'Italic Script'},
  {'id': 'bold_poster', 'label': 'Heavy Bold'},
];

const List<String> kNoticeQuickEmojis = [
  '👑', '✨', '🔥', '❤️', '🥳', '🎤', '🎵', '🌹',
  '🏆', '💫', '🙏', '🎉', '💎', '⚡', '🕊️', '🦋',
  '🌟', '🎈', '💥', '🤗', '😍', '🤝', '🎯', '🪅',
];

String _toMathematicalFont(String input, String mode) {
  final out = StringBuffer();
  for (final rune in input.runes) {
    if (mode == 'bold') {
      if (rune >= 65 && rune <= 90) {
        out.writeCharCode(0x1D400 + (rune - 65));
        continue;
      }
      if (rune >= 97 && rune <= 122) {
        out.writeCharCode(0x1D41A + (rune - 97));
        continue;
      }
      if (rune >= 48 && rune <= 57) {
        out.writeCharCode(0x1D7CE + (rune - 48));
        continue;
      }
    } else if (mode == 'double') {
      if (rune >= 65 && rune <= 90) {
        const specials = {67: 0x2102, 72: 0x210D, 78: 0x2115, 80: 0x2119, 81: 0x211A, 82: 0x211D, 90: 0x2124};
        out.writeCharCode(specials[rune] ?? (0x1D538 + (rune - 65)));
        continue;
      }
      if (rune >= 97 && rune <= 122) {
        out.writeCharCode(0x1D552 + (rune - 97));
        continue;
      }
    } else if (mode == 'script') {
      if (rune >= 65 && rune <= 90) {
        out.writeCharCode(0x1D4D0 + (rune - 65));
        continue;
      }
      if (rune >= 97 && rune <= 122) {
        out.writeCharCode(0x1D4EA + (rune - 97));
        continue;
      }
    }
    out.writeCharCode(rune);
  }
  return out.toString();
}

Future<void> openRoomNoticeSheet({
  required BuildContext context,
  required String roomTitle,
  required String currentNotice,
  required String currentFont,
  required String updatedBy,
  required bool canEdit,
  required Color accentColor,
  required Future<void> Function(String text, String font) onSave,
}) async {
  final ctrl = TextEditingController(text: currentNotice);
  String selectedFont = currentFont.isEmpty ? 'classic' : currentFont;
  bool editing = canEdit && currentNotice.trim().isEmpty;
  bool saving = false;

  await showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: const Color(0xFF140D2A),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setS) {
        final bottomInset = MediaQuery.of(ctx).viewInsets.bottom;
        final textLen = ctrl.text.characters.length;
        return Padding(
          padding: EdgeInsets.fromLTRB(16, 14, 16, 16 + bottomInset),
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.84),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: accentColor.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: accentColor.withValues(alpha: 0.45)),
                        ),
                        child: Icon(Icons.campaign_rounded, color: accentColor, size: 20),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Room Notice & Announcement',
                              style: TextStyle(color: Colors.white, fontSize: 15.5, fontWeight: FontWeight.bold),
                            ),
                            Text(
                              roomTitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: Colors.white60, fontSize: 11.5),
                            ),
                          ],
                        ),
                      ),
                      if (canEdit)
                        TextButton.icon(
                          onPressed: () => setS(() => editing = !editing),
                          icon: Icon(editing ? Icons.visibility_rounded : Icons.edit_rounded, size: 16, color: accentColor),
                          label: Text(
                            editing ? 'Preview' : 'Edit',
                            style: TextStyle(color: accentColor, fontWeight: FontWeight.bold, fontSize: 12),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (!editing) ...[
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            accentColor.withValues(alpha: 0.14),
                            Colors.white.withValues(alpha: 0.04),
                          ],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: accentColor.withValues(alpha: 0.42)),
                      ),
                      child: ctrl.text.trim().isEmpty
                          ? const Padding(
                              padding: EdgeInsets.symmetric(vertical: 14),
                              child: Text(
                                'No Room Notice set yet.\nModerators (Owner / Super Admin / Admin) can add up to 2000 letters with all fonts & emojis.',
                                style: TextStyle(color: Colors.white60, fontSize: 13, height: 1.5),
                              ),
                            )
                          : SelectableText(
                              ctrl.text.trim(),
                              style: buildRoomNoticeTextStyle(selectedFont, fontSize: 14.5, color: Colors.white),
                            ),
                    ),
                    if (updatedBy.isNotEmpty && ctrl.text.trim().isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(
                        'Posted by $updatedBy • Shows automatically in chat on entry',
                        style: const TextStyle(color: Colors.white54, fontSize: 11),
                      ),
                    ],
                  ] else ...[
                    const Text(
                      'Font Style (Zero clipping • Supports all Unicode fonts & emojis)',
                      style: TextStyle(color: Colors.white70, fontSize: 11.5, fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 6),
                    SizedBox(
                      height: 36,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: kNoticeFontOptions.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 8),
                        itemBuilder: (_, i) {
                          final opt = kNoticeFontOptions[i];
                          final active = selectedFont == opt['id'];
                          return ChoiceChip(
                            label: Text(
                              opt['label']!,
                              style: buildRoomNoticeTextStyle(
                                opt['id']!,
                                fontSize: 11.5,
                                color: active ? Colors.black : Colors.white,
                              ).copyWith(height: 1.15, shadows: const []),
                            ),
                            selected: active,
                            selectedColor: accentColor,
                            backgroundColor: Colors.white.withValues(alpha: 0.08),
                            onSelected: (_) => setS(() => selectedFont = opt['id']!),
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        ActionChip(
                          label: const Text('𝐁𝐨𝐥𝐝 Fancy', style: TextStyle(fontSize: 11, color: Colors.white)),
                          backgroundColor: Colors.white.withValues(alpha: 0.1),
                          onPressed: () {
                            if (ctrl.text.isEmpty) return;
                            setS(() => ctrl.text = _toMathematicalFont(ctrl.text, 'bold'));
                          },
                        ),
                        ActionChip(
                          label: const Text('𝓢𝓬𝓻𝓲𝓹𝓽 Fancy', style: TextStyle(fontSize: 11, color: Colors.white)),
                          backgroundColor: Colors.white.withValues(alpha: 0.1),
                          onPressed: () {
                            if (ctrl.text.isEmpty) return;
                            setS(() => ctrl.text = _toMathematicalFont(ctrl.text, 'script'));
                          },
                        ),
                        ActionChip(
                          label: const Text('ℝ𝕠𝕪𝕒𝕝 Fancy', style: TextStyle(fontSize: 11, color: Colors.white)),
                          backgroundColor: Colors.white.withValues(alpha: 0.1),
                          onPressed: () {
                            if (ctrl.text.isEmpty) return;
                            setS(() => ctrl.text = _toMathematicalFont(ctrl.text, 'double'));
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      height: 36,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: kNoticeQuickEmojis.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 4),
                        itemBuilder: (_, i) {
                          final em = kNoticeQuickEmojis[i];
                          return InkWell(
                            borderRadius: BorderRadius.circular(10),
                            onTap: () {
                              final sel = ctrl.selection;
                              final pos = sel.isValid && sel.start >= 0 ? sel.start : ctrl.text.length;
                              final next = ctrl.text.replaceRange(pos, pos, em);
                              if (next.characters.length <= 2000) {
                                setS(() {
                                  ctrl.text = next;
                                  ctrl.selection = TextSelection.collapsed(offset: pos + em.length);
                                });
                              }
                            },
                            child: Container(
                              width: 34,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.08),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(em, style: const TextStyle(fontSize: 18)),
                            ),
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: ctrl,
                      maxLines: 8,
                      minLines: 4,
                      maxLength: 2000,
                      onChanged: (_) => setS(() {}),
                      style: buildRoomNoticeTextStyle(selectedFont, fontSize: 14, color: Colors.white),
                      decoration: InputDecoration(
                        hintText: 'Write welcome notice, room rules, timings or greetings (supports 1000+ letters, Hindi/English/Unicode fonts & emojis)...',
                        hintStyle: const TextStyle(color: Colors.white38, fontSize: 12.5, height: 1.4),
                        counterText: '$textLen / 2000 chars (Min 1000+ supported)',
                        counterStyle: TextStyle(color: accentColor, fontSize: 11),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                        filled: true,
                        fillColor: Colors.white.withValues(alpha: 0.06),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide(color: accentColor.withValues(alpha: 0.4)),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        if (ctrl.text.isNotEmpty)
                          OutlinedButton(
                            onPressed: saving
                                ? null
                                : () async {
                                    setS(() => saving = true);
                                    await onSave('', selectedFont);
                                    if (ctx.mounted) Navigator.of(ctx).pop();
                                  },
                            child: const Text('Clear Notice'),
                          ),
                        const Spacer(),
                        FilledButton.icon(
                          style: FilledButton.styleFrom(backgroundColor: accentColor, foregroundColor: Colors.black),
                          onPressed: saving
                              ? null
                              : () async {
                                  setS(() => saving = true);
                                  await onSave(ctrl.text.trim(), selectedFont);
                                  if (ctx.mounted) Navigator.of(ctx).pop();
                                },
                          icon: saving
                              ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                              : const Icon(Icons.check_rounded, size: 18),
                          label: Text(saving ? 'Saving...' : 'Publish Room Notice'),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    ),
  );
  ctrl.dispose();
}
