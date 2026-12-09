import 'package:flutter/material.dart';

import '../theme.dart';

class MarkdownText extends StatelessWidget {
  const MarkdownText(this.text, {super.key, this.style = AppText.body});

  final String text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final blocks = parseBlocks(text);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < blocks.length; i++)
          Padding(
            padding: EdgeInsets.only(top: i == 0 ? 0 : _gapBefore(blocks, i)),
            child: _block(blocks[i]),
          ),
      ],
    );
  }

  static double _gapBefore(List<MdBlock> blocks, int i) {
    final prev = blocks[i - 1].kind;
    final cur = blocks[i].kind;
    final listItem = {MdKind.bullet, MdKind.numbered};
    if (listItem.contains(prev) && listItem.contains(cur)) return 4;
    return 10;
  }

  Widget _block(MdBlock b) {
    switch (b.kind) {
      case MdKind.code:
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: AppColors.surfaceRaised,
            borderRadius: BorderRadius.circular(8),
          ),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: SelectableText(b.text, style: AppText.mono13),
          ),
        );
      case MdKind.heading:
        return SelectableText.rich(TextSpan(
          style: style.copyWith(fontWeight: FontWeight.w600),
          children: inlineSpans(b.text, style),
        ));
      case MdKind.bullet:
      case MdKind.numbered:
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: b.kind == MdKind.bullet ? 16 : 22,
              child: Text(b.kind == MdKind.bullet ? '•' : '${b.number}.',
                  style: style.copyWith(color: AppColors.textSecondary)),
            ),
            Expanded(
              child: SelectableText.rich(
                  TextSpan(style: style, children: inlineSpans(b.text, style))),
            ),
          ],
        );
      case MdKind.paragraph:
        return SelectableText.rich(
            TextSpan(style: style, children: inlineSpans(b.text, style)));
    }
  }
}

enum MdKind { paragraph, heading, bullet, numbered, code }

class MdBlock {
  const MdBlock(this.kind, this.text, {this.number = 0});

  final MdKind kind;
  final String text;
  final int number;
}

final _bullet = RegExp(r'^\s*[-*+]\s+(.*)$');
final _numbered = RegExp(r'^\s*(\d+)[.)]\s+(.*)$');
final _heading = RegExp(r'^\s*#{1,6}\s+(.*?)\s*#*\s*$');

List<MdBlock> parseBlocks(String text) {
  final blocks = <MdBlock>[];
  final paragraph = <String>[];
  final lines = text.replaceAll('\r\n', '\n').split('\n');

  void flush() {
    if (paragraph.isEmpty) return;
    blocks.add(MdBlock(MdKind.paragraph, paragraph.join('\n')));
    paragraph.clear();
  }

  for (var i = 0; i < lines.length; i++) {
    final line = lines[i];
    if (line.trimLeft().startsWith('```')) {
      flush();
      final code = <String>[];
      i++;
      while (i < lines.length && !lines[i].trimLeft().startsWith('```')) {
        code.add(lines[i]);
        i++;
      }
      blocks.add(MdBlock(MdKind.code, code.join('\n')));
      continue;
    }
    if (line.trim().isEmpty) {
      flush();
      continue;
    }
    final h = _heading.firstMatch(line);
    if (h != null) {
      flush();
      blocks.add(MdBlock(MdKind.heading, h.group(1)!));
      continue;
    }
    final b = _bullet.firstMatch(line);
    if (b != null) {
      flush();
      blocks.add(MdBlock(MdKind.bullet, b.group(1)!));
      continue;
    }
    final n = _numbered.firstMatch(line);
    if (n != null) {
      flush();
      blocks.add(MdBlock(MdKind.numbered, n.group(2)!,
          number: int.parse(n.group(1)!)));
      continue;
    }
    paragraph.add(line.trim());
  }
  flush();
  return blocks;
}

final _inline = RegExp(
  r'`([^`\n]+)`'
  r'|\*\*(.+?)\*\*'
  r'|__(.+?)__'
  r'|(?<![\w*])\*(?!\s)([^*\n]+?)(?<!\s)\*(?![\w*])'
  r'|(?<![\w_])_(?!\s)([^_\n]+?)(?<!\s)_(?![\w_])',
);

List<InlineSpan> inlineSpans(String text, TextStyle base) {
  final spans = <InlineSpan>[];
  var pos = 0;
  for (final m in _inline.allMatches(text)) {
    if (m.start > pos) spans.add(TextSpan(text: text.substring(pos, m.start)));
    if (m.group(1) != null) {
      spans.add(TextSpan(
        text: m.group(1),
        style: AppText.mono13.copyWith(
          fontSize: (base.fontSize ?? 15) - 1,
          backgroundColor: AppColors.surfaceRaised,
        ),
      ));
    } else if (m.group(2) != null || m.group(3) != null) {
      final inner = m.group(2) ?? m.group(3)!;
      spans.add(TextSpan(
        style: const TextStyle(fontWeight: FontWeight.w600),
        children: inlineSpans(inner, base),
      ));
    } else {
      spans.add(TextSpan(
        text: m.group(4) ?? m.group(5),
        style: const TextStyle(fontStyle: FontStyle.italic),
      ));
    }
    pos = m.end;
  }
  if (pos < text.length) spans.add(TextSpan(text: text.substring(pos)));
  return spans;
}
