import 'package:shared_preferences/shared_preferences.dart';

/// User-provided configuration for connecting to the S3 bucket.
///
/// Stored locally via [SharedPreferences]. Because this is a single-user
/// personal app the static IAM keys are kept in plain local prefs — they never
/// leave the device and are not committed to source control. See SETUP.md.
class AppSettings {
  AppSettings({
    required this.region,
    required this.bucket,
    required this.accessKey,
    required this.secretKey,
    this.prefix = '',
    this.pollSeconds = 2,
  });

  /// AWS region of the bucket, e.g. `us-east-1`.
  final String region;

  /// Bucket name. Avoid dots in the name so TLS virtual-hosting works.
  final String bucket;

  final String accessKey;
  final String secretKey;

  /// Optional key prefix ("folder") inside the bucket, e.g. `cannes/`.
  final String prefix;

  /// How often (seconds) to poll S3 for remote changes.
  final int pollSeconds;

  bool get isComplete =>
      region.isNotEmpty &&
      bucket.isNotEmpty &&
      accessKey.isNotEmpty &&
      secretKey.isNotEmpty;

  AppSettings copyWith({
    String? region,
    String? bucket,
    String? accessKey,
    String? secretKey,
    String? prefix,
    int? pollSeconds,
  }) {
    return AppSettings(
      region: region ?? this.region,
      bucket: bucket ?? this.bucket,
      accessKey: accessKey ?? this.accessKey,
      secretKey: secretKey ?? this.secretKey,
      prefix: prefix ?? this.prefix,
      pollSeconds: pollSeconds ?? this.pollSeconds,
    );
  }

  static const _kRegion = 'region';
  static const _kBucket = 'bucket';
  static const _kAccessKey = 'accessKey';
  static const _kSecretKey = 'secretKey';
  static const _kPrefix = 'prefix';
  static const _kPollSeconds = 'pollSeconds';

  static Future<AppSettings> load() async {
    final p = await SharedPreferences.getInstance();
    return AppSettings(
      region: p.getString(_kRegion) ?? '',
      bucket: p.getString(_kBucket) ?? '',
      accessKey: p.getString(_kAccessKey) ?? '',
      secretKey: p.getString(_kSecretKey) ?? '',
      prefix: p.getString(_kPrefix) ?? '',
      pollSeconds: p.getInt(_kPollSeconds) ?? 2,
    );
  }

  Future<void> save() async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_kRegion, region.trim());
    await p.setString(_kBucket, bucket.trim());
    await p.setString(_kAccessKey, accessKey.trim());
    await p.setString(_kSecretKey, secretKey.trim());
    await p.setString(_kPrefix, prefix.trim());
    await p.setInt(_kPollSeconds, pollSeconds);
  }
}
