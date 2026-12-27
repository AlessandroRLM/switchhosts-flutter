import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/i18n/switch_hosts_i18n.dart';
import '../../domain/models/constants.dart';
import '../state/switch_hosts_scope.dart';
import '../state/switch_hosts_state.dart';
import '../theme/switch_hosts_theme.dart';

const String kCurrentAppVersion = '4.3.0';
const int kCurrentAppBuild = 6137;
const Duration _kUpdateCheckTimeout = Duration(seconds: 5);

typedef VersionTextFetcher = Future<String> Function(Uri url);

List<int>? _parseVersionParts(String raw) {
  var trimmed = raw.trim();
  if (trimmed.isEmpty) return null;
  if (trimmed.startsWith('v') || trimmed.startsWith('V')) {
    trimmed = trimmed.substring(1);
  }
  if (trimmed.isEmpty) return null;

  final segments = trimmed.split('.');
  final parsed = <int>[];
  for (final segment in segments) {
    if (segment.isEmpty) return null;
    final value = int.tryParse(segment);
    if (value == null || value < 0) return null;
    for (var i = 0; i < segment.length; i++) {
      final code = segment.codeUnitAt(i);
      if (code < 0x30 || code > 0x39) return null;
    }
    parsed.add(value);
  }
  return parsed;
}

bool isNewerVersion(String current, String remote) {
  final currentParts = _parseVersionParts(current);
  final remoteParts = _parseVersionParts(remote);
  if (currentParts == null || remoteParts == null) return false;

  final maxLength = currentParts.length > remoteParts.length
      ? currentParts.length
      : remoteParts.length;
  for (var i = 0; i < maxLength; i++) {
    final c = i < currentParts.length ? currentParts[i] : 0;
    final r = i < remoteParts.length ? remoteParts[i] : 0;
    if (r > c) return true;
    if (r < c) return false;
  }
  return false;
}

String? _normalizeVersionText(String raw) {
  final parts = _parseVersionParts(raw);
  if (parts == null) return null;
  return parts.join('.');
}

Future<String> _defaultVersionFetcher(Uri url) async {
  final client = HttpClient()..connectionTimeout = _kUpdateCheckTimeout;
  try {
    final request = await client.getUrl(url).timeout(_kUpdateCheckTimeout);
    final response = await request.close().timeout(_kUpdateCheckTimeout);
    if (response.statusCode != HttpStatus.ok) {
      await response.drain<void>();
      throw HttpException('HTTP ${response.statusCode}', uri: url);
    }
    return await utf8.decoder
        .bind(response)
        .join()
        .timeout(_kUpdateCheckTimeout);
  } finally {
    client.close();
  }
}

sealed class _UpdateCheckStatus {
  const _UpdateCheckStatus();
}

final class _UpdateIdle extends _UpdateCheckStatus {
  const _UpdateIdle();
}

final class _UpdateChecking extends _UpdateCheckStatus {
  const _UpdateChecking();
}

final class _UpdateUpToDate extends _UpdateCheckStatus {
  const _UpdateUpToDate();
}

final class _UpdateAvailable extends _UpdateCheckStatus {
  const _UpdateAvailable(this.remoteVersion);

  final String remoteVersion;
}

final class _UpdateFailed extends _UpdateCheckStatus {
  const _UpdateFailed();
}

Future<void> showAboutSwitchHostsDialog(
  BuildContext context, {
  VersionTextFetcher? versionFetcher,
}) {
  return showDialog<void>(
    context: context,
    barrierDismissible: true,
    builder: (BuildContext dialogContext) {
      return SwitchHostsAboutDialog(versionFetcher: versionFetcher);
    },
  );
}

final class SwitchHostsAboutDialog extends StatefulWidget {
  const SwitchHostsAboutDialog({
    this.versionFetcher,
    super.key = const Key('about_dialog'),
  });

  final VersionTextFetcher? versionFetcher;

