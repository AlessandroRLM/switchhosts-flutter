import 'dart:io';

import 'package:meta/meta.dart';

/// Structured representation of a single parsed hosts file line.
@immutable
final class HostsLine {
  HostsLine({
    this.ip = '',
    Iterable<String> domains = const [],
    this.comment = '',
  }) : domains = List.unmodifiable(domains);

  final String ip;
  final List<String> domains;
  final String comment;

  Map<String, Object?> toJson() => {
    'ip': ip,
    'domains': domains,
    'comment': comment,
  };

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) {
      return true;
    }
    if (other is! HostsLine) {
      return false;
    }
    if (other.ip != ip ||
        other.comment != comment ||
        other.domains.length != domains.length) {
      return false;
    }
    for (var i = 0; i < domains.length; i += 1) {
      if (other.domains[i] != domains[i]) {
        return false;
      }
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(ip, comment, Object.hashAll(domains));

  @override
  String toString() =>
      'HostsLine(ip: $ip, domains: $domains, comment: $comment)';
}

/// Configuration for [normalizeHosts].
final class NormalizeOptions {
  const NormalizeOptions({
    this.removeDuplicateRecords = false,
    this.eol,
  });

  final bool removeDuplicateRecords;
  final String? eol;
}

bool _isAsciiOrUnicodeWhitespace(int codeUnit) =>
    codeUnit == 0x20 ||
    codeUnit == 0x09 ||
    codeUnit == 0x0D ||
    codeUnit == 0x0A ||
    codeUnit == 0x0B ||
    codeUnit == 0x0C ||
    codeUnit == 0xA0 ||
    codeUnit == 0xFEFF;

({String ip, List<String> domains, String comment}) _scanHostsLine(
  String line,
) {
  final hashIdx = line.indexOf('#');
  final contentEnd = hashIdx == -1 ? line.length : hashIdx;
  final comment = hashIdx == -1 ? '' : line.substring(hashIdx + 1).trim();

  var i = 0;
  while (i < contentEnd && _isAsciiOrUnicodeWhitespace(line.codeUnitAt(i))) {
    i += 1;
  }
  if (i >= contentEnd) {
    return (ip: '', domains: const <String>[], comment: comment);
  }

  final ipStart = i;
  while (i < contentEnd && !_isAsciiOrUnicodeWhitespace(line.codeUnitAt(i))) {
    i += 1;
  }
  final ip = line.substring(ipStart, i);

  List<String>? domains;
  while (i < contentEnd) {
    while (i < contentEnd && _isAsciiOrUnicodeWhitespace(line.codeUnitAt(i))) {
      i += 1;
    }
    if (i >= contentEnd) {
      break;
    }
    final tokStart = i;
    while (i < contentEnd && !_isAsciiOrUnicodeWhitespace(line.codeUnitAt(i))) {
      i += 1;
    }
    (domains ??= <String>[]).add(line.substring(tokStart, i));
  }

  return (ip: ip, domains: domains ?? const <String>[], comment: comment);
}

/// Parses a single hosts line into its IP, domain list, and trailing comment.
HostsLine parseLine(String line) {
  final scanned = _scanHostsLine(line);
  return HostsLine(
    ip: scanned.ip,
    domains: scanned.domains,
    comment: scanned.comment,
  );
}

/// Formats a [HostsLine] back into canonical hosts-file text.
String formatLine(HostsLine line) =>
    _formatParts(line.ip, line.domains, line.comment);

String _formatParts(String ip, List<String> domains, String comment) {
  final hasComment = comment.isNotEmpty;
  if (ip.isEmpty && domains.isEmpty) {
    return hasComment ? '# $comment' : '';
  }
  final domainsText = domains.length == 1 ? domains[0] : domains.join(' ');
  if (hasComment) {
    return '$ip $domainsText # $comment'.trim();
  }
  return '$ip $domainsText'.trim();
}

/// Normalizes [hostsContent] according to [options].
String normalizeHosts(
  String hostsContent, {
  NormalizeOptions options = const NormalizeOptions(),
}) {
  if (!options.removeDuplicateRecords) {
    return hostsContent;
  }
  return _removeDuplicateRecords(hostsContent, options.eol);
}

String _removeDuplicateRecords(String content, String? eol) {
  final seenV4 = <String>{};
  final seenV6 = <String>{};
  final separator = eol ?? Platform.lineTerminator;
  final out = StringBuffer();
  var lineStart = 0;
  var isFirstOutput = true;

  void appendLine(String value) {
    if (!isFirstOutput) {
      out.write(separator);
    }
    isFirstOutput = false;
    out.write(value);
  }

  while (true) {
    final nlIdx = content.indexOf('\n', lineStart);
    final line = nlIdx == -1
        ? content.substring(lineStart)
        : content.substring(lineStart, nlIdx);

    final scanned = _scanHostsLine(line);
    if (scanned.ip.isEmpty || scanned.domains.isEmpty) {
      appendLine(line);
    } else {
      final seen = scanned.ip.contains(':') ? seenV6 : seenV4;
      if (scanned.domains.length == 1) {
        final domain = scanned.domains[0];
        if (seen.add(domain)) {
          appendLine(_formatParts(scanned.ip, scanned.domains, scanned.comment));
        } else {
          appendLine('# invalid hosts (repeated): ${scanned.ip} $domain');
        }
      } else {
        final newDomains = <String>[];
        final duplicateDomains = <String>[];
        for (final domain in scanned.domains) {
          if (seen.add(domain)) {
            newDomains.add(domain);
          } else {
            duplicateDomains.add(domain);
          }
        }
        if (newDomains.isNotEmpty) {
          appendLine(_formatParts(scanned.ip, newDomains, scanned.comment));
        }
        if (duplicateDomains.isNotEmpty) {
          final repeated = _formatParts(scanned.ip, duplicateDomains, '');
          appendLine('# invalid hosts (repeated): $repeated');
        }
      }
    }

    if (nlIdx == -1) {
      break;
    }
    lineStart = nlIdx + 1;
  }

  return out.toString();
}
