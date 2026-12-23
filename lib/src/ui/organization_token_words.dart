import '../app/host_progress.dart';
import '../app/organization_source.dart';
import '../app/shown_text.dart' show oneLineShown;

/// The central forge's address: as the organization names it, or as its repository's address says.
String organizationForgeAddress(OrganizationView? view) {
  final named = view?.forge?.trim() ?? '';
  if (named.isNotEmpty) return named;
  final repository = view?.address ?? '';
  final host = Uri.tryParse(repository)?.host ?? '';
  if (host.isNotEmpty) return host;
  return RegExp(r'^[^@/\s]+@([^:/\s]+):').firstMatch(repository)?.group(1) ?? '';
}

/// The forge's own word for what holds the Porelo organization's repository, and none where it is not known.
String forgeOrganizationWords(OrganizationView? view) => switch (_forgeName(view)) {
  final name? => 'the $name organization',
  null => "your forge's organization",
};

String? _forgeName(OrganizationView? view) => switch (oneLineShown(view?.forgeName ?? '', most: 64)) {
  '' => null,
  final name => name,
};

/// The central forge by the name Porelo gives it, else by its address.
String organizationForgeName(OrganizationView? view) =>
    _forgeName(view) ??
    switch (organizationForgeAddress(view)) {
      '' => 'central forge',
      final address => address,
    };

/// Explains the setup token before the machine asks for it, for the organization or one waiting project.
String organizationTokenWords(OrganizationView view, String machine, {String? project}) {
  final forge = organizationForgeName(view);
  final where = forge == 'central forge' ? 'the central forge' : forge;
  if (project == null) {
    return '$machine has no account at $where, so it needs your $forge token once: it adds its own read-only key to '
        "the Porelo organization's repository. From then on it reads with that key. It does not keep the token. "
        'The token must be allowed to administer the repository (Administration: write) and read its contents.';
  }
  return '$machine has no account at $where and keeps no token, so it needs your $forge token once for $project: each '
      'repository of it the machine takes needs a read-only key added at $where and its first copy made on the '
      "machine's own forge. From then on it reads with those keys. "
      'The token must be allowed to administer those repositories (Administration: write) and read their contents.';
}

/// What [said] waits for, beside the project or its repository: this person's token for [forge], or the project's Git
/// repository where the machine took no address for it, which a token cannot help; null where it waits for neither.
String? waitingWords(HostProjectProgress? said, String forge) {
  if (said == null) return null;
  if (said.hasNoAddress) {
    return "waits for its Git repository to be made: the machine has no address for it until the project's admin "
        'creates it or files its address anew';
  }
  if (!said.waitsForToken) return null;
  final words = 'waits for your $forge token';
  return said.why == null ? words : '$words: ${said.why}';
}

/// Said of a project whose machine is taking the token handed on for it, in place of its wait.
const tokenTakenWords = 'has your token and is taking it';

/// [waitingWords] for [said], [host]'s word on a project, as [connections] tell it: a wait that a token handed on
/// answers is said as being taken, never as a wait.
String? heardWaitingWords(HostConnections? connections, String host, HostProjectProgress? said, String forge) =>
    said != null && said.waitsForToken && connections != null && !connections.asksForToken(host, said)
    ? tokenTakenWords
    : waitingWords(said, forge);

/// One machine an organization names that, as it said last, waits for this person's token for a project, or for that
/// project's Git repository.
typedef ProjectWait = ({String host, HostProjectProgress said});

/// The machines carrying [project] that, as [connections] heard them last, wait for it: one for each, so a project on
/// two machines is given its token on the one that waits. Only a Machine Admin's machines were asked.
List<ProjectWait> projectWaits(OrganizationView? view, HostConnections? connections, String project) => [
  if (view != null && connections != null)
    for (final host in view.hosts)
      if (host.projects.contains(project) ||
          view.projects.any((each) => each.name == project && each.host == host.name))
        if (connections.heard(host.name)?.of(project) case final said?
            when connections.asksForToken(host.name, said) || said.hasNoAddress)
          (host: host.name, said: said),
];
