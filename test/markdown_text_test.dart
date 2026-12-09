import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:mobile_ssh_client/ai/markdown_text.dart';
import 'package:mobile_ssh_client/theme.dart';

String plain(List<InlineSpan> spans) =>
    spans.map((s) => s.toPlainText()).join();

TextStyle? styleOf(List<InlineSpan> spans, String text) {
  for (final s in spans) {
    if (s is TextSpan && s.toPlainText() == text) return s.style;
  }
  return null;
}

void main() {
  test('bold, italic and code lose their markers', () {
    final spans = inlineSpans(
        'Server **db1** uses *81%* RAM, run `free -h`.', AppText.body);
    expect(plain(spans), 'Server db1 uses 81% RAM, run free -h.');
    expect(styleOf(spans, 'db1')!.fontWeight, FontWeight.w600);
    expect(styleOf(spans, '81%')!.fontStyle, FontStyle.italic);
    expect(styleOf(spans, 'free -h')!.fontFamily, AppText.mono13.fontFamily);
  });

  test('stray asterisks and snake_case stay as they are', () {
    expect(plain(inlineSpans('2 * 3 * 4', AppText.body)), '2 * 3 * 4');
    expect(plain(inlineSpans('max_user_watches', AppText.body)),
        'max_user_watches');
    expect(plain(inlineSpans('ls *.log', AppText.body)), 'ls *.log');
  });

  test('blocks: headings, lists, code and paragraphs', () {
    final blocks = parseBlocks('''
## Summary
Two servers are online.

- **web1**: 34%
* db1: 81%
1. Restart nginx
2) Check logs

```
free -h
df -h
```''');
    expect(blocks.map((b) => b.kind).toList(), [
      MdKind.heading,
      MdKind.paragraph,
      MdKind.bullet,
      MdKind.bullet,
      MdKind.numbered,
      MdKind.numbered,
      MdKind.code,
    ]);
    expect(blocks[0].text, 'Summary');
    expect(blocks[2].text, '**web1**: 34%');
    expect(blocks[5].number, 2);
    expect(blocks[6].text, 'free -h\ndf -h');
  });

  testWidgets('renders without markdown markers', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(body: MarkdownText('**db1** uses the most RAM\n\n- one')),
    ));
    expect(find.textContaining('**'), findsNothing);
    expect(find.textContaining('db1 uses the most RAM'), findsOneWidget);
    expect(find.text('•'), findsOneWidget);
  });
}
