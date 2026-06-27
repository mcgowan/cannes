import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:cannes/checkbox_formatter.dart';

TextEditingValue _val(String text, int caret) =>
    TextEditingValue(text: text, selection: TextSelection.collapsed(offset: caret));

/// Applies the formatter as if [typed] just produced [text] with the caret at
/// [caret], returning the resulting value.
TextEditingValue _apply(String text, int caret) =>
    const CheckboxNormalizer().formatEditUpdate(TextEditingValue.empty, _val(text, caret));

void main() {
  group('normalizeCheckboxes (text only)', () {
    test('collapses stray spaces around markers', () {
      expect(normalizeCheckboxes('[ x] milk'), '[x] milk');
      expect(normalizeCheckboxes('[x ] milk'), '[x] milk');
      expect(normalizeCheckboxes('[ x ] milk'), '[x] milk');
      expect(normalizeCheckboxes('[!] urgent'), '[!] urgent');
      expect(normalizeCheckboxes('[ ! ] urgent'), '[!] urgent');
      expect(normalizeCheckboxes('[ ~ ] later'), '[~] later');
    });

    test('empty box stays empty; a typed space marks it done', () {
      expect(normalizeCheckboxes('[] item'), '[ ] item'); // 0 spaces -> empty
      expect(normalizeCheckboxes('[ ] item'), '[ ] item'); // resting empty
      expect(normalizeCheckboxes('[  ] item'), '[x] item'); // typed space -> x
      expect(normalizeCheckboxes('[   ] item'), '[x] item');
    });

    test('uppercase X is lowercased', () {
      expect(normalizeCheckboxes('[X] done'), '[x] done');
    });

    test('leaves freeform bracket text and mid-line brackets alone', () {
      expect(normalizeCheckboxes('[note] keep'), '[note] keep');
      expect(normalizeCheckboxes('[xy] keep'), '[xy] keep');
      expect(normalizeCheckboxes('todo [ x] mid'), 'todo [ x] mid');
    });

    test('normalizes each line independently, preserving indent', () {
      expect(
        normalizeCheckboxes('[ x] a\n  [ ! ] b\n[note] c'),
        '[x] a\n  [!] b\n[note] c',
      );
    });
  });

  group('formatter cursor mapping', () {
    test('caret inside collapsed token lands just before "]"', () {
      // Typed "x" after the space: "[ x] milk", caret after x (index 3).
      final r = _apply('[ x] milk', 3);
      expect(r.text, '[x] milk');
      expect(r.selection.baseOffset, 2); // between 'x' and ']'
    });

    test('caret after the token shifts left by removed chars', () {
      // Caret in the word after a 1-char collapse.
      final r = _apply('[ x] milk', 6); // caret inside "milk"
      expect(r.text, '[x] milk');
      expect(r.selection.baseOffset, 5);
    });

    test('typing space into empty box checks it, caret before "]"', () {
      // "[ ] item" with a space typed inside -> "[  ] item", caret after it.
      final r = _apply('[  ] item', 2);
      expect(r.text, '[x] item');
      expect(r.selection.baseOffset, 2);
    });

    test('no checkbox change passes value through untouched', () {
      final v = _val('[ ] groceries', 8);
      final r = const CheckboxNormalizer().formatEditUpdate(TextEditingValue.empty, v);
      expect(r, v);
    });

    test('second line collapse only shifts carets past it', () {
      final r = _apply('[x] a\n[ ! ] b', 12); // caret in second line after token
      expect(r.text, '[x] a\n[!] b');
      // second token '[ ! ]'(5) -> '[!]'(3): removed 2 before caret 12 -> 10
      expect(r.selection.baseOffset, 10);
    });
  });
}