  @override
  State<SwitchHostsAboutDialog> createState() => _SwitchHostsAboutDialogState();
}

final class _SwitchHostsAboutDialogState extends State<SwitchHostsAboutDialog> {
  _UpdateCheckStatus _status = const _UpdateIdle();
  String? _copiedUrl;

  Future<void> _handleCheckUpdate() async {
    if (_status is _UpdateChecking) return;
    setState(() {
      _status = const _UpdateChecking();
    });

    final fetcher = widget.versionFetcher ?? _defaultVersionFetcher;
    final url = Uri.parse('$kServerUrl/v.txt');
    try {
      final raw = await fetcher(url).timeout(_kUpdateCheckTimeout);
      if (!mounted) return;
      final normalized = _normalizeVersionText(raw);
      if (normalized == null) {
        setState(() {
          _status = const _UpdateFailed();
        });
        return;
      }
      setState(() {
        _status = isNewerVersion(kCurrentAppVersion, normalized)
            ? _UpdateAvailable(normalized)
            : const _UpdateUpToDate();
      });
    } on Exception {
      if (!mounted) return;
      setState(() {
        _status = const _UpdateFailed();
      });
    }
  }

  Future<void> _handleCopyUrl(String url) async {
    await Clipboard.setData(ClipboardData(text: url));
    if (!mounted) return;
    setState(() {
      _copiedUrl = url;
    });
  }

  void _handleClose() {
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final colors = SwitchHostsColors.of(context);
    return SwitchHostsSelector<SwitchHostsI18n>(
      selector: (SwitchHostsState state) => state.i18n,
      builder: (BuildContext context, SwitchHostsI18n i18n, Widget? _) {
        final isChecking = _status is _UpdateChecking;
        return Dialog(
          backgroundColor: colors.mainBg,
          surfaceTintColor: Colors.transparent,
          insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
            side: BorderSide(color: colors.border1),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 420, maxWidth: 500),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 18, 12, 12),
                  child: Row(
                    children: <Widget>[
                      Icon(
                        Icons.dns_outlined,
                        size: 22,
                        color: colors.primary,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          i18n.trans('about'),
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: colors.fontColor,
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: _handleClose,
                        icon: const Icon(Icons.close),
                        iconSize: 18,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints.tightFor(
                          width: 28,
                          height: 28,
                        ),
                        color: colors.fontWeak,
                        tooltip: i18n.trans('close'),
                      ),
                    ],
                  ),
                ),
                Divider(height: 1, thickness: 1, color: colors.border1),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Center(
                        child: Text(
                          'SwitchHosts',
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w700,
                            color: colors.fontColor,
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Center(
                        child: Text(
                          'v$kCurrentAppVersion ($kCurrentAppBuild)',
                          style: TextStyle(
                            fontSize: 13,
                            color: colors.fontWeak,
                          ),
                        ),
                      ),
                      const SizedBox(height: 18),
                      _AboutLinkRow(
                        label: i18n.trans('homepage'),
                        url: kHomepageUrl,
                        copied: _copiedUrl == kHomepageUrl,
                        copyTooltip: i18n.trans('copy'),
                        onCopy: () => unawaited(_handleCopyUrl(kHomepageUrl)),
                      ),
                      const SizedBox(height: 8),
                      _AboutLinkRow(
                        label: i18n.trans('source_code'),
                        url: kSourceUrl,
                        copied: _copiedUrl == kSourceUrl,
                        copyTooltip: i18n.trans('copy'),
                        onCopy: () => unawaited(_handleCopyUrl(kSourceUrl)),
                      ),
                      const SizedBox(height: 8),
                      _AboutLinkRow(
                        label: i18n.trans('download'),
                        url: kDownloadUrl,
                        copied: _copiedUrl == kDownloadUrl,
                        copyTooltip: i18n.trans('copy'),
                        onCopy: () => unawaited(_handleCopyUrl(kDownloadUrl)),
                      ),
                      const SizedBox(height: 8),
                      _AboutLinkRow(
                        label: i18n.trans('feedback'),
                        url: kFeedbackUrl,
                        copied: _copiedUrl == kFeedbackUrl,
                        copyTooltip: i18n.trans('copy'),
                        onCopy: () => unawaited(_handleCopyUrl(kFeedbackUrl)),
                      ),
                      const SizedBox(height: 16),
                      _UpdateStatusView(status: _status, i18n: i18n),
                    ],
                  ),
                ),
                Divider(height: 1, thickness: 1, color: colors.border1),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: <Widget>[
                      OutlinedButton.icon(
                        key: const Key('about_check_update_button'),
                        onPressed: isChecking
                            ? null
                            : () => unawaited(_handleCheckUpdate()),
                        icon: const Icon(Icons.system_update_alt, size: 16),
                        label: Text(i18n.trans('check_update')),
                      ),
                      const SizedBox(width: 8),
                      FilledButton(
                        key: const Key('about_close_button'),
                        onPressed: _handleClose,
                        child: Text(i18n.trans('close')),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

final class _AboutLinkRow extends StatelessWidget {
  const _AboutLinkRow({
    required this.label,
    required this.url,
    required this.copied,
    required this.copyTooltip,
    required this.onCopy,
  });

  final String label;
  final String url;
  final bool copied;
  final String copyTooltip;
  final VoidCallback onCopy;

  @override
  Widget build(BuildContext context) {
    final colors = SwitchHostsColors.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.leftPanelBg,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: colors.border1),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: Row(
          children: <Widget>[
            SizedBox(
              width: 96,
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: colors.fontColor,
                ),
              ),
            ),
            Expanded(
              child: SelectableText(
                url,
                maxLines: 1,
                style: TextStyle(
                  fontSize: 12,
                  color: colors.primary,
                ),
              ),
            ),
            const SizedBox(width: 4),
            IconButton(
              onPressed: onCopy,
              icon: Icon(
                copied ? Icons.check : Icons.copy_outlined,
                size: 15,
              ),
              color: copied ? colors.switchOn : colors.fontWeak,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints.tightFor(width: 26, height: 26),
              tooltip: copyTooltip,
            ),
          ],
        ),
      ),
    );
  }
}

