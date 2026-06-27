import 'package:flutter/widgets.dart';

const _month =
    r'(?:Jan(?:uary)?|Feb(?:ruary)?|Mar(?:ch)?|Apr(?:il)?|May|Jun(?:e)?'
    r'|Jul(?:y)?|Aug(?:ust)?|Sep(?:t(?:ember)?)?|Oct(?:ober)?|Nov(?:ember)?'
    r'|Dec(?:ember)?)';

/// Recognises only *fully determined* dates — day, month, and year all present:
///   2026-06-26 · 2026/06/26 · 06/26/2026 · June 26, 2026 · 26 June 2026
/// Partial forms like `6/26` or `Jun 26` are intentionally not matched.
final RegExp dateRegExp = RegExp(
  <String>[
    r'\b\d{4}-\d{2}-\d{2}\b', // ISO 2026-06-26
    r'\b\d{4}/\d{1,2}/\d{1,2}\b', // 2026/06/26
    r'\b\d{1,2}/\d{1,2}/\d{2,4}\b', // 06/26/2026
    r'\b' '$_month' r'\.?\s+\d{1,2}(?:st|nd|rd|th)?,?\s+\d{4}\b', // June 26, 2026
    r'\b\d{1,2}(?:st|nd|rd|th)?\s+' '$_month' r',?\s+\d{4}\b', // 26 June 2026
  ].join('|'),
  caseSensitive: false,
);

/// The date strings found in [text], left-to-right (exposed for testing).
List<String> extractDates(String text) =>
    dateRegExp.allMatches(text).map((m) => m.group(0)!).toList();

/// A row of two or more dashes (a heading "underline"), optional trailing space.
final RegExp _dashesLine = RegExp(r'^-{2,}[ \t]*$');

/// Character ranges to highlight: every fully-determined date, plus a row of
/// dashes sitting directly beneath a date line (the date's underline).
/// Returned sorted by start, non-overlapping.
List<(int, int)> highlightRanges(String text) {
  final ranges = <(int, int)>[];
  for (final m in dateRegExp.allMatches(text)) {
    ranges.add((m.start, m.end));
  }

  // Walk lines to find dashes rows immediately under a date line.
  final lines = text.split('\n');
  var offset = 0;
  var prevHadDate = false;
  for (final line in lines) {
    if (prevHadDate && _dashesLine.hasMatch(line)) {
      final dashLen = line.replaceAll(RegExp(r'[ \t]+$'), '').length;
      ranges.add((offset, offset + dashLen));
    }
    prevHadDate = dateRegExp.hasMatch(line);
    offset += line.length + 1; // + newline
  }

  ranges.sort((a, b) => a.$1.compareTo(b.$1));
  return ranges;
}

/// A [TextEditingController] that tints detected dates (and the dashes row
/// underneath them) while leaving the underlying text fully editable.
class DateHighlightingController extends TextEditingController {
  DateHighlightingController({super.text});

  static const Color highlightColor = Color(0xFFF3E3BC);

  static const TextStyle _highlightStyle = TextStyle(color: highlightColor);

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    final value = text;
    final children = <InlineSpan>[];
    var last = 0;
    for (final (start, end) in highlightRanges(value)) {
      if (start < last) continue; // guard against any overlap
      if (start > last) {
        children.add(TextSpan(text: value.substring(last, start)));
      }
      children.add(TextSpan(text: value.substring(start, end), style: _highlightStyle));
      last = end;
    }
    if (last < value.length) {
      children.add(TextSpan(text: value.substring(last)));
    }
    // Children inherit the editor's base style (font, size); highlighted spans
    // merge colour on top.
    return TextSpan(style: style, children: children);
  }
}
