import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:cannes/line_move.dart';

void main() {
  group('moveItemInText', () {
    // Items separated by blank lines, like the app produces.
    const doc = '[ ] a\n\n[x] b\n\n[!] c';
    // Offsets:    0-5   6  7-12  13 14-19

    test('moves middle item up, swapping with the item above', () {
      // caret on "b" (offset 9), Option+Up
      final r = moveItemInText(doc, 9, up: true)!;
      expect(r.text, '[x] b\n\n[ ] a\n\n[!] c');
      // caret follows b to the top line, same column (9 - 7 = col 2 -> offset 2)
      expect(r.caret, 2);
    });

    test('moves middle item down, swapping with the item below', () {
      final r = moveItemInText(doc, 9, up: false)!;
      expect(r.text, '[ ] a\n\n[!] c\n\n[x] b');
      // caret follows b to the last line (col 2 -> offset 16)
      expect(r.caret, 16);
    });

    test('first item cannot move up', () {
      expect(moveItemInText(doc, 1, up: true), isNull);
    });

    test('last item cannot move down', () {
      expect(moveItemInText(doc, 15, up: false), isNull);
    });

    test('caret on a blank line is a no-op', () {
      expect(moveItemInText(doc, 6, up: true), isNull); // the blank after "a"
    });

    test('works with no blank separators (adjacent lines)', () {
      final r = moveItemInText('one\ntwo\nthree', 5, up: true)!; // caret in "two"
      expect(r.text, 'two\none\nthree');
      expect(r.caret, 1);
    });

    test('column is clamped to the shorter swapped line', () {
      // caret near end of a long line moving onto a short line.
      final r = moveItemInText('[ ] longer item\n\n[x] s', 20, up: true)!;
      expect(r.text, '[x] s\n\n[ ] longer item');
      // original col = 20 - 17 = 3; new line "[x] s" len 5 -> col stays 3
      expect(r.caret, 3);
    });
  });

  testWidgets('Option+Arrow is intercepted over default text shortcuts',
      (tester) async {
    var up = 0;
    var down = 0;
    final controller = TextEditingController(text: 'a\n\nb');
    final node = FocusNode();
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: CallbackShortcuts(
          bindings: {
            const SingleActivator(LogicalKeyboardKey.arrowUp, alt: true): () => up++,
            const SingleActivator(LogicalKeyboardKey.arrowDown, alt: true): () => down++,
          },
          child: TextField(controller: controller, focusNode: node, maxLines: null),
        ),
      ),
    ));
    await tester.tap(find.byType(TextField));
    await tester.pump();

    await simulateKeyDownEvent(LogicalKeyboardKey.altLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await simulateKeyUpEvent(LogicalKeyboardKey.altLeft);
    await tester.pump();

    expect(up, 1);
    expect(down, 1);
  });
}
