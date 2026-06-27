import 'package:flutter/services.dart';

/// The set of recognised single-character checkbox markers. Anything else
/// between the leading brackets is left untouched (so `[note]` stays `[note]`).
const _markers = {'x', '!', '~'};

/// Returns the canonical inner content for a leading `[...]` token, or `null`
/// if the token should be left exactly as the user typed it.
///
/// - empty / single space   -> `' '`  (the resting `[ ]` box)
/// - two+ whitespace chars   -> `'x'`  (a space was *typed* into the box, which
///                                      equates to typing `x` -> `[x]`)
/// - a single `x`/`X`        -> `'x'`  (`[x]`)
/// - a single `!`            -> `'!'`  (`[!]`)
/// - a single `~`            -> `'~'`  (`[~]`)
/// - anything else           -> `null` (leave alone)
String? _canonicalInner(String inner) {
  final stripped = inner.replaceAll(RegExp(r'\s'), '');
  if (stripped.isEmpty) {
    // The empty box rests as exactly one space. Anything more means the user
    // typed a space into it — treat that the same as typing `x`.
    return inner.length >= 2 ? 'x' : ' ';
  }
  final lower = stripped.toLowerCase();
  if (stripped.length == 1 && _markers.contains(lower)) return lower;
  return null;
}

class _Seg {
  _Seg(this.oldStart, this.oldEnd, this.newStart, this.newEnd);
  final int oldStart;
  final int oldEnd;
  final int newStart;
  final int newEnd;
}

/// Pure text transform (no cursor handling) — exposed for testing.
String normalizeCheckboxes(String text) =>
    _CheckboxNormalizer._rewrite(text).text;

/// Keeps the leading checkbox token on each line in a canonical, space-free
/// form (`[ ]` / `[x]` / `[!]` / `[~]`) as the user types, e.g. `[ x]` or
/// `[x ]` both snap to `[x]`.
class CheckboxNormalizer extends TextInputFormatter {
  const CheckboxNormalizer();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final result = _CheckboxNormalizer._rewrite(newValue.text);
    if (result.text == newValue.text) return newValue;

    int map(int offset) => result.mapOffset(offset.clamp(0, newValue.text.length));
    return TextEditingValue(
      text: result.text,
      selection: TextSelection(
        baseOffset: map(newValue.selection.baseOffset),
        extentOffset: map(newValue.selection.extentOffset),
      ),
    );
  }
}

class _CheckboxNormalizer {
  _CheckboxNormalizer(this.text, this._segments);

  final String text;
  final List<_Seg> _segments;

  // Leading (per line) `[...]` token: optional indent, then [, inner, ].
  static final _re = RegExp(r'^([ \t]*)\[([^\]\n]*)\]', multiLine: true);

  static _CheckboxNormalizer _rewrite(String text) {
    final buf = StringBuffer();
    final segments = <_Seg>[];
    var last = 0;
    var delta = 0;
    for (final m in _re.allMatches(text)) {
      buf.write(text.substring(last, m.start));
      final lead = m.group(1)!;
      final inner = m.group(2)!;
      final canonical = _canonicalInner(inner);
      final oldTok = m.group(0)!;
      final newTok = canonical == null ? oldTok : '$lead[$canonical]';
      final newStart = m.start + delta;
      buf.write(newTok);
      segments.add(_Seg(m.start, m.end, newStart, newStart + newTok.length));
      delta += newTok.length - oldTok.length;
      last = m.end;
    }
    buf.write(text.substring(last));
    return _CheckboxNormalizer(buf.toString(), segments);
  }

  /// Maps a caret offset from the original text into the rewritten text.
  int mapOffset(int offset) {
    var delta = 0;
    for (final s in _segments) {
      if (offset >= s.oldEnd) {
        delta += (s.newEnd - s.newStart) - (s.oldEnd - s.oldStart);
      } else if (offset > s.oldStart) {
        // Caret sat inside a rewritten token — land it just before the `]`.
        return s.newEnd - 1;
      } else {
        break;
      }
    }
    return offset + delta;
  }
}
