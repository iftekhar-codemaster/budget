import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../config/app_build_info.dart';

class AppUpdateException implements Exception {
  const AppUpdateException(this.message);

  final String message;

  @override
  String toString() => message;
}

class UpdateCheckResult {
  const UpdateCheckResult({
    required this.currentVersion,
    required this.latestVersion,
    required this.isUpdateAvailable,
    required this.releasePageUrl,
    this.apkDownloadUrl,
    this.apkSizeBytes,
    this.releaseNotes = '',
    required this.checkedAt,
  });

  final String currentVersion;
  final String latestVersion;
  final bool isUpdateAvailable;
  final String releasePageUrl;
  final String? apkDownloadUrl;
  final int? apkSizeBytes;
  final String releaseNotes;
  final DateTime checkedAt;
}

/// Checks GitHub Releases for newer HisabMate Android APK builds.
class AppUpdateService {
  AppUpdateService({
    http.Client? httpClient,
    String? latestReleaseApiUrl,
  })  : _client = httpClient ?? http.Client(),
        _latestReleaseApiUrl =
            latestReleaseApiUrl ?? AppBuildInfo.latestReleaseApiUrl;

  final http.Client _client;
  final String _latestReleaseApiUrl;

  /// Normalizes a version string like `v1.4.0+6` or `1.5.0-beta.1` to numeric
  /// core parts (`[major, minor, patch]`).
  static List<int> _parseVersionCore(String raw) {
    var s = raw.trim();
    if (s.startsWith('v') || s.startsWith('V')) {
      s = s.substring(1);
    }
    final plusIdx = s.indexOf('+');
    if (plusIdx >= 0) {
      s = s.substring(0, plusIdx);
    }
    final dashIdx = s.indexOf('-');
    if (dashIdx >= 0) {
      s = s.substring(0, dashIdx);
    }
    final parts = s.split('.');
    return List<int>.generate(3, (index) {
      if (index >= parts.length) return 0;
      return int.tryParse(parts[index].trim()) ?? 0;
    });
  }

  /// Returns `true` when [candidate] is strictly newer than [current].
  static bool isNewerVersion(String current, String candidate) {
    final cur = _parseVersionCore(current);
    final next = _parseVersionCore(candidate);
    for (var i = 0; i < 3; i++) {
      if (next[i] > cur[i]) return true;
      if (next[i] < cur[i]) return false;
    }
    return false;
  }

  Future<UpdateCheckResult> checkForUpdate({String? currentVersion}) async {
    final installed = (currentVersion ?? AppBuildInfo.version).trim();
    final http.Response res;
    try {
      res = await _client
          .get(
            Uri.parse(_latestReleaseApiUrl),
            headers: <String, String>{
              'Accept': 'application/vnd.github+json',
              'User-Agent': 'HisabMate-App/$installed',
            },
          )
          .timeout(const Duration(seconds: 12));
    } catch (_) {
      throw const AppUpdateException(
        'Could not reach GitHub Releases. Please check your internet connection.',
      );
    }

    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw AppUpdateException(
        'Update check failed (HTTP ${res.statusCode}). Please try again later.',
      );
    }

    final Map<String, dynamic> decoded;
    try {
      final raw = jsonDecode(res.body);
      if (raw is! Map) {
        throw const FormatException('Unexpected JSON root');
      }
      decoded = raw.cast<String, dynamic>();
    } catch (_) {
      throw const AppUpdateException(
        'Received an unexpected response from GitHub Releases.',
      );
    }

    final tagRaw = (decoded['tag_name'] as String?)?.trim() ?? '';
    final cleanLatest =
        tagRaw.startsWith('v') || tagRaw.startsWith('V')
            ? tagRaw.substring(1)
            : tagRaw;
    if (cleanLatest.isEmpty) {
      throw const AppUpdateException(
        'Latest release did not contain a valid version tag.',
      );
    }

    final releasePageUrl =
        (decoded['html_url'] as String?)?.trim().isNotEmpty == true
            ? (decoded['html_url'] as String).trim()
            : AppBuildInfo.releasesUrl;
    final releaseNotes = (decoded['body'] as String?)?.trim() ?? '';

    String? apkDownloadUrl;
    int? apkSizeBytes;
    final assets = decoded['assets'];
    if (assets is List) {
      for (final item in assets) {
        if (item is! Map) continue;
        final name = (item['name'] as String?) ?? '';
        if (name.toLowerCase().endsWith('.apk')) {
          final url = (item['browser_download_url'] as String?)?.trim();
          if (url != null && url.isNotEmpty) {
            apkDownloadUrl = url;
            final size = item['size'];
            if (size is num) {
              apkSizeBytes = size.toInt();
            }
            break;
          }
        }
      }
    }

    return UpdateCheckResult(
      currentVersion: installed,
      latestVersion: cleanLatest,
      isUpdateAvailable: isNewerVersion(installed, cleanLatest),
      releasePageUrl: releasePageUrl,
      apkDownloadUrl: apkDownloadUrl,
      apkSizeBytes: apkSizeBytes,
      releaseNotes: releaseNotes,
      checkedAt: DateTime.now(),
    );
  }
}

final appUpdateServiceProvider = Provider<AppUpdateService>((ref) {
  return AppUpdateService();
});
