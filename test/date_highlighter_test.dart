import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:cannes/date_highlighter.dart';

void main() {
  group('extractDates', () {
    test('detects fully determined ISO, slash, and month-name forms', () {
      expect(extractDates('due 2026-06-26 ok'), ['2026-06-26']);
      expect(extractDates('due 2026/06/26 ok'), ['2026/06/26']);
      expect(extractDates('meet 06/26/2026'), ['06/26/2026']);
      expect(extractDates('meet 6/26/26'), ['6/26/26']);
      expect(extractDates('ship June 26, 2026'), ['June 26, 2026']);
      expect(extractDates('ship 26 June 2026'), ['26 June 2026']);
      expect(extractDates('by Sept. 5, 2026'), ['Sept. 5, 2026']);
      expect(extractDates('on 3rd Feb 2026'), ['3rd Feb 2026']);
    });

    test('finds multiple dates in one line', () {
      expect(
        extractDates('from 2026-01-01 to Mar 3, 2026'),
        ['2026-01-01', 'Mar 3, 2026'],
      );
    });

    test('does NOT match partial dates (missing year)', () {
      expect(extractDates('meet 6/26'), isEmpty);
      expect(extractDates('ship Jun 26'), isEmpty);
      expect(extractDates('by Sept. 5'), isEmpty);
      expect(extractDates('on 3rd Feb'), isEmpty);
      expect(extractDates('half 1/2 done'), isEmpty); // the fraction case
    });

    test('does not match a bare month word with no day', () {
      expect(extractDates('May I help you'), isEmpty);
      expect(extractDates('the march continued'), isEmpty);
    });

    test('no dates -> empty', () {
      expect(extractDates('just some notes'), isEmpty);
    });
  });

  group('highlightRanges', () {
    test('highlights a dashes row directly under a date', () {
      const t = '2026-06-28\n----------\nbody';
      // date "2026-06-28" -> (0,10); dashes line -> (11,21)
      expect(highlightRanges(t), [(0, 10), (11, 21)]);
    });

    test('dashes NOT under a date are not highlighted', () {
      expect(highlightRanges('heading\n----------\n'), isEmpty);
    });

    test('date with no dashes under it highlights only the date', () {
      expect(highlightRanges('2026-06-28\nbody'), [(0, 10)]);
    });

    test('trailing spaces on the dashes row are not coloured', () {
      const t = '2026-06-28\n-----   \n';
      expect(highlightRanges(t), [(0, 10), (11, 16)]); // only the 5 dashes
    });
  });

  testWidgets('controller tints dates (and dashes) without underline',
      (tester) async {
    final controller =
        DateHighlightingController(text: '2026-06-28\n----------\nnote');
    late BuildContext ctx;
    await tester.pumpWidget(MaterialApp(
      home: Builder(builder: (context) {
        ctx = context;
        return const SizedBox();
      }),
    ));

    final span = controller.buildTextSpan(
      context: ctx,
      style: const TextStyle(fontSize: 15),
      withComposing: false,
    );
    final children = (span.children ?? const <InlineSpan>[]).cast<TextSpan>();

    final dateSpan = children.firstWhere((s) => s.text == '2026-06-28');
    expect(dateSpan.style?.color, const Color(0xFFF3E3BC));
    expect(dateSpan.style?.decoration, isNull); // no underline

    final dashSpan = children.firstWhere((s) => s.text == '----------');
    expect(dashSpan.style?.color, const Color(0xFFF3E3BC));

    expect(span.style?.fontSize, 15); // base style preserved
  });
}
