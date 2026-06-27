import 'dart:async';

import 'package:flutter/widgets.dart';

import 'date_highlighter.dart';
import 'line_move.dart';
import 's3_service.dart';

/// Drives one note page: loads its text file from S3, polls for remote
/// changes, and debounce-saves local edits back to S3.
///
/// Single-user / last-write-wins by design: a poll never overwrites text the
/// user is actively editing (the page is "dirty"), and we briefly suppress
/// polling right after our own save since we already know the latest ETag.
class NoteController extends ChangeNotifier {
  NoteController({
    required this.s3,
    required this.fileKey,
    required this.pollInterval,
  }) {
    text.addListener(_onTextChanged);
    _init();
  }

  final S3Service s3;
  final String fileKey;
  final Duration pollInterval;

  final TextEditingController text = DateHighlightingController();
  final FocusNode focusNode = FocusNode();

  String? _lastEtag;
  bool _applyingRemote = false;
  bool _loading = true;
  bool _saving = false;
  bool _dirty = false;
  String? _error;
  DateTime? _suppressPollUntil;

  Timer? _pollTimer;
  Timer? _saveDebounce;

  bool get loading => _loading;
  bool get saving => _saving;
  bool get dirty => _dirty;
  String? get error => _error;

  Future<void> _init() async {
    await _load(initial: true);
    _pollTimer = Timer.periodic(pollInterval, (_) => _poll());
  }

  Future<void> _load({bool initial = false}) async {
    try {
      final note = await s3.getText(fileKey);
      _applyingRemote = true;
      // Preserve cursor position when content is unchanged (avoids jumping
      // the caret during routine polls that re-apply identical text).
      if (text.text != note.content) {
        text.value = TextEditingValue(
          text: note.content,
          selection: TextSelection.collapsed(offset: note.content.length),
        );
      }
      _applyingRemote = false;
      _lastEtag = note.etag;
      _dirty = false;
      _error = null;
    } catch (e) {
      _error = _describe(e);
    } finally {
      if (initial) _loading = false;
      notifyListeners();
    }
  }

  Future<void> _poll() async {
    if (_dirty || _saving) return; // don't clobber active edits / in-flight save
    final suppress = _suppressPollUntil;
    if (suppress != null && DateTime.now().isBefore(suppress)) return;
    try {
      final etag = await s3.headEtag(fileKey);
      if (etag != _lastEtag) {
        await _load();
      } else if (_error != null) {
        _error = null;
        notifyListeners();
      }
    } catch (_) {
      // Transient network blips are ignored; the next poll retries.
    }
  }

  void _onTextChanged() {
    if (_applyingRemote) return;
    _dirty = true;
    _error = null;
    notifyListeners();
    _saveDebounce?.cancel();
    _saveDebounce = Timer(const Duration(milliseconds: 700), save);
  }

  /// Flush any pending edit to S3 immediately.
  Future<void> save() async {
    _saveDebounce?.cancel();
    if (!_dirty || _saving) return;
    _saving = true;
    notifyListeners();
    final pending = text.text;
    try {
      final etag = await s3.putText(fileKey, pending);
      _lastEtag = etag;
      // We hold the latest version; skip the next poll cycle so a stale HEAD
      // (read-after-write lag) can't trigger a needless reload.
      _suppressPollUntil = DateTime.now().add(pollInterval);
      // Only clear dirty if the user hasn't typed more since this save began.
      if (text.text == pending) _dirty = false;
      _error = null;
    } catch (e) {
      _error = _describe(e); // stay dirty so the next edit/poll retries
    } finally {
      _saving = false;
      notifyListeners();
    }
  }

  /// Append a new checklist row `[ ] item` at the end, separated from any
  /// existing content by a blank line, with the placeholder word selected and
  /// the editor focused so the user can immediately type over it.
  void addChecklistItem() {
    const placeholder = 'item';
    // Drop trailing whitespace so we always land exactly one blank line below
    // the last real content (and no leading blank line on an empty page).
    final base = text.text.replaceAll(RegExp(r'\s+$'), '');
    final prefix = base.isEmpty ? '' : '$base\n\n';
    final newText = '$prefix[ ] $placeholder';
    // Setting `text.value` fires the change listener → marks dirty → debounced
    // save, exactly as a manual edit would.
    text.value = TextEditingValue(
      text: newText,
      selection: TextSelection(
        baseOffset: newText.length - placeholder.length,
        extentOffset: newText.length,
      ),
    );
    focusNode.requestFocus();
  }

  /// Move the item row at the caret up or down, swapping with the adjacent
  /// item (Option/Alt + Up/Down). No-op when the caret isn't on an item row.
  void moveItem({required bool up}) {
    final caret = text.selection.baseOffset;
    final from = caret >= 0 ? caret : text.text.length;
    final result = moveItemInText(text.text, from, up: up);
    if (result == null) return;
    text.value = TextEditingValue(
      text: result.text,
      selection: TextSelection.collapsed(offset: result.caret),
    );
  }

  /// Force a fresh read from S3, discarding any unsaved local edits.
  Future<void> refresh() async {
    _saveDebounce?.cancel();
    _dirty = false;
    await _load();
  }

  String _describe(Object e) {
    final s = e.toString();
    return s.startsWith('Exception: ') ? s.substring(11) : s;
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _saveDebounce?.cancel();
    text.removeListener(_onTextChanged);
    text.dispose();
    focusNode.dispose();
    super.dispose();
  }
}