final class _UpdateStatusView extends StatelessWidget {
  const _UpdateStatusView({required this.status, required this.i18n});

  final _UpdateCheckStatus status;
  final SwitchHostsI18n i18n;

  @override
  Widget build(BuildContext context) {
    final colors = SwitchHostsColors.of(context);
    final (String text, Color accent, IconData icon) = switch (status) {
      _UpdateIdle() => ('', colors.fontWeak, Icons.info_outline),
      _UpdateChecking() => (
        i18n.trans('loading'),
        colors.primary,
        Icons.hourglass_top,
      ),
      _UpdateUpToDate() => (
        i18n.trans('is_latest_version_inform'),
        colors.switchOn,
        Icons.check_circle_outline,
      ),
      _UpdateAvailable(:final remoteVersion) => (
        '${i18n.trans('new_version_found')}: '
            '${i18n.trans('latest_version_desc', <String>[remoteVersion])}',
        colors.primary,
        Icons.new_releases_outlined,
      ),
      _UpdateFailed() => (
        i18n.trans('check_update_failed'),
        colors.editorError,
        Icons.error_outline,
      ),
    };

    if (status is _UpdateIdle) {
      return const SizedBox.shrink(key: Key('about_update_status'));
    }

    return DecoratedBox(
      key: const Key('about_update_status'),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.12),
        border: Border.all(color: accent.withValues(alpha: 0.5)),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        child: Row(
          children: <Widget>[
            Icon(icon, size: 16, color: accent),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                text,
                style: TextStyle(fontSize: 12, color: colors.fontColor),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
