import 'dart:convert';
import 'dart:typed_data';

import 'package:minio/minio.dart';

import 'app_settings.dart';

/// Result of reading an object: its decoded text plus the ETag fingerprint
/// used to detect remote changes.
class RemoteNote {
  RemoteNote(this.content, this.etag);
  final String content;
  final String? etag;
}

/// Thin wrapper over [Minio] for the three plain-text note objects.
///
/// Only three operations are needed: read text, write text, and a cheap
/// HEAD to grab the current ETag for change detection.
class S3Service {
  S3Service(this.settings)
      : _minio = Minio(
          endPoint: 's3.${settings.region}.amazonaws.com',
          region: settings.region,
          accessKey: settings.accessKey,
          secretKey: settings.secretKey,
          useSSL: true,
        );

  final AppSettings settings;
  final Minio _minio;

  String _objectKey(String fileKey) {
    final prefix = settings.prefix.trim();
    if (prefix.isEmpty) return fileKey;
    final normalized = prefix.endsWith('/') ? prefix : '$prefix/';
    return '$normalized$fileKey';
  }

  /// Returns the current ETag of [fileKey], or null if the object does not
  /// exist yet. Uses a HEAD request — no body transfer.
  Future<String?> headEtag(String fileKey) async {
    try {
      final stat = await _minio.statObject(
        settings.bucket,
        _objectKey(fileKey),
        retrieveAcls: false,
      );
      return stat.etag;
    } on MinioS3Error catch (e) {
      if (e.response?.statusCode == 404) return null;
      rethrow;
    }
  }

  /// Reads the object text. Returns content `''` with a null ETag when the
  /// object does not exist yet (first run, before any save).
  Future<RemoteNote> getText(String fileKey) async {
    final key = _objectKey(fileKey);
    try {
      final stat = await _minio.statObject(
        settings.bucket,
        key,
        retrieveAcls: false,
      );
      final stream = await _minio.getObject(settings.bucket, key);
      final bytes = await stream.fold<BytesBuilder>(
        BytesBuilder(),
        (b, chunk) => b..add(chunk),
      );
      return RemoteNote(utf8.decode(bytes.takeBytes()), stat.etag);
    } on MinioS3Error catch (e) {
      if (e.response?.statusCode == 404) return RemoteNote('', null);
      rethrow;
    }
  }

  /// Writes [content] to [fileKey] and returns the new ETag.
  Future<String?> putText(String fileKey, String content) async {
    final bytes = Uint8List.fromList(utf8.encode(content));
    return _minio.putObject(
      settings.bucket,
      _objectKey(fileKey),
      Stream<Uint8List>.value(bytes),
      size: bytes.length,
      metadata: {'Content-Type': 'text/plain; charset=utf-8'},
    );
  }
}
