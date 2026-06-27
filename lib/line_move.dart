/// Result of a line-move: the new text and where the caret should land.
class MoveResult {
  const MoveResult(this.text, this.caret);
  final String text;
  final int caret;
}

bool _isBlank(String s) => s.trim().isEmpty;

/// Moves the item row containing [caret] up or down by swapping it with the
/// nearest non-blank line in that direction. Blank separator lines stay put;
/// the caret follows the moved item (keeping its column where possible).
///
/// Returns `null` (no change) when the caret is on a blank line or there is no
/// item to swap with in that direction.
MoveResult? moveItemInText(String text, int caret, {required bool up}) {
  final lines = text.split('\n');

  // Locate the line containing the caret and the caret's column within it.
  var idx = lines.length - 1;
  var col = lines.isEmpty ? 0 : lines.last.length;
  var acc = 0;
  for (var i = 0; i < lines.length; i++) {
    final end = acc + lines[i].length; // offset of this line's last char + 1
    if (caret <= end) {
      idx = i;
      col = caret - acc;
      break;
    }
    acc = end + 1; // step past the '\n'
  }
  if (col < 0) col = 0;

  // Only item (non-blank) rows move.
  if (_isBlank(lines[idx])) return null;

  // Find the nearest non-blank line in the requested direction.
  var t = up ? idx - 1 : idx + 1;
  while (t >= 0 && t < lines.length && _isBlank(lines[t])) {
    t += up ? -1 : 1;
  }
  if (t < 0 || t >= lines.length) return null; // nothing to swap with

  final moved = lines[idx];
  lines[idx] = lines[t];
  lines[t] = moved;

  // Caret follows the moved item to line `t`, same column (clamped).
  final newCol = col.clamp(0, lines[t].length);
  var newCaret = 0;
  for (var i = 0; i < t; i++) {
    newCaret += lines[i].length + 1;
  }
  newCaret += newCol;

  return MoveResult(lines.join('\n'), newCaret);
}
