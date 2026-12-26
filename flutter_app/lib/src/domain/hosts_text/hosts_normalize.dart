import 'dart:io';

final RegExp _whitespacePattern = RegExp(r'\s+');

/// Structured representation of a single parsed hosts file line.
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

/// Parses a single hosts line into its IP, domain list, and trailing comment.
HostsLine parseLine(String line) {
  final hashParts = line.split('#');
  final (contentPart, commentParts) = switch (hashParts) {
    [final first, ...final rest] => (first, rest),
    [] => ('', const <String>[]),
  };

  final comment = commentParts.join('#').trim();
  final collapsed = contentPart.trim().replaceAll(_whitespacePattern, ' ');
  final tokens = collapsed.split(' ');

  final (ip, domains) = switch (tokens) {
    [final first, ...final rest] => (first, rest),
    [] => ('', const <String>[]),
  };

  return HostsLine(ip: ip, domains: domains, comment: comment);
}

/// Formats a [HostsLine] back into canonical hosts-file text.
String formatLine(HostsLine line) {
  final comment = line.comment.isNotEmpty ? '# ${line.comment}' : '';
  return [line.ip, line.domains.join(' '), comment].join(' ').trim();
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
  final domainIpMap = <String, String>{};
  final lines = content.split('\n');
  final newLines = <String>[];

  for (final line in lines) {
    final parsed = parseLine(line);
    if (parsed.ip.isEmpty || parsed.domains.isEmpty) {
      newLines.add(line);
      continue;
    }

    final ipVersion = parsed.ip.contains(':') ? 6 : 4;
    final newDomains = <String>[];
    final duplicateDomains = <String>[];

    for (final domain in parsed.domains) {
      final key = '${domain}_$ipVersion';
      if (domainIpMap.containsKey(key)) {
        duplicateDomains.add(domain);
      } else {
        newDomains.add(domain);
        domainIpMap[key] = parsed.ip;
      }
    }

    if (newDomains.isNotEmpty) {
      newLines.add(
        formatLine(
          HostsLine(
            ip: parsed.ip,
            domains: newDomains,
            comment: parsed.comment,
          ),
        ),
      );
    }
    if (duplicateDomains.isNotEmpty) {
      final repeated = formatLine(
        HostsLine(ip: parsed.ip, domains: duplicateDomains),
      );
      newLines.add(
        formatLine(
          HostsLine(comment: 'invalid hosts (repeated): $repeated'),
        ),
      );
    }
  }

  return newLines.join(eol ?? Platform.lineTerminator);
}
