/// The host a repository's address names: `github.com` for
/// `git@github.com:acme/api.git` and `https://github.com/acme/api`. Null for a local path.
String? hostOf(String url) {
  final scp = RegExp(r'^[^@/:]+@([^:/]+):').firstMatch(url.trim());
  if (scp != null) return scp.group(1)!.toLowerCase();
  final uri = Uri.tryParse(url.trim());
  return uri == null || uri.host.isEmpty ? null : uri.host.toLowerCase();
}

/// `owner/name` for a repository's address on any host, or null.
String? fullNameOf(String url) {
  final match = RegExp(r'^(?:[^@/:]+@[^:/]+:|[a-z+]+://(?:[^@/]+@)?[^/]+/)([^/]+/[^/]+?)(?:\.git)?/?$')
      .firstMatch(url.trim());
  return match?.group(1);
}
