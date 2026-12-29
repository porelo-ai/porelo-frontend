import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:porelo_frontend/client.dart' show Project;

import '../telemetry/apart.dart';
import 'declared_hand_on.dart';
import 'hidden_values.dart';
import 'host_progress.dart';

/// How a person's card stands in the organization.
enum CardStanding {
  /// The identity source vouches for its key and it is not revoked.
  trusted,

  /// It was accepted before the identity source could say whether its key is theirs: it holds its roles all the same.
  notYet,

  /// It was revoked, and holds in every project at once.
  revoked,

  /// The store refused it: it is answered, but is no card, and holds nothing.
  refused,
}

/// One person of the organization, by their card.
@immutable
class OrganizationPerson {
  /// Keeps the card's public parts and how it stands.
  const OrganizationPerson({required this.login, required this.standing, this.key, this.words, this.expires});

  /// Their login at the identity source.
  final String login;

  /// How their card stands.
  final CardStanding standing;

  /// Their key's fingerprint, absent where the card could not be read.
  final String? key;

  /// The store's own words on why the card stands as it does, where it gave any.
  final String? words;

  /// The day the card runs out, where the store said.
  final String? expires;
}

/// One project of the organization.
@immutable
class OrganizationProject {
  /// Keeps its card and who belongs to it.
  const OrganizationProject({
    required this.name,
    required this.admins,
    this.members = const [],
    this.host,
    this.repositories,
    this.repositoriesReadAt,
    this.repositoriesCause,
    this.opened,
  });

  /// Its name.
  final String name;

  /// Whether its Git repository is filed, or null where an older Porelo does not say.
  final bool? opened;

  /// Whether it is known to have no Git repository yet: an older Porelo saying nothing is not that.
  bool get hasNoRepository => opened == false;

  /// The logins of its project admins.
  final List<String> admins;

  /// The logins of its other members.
  final List<String> members;

  /// The host carrying it: a project is on one host at a time. Absent until a host admin puts it on one.
  final String? host;

  /// How many repositories it has, where the store said: they stand in the project's own repository.
  final int? repositories;

  /// When [repositories] was read.
  final DateTime? repositoriesReadAt;

  /// Why [repositories] is not known, or why the newest read did not renew it, in Porelo's word; null where it did.
  final String? repositoriesCause;
}

/// Why a project's repositories are not known, or not read anew, for [cause] as Porelo names it; [forge] is the central
/// forge's name. A cause this window does not know reads as a forge that was not reached.
String repositoriesCauseWords(String cause, String forge) => switch (cause) {
  'not-read-yet' => 'its repositories are not read yet',
  'not-allowed' => 'you cannot read its repository list on $forge',
  'missing-or-not-allowed' => 'its own repository is not on $forge, or you may not read it',
  'refused' => 'its repository list was refused',
  'not-opened' => 'it has no Git repository yet',
  'timeout' => '$forge did not answer in time',
  'host-key' => "$forge's SSH host key is not trusted on this computer",
  'key-refused' => '$forge refused your key',
  'no-network' => 'this computer has no network',
  _ => '$forge was not reached',
};

/// Everyone in [project], its admins with its members, in the one count every page says.
String peopleOf(OrganizationProject project) {
  final count = {...project.admins, ...project.members}.length;
  return '$count ${count == 1 ? 'person' : 'people'}';
}

/// One row of a host's admins as the store answered it: one per key, backup keys among them.
@immutable
class HostAdminKey {
  /// Keeps the row.
  const HostAdminKey({required this.login, required this.key, this.backup = false});

  /// Whose key it is.
  final String login;

  /// The public key, absent where the answer gave none.
  final String? key;

  /// Whether it is a backup key, which is no admin of its own.
  final bool backup;
}

/// One service a host's card lists: a port a person's machine forwards, and what it does with it.
@immutable
class HostService {
  /// Keeps the row as the card names it.
  const HostService(this.name, this.port, this.opens);

  /// The name of a host's forge page, as the host itself gives it.
  static const forgeWeb = 'forge-web';

  /// The name of a host's forge for git, as the host itself gives it.
  static const forgeGit = 'forge-git';

  /// The name of a host's messaging server, as the host itself gives it.
  static const transport = 'transport';

  /// What a page in the person's browser opens.
  static const browser = 'browser';

  /// What git connects to.
  static const git = 'git';

  /// What the person's messaging connects to.
  static const messaging = 'messaging';

  static const _telemetryPage = 'telemetry';

  static const _namedByTheHost = {browser: forgeWeb, git: forgeGit, messaging: transport};

  /// The most services porelo takes on one card.
  static const most = 16;

  static final _name = RegExp(r'^[a-z0-9][a-z0-9-]{0,31}$');

  /// Its name, unique on the card.
  final String name;

  /// Its local port.
  final int port;

  /// What a person's machine does with it: [browser], [git], [messaging] or `telemetry`.
  final String opens;

  /// Reads a row of the organization's answer; null where it is not of the card's form.
  static HostService? read(Object? row) => switch (row) {
    {'name': final String name, 'port': final int port, 'opens': final String opens}
        when _name.hasMatch(name) &&
            port >= 1 &&
            port <= 65535 &&
            (opens == 'telemetry' || _namedByTheHost.containsKey(opens)) =>
      HostService(name, port, opens),
    _ => null,
  };

  /// Which of [services] the window uses for [opens], or -1: the one under the host's own name, else the first. A host's
  /// telemetry page is a browser's too, and never its forge.
  static int _used(List<HostService> services, String opens) {
    final own = services.indexWhere((each) => each.name == _namedByTheHost[opens] && each.opens == opens);
    return own >= 0
        ? own
        : services.indexWhere((each) => each.opens == opens && !(opens == browser && each.name == _telemetryPage));
  }

  /// [services] with the one used for [opens] at [port], or without it where [port] is null; every other one stays. It
  /// keeps its name, and a new one takes the name a host gives it.
  static List<HostService> changed(List<HostService> services, String opens, int? port) {
    final at = _used(services, opens);
    final next = [...services];
    if (port == null) {
      if (at >= 0) next.removeAt(at);
    } else if (at < 0) {
      next.add(HostService(_namedByTheHost[opens]!, port, opens));
    } else {
      next[at] = HostService(next[at].name, port, opens);
    }
    return next;
  }

  /// [services] with [served], which the host itself serves: in the place of the one of its name, else of the one with
  /// its port and use, which is the same under another name, else added. Every other one stays.
  static List<HostService> merged(List<HostService> services, HostService served) {
    var at = services.indexWhere((each) => each.name == served.name);
    if (at < 0) at = services.indexWhere((each) => each.port == served.port && each.opens == served.opens);
    return at < 0 ? [...services, served] : ([...services]..[at] = served);
  }

  /// Why the card of [host] cannot list [services], as porelo refuses them, or null where it can.
  static String? whyNotListed(String host, List<HostService> services) {
    for (final (at, each) in services.indexed) {
      for (final other in services.take(at)) {
        if (other.name == each.name) {
          return 'On the card of $host two services would be named ${each.name}, and each needs its own name.';
        }
        if (other.port == each.port) {
          return 'On the card of $host the services ${other.name} and ${each.name} would both have port ${each.port}, '
              'and each needs its own.';
        }
      }
    }
    return services.length > most
        ? 'The card of $host would list ${services.length} services, and it holds $most at most.'
        : null;
  }

  /// [services] as a change names them, each `NAME=PORT:OPENS`: the whole list, empty for none.
  static String written(List<HostService> services) => services.map((each) => '$each').join(',');

  @override
  bool operator ==(Object other) =>
      other is HostService && other.name == name && other.port == port && other.opens == opens;

  @override
  int get hashCode => Object.hash(name, port, opens);

  @override
  String toString() => '$name=$port:$opens';
}

/// One host of the organization.
@immutable
class OrganizationHost {
  /// Keeps its card and who administers it.
  const OrganizationHost({
    required this.name,
    this.address,
    this.port,
    this.hostKey,
    this.services = const [],
    this.servicesUnread = false,
    this.admins = const [],
    this.adminKeys = const [],
    this.projects = const [],
    this.repositories = const {},
  });

  /// Its name.
  final String name;

  /// Its address, absent until its host admin entered it.
  final String? address;

  /// Whether neither its address nor its SSH host key is there yet, so it is prepared and not changed.
  bool get hasNoReach => address == null && hostKey == null;

  /// Its ssh port, absent until its host admin entered it.
  final int? port;

  /// Its host key, absent until its host admin entered it.
  final String? hostKey;

  /// The services its card lists, those the window has no use for among them.
  final List<HostService> services;

  /// Whether its card lists a service that could not be read: a change of the list would drop it.
  final bool servicesUnread;

  /// The local forge's web port on it, from its card.
  int? get webPort => _port(HostService.browser);

  /// The local forge's git port on it, from its card.
  int? get gitPort => _port(HostService.git);

  /// The homeserver's port on it, from its card.
  int? get matrixPort => _port(HostService.messaging);

  int? _port(String opens) {
    final at = HostService._used(services, opens);
    return at < 0 ? null : services[at].port;
  }

  /// Why its services cannot be changed from here, or null where they can.
  String? get whyServicesStay => servicesUnread
      ? 'The card of $name lists a service that this window cannot read, so its ports cannot be changed here.'
      : null;

  /// The logins of its host admins; a backup key is no admin of its own.
  final List<String> admins;

  /// Every key of its host admins, backup keys among them: the pin a first `up` starts from.
  final List<HostAdminKey> adminKeys;

  /// The projects it carries, whole or by some of their repositories.
  final List<String> projects;

  /// For each project it carries by some of its repositories, their names; a project in [projects] and not here it
  /// carries whole.
  final Map<String, List<String>> repositories;

  /// Whether it carries [project] whole.
  bool carriesWhole(String project) => projects.contains(project) && !repositories.containsKey(project);
}

/// Says when a stale state was checked last: [checkedAt] in local time, with its date when that is not [now]'s day.
String lastChecked(DateTime? checkedAt, {DateTime? now}) {
  if (checkedAt == null) return 'Porelo does not say when it was checked last.';
  return 'It was checked last at ${timeSaid(checkedAt, now: now)}.';
}

/// [time] in local time, with its date when that is not [now]'s day.
String timeSaid(DateTime time, {DateTime? now}) {
  final at = time.toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  final today = (now ?? DateTime.now()).toLocal();
  final day = at.year == today.year && at.month == today.month && at.day == today.day
      ? ''
      : ' on ${at.year}-${two(at.month)}-${two(at.day)}';
  return '${two(at.hour)}:${two(at.minute)}$day';
}

/// Why Porelo answered the state it kept rather than one it checked now.
@immutable
class StaleWhy {
  /// Keeps Porelo's cause and git's own lines.
  const StaleWhy(this.cause, {this.said}) : _notChecked = null;

  /// The window's own check of the kept state was refused or did not end, as [words] say.
  const StaleWhy.notChecked(String words) : cause = 'not-checked', said = null, _notChecked = words;

  final String? _notChecked;

  /// Porelo's word for the cause: `kept`, `host-key`, `key-refused`, `no-network`, `timeout`, `unreachable`,
  /// `incomplete`, `failed`, `forge-token-needed`, or one this build does not know; [noTokenGiven] where the person was
  /// asked for the token and gave none.
  final String cause;

  /// Git's own lines, never the forge's, where it wrote any; for [forgeTokenNeeded] Porelo's words, which say the same.
  final String? said;

  /// The cause as a sentence, with git's lines where there are any; a cause this build does not know is named.
  String get words {
    final why = switch (cause) {
      'not-checked' => _notChecked ?? 'the check did not answer',
      'kept' => 'Porelo showed the state it kept and had not checked it again yet',
      'host-key' => "the forge's SSH host key is not trusted on this machine",
      'key-refused' => 'the forge refused the key offered: check that your SSH agent is running and holds your key',
      'no-network' => 'this machine has no network',
      'timeout' => 'the forge did not answer in time',
      'unreachable' => 'the forge could not be reached',
      'incomplete' => 'the check could not judge everything new',
      forgeTokenNeeded => "the forge's token is needed to say who the organization belongs to",
      noTokenGiven => 'no token was given',
      'failed' => 'the check failed, and Porelo keeps its words back since they may quote a secret',
      _ => 'Porelo names the cause "$cause"',
    };
    // Porelo keeps a failed check's words back, and so does the window if they came anyway.
    final git = cause == 'failed' || cause == forgeTokenNeeded ? '' : said?.trim() ?? '';
    // What a refused check said may end its sentence itself.
    final sentence = why.endsWith('.') ? why : '$why.';
    return git.isEmpty ? sentence : '$sentence Git said: $git';
  }
}

/// One state of the organization, as the store answered it for the person asking.
@immutable
class OrganizationView {
  /// Keeps everything one read answered, at one revision.
  const OrganizationView({
    this.stale = false,
    this.checkedAt,
    this.staleWhy,
    this.notes = const [],
    required this.name,
    required this.keptIn,
    this.settings,
    this.forge,
    this.forgeName,
    this.address,
    required this.vouchedBy,
    required this.revision,
    required this.me,
    this.persons = const [],
    this.projects = const [],
    this.hosts = const [],
    this.owners = const [],
    this.ownersWithBackup = const [],
    this.organizationAdmins,
  });

  /// The organization's name.
  final String name;

  /// Where it is kept, in the store's words.
  final String keptIn;

  /// This machine's organization settings as Porelo answers them, handed to a new host unread; absent where not said.
  final String? settings;

  /// The host of the organization's address, as `known_hosts` names it; absent where not said.
  final String? forge;

  /// The name of the central forge's product, as its adapter gives it; absent where none is known.
  final String? forgeName;

  /// The organization's own address, as `porelo org` answers it; absent where not said.
  final String? address;

  /// What vouches for its people's keys, in the store's words.
  final String vouchedBy;

  /// The revision every part of this view rests on.
  final String revision;

  /// The login of the person asking.
  final String me;

  /// Its people.
  final List<OrganizationPerson> persons;

  /// Its projects.
  final List<OrganizationProject> projects;

  /// Its hosts.
  final List<OrganizationHost> hosts;

  /// The logins of its organization owners; a backup key is no owner of its own.
  final List<String> owners;

  /// The owners among [owners] who have made a backup key.
  final List<String> ownersWithBackup;

  /// The logins it lists as Organization Admins, or null while its file is absent: then its owners do that work.
  final List<String>? organizationAdmins;

  /// Whether this is the last state read because the store could not be reached.
  final bool stale;

  /// When the store answered this state; on a stale read the last time it was reached, absent where not said.
  final DateTime? checkedAt;

  /// Why a stale read is stale, where Porelo says; null on a fresh read and from a Porelo that does not say.
  final StaleWhy? staleWhy;

  /// What the store warns of: changes it refused, a sole holder with no backup key.
  final List<String> notes;

  /// The machines [project] is on, whole or by some of its repositories, by name.
  List<String> machinesOf(String project) => [
    for (final host in hosts)
      if (host.projects.contains(project)) host.name,
  ];

  /// The machine [repository] of [project] is on, or null for none.
  String? machineOf(String project, String repository) => hosts
      .where((host) => host.carriesWhole(project) || (host.repositories[project]?.contains(repository) ?? false))
      .firstOrNull
      ?.name;

  /// The asking person's own card, or null where they have none.
  OrganizationPerson? get myCard => persons.where((person) => person.login == me).firstOrNull;

  /// Whether the person holds any role: a revoked card or none holds nothing, so the page offers them no action.
  bool get holdsRoles => myCard?.standing == CardStanding.trusted || myCard?.standing == CardStanding.notYet;

  /// Whether the person names the owners and the Organization Admins.
  bool get isOwner => holdsRoles && owners.contains(me);

  /// Whether the person may change the organization's cards, projects and machines and name their admins.
  ///
  /// The one place the rule stands: once the list exists only the list counts, and an unlisted owner is no admin.
  bool get isOrganizationAdmin => holdsRoles && (organizationAdmins ?? owners).contains(me);

  /// Whether the person may name further admins of [host]: its own admins, until the list exists.
  bool mayNameAdminsOf(OrganizationHost host) =>
      organizationAdmins == null ? holdsRoles && host.admins.contains(me) : isOrganizationAdmin;

  /// Where a task on its machine reads [repository] of [project]: that machine's own forge, by the port its card
  /// names. Null for a project on no machine, or on one whose card names no port.
  String? localAddress(String project, String repository) {
    final port = hosts.where((host) => host.projects.contains(project) && host.gitPort != null).firstOrNull?.gitPort;
    return port == null ? null : 'http://127.0.0.1:$port/$project/${endOfAddress(repository)}.git';
  }

  /// What an address ends in, its repository's name there. The machine's forge names a repository so, and Core refuses
  /// a local address that ends otherwise than the central one.
  static String endOfAddress(String address) {
    final bare = address.replaceFirst(RegExp(r'/+$'), '').replaceFirst(RegExp(r'\.git$'), '');
    return bare.substring(bare.lastIndexOf(RegExp('[/:]')) + 1);
  }

  /// Whether the person may remove [host] from the organization: its owners, until the list exists.
  bool mayRemove(OrganizationHost host) =>
      isOrganizationAdmin || (organizationAdmins != null && holdsRoles && host.admins.contains(me));

  /// Whether a project's admin, as [isProjectAdmin] says, may change a member of [role], or give someone that role.
  bool mayChangeMember(String role, {required bool isProjectAdmin}) =>
      organizationAdmins == null || role != ProjectView.adminRole ? isProjectAdmin : isOrganizationAdmin;

  /// Whether [project] is known to have no Git repository: a stale read cannot tell that one is missing.
  bool saysNoRepository(OrganizationProject project) => !stale && project.hasNoRepository;

  /// Whether a machine carries [project] whole, or the store names a machine for it and none says it carries a part:
  /// one carried in part may have its other repositories put on a machine.
  bool carriedWhole(String project) =>
      hosts.any((host) => host.carriesWhole(project)) ||
      (projects.any((each) => each.name == project && each.host != null) &&
          !hosts.any((host) => host.repositories.containsKey(project)));

  /// Whether [project] stands under *My projects*: this person holds a role in it, and it has its Git
  /// repository, as one with none yet stands on the Organization page, where it is made.
  bool isMine(OrganizationProject project) =>
      holdsRoles && !saysNoRepository(project) && (project.admins.contains(me) || project.members.contains(me));

  /// The hosts this person has to do with: those they administer, and those carrying a project of theirs.
  List<OrganizationHost> get myHosts => !holdsRoles
      ? const []
      : [
          for (final host in hosts)
            if (host.admins.contains(me) ||
                projects.any(
                  (project) =>
                      (project.host == host.name || host.projects.contains(project.name)) &&
                      (project.admins.contains(me) || project.members.contains(me)),
                ))
              host,
        ];

  /// The projects on no host yet, which a host admin can put on theirs: a project is on one host at a time.
  List<OrganizationProject> get projectsOnNoHost => [
    for (final project in projects)
      if (project.host == null) project,
  ];

  /// The persons one can name as a project admin or a first host admin.
  List<OrganizationPerson> get holdingRoles => [
    for (final person in persons)
      if (person.standing == CardStanding.trusted || person.standing == CardStanding.notYet) person,
  ];
}

/// One project as `project list` answers it for the person asking.
@immutable
class ListedProject {
  /// Keeps where it comes from and how the person stands in it.
  const ListedProject({
    required this.name,
    required this.source,
    this.role,
    this.locked = false,
    this.host,
    this.stale = false,
  });

  /// Its name.
  final String name;

  /// `organization`, `local` or `built-in`.
  final String source;

  /// The person's role in it, where it has roles.
  final String? role;

  /// Whether the person is locked in it: listed, but may do nothing.
  final bool locked;

  /// The host carrying it, where one does.
  final String? host;

  /// Whether the answer it came in is the last state read, because the store could not be reached.
  final bool stale;

  /// Whether it is the organization's.
  bool get ofTheOrganization => source == 'organization';
}

/// What was last answered of a project's address: absence is a state of its own, and never a forge matched.
@immutable
class KnownAddress {
  /// Keeps the address, or why there is none to show.
  const KnownAddress({this.address, this.repositories, this.problem});

  /// The address of its project repository, absent where none is filed or none could be read.
  final String? address;

  /// The repositories its file names now, absent where they could not be read.
  final List<String>? repositories;

  /// Why it could not be read, in Porelo's words, where it could not.
  final String? problem;
}

/// One repository of a project: a place of work, named by the address it is worked on at.
@immutable
class ProjectRepository {
  /// Keeps its name, addresses and review policy.
  const ProjectRepository({required this.name, this.address, this.central, this.review});

  /// Its name.
  final String name;

  /// Where it is worked on, absent where no upstream is named.
  final String? address;

  /// Where a machine takes it from: empty where the row names none, so a machine takes nothing from
  /// it, and null where an older Porelo does not say.
  final String? central;

  /// Whether the row is known to name nowhere a machine takes it from.
  bool get namesNoCentral => central != null && central!.isEmpty;

  /// The review policy Core names for it, or null where it names none; unknown words remain visible.
  final String? review;
}

/// One member of a project, by their card.
@immutable
class ProjectMember {
  /// Keeps who they are, what they do and how their card stands.
  const ProjectMember({required this.login, required this.role, required this.standing, this.locked = false});

  /// Their login.
  final String login;

  /// Their role in the project.
  final String role;

  /// How their card stands.
  final CardStanding standing;

  /// Whether they are locked: listed, but may do nothing until a project admin unlocks them.
  final bool locked;
}

/// One project as the store answered it.
@immutable
class ProjectView {
  /// Keeps everything one read answered, at one revision.
  const ProjectView({
    required this.name,
    required this.revision,
    this.repositoriesRevision,
    this.repositoriesProblem,
    this.repositoriesCause,
    this.host,
    this.address,
    this.opened = true,
    this.review,
    this.repositories = const [],
    this.members = const [],
    this.roles = const [],
    this.stale = false,
    this.checkedAt,
    this.staleWhy,
  });

  /// Whether this is the state Porelo kept rather than one it checked for this read: shown as such, never as just read.
  final bool stale;

  /// When the state was checked last, on a stale read; absent where Porelo does not say.
  final DateTime? checkedAt;

  /// Why a stale read is stale, where Porelo says.
  final StaleWhy? staleWhy;

  /// The project repository's revision, the base of a change to its repositories; absent where they were not read.
  final String? repositoriesRevision;

  /// Why its repositories could not be read, where they could not.
  final String? repositoriesProblem;

  /// Porelo's word for why they could not be read, where the forge was asked.
  final String? repositoriesCause;

  /// Its name.
  final String name;

  /// The revision every part of this view rests on.
  final String revision;

  /// The host carrying it: a project is on one host at a time. Absent until a host admin puts it on one.
  final String? host;

  /// The address of its project repository, filed by its project admins; absent until one named it.
  final String? address;

  /// Whether its project admin has opened it: until then it has no repositories, and only their key can sign the first
  /// `project.yml`.
  final bool opened;

  /// The review policy Core names, or null where it names none; unknown words remain visible.
  final String? review;

  /// Its repositories.
  final List<ProjectRepository> repositories;

  /// Its members.
  final List<ProjectMember> members;

  /// The roles a member can be given, the one a new member gets first.
  final List<String> roles;

  /// The role that may change the project.
  static const adminRole = 'admin';

  /// The logins of its project admins.
  List<String> get admins => [
    for (final member in members)
      if (member.role == adminRole) member.login,
  ];
}

/// One proposed setting and the evidence Core gives for it.
@immutable
class ProjectInitValue {
  /// Keeps the value as display text and its provenance without interpreting the setting.
  const ProjectInitValue({
    required this.key,
    required this.value,
    required this.unknown,
    this.file,
    this.line,
    this.origin,
    this.note,
    this.plugin,
  });

  /// The setting's key.
  final String key;

  /// Its value, with structured JSON preserved as text.
  final String value;

  /// Whether Core cannot determine this value.
  final bool unknown;

  /// Its source file, where named.
  final String? file;

  /// Its source line, where named.
  final int? line;

  /// Its other origin, where named.
  final String? origin;

  /// Core's note about this value.
  final String? note;

  /// The plugin that proposed it, where named.
  final String? plugin;
}

/// A read-only checkout draft, with every warning kept before signing is offered.
@immutable
class ProjectInitDraft {
  /// Keeps only Core's answer; no project file is written by the interface.
  const ProjectInitDraft({
    required this.repository,
    required this.upstream,
    required this.draft,
    required this.revision,
    this.entry,
    required this.values,
    required this.disagreements,
    required this.unplaced,
    required this.notPlaced,
    required this.credentialsNeeded,
    required this.plugins,
  });

  /// The repository Core found.
  final String repository;

  /// Its upstream, absent where Core names none.
  final String? upstream;

  /// The proposed project file, shown without editing.
  final String draft;

  /// The revision this draft stands on, where Porelo names one; current Porelo names none, as nothing is signed.
  final String? revision;

  /// The entry a project admin adds to the project's file, where Porelo says it; absent from an older Porelo.
  final String? entry;

  /// The proposed settings, with their provenance.
  final List<ProjectInitValue> values;

  /// Conflicting readings, preserving all of Core's alternatives as display text.
  final List<({String key, String values})> disagreements;

  /// Core's unplaced findings, preserved as display text.
  final String unplaced;

  /// Core's explanation of what was not placed, preserved as display text.
  final String notPlaced;

  /// The credential requirements, never credential values.
  final String credentialsNeeded;

  /// Every plugin's state and explanation, including unknown states.
  final List<({String name, String state, String? why})> plugins;
}

/// What can be changed on the organization's and a project's pages.
enum OrganizationChange {
  /// File the person's own card.
  addCard,

  /// Change the person's own key.
  changeCard,

  /// Revoke a card: one's own, or any for an organization owner.
  revokeCard,

  /// Put a person's new card in place of a lost key's: an organization owner's.
  replaceCard,

  /// Change a host's address and host key.
  changeHost,

  /// Name another host admin.
  addHostAdmin,

  /// Remove a host admin.
  removeHostAdmin,

  /// Put a project on a host, with every member it has.
  addProjectToHost,

  /// Take a project off a host.
  removeProjectFromHost,

  /// Add a project and name its project admin.
  addProject,

  /// Name another project admin.
  changeProjectAdmin,

  /// Remove a project.
  removeProject,

  /// Add a host and name its first host admin.
  addHost,

  /// Remove a host.
  removeHost,

  /// Name another organization owner.
  addOrganizationOwner,

  /// Remove an organization owner.
  removeOrganizationOwner,

  /// List someone as an Organization Admin; the first listing makes the list that counts from then on.
  addOrganizationAdmin,

  /// Take someone off the list of Organization Admins.
  removeOrganizationAdmin,

  /// Creates a project's Git repository, and signs its first `project.yml`.
  createProjectRepository,

  /// Change whether the project or one of its repositories requires review.
  changeProjectReview,

  /// Say the entry that adds a checkout's repository to a project.
  initializeProject,

  /// Change the address of a project's repository.
  changeProjectRepository,

  /// Add a repository to a project.
  addProjectRepository,

  /// Remove a repository from a project.
  removeProjectRepository,

  /// Names where a machine takes a repository from, on a row that names nowhere.
  nameRepositoryCentral,

  /// Add a member to a project, with their role.
  addProjectMember,

  /// Change a member's role.
  changeProjectMemberRole,

  /// Remove a member from a project.
  removeProjectMember,

  /// Lock a member: listed, but may do nothing.
  lockProjectMember,

  /// Unlock a member.
  unlockProjectMember,

  /// Fill an empty repository the person made as a new organization, with them as its only owner.
  createOrganization,

  /// Name the organization this computer reads.
  chooseOrganization;

  /// Whether it can be asked for with no organization read, and so is made against no revision.
  bool get standsBeforeAnOrganization => this == createOrganization || this == chooseOrganization;

  /// Whether it changes a project file that exists, which Porelo never does: a project admin writes the entry Porelo
  /// says, and commits it.
  bool get byHand => switch (this) {
    initializeProject || changeProjectReview || addProjectRepository || nameRepositoryCentral => true,
    removeProjectRepository => true,
    _ => false,
  };
}

/// The entry a project admin writes into a project file and commits, as Porelo says it: Porelo changes no project file
/// that exists.
@immutable
class ProjectFileByHand implements Exception {
  /// Keeps the project whose file it goes in, the entry as Porelo gave it, and its words.
  const ProjectFileByHand({required this.project, required this.entry, this.words = ''});

  /// The project whose own repository holds the file.
  final String project;

  /// The YAML to write, exactly as Porelo gave it; null where there is nothing to write, only something to take out.
  final String? entry;

  /// What Porelo says to do, for a person; the only guide where there is no [entry].
  final String words;

  /// Where it goes, in words.
  String get file => "project.yml in the own repository of project $project";

  @override
  String toString() => entry == null ? words : 'Write this into $file:\n$entry';
}

/// One change as the store is asked for it: who asks, against which revision, and an id, so that the same id asked again
/// gets the same answer and a store that moved on refuses it.
@immutable
class OrganizationWrite {
  /// Keeps plain data only: no path, commit or signature.
  const OrganizationWrite({
    required this.change,
    required this.input,
    required this.person,
    required this.base,
    required this.id,
  });

  /// What is changed.
  final OrganizationChange change;

  /// Its values, by name.
  final Map<String, String> input;

  /// The login of the acting person.
  final String person;

  /// The revision it was made against.
  final String base;

  /// Its id.
  final String id;
}

/// A key this person could file, and what the identity source says of it.
@immutable
class OrganizationKey {
  /// Keeps its fingerprint and the source's answer; [vouched] is null where the source could not say.
  const OrganizationKey({required this.fingerprint, required this.vouched, this.label = ''});

  /// Its fingerprint.
  final String fingerprint;

  /// Where it is, in the person's words.
  final String label;

  /// Whether the identity source lists it for this person; null where it could not say.
  final bool? vouched;
}

/// The [OrganizationRefused.reason] of a connection refused because SSH files of an earlier setup lie where the card's
/// go: the machine may well be reachable, and what stops it is on this computer.
const hostFilesInTheWay = 'files-in-the-way';

/// The [OrganizationRefused.reason] of a connection refused because the server answers with another host key than its
/// card names.
const anotherHostKey = 'another-host-key';

/// The [OrganizationRefused.reason] of an organization refused because several installed adapters fit its central
/// forge's address and none was named.
const severalForgeAdapters = 'several-forge-adapters';

/// What is said for [severalForgeAdapters] beside the list the adapter is chosen from.
const severalForgeAdaptersWords = 'Several forge adapters here fit this forge. Choose the one that serves it.';

/// The reason of a refusal where this computer reads no organization yet.
const noOrganizationReason = 'no-organization';

const _noToken = #askingForNoToken;

/// Runs [reads], which the person did not ask for themselves: a token missing in them is said and not asked for.
Future<T> askingForNoToken<T>(Future<T> Function() reads) => runZoned(reads, zoneValues: const {_noToken: true});

/// Whether what runs now may ask the person for a forge's token.
bool get mayAskForAToken => Zone.current[_noToken] != true;

/// How a command run in a terminal with the forge's token ended: its exit code, null where none was seen, and the JSON
/// it answered, null where none was read.
typedef ForgeTokenRun = ({int? code, String? answer});

/// Runs a command again in a terminal that takes the forge's token, where [changes] says that it writes to the
/// organization. The token goes from the terminal to the command, which keeps it nowhere, and never to this program.
/// Answers null where no terminal ran it.
typedef AskForgeToken = Future<ForgeTokenRun?> Function(List<String> arguments, {bool changes});

/// Why a read of the organization, a set-up or a write to it is not done: only the forge's token can, and this computer
/// has no vault that holds one. The cause of a stale answer, and the reason of a refusal.
const forgeTokenNeeded = 'forge-token-needed';

/// Why a command that asked for the forge's token did nothing: none was typed, or its KeePassXC entry holds none.
const noTokenGiven = 'no-token';

/// The words of [noTokenGiven], the window's own: Porelo's speak to someone at its command line.
const noTokenGivenWords = 'No token was given.';

/// What refused a command run with the forge's token, as the answer of [ForgeTokenRun] says it; null where it gives no
/// reason.
Map<String, dynamic>? refusedWithTheToken(ForgeTokenRun run) {
  try {
    final said = jsonDecode(run.answer ?? '');
    return said is Map<String, dynamic> && said['reason'] is String ? said : null;
  } on FormatException {
    return null;
  }
}

/// The [OrganizationRefused.reason] of an organization at an https address that is read over ssh alone here.
const addressNeedsSsh = 'address-needs-ssh';

/// A refusal in the store's own words, or no answer at all.
class OrganizationRefused implements Exception {
  /// Keeps the words; [answered] is false where no answer came, so the same id is asked again.
  const OrganizationRefused(
    this.words, {
    this.answered = true,
    this.reason,
    this.entry,
    this.exitCode,
    this.forgeAdapters = const [],
  });

  /// The sentence shown.
  final String words;

  /// Whether the store answered.
  final bool answered;

  /// Its reason for a program, where it gave one.
  final String? reason;

  /// The entry a project admin writes, where the reason is `by-hand` and Porelo gave it.
  final String? entry;

  /// The exit code Porelo's command line ended with, where it ran and refused; null otherwise.
  final int? exitCode;

  /// The installed adapters that fit the central forge's address, where the reason is [severalForgeAdapters].
  final List<String> forgeAdapters;

  /// The sentence shown on a page of this window: its own where [words] name a command for what a button or a list of
  /// the window does.
  String get wordsHere => switch (reason) {
    severalForgeAdapters when forgeAdapters.isNotEmpty => severalForgeAdaptersWords,
    noOrganizationReason => 'This computer reads no Porelo organization yet.',
    _ => words,
  };

  @override
  String toString() => words;
}

/// A source that answers the state Porelo kept at once, before it waits for that state to be checked: a page shows it
/// with its age and replaces it with the checked one.
abstract interface class ReadsKeptFirst {
  /// As [OrganizationSource.read], handing [kept] the kept state first where the answer is not a checked one.
  Future<OrganizationView> readKeptFirst(void Function(OrganizationView kept) kept);

  /// As [OrganizationSource.readProject], handing [kept] the kept state first where the answer is not a checked one.
  Future<ProjectView> readProjectKeptFirst(String project, void Function(ProjectView kept) kept);
}

/// A source that reads how many repositories each project has only when asked: that asks every project's forge.
abstract interface class CountsRepositories {
  /// The organization with those numbers read anew, where they are not from the last minutes.
  Future<OrganizationView> readCounted();
}

/// Where the organization is read and changed, whatever keeps it.
abstract interface class OrganizationSource {
  /// The organization's current state for this person.
  Future<OrganizationView> read();

  /// Has Porelo hand [host] the token this machine's vault declares for the organization's forge, once, for its
  /// `org refresh`; answers whether it was handed over. The value never reaches this window.
  Future<bool> handTokenTo(String host);

  /// One project's current state.
  Future<ProjectView> readProject(String project);

  /// Reads a checkout's draft without writing, against [project] where one is named.
  Future<ProjectInitDraft> readProjectInit(String checkout, {String? project, String? name, String? upstream});

  /// The keys this person could file, each with the identity source's answer.
  Future<List<OrganizationKey>> myKeys();

  /// The organization's projects this person is in, then those registered on this computer alone.
  Future<List<ListedProject>> myProjects();

  /// Asks for [write]; a store that refuses throws [OrganizationRefused] in its words.
  Future<void> apply(OrganizationWrite write);
}

/// How long a machine handed the token for a project is taken to be busy with it while it still answers that it waits:
/// its run with the token reads a key and makes a first copy of each repository, often a minute or more, and says
/// `waiting-for-token` until it ends.
const tokenTakingTime = Duration(minutes: 5);

/// A token handed on to a machine for one project, as [HostConnections.handedOn] answers it.
@immutable
class TokenHandOn {
  /// Keeps when it was handed on, and what came of it.
  const TokenHandOn({required this.at, this.notHelped, this.count});

  /// When the machine took it, by [HostConnections.clock].
  final DateTime at;

  /// Why the token is asked for again: the machine still waits [tokenTakingTime] after it; null while it is taking it.
  final String? notHelped;

  /// How many of the project's repositories the machine took, of those it takes, where its answer lists them all.
  final ({int taken, int of})? count;

  /// Whether the machine is taken to be busy with the token, so nothing asks for it again.
  bool get taking => notHelped == null;

  /// The count in words, or null where there is none.
  String? get countWords => switch (count) {
    (:final taken, of: final all)? => '$taken of $all taken',
    null => null,
  };
}

/// One token handed on to a machine for a project: when, to which machine, and its read at [tokenTakingTime].
class _HandOnRecord {
  _HandOnRecord(this.at, this.machine);

  final DateTime at;
  final Object? machine;

  /// Reads the machine once [tokenTakingTime] is over.
  Timer? timer;

  /// Whether [tokenTakingTime] is over by the timer, whatever the clock says.
  bool reached = false;
}

/// This person's one connection to each host: ssh, its pinned host key and the tunnels, whatever number of projects it
/// carries. Each throws [OrganizationRefused] in words a person can act on.
abstract class HostConnections extends ChangeNotifier {
  /// Where a hand-over's time and its age are read from; a test sets its own.
  DateTime Function() clock = DateTime.now;

  /// Each token handed on, by host and project, with the machine it went to: it stands until the machine says the
  /// project is carried, held or refused, or still waits [tokenTakingTime] after it, or the connection goes.
  final _handOns = <String, Map<String, _HandOnRecord>>{};

  /// Each hand-over that did not help, by host and project: why the token is asked for again, until the next one or
  /// the project's end.
  final _notHelped = <String, Map<String, ({DateTime at, Object? machine, String words})>>{};

  /// The token handed on to [host] for [project], as it stands now; null where none was, or its word has ended.
  ///
  /// The one place that tells whether a machine's `waiting-for-token` asks for the token: right after the hand-over
  /// it does not, as the machine still says it while it takes the project's repositories.
  TokenHandOn? handedOn(String host, String project) {
    _settleHandOns(host);
    if (_handOns[host]?[project] case final record?) {
      return TokenHandOn(at: record.at, count: heard(host)?.of(project)?.takenCount);
    }
    if (_notHelped[host]?[project] case final record?) return TokenHandOn(at: record.at, notHelped: record.words);
    return null;
  }

  /// Whether [said], [host]'s word on one project, asks for the token: not while a token handed on for it is taken.
  bool asksForToken(String host, HostProjectProgress? said) =>
      said != null && said.waitsForToken && !(handedOn(host, said.project)?.taking ?? false);

  /// Whether anything in [progress], [host]'s word, asks for the token: its first one, or one of a project's.
  bool wantsToken(String host, HostProgress? progress) =>
      progress != null && (progress.waitsForToken || progress.projects.any((each) => asksForToken(host, each)));

  /// Ends what no longer stands of [host]'s hand-overs: all of them once its connection went, those of another
  /// machine under its name, those of a project the machine says it carried, held, refused or has no address for, and
  /// those it still waits for [tokenTakingTime] after, which then ask for the token again with their reason.
  void _settleHandOns(String host) {
    final handed = _handOns[host];
    final notHelped = _notHelped[host];
    if (handed == null && notHelped == null) return;
    // Said only of a machine this computer reads: once disconnected, nothing follows how its run goes on.
    if (!connected(host)) {
      _forgetHandOns(host);
      return;
    }
    final machine = machineOf(host);
    final said = heard(host);
    bool ended(String project, Object? of) {
      if (of != machine) return true;
      final word = said?.of(project);
      return word != null && (word.hasNoAddress || const {'carried', 'held', 'refused'}.contains(word.state));
    }

    handed?.removeWhere((project, record) {
      final gone = ended(project, record.machine);
      if (gone) record.timer?.cancel();
      return gone;
    });
    notHelped?.removeWhere((project, record) => ended(project, record.machine));
    final now = clock();
    for (final MapEntry(key: project, value: record)
        in handed?.entries.toList() ?? <MapEntry<String, _HandOnRecord>>[]) {
      final waited = now.difference(record.at);
      if ((waited < tokenTakingTime && !record.reached) || !(said?.of(project)?.waitsForToken ?? false)) continue;
      record.timer?.cancel();
      handed!.remove(project);
      final minutes = waited < tokenTakingTime ? tokenTakingTime.inMinutes : waited.inMinutes;
      (_notHelped[host] ??= {})[project] = (
        at: record.at,
        machine: record.machine,
        words: '$host still waits for the token you gave $minutes minutes ago.',
      );
    }
    if (handed?.isEmpty ?? false) _handOns.remove(host);
    if (_notHelped[host]?.isEmpty ?? false) _notHelped.remove(host);
  }

  /// Starts the word of a token handed on to [host] at [at] for [projects], ending what an earlier one came to; at
  /// [tokenTakingTime] after it the machine is read once, so that every page hears whether it still waits.
  void _handedOnNow(String host, Iterable<String> projects, {DateTime? at}) {
    final machine = machineOf(host);
    final given = at ?? clock();
    for (final project in projects) {
      _handOns[host]?[project]?.timer?.cancel();
      (_handOns[host] ??= {})[project] = _HandOnRecord(given, machine);
      _notHelped[host]?.remove(project);
    }
    _armTimers();
  }

  /// Sets each hand-over's read at its [tokenTakingTime], while anyone listens: with nobody left to tell, as once
  /// every page and the window let go, nothing reads the machine, and [handedOn] still settles by the clock.
  void _armTimers() {
    if (_letGo || !hasListeners) return;
    for (final MapEntry(key: host, value: records) in _handOns.entries) {
      for (final MapEntry(key: project, value: record) in records.entries) {
        if (record.timer != null) continue;
        final left = tokenTakingTime - clock().difference(record.at);
        record.timer = Timer(
          left.isNegative ? Duration.zero : left,
          apart('hand-on', () => _takingTimeOver(host, project, record)),
        );
      }
    }
  }

  void _disarmTimers() {
    for (final records in _handOns.values) {
      for (final record in records.values) {
        record.timer?.cancel();
        record.timer = null;
      }
    }
  }

  @override
  void addListener(VoidCallback listener) {
    super.addListener(listener);
    _armTimers();
  }

  @override
  void removeListener(VoidCallback listener) {
    super.removeListener(listener);
    if (!hasListeners) _disarmTimers();
  }

  /// [record]'s [tokenTakingTime] is over: the machine is asked what it says now, and the record settled on that.
  void _takingTimeOver(String host, String project, _HandOnRecord record) {
    record.timer = null;
    if (_letGo || !identical(_handOns[host]?[project], record)) return;
    record.reached = true;
    void settle() {
      if (_letGo) return;
      _settleHandOns(host);
      notifyListeners();
    }

    if (!connected(host)) return settle();
    unawaited(ask(host).then<void>((_) => settle(), onError: (Object _) => settle()));
  }

  void _forgetHandOns(String host) {
    for (final record in _handOns.remove(host)?.values ?? const <_HandOnRecord>[]) {
      record.timer?.cancel();
    }
    _notHelped.remove(host);
  }

  /// Whether this computer is connected to [host].
  bool connected(String host);

  /// Hands a host the token this computer's Porelo-Vault declares, by itself, for the projects heard waiting for it,
  /// once per wait (see [DeclaredHandOn]); null where this window does not.
  Future<HandOn> Function(String host, Set<String> waiting)? handOnDeclared;

  /// Which step the hand-over [handOnDeclared] runs to a host is in, or null where none runs; [handOnChanges] says when
  /// it moves on. Null where this window hands nothing on.
  HandOverStage? Function(String host)? handOnStage;

  /// Notifies as a hand-over [handOnDeclared] runs moves from step to step.
  Listenable? handOnChanges;

  /// The forwarded forge URL from [host]'s card while connected, or `null` where none is held.
  String? forgeUrl(String host) => null;

  /// Whether that connection is up: a host still waiting for its first token has made no account to connect to.
  bool up(String host) => connected(host);

  /// Whether [host]'s forge answers through this computer's forward; null where that cannot be asked, as for a host
  /// without a forge or a connection that is not up.
  Future<bool?> forgeAnswers(String host) async => null;

  /// Takes this computer's forward to [host] down and raises it anew, for a forge that stopped answering through it.
  Future<void> raiseForwardAnew(String host) async =>
      throw OrganizationRefused('This computer cannot raise its forward to $host anew.');

  /// Whether the last *Connect* found [host] waiting for its first token, so its connection cannot be up.
  bool waitsForToken(String host) => false;

  /// Whether [host], prepared moments ago, turned the person away before its first follow made their account.
  bool waitsForAdmission(String host) => false;

  /// Why this computer does not connect to [host], where it answered with another host key than its card names; null
  /// otherwise, and again once the organization names another machine for it.
  String? hostKeyRefusal(String host) => null;

  /// What the last *Connect* to [host] in this run did, or null where there was none.
  ConnectAttempt? lastAttempt(String host) => null;

  /// Sets up the connection to [host] and raises it.
  Future<void> connect(String host);

  /// Takes the connection to [host] down.
  Future<void> disconnect(String host);

  /// Asks [host] to fetch its organization's and its projects' state now, rather than within five minutes, and what it
  /// says then. Only a host admin has this way in.
  Future<HostProgress> refresh(String host);

  /// What [host] says of how far it has come. Only a host admin has this way in.
  Future<HostProgress> progress(String host);

  /// Why [host] cannot be asked to read the organization now, or null where it can.
  String? whyNotFollowNow(String host) => 'This computer cannot ask $host to read the organization now.';

  /// Has [host] read the organization now, rather than at its next round within five minutes, through the person's own
  /// account there, and answers what it said of that read. Anyone with an account there has this way in.
  Future<String> followNow(String host) async => throw OrganizationRefused(
    whyNotFollowNow(host) ?? 'This computer cannot ask $host to read the organization now.',
  );

  /// How [project] on [host] stands with the central forge; cannot say where this computer cannot ask.
  Future<CentralState> central(String host, String project) async => const CentralState();

  final _heard = <String, HostProgress>{};

  /// Which machine of each host's name said what [_heard] keeps: another one's word is none of the one named now.
  final _heardOf = <String, Object?>{};
  final _askedOnce = <String>{};

  /// When each host was last heard to wait for its first token, and which machine of that name it was then.
  final _tokenWaits = <String, ({DateTime at, Object? machine})>{};

  /// How often a wait for each host's first token was ended other than by a read, as by the token taken.
  final _tokenWaitEnds = <String, int>{};

  /// When [host] was last heard to wait for its first token - by a read of how far it has come, a *Connect*, or the
  /// setup that prepared it from this computer - or null where nothing heard since says so. It stays while this
  /// computer is not connected: it is the last word this window has of the machine, and of that machine alone.
  DateTime? tokenWaitHeard(String host) {
    final wait = _tokenWaits[host];
    return wait != null && wait.machine == machineOf(host) ? wait.at : null;
  }

  /// Which machine the organization names [host] now, as its address and keys; a wait heard of another is none of it.
  @protected
  Object? machineOf(String host) => null;

  /// Whether a card at [address], [port] with [hostKey] is the machine the organization names [host] now; true where
  /// the connection keeps no such identity.
  bool isTheMachine(String host, {required String address, required int port, required String hostKey}) {
    final identity = machineOf(host);
    return identity == null || identity == (address: address, port: port, hostKey: hostKey);
  }

  /// Counts each end of [host]'s wait that was no read: a page drops what it read of the wait when it changes.
  int tokenWaitEnds(String host) => _tokenWaitEnds[host] ?? 0;

  /// Keeps what was just heard of [host]'s first token: that it [waits] for it, or no longer does, as once it took one
  /// or let this person in. No longer waiting ends every word of the wait kept for it, a read's too.
  void hearTokenWait(String host, {required bool waits}) {
    if (_letGo) return;
    if (waits) {
      _keepTokenWait(host, waits: true);
      notifyListeners();
    } else if (_endTokenWait(host)) {
      notifyListeners();
    }
  }

  /// What the token's step does once [host] took a token: the wait it waited for is no longer the last word of it,
  /// whether or not it can be read now, and a machine connected to is asked what it says now, joining every other ask
  /// begun since rather than logging in as root beside it.
  /// An ask begun before the token is no answer to it, a project's token too. A refusal of this ask is kept for
  /// [tokenTakenRead] and thrown.
  /// The projects heard waiting for it then were handed it: their wait is no longer said while the machine takes them
  /// (see [handedOn]).
  Future<void> tokenTaken(String host) async {
    final given = clock();
    final waited = [
      for (final project in heard(host)?.projects ?? const <HostProjectProgress>[])
        if (project.waitsForToken) project.project,
    ];
    if (!_letGo && waited.isNotEmpty) {
      _handedOnNow(host, waited, at: given);
      notifyListeners();
    }
    _asking.remove(host);
    hearTokenWait(host, waits: false);
    String? refused;
    try {
      if (connected(host)) {
        final said = await ask(host);
        // Nothing was heard waiting before, as of a machine not asked yet: the projects that wait right after the
        // token are the ones it was handed for, and the machine is taking them.
        final waiting = [
          for (final project in said.projects)
            if (project.waitsForToken) project.project,
        ];
        if (!_letGo && waited.isEmpty && waiting.isNotEmpty) {
          _handedOnNow(host, waiting, at: given);
          notifyListeners();
        }
      }
    } on OrganizationRefused catch (refusal) {
      refused = refusal.words;
      rethrow;
    } finally {
      _tokensTaken[host] = (count: tokenTakenRead(host).count + 1, refused: refused);
    }
  }

  final _tokensTaken = <String, ({int count, String? refused})>{};

  /// How often [tokenTaken] ran for [host], and why its last read was refused, or null where it was not: a page that
  /// gave the token takes that, rather than asking the machine again as root.
  ({int count, String? refused}) tokenTakenRead(String host) => _tokensTaken[host] ?? (count: 0, refused: null);

  /// Ends every word of [host]'s wait for its first token; answers whether there was one.
  bool _endTokenWait(String host) {
    final kept = _tokenWaits.remove(host) != null;
    final read = _heard[host]?.waitsForToken ?? false;
    // What it said is no longer so.
    if (read) _heard.remove(host);
    final ended = dropTokenWait(host) | kept | read;
    if (ended) {
      _tokenWaitEnds[host] = tokenWaitEnds(host) + 1;
      // Asked again once, also where its last read was refused.
      _askedOnce.remove(host);
      // An ask begun before is no answer to what the machine says now: the next ask starts anew, and others join it.
      _asking.remove(host);
    }
    return ended;
  }

  /// Drops what this kind of connection keeps of [host]'s wait for its first token; answers whether it kept one.
  @protected
  bool dropTokenWait(String host) => false;

  void _keepTokenWait(String host, {required bool waits}) {
    if (waits) {
      _tokenWaits[host] = (at: DateTime.now(), machine: machineOf(host));
    } else {
      _tokenWaits.remove(host);
    }
  }

  /// The hosts the last [askOnce] found not this person's to administer.
  final _notTheirs = <String>{};

  /// The ask of each host on its way and the machine it asks, which a second ask of that machine joins.
  final _asking = <String, ({Object? machine, Future<HostProgress> asking})>{};

  /// Asks [host] how far it has come, as [progress] does, joining an ask of the same machine already on its way rather
  /// than logging in as root a second time; one of a machine moved since is no answer for this one.
  Future<HostProgress> ask(String host) {
    final machine = machineOf(host);
    if (_asking[host] case (machine: final asked, :final asking) when asked == machine) return asking;
    late final Future<HostProgress> asking;
    asking = progress(host).whenComplete(() {
      // In a block: a callback answering this very future would wait for itself. An ask begun since stays.
      if (identical(_asking[host]?.asking, asking)) _asking.remove(host);
    });
    _asking[host] = (machine: machine, asking: asking);
    return asking;
  }

  /// What [host] last said of how far it has come, while this computer is connected to it; null where it was not
  /// asked. Asking it is [progress] or [refresh]; this asks nothing.
  ///
  /// It was said as root and is kept until the connection comes back or a refresh; what the machine's own Porelo lists
  /// since, read afresh from the host's same publication, stands in place of a word on a project it now says otherwise.
  ///
  /// The same answer is the same object while neither it nor the list changed, so a page can tell a new one by identity.
  HostProgress? heard(String host) {
    final said = heardAsSaid(host);
    final listed = said == null ? null : listedOn?.call(host);
    if (said == null || listed == null) return said;
    if (_reconciled[host] case (:final from, :final at, :final made) when identical(from, said) && at == listed.at) {
      return made;
    }
    final made = said.asListedBy(listed.projects, listedAt: listed.at);
    _reconciled[host] = (from: said, at: listed.at, made: made);
    return made;
  }

  final _reconciled = <String, ({HostProgress from, DateTime at, HostProgress made})>{};

  /// What [host] last said of how far it has come, as root, with nothing of its Porelo's list in it: what tells an
  /// answer heard since from one heard before.
  HostProgress? heardAsSaid(String host) => connected(host) && _heardOf[host] == machineOf(host) ? _heard[host] : null;

  /// What the Porelo of the machine a host names lists of its projects, and when it read them; null where this window
  /// does not watch that machine or has not read it yet. Set by the window, which watches the machines.
  ({List<Project> projects, DateTime at})? Function(String host)? listedOn;

  /// Tells every page that shows what a host said that a machine's own list of its projects was read anew.
  void listedAnew() {
    if (_letGo) return;
    // What the list says now may end a hand-over's word, as the project carried.
    for (final host in {..._handOns.keys, ..._notHelped.keys}) {
      _settleHandOns(host);
    }
    notifyListeners();
  }

  /// How many reads of each host were begun, and which of them said what [heard] keeps.
  final _readsBegun = <String, int>{};
  final _readKept = <String, int>{};

  /// Counts a read of [host] begun now; its number goes to [keepHeard] with its answer, so that a read begun earlier
  /// and answered later never stands over a later one's word.
  @protected
  int beginRead(String host) => _readsBegun[host] = (_readsBegun[host] ?? 0) + 1;

  /// Keeps [progress] as what [host] said last, for every page that shows it, and answers it. [read] is its number
  /// from [beginRead]; without one it counts as the latest begun. An answer to a read begun before the one kept is
  /// answered to its own asker alone, and not kept.
  @protected
  HostProgress keepHeard(String host, HostProgress progress, {int? read}) {
    // An answer that comes after these connections were let go has nobody left to tell.
    if (_letGo) return progress;
    // Asked before the connection went or the role was taken, it stands for nobody now.
    if (!connected(host) || _notTheirs.contains(host)) return progress;
    final number = read ?? _readsBegun[host] ?? 0;
    if (number < (_readKept[host] ?? 0) && _heardOf[host] == machineOf(host)) return progress;
    _readKept[host] = number;
    // When it was heard, so a project list read before it never stands over it.
    progress = progress.heard(DateTime.now());
    _heard[host] = progress;
    _heardOf[host] = machineOf(host);
    _keepTokenWait(host, waits: progress.waitsForToken);
    _settleHandOns(host);
    notifyListeners();
    return progress;
  }

  bool _letGo = false;

  @override
  void dispose() {
    _letGo = true;
    for (final host in [..._handOns.keys]) {
      _forgetHandOns(host);
    }
    super.dispose();
  }

  /// Asks each machine of [view] once how far it has come, where this person is its Machine Admin and connected to
  /// it: asking logs in as root, which a host counts against anyone else. Asked again only once the connection went
  /// and came back, or [again], as by a refresh; a refusal is no answer and leaves [heard] as it was.
  void askOnce(OrganizationView view, {bool again = false}) {
    if (again) _askedOnce.clear();
    // A machine the organization no longer names: its wait and what it said are no word of one added under its name
    // later, at the same address or not.
    final named = {for (final host in view.hosts) host.name};
    for (final gone in {
      ..._tokenWaits.keys,
      ..._heard.keys,
      ..._askedOnce,
      ..._handOns.keys,
      ..._notHelped.keys,
    }.difference(named)) {
      _forgetHandOns(gone);
      _tokenWaits.remove(gone);
      dropTokenWait(gone);
      _heard.remove(gone);
      _askedOnce.remove(gone);
    }
    for (final host in view.hosts) {
      final administers = view.holdsRoles && host.admins.contains(view.me);
      // Heard as its Machine Admin, a wait is no word for someone who no longer is one; a lost connection keeps it.
      if (!administers) {
        _tokenWaits.remove(host.name);
        dropTokenWait(host.name);
      }
      // A token handed on is said to its Machine Admin alone, and of a machine the organization still says where it is.
      if (!administers || host.address == null) _forgetHandOns(host.name);
      // Not theirs to ask, a read on its way is kept for nobody; one not connected yet is kept once connected.
      if (administers) {
        _notTheirs.remove(host.name);
      } else {
        _notTheirs.add(host.name);
      }
      final mayAsk = administers && connected(host.name);
      if (!mayAsk) {
        // Gone or no longer theirs to ask: what it said before stands for nobody now.
        _askedOnce.remove(host.name);
        _heard.remove(host.name);
        continue;
      }
      // What another machine of this name said is no answer: the one named now is asked.
      if (_heard.containsKey(host.name) && _heardOf[host.name] != machineOf(host.name)) {
        _heard.remove(host.name);
        _askedOnce.remove(host.name);
      }
      if (!_askedOnce.add(host.name)) continue;
      unawaited(ask(host.name).then<void>((_) {}, onError: (Object _) {}));
    }
  }
}

/// One thing founding a Porelo organization needs, as Core says it: its words are shown, not read.
class FoundingNeed {
  /// Keeps what Core answered.
  const FoundingNeed({
    required this.name,
    required this.state,
    required this.words,
    this.next,
    this.forgeAdapters = const [],
  });

  /// Which need, such as `token`.
  final String name;

  /// `ready`, `missing`, `cannot-tell` or `not-known-until-created`.
  final String state;

  /// How it stands.
  final String words;

  /// What to do, where something is.
  final String? next;

  /// The installed adapters that fit the central forge's address, where this need names them.
  final List<String> forgeAdapters;

  /// Whether the person has to say which of [forgeAdapters] serves the forge.
  bool get asksForAnAdapter => state != 'ready' && forgeAdapters.length > 1;
}

/// Asks what founding at an address needs, changing nothing.
abstract interface class FoundingChecks {
  /// What founding at [address] needs and how each need stands, with [forgeAdapter] serving its forge where the
  /// person chose one.
  Future<List<FoundingNeed>> checkFounding(String address, {bool replace = false, String? forgeAdapter});
}

/// What the last *Connect* to a machine did, step by step, to be opened after it ended.
class ConnectAttempt {
  /// Keeps [lines], begun at [at].
  const ConnectAttempt(this.at, this.lines);

  /// When it began.
  final DateTime at;

  /// What it did and what it was told, in order.
  final List<String> lines;
}

/// One answer a frame uses without waiting for it, and when it came.
class _Kept<T> {
  T? value;
  String? problem;
  DateTime? at;
  Future<void>? reading;
}

/// A list change kept while it runs, or until its refusal is retried or dropped.
class OrganizationRowChange {
  /// Keeps the request independently of the dialog and page that started it.
  OrganizationRowChange(this.change, Map<String, String> input, this.base)
    : input = Map<String, String>.unmodifiable(input);

  /// The operation to retry.
  final OrganizationChange change;

  /// The original values to retry.
  final Map<String, String> input;

  /// The revision the person saw.
  final String? base;

  /// Whether its answer and the reads after it are still awaited.
  bool running = true;

  /// A refusal that stays until the person acts on it.
  String? refusal;

  /// Whether retry must replay the original id: the store never answered, or a one-step add left its project without
  /// its repository.
  bool unanswered = false;

  /// The row to mark in [scope], including the project row from which a nested change was asked.
  ({String scope, String name, String doing})? inList(String scope) {
    final primary = target(change, input);
    if (primary?.scope == scope) return primary;
    if (primary != null && scope == 'organization-projects' && input.containsKey('project')) {
      return (scope: scope, name: input['project']!, doing: primary.doing);
    }
    return null;
  }

  /// The repositories a carry or uncarry names, as said in its row, or "it " for the whole project.
  static String _some(Map<String, String> input) => switch (repositoriesOf(input)) {
    [] => 'it ',
    final names => '${names.join(', ')} ',
  };

  /// The repositories a carry or uncarry names, comma-separated in its input; none for the whole project.
  static List<String> repositoriesOf(Map<String, String> input) => [
    for (final name in (input['repositories'] ?? '').split(','))
      if (name.trim().isNotEmpty) name.trim(),
  ];

  /// The list and row it marks, absent for changes that stay in a dialog.
  static ({String scope, String name, String doing})? target(OrganizationChange change, Map<String, String> input) {
    final project = input['project'] ?? '';
    final host = input['host'] ?? '';
    final login = input['login'] ?? '';
    return switch (change) {
      OrganizationChange.createProjectRepository => (
        scope: 'project-create $project',
        name: project,
        doing: 'Creating…',
      ),
      OrganizationChange.addProject => (scope: 'organization-projects', name: project, doing: 'Adding…'),
      OrganizationChange.removeProject => (scope: 'organization-projects', name: project, doing: 'Removing…'),
      OrganizationChange.addHost => (scope: 'organization-hosts', name: host, doing: 'Adding…'),
      OrganizationChange.removeHost => (scope: 'organization-hosts', name: host, doing: 'Removing…'),
      OrganizationChange.addOrganizationOwner => (scope: 'organization-owners', name: login, doing: 'Adding…'),
      OrganizationChange.removeOrganizationOwner => (scope: 'organization-owners', name: login, doing: 'Removing…'),
      OrganizationChange.addOrganizationAdmin => (scope: 'organization-admins', name: login, doing: 'Adding…'),
      OrganizationChange.removeOrganizationAdmin => (scope: 'organization-admins', name: login, doing: 'Removing…'),
      OrganizationChange.addHostAdmin => (scope: 'host-admins $host', name: login, doing: 'Adding…'),
      OrganizationChange.removeHostAdmin => (scope: 'host-admins $host', name: login, doing: 'Removing…'),
      OrganizationChange.addProjectToHost => (
        scope: 'organization-projects',
        name: project,
        doing: 'Putting ${_some(input)}on $host…',
      ),
      OrganizationChange.removeProjectFromHost => (
        scope: 'organization-projects',
        name: project,
        doing: 'Taking ${_some(input)}off $host…',
      ),
      OrganizationChange.addProjectMember => (scope: 'project-members $project', name: login, doing: 'Adding…'),
      OrganizationChange.removeProjectMember => (scope: 'project-members $project', name: login, doing: 'Removing…'),
      OrganizationChange.addCard => (scope: 'organization-people', name: login, doing: 'Adding…'),
      _ => null,
    };
  }
}

/// The organization as the page shows it: only what the store answered, and the last list when it no longer answers.
class Organization extends ChangeNotifier {
  /// Reads and changes it through [source].
  Organization(this.source, {DateTime Function()? clock, Random? random})
    : _clock = clock ?? DateTime.now,
      _random = random ?? Random.secure();

  /// Where it is kept.
  final OrganizationSource source;

  final DateTime Function() _clock;
  final Random _random;
  final _unanswered = <String, ({String id, String base})>{};

  /// The one-step adds in [_unanswered] because their project stands without its repository, with that project.
  final _partlyAdded = <String, String>{};
  int _reads = 0;
  Future<void> _lastRead = Future<void>.value();
  final _addresses = <String, _Kept<KnownAddress>>{};
  final _listed = _Kept<List<ListedProject>>();
  Future<void> _answersInTurn = Future<void>.value();

  /// Whether this computer's Porelo-Vault is shut, where the window can tell; null where it cannot. A refusal is
  /// followed by the way to open it while it is shut: Porelo reads the person's forge token from it.
  Future<bool?> Function()? thisComputersVaultShut;

  /// Opens this computer's Porelo-Vault.
  Future<void> Function()? openThisComputersVault;

  /// Told of each change the store took, for what the window keeps of it itself.
  void Function(OrganizationChange change, Map<String, String> input)? afterWrite;

  final _rowChanges = <OrganizationRowChange>[];
  final _writeReads = <Future<void> Function()>[];
  final _projectBases = <String, String>{};
  final _signedReviewChoices = <String, String>{};
  Completer<void>? _writeFinished;

  /// Completes when the current change and its rereads finish, including after an early dialog close.
  Future<void> get whenIdle => _writeFinished?.future ?? Future<void>.value();

  /// Provisional rows, including refusals kept after leaving a page.
  Iterable<OrganizationRowChange> get rowChanges => List<OrganizationRowChange>.unmodifiable(_rowChanges);

  /// Keeps what a project's page read: its revision for an answered request's next attempt, the whole view to show at
  /// once, marked as the last read, when the page opens again.
  void rememberProjectRevision(ProjectView project) {
    // A state Porelo kept and did not check is no base a change can be asked from again.
    if (!project.stale) _projectBases[project.name] = project.revision;
    _lastReads[project.name] = project;
  }

  final _lastReads = <String, ProjectView>{};

  /// What a page of [project] read last in this session, or null where none did.
  ProjectView? lastReadOf(String project) => _lastReads[project];

  /// Takes [project]'s last read back from what counts as reviewed while a page reads it again: until that read
  /// lands, a refused change of it waits.
  void readingProjectAgain(String project) => _projectBases.remove(project);

  /// Forgets every project's last read and revision, and what was answered of them, as when the organization they
  /// belong to is no longer this one.
  void _forgetProjects() {
    _projectBases.clear();
    _lastReads.clear();
    _addresses.clear();
    _listed
      ..value = null
      ..problem = null
      ..at = null;
  }

  /// Forgets [project]'s last read and its revision: what its page shows next comes from a read of its own.
  void _forgetProject(String project) {
    _projectBases.remove(project);
    _lastReads.remove(project);
  }

  int _writesAsked = 0;
  bool _applying = false;

  /// Whether a project read was not taken since the last request for an entry began: one that asks for no change reads
  /// the page again.
  bool _readHeldBack = false;

  /// A mark of the writes asked for so far, taken as a project's read starts; null while one is being asked for.
  int? get writeMark => _applying ? null : _writesAsked;

  /// Whether a project read that started at [mark] answers the project after every write asked for since: one begun
  /// before a write was answered may hold the project as it stood before, and the write reads it again.
  bool readsAfterWrites(int? mark) {
    final after = mark == _writesAsked && !_applying;
    if (!after) _readHeldBack = true;
    return after;
  }

  /// How the person stands in [project] as `project list` last answered of the organization, or null where it has not
  /// or could not vouch for it.
  ListedProject? listedOf(String project) =>
      _listed.value?.where((each) => each.name == project && each.ofTheOrganization && !each.stale).firstOrNull;

  /// Keeps [listed] as what `project list` answered, for [listedOf] and [whyNoRemoval].
  @visibleForTesting
  void keepListed(List<ListedProject> listed) {
    _listed
      ..value = listed
      ..problem = null
      ..at = _clock();
  }

  /// The default for a new repository: Core's policy, or this window's last confirmed project choice.
  ///
  /// This does not establish the current policy when Core names none; the project page still says it cannot tell.
  String? reviewForNewRepositories(ProjectView project) => project.review ?? _signedReviewChoices[project.name];

  /// What the current change is waiting for.
  String? changeProgress;

  /// Keeps the existing page reread within the change's busy interval.
  void addWriteRead(Future<void> Function() read) => _writeReads.add(read);

  /// Stops asking a page that has closed to reread after changes.
  void removeWriteRead(Future<void> Function() read) => _writeReads.remove(read);

  /// Drops only the provisional row; an unanswered request retains its safe retry id.
  void dropRowChange(OrganizationRowChange change) {
    if (change.running) return;
    _rowChanges.remove(change);
    _changed();
  }

  /// Why a retry must wait, including a project revision that has not been reviewed since a refusal.
  String? whyNoRetry(OrganizationRowChange change) {
    if (busy) return 'Another change is still being asked for.';
    if (!change.unanswered && change.base != null && !_projectBases.containsKey(change.input['project'])) {
      return 'Review the project before asking again.';
    }
    return null;
  }

  /// Retries the original request, reusing its id where no answer came.
  Future<void> retryRowChange(OrganizationRowChange change) async {
    if (change.running || whyNoRetry(change) != null) return;
    final base = change.base == null ? null : _projectBases[change.input['project']] ?? change.base;
    await write(change.change, change.input, base: base, provisional: true);
  }

  /// How long [addressOf] and [whyNoRemoval] go on using an answer before the next need reads it again.
  static const answersKeptFor = Duration(minutes: 5);

  /// The last state read, or null before any.
  OrganizationView? get view => _view;
  OrganizationView? _view;
  set view(OrganizationView? view) {
    _view = view;
    hiddenValues.keep([for (final host in view?.hosts ?? const <OrganizationHost>[]) host.address]);
  }

  /// When the store answered [view]: on a stale read its last answer, null where Porelo does not say.
  DateTime? readAt;

  /// Why the last read gave nothing, or null where it did.
  String? problem;

  /// Whether the last read said this computer names no organization yet.
  bool noOrganization = false;

  /// Whether a change is being asked for.
  bool busy = false;

  bool _disposed = false;

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  void _changed() {
    if (!_disposed) notifyListeners();
  }

  /// What is known of [project]'s address, or null where nothing is yet; with [ask], reads it where it is not known.
  ///
  /// A frame calls this, so it never waits and never reads twice at once; reads go one after the other, as each fetches.
  KnownAddress? addressOf(String project, {bool ask = true}) {
    final kept = _addresses[project] ??= _Kept();
    if (ask) unawaited(_readAddress(project, kept));
    return kept.value;
  }

  /// [project]'s address as it is read now, or as kept where that answer is still good.
  Future<KnownAddress> readAddress(String project) async {
    final kept = _addresses[project] ??= _Kept();
    await _readAddress(project, kept);
    return kept.value!;
  }

  Future<void> _readAddress(String project, _Kept<KnownAddress> kept) => _keeping(kept, () async {
    try {
      final read = await source.readProject(project);
      final named = read.stale || read.repositoriesProblem != null || read.repositoriesCause != null
          ? null
          : [
              for (final each in read.repositories)
                // The repository that holds the project's file is none to work in, beside others.
                if (read.repositories.length == 1 || each.address == null || each.address != read.address) each.name,
            ];
      kept.value = KnownAddress(address: read.address, repositories: named);
    } on OrganizationRefused catch (refused) {
      kept.value = KnownAddress(problem: refused.words);
    } on Exception {
      kept.value = const KnownAddress(problem: 'Its address could not be read.');
    }
  });

  /// Why [project] cannot be removed here, or null where `project list` says it is registered here alone.
  ///
  /// Removing a project loses data, so everything but that one answer is a reason not to offer it, an answer not yet
  /// read and one the store could not vouch for among them. A frame calls this, so it never waits.
  String? whyNoRemoval(String project) {
    unawaited(
      _keeping(_listed, () async {
        try {
          _listed.value = await source.myProjects();
          _listed.problem = null;
        } on OrganizationRefused catch (refused) {
          _listed.problem = refused.words;
        } on Exception {
          _listed.problem = 'Its source could not be read.';
        }
      }),
    );
    if (_listed.problem case final problem?) return 'Porelo cannot say whose this project is: $problem';
    final listed = _listed.value;
    if (listed == null) return 'Porelo has not said yet whose this project is.';
    if (listed.any((each) => each.stale)) {
      return 'Porelo cannot reach the Porelo organization just now, so it cannot say whose this project is.';
    }
    final mine = listed.where((each) => each.name == project).firstOrNull;
    return switch (mine?.source) {
      'local' => null,
      'organization' => 'This project is the organization’s: it is removed from the organization’s page.',
      'built-in' => 'This project comes with Porelo and is always there.',
      null => 'Porelo here lists no project called $project, so it cannot say whose it is.',
      final other => 'Porelo calls this project’s source “$other”, and only a local project is removed here.',
    };
  }

  /// Has the next need read [addressOf] and [whyNoRemoval] again, as every read fetches: this is what *Refresh* does.
  void readAnswersAgain() {
    _listed.at = null;
    for (final kept in _addresses.values) {
      kept.at = null;
    }
  }

  /// Runs [read] in turn, unless [kept] is good or being read; ends when the answer for it is there.
  Future<void> _keeping<T>(_Kept<T> kept, Future<void> Function() read) {
    if (kept.reading case final reading?) return reading;
    final at = kept.at;
    if (at != null && _clock().difference(at) < answersKeptFor) return Future<void>.value();
    return kept.reading = _answersInTurn = _answersInTurn.then((_) async {
      await read();
      kept
        ..at = _clock()
        ..reading = null;
      _changed();
    });
  }

  /// Reads it again. A read that answers after a later one was asked for says nothing: it may be the older.
  Future<void> refresh() {
    _readsRunning++;
    return _lastRead = _read().whenComplete(() => _readsRunning--);
  }

  int _readsRunning = 0;

  Future<void>? _counting;

  /// Whether the numbers of repositories are being read.
  bool get counting => _counting != null;

  /// Why the numbers of repositories were not read, or null.
  String? countingProblem;

  /// Reads how many repositories each project has, once the newest read has ended; joins a run under way.
  Future<void> countRepositories() => _counting ??= _count().whenComplete(() {
    _counting = null;
    _changed();
  });

  Future<void> _count() async {
    final source = this.source;
    if (source is! CountsRepositories || _disposed) return;
    await _newestRead();
    if (view == null || _disposed) return;
    final read = _reads;
    try {
      final counted = await (source as CountsRepositories).readCounted();
      countingProblem = null;
      // A read asked for meanwhile may be newer: Porelo kept the numbers, so another read holds both.
      if (read != _reads) return await refresh();
      _take(counted);
    } on OrganizationRefused catch (refused) {
      countingProblem = refused.wordsHere;
    } on Exception {
      countingProblem = 'The numbers of repositories could not be read.';
    }
  }

  /// Whether a read of it is under way.
  bool get reading => _readsRunning > 0;

  /// Ends once the newest read under way has: what must not rest on a kept state shown while its check runs waits
  /// for that check.
  Future<void> newestRead() => _newestRead();

  /// Ends once the newest read has, so what it decides on is at least as new as a read asked for before.
  Future<void> _newestRead() async {
    for (var reading = _lastRead; ; reading = _lastRead) {
      await reading;
      if (identical(reading, _lastRead)) return;
    }
  }

  Future<void> _read() async {
    readAnswersAgain();
    final read = ++_reads;
    try {
      final answer = await switch (source) {
        final ReadsKeptFirst keptFirst => keptFirst.readKeptFirst((kept) => _showKept(read, kept)),
        _ => source.read(),
      };
      if (read != _reads) return;
      _take(answer);
    } on OrganizationRefused catch (refused) {
      if (read != _reads) return;
      problem = refused.wordsHere;
      noOrganization = refused.reason == noOrganizationReason;
      if (noOrganization) _forgetProjects();
    } on Exception {
      if (read != _reads) return;
      problem = 'The Porelo organization could not be read.';
      noOrganization = false;
    }
    _changed();
  }

  /// Shows [answer], a whole state of the organization, and forgets what was read of projects it no longer has.
  void _take(OrganizationView answer) {
    // What was read of a project of that name in another organization is not this one's.
    if (view case final shown? when shown.name != answer.name || shown.address != answer.address) _forgetProjects();
    view = answer;
    // A stale state is as old as the store's last answer, and unknown where Porelo does not say.
    readAt = answer.stale ? answer.checkedAt : _clock();
    problem = null;
    noOrganization = false;
    // A stale read cannot tell that a project is gone.
    if (answer.stale) return;
    final standing = {for (final project in answer.projects) project.name};
    for (final project in [..._lastReads.keys, ..._projectBases.keys]) {
      if (!standing.contains(project)) _forgetProject(project);
    }
  }

  /// Shows [kept], the state Porelo kept, while read [read] waits for its check: only where nothing newer is shown, as
  /// a stale state with its age.
  void _showKept(int read, OrganizationView kept) {
    if (read != _reads || !(view?.stale ?? true)) return;
    view = kept;
    readAt = kept.checkedAt;
    problem = null;
    noOrganization = false;
    _changed();
  }

  /// Asks for [change], then reads again; answers the store's words where it refused, and null where it took it.
  ///
  /// Provisional rows say only what is being asked; source rows change only after the reads. The id stays for a change
  /// that got no answer, so that asking again cannot do it twice.
  ///
  /// [base] is the revision it is made against where it is not the organization's as last read. [onRefused] is given
  /// the store's refusal whole, for a caller that asks the person what it names.
  Future<String?> write(
    OrganizationChange change,
    Map<String, String> input, {
    String? base,
    bool provisional = false,
    void Function(OrganizationRefused refused)? onRefused,
  }) async {
    // Its answer is an entry to show, which a write has nowhere to put.
    if (change.byHand) return 'Porelo changes no project file: ask it for the entry to write.';
    final current = view;
    final beforeAny = change.standsBeforeAnOrganization || (noOrganization && change == OrganizationChange.addCard);
    if (current == null && !beforeAny) return 'The Porelo organization has not been read yet.';
    if (busy) return 'Another change is still being asked for.';
    final sameChange = '${change.name} ${[for (final entry in input.entries) '${entry.key}=${entry.value}'].join(' ')}';
    // A project that no longer stands without its repository was finished or removed: adding it again is a new change.
    if (_partlyAdded.containsKey(sameChange) && _readWell && !_standsWithoutRepository(input)) {
      _partlyAdded.remove(sameChange);
      _unanswered.remove(sameChange);
    }
    final keptForRepository = _partlyAdded.containsKey(sameChange);
    final mayBeMade = _unanswered.containsKey(sameChange);
    // Asked again as it was asked: with no answer it may have been taken, at the revision it was decided on.
    final asked = _unanswered[sameChange] ??= (
      id: _newId(),
      base: change.standsBeforeAnOrganization ? '' : base ?? current?.revision ?? '',
    );
    OrganizationRowChange? row;
    final target = OrganizationRowChange.target(change, input);
    if (provisional && target != null) {
      _rowChanges.removeWhere((each) {
        final other = OrganizationRowChange.target(each.change, each.input);
        return other?.scope == target.scope && other?.name == target.name;
      });
      row = OrganizationRowChange(change, input, base);
      _rowChanges.add(row);
    }
    busy = true;
    _writeFinished = Completer<void>();
    changeProgress = 'Asking for the change…';
    _changed();
    String? refusal;
    var mayBeHalfway = false;
    try {
      _writesAsked++;
      _applying = true;
      try {
        await source.apply(
          OrganizationWrite(change: change, input: input, person: current?.me ?? '', base: asked.base, id: asked.id),
        );
      } finally {
        _applying = false;
      }
      _unanswered.remove(sameChange);
      // Its page shows it as last read only until it reads it again.
      if (input['project'] case final project?) _forgetProject(project);
      if (change.standsBeforeAnOrganization) _forgetProjects();
      _partlyAdded.remove(sameChange);
      if (change == OrganizationChange.createProjectRepository || change == OrganizationChange.removeProject) {
        for (final kept in [..._partlyAdded.entries.where((kept) => kept.value == input['project'])]) {
          _partlyAdded.remove(kept.key);
          _unanswered.remove(kept.key);
        }
      }
      if ((change == OrganizationChange.createProjectRepository || change == OrganizationChange.addProject) &&
          input['repository'] == null &&
          input['project'] != null &&
          input['review'] != null) {
        _signedReviewChoices[input['project']!] = input['review']!;
      }
      afterWrite?.call(change, input);
      if (change == OrganizationChange.chooseOrganization) {
        _rowChanges.clear();
        _unanswered.clear();
        _partlyAdded.clear();
        _signedReviewChoices.clear();
      }
    } on OrganizationRefused catch (refused) {
      // One that stopped for want of a token says nothing of the try before it that had no answer.
      final settled =
          refused.answered && !(mayBeMade && const {noTokenGiven, forgeTokenNeeded}.contains(refused.reason));
      if (settled) _unanswered.remove(sameChange);
      // Someone else changed the organization first, so nothing of this request was taken.
      mayBeHalfway = refused.answered && refused.reason != 'moved-on' && _addsWithRepository(change, input);
      if (row != null) {
        row.unanswered = !settled;
        if (settled && row.base != null) _projectBases.remove(input['project']);
      }
      refusal = refused.reason == 'moved-on'
          ? '${refused.words.endsWith('.') ? refused.words : '${refused.words}.'} The page has read what changed: look at it, and ask again from there.'
          : refused.wordsHere;
      onRefused?.call(refused);
    } on Exception {
      row?.unanswered = true;
      refusal = 'The change could not be asked for. Nothing is known to have changed; look at the list and try again.';
    }
    try {
      // Read in both cases: a store that moved on refused this change, and its new state is what is decided on next.
      changeProgress = 'Reading the Porelo organization again…';
      _changed();
      // The person asked for the change, not for this read: a token they did not give is not asked for again.
      await askingForNoToken(refresh);
      // A project added with its repository in one step may stand now without it. Under the same id Porelo finds the
      // project it added and makes the repository; under a new one it refuses the project as one that exists.
      if (mayBeHalfway) {
        await _newestRead();
        if (_addedWithoutRepository(input, before: current, kept: keptForRepository)) {
          _unanswered[sameChange] = asked;
          _partlyAdded[sameChange] = input['project']!;
          row?.unanswered = true;
        } else {
          _partlyAdded.remove(sameChange);
        }
      }
      if (_writeReads.isNotEmpty) {
        changeProgress = 'Reading the project again…';
        _changed();
        for (final read in List.of(_writeReads)) {
          await read();
        }
      }
    } finally {
      if (row != null) {
        row.running = false;
        row.refusal = refusal;
        if (refusal == null) _rowChanges.remove(row);
      }
      busy = false;
      changeProgress = null;
      _writeFinished?.complete();
      _writeFinished = null;
      _changed();
    }
    return refusal;
  }

  /// Whether [change] adds a project with its repository in one step.
  static bool _addsWithRepository(OrganizationChange change, Map<String, String> input) =>
      change == OrganizationChange.addProject && input['review'] != null && input['project'] != null;

  /// Whether the last read answered the organization as it stands, rather than failing or keeping an older state.
  bool get _readWell => problem == null && !(view?.stale ?? true);

  /// Whether [view] holds the project [input] adds, under its admin and still without its repository.
  bool _standsWithoutRepository(Map<String, String> input) =>
      view?.projects.any(
        (project) =>
            project.name == input['project'] && project.opened != true && project.admins.contains(input['admin']),
      ) ??
      false;

  /// Whether a refused one-step add may have added its project without the repository: it was [kept] for that, or the
  /// project did not stand [before]; and it stands so now, or the read after the refusal cannot tell.
  bool _addedWithoutRepository(Map<String, String> input, {required OrganizationView? before, required bool kept}) {
    final stoodBefore = before?.projects.any((project) => project.name == input['project']) ?? false;
    return (kept || !stoodBefore) && (!_readWell || _standsWithoutRepository(input));
  }

  /// Asks Porelo for the entry a project admin writes for [change], which changes a project file that exists.
  ///
  /// Nothing is written, so nothing is read again and no id is kept: asking twice asks twice. Answers the entry, or
  /// Porelo's refusal in words; both null where the source made the change itself, as only an older Porelo does.
  Future<({ProjectFileByHand? byHand, String? refusal})> entryFor(
    OrganizationChange change,
    Map<String, String> input,
  ) async {
    assert(change.byHand, '$change changes no project file');
    if (busy) return (byHand: null, refusal: 'Another change is still being asked for.');
    busy = true;
    changeProgress = 'Asking Porelo for the entry…';
    _changed();
    _readHeldBack = false;
    var written = false;
    try {
      _applying = true;
      try {
        await source.apply(OrganizationWrite(change: change, input: input, person: view?.me ?? '', base: '', id: ''));
      } finally {
        _applying = false;
      }
      // Made by the source itself, as an older Porelo does: what it holds now is what the page shows next.
      written = true;
      _writesAsked++;
      if (input['project'] case final project?) _forgetProject(project);
      changeProgress = 'Reading the Porelo organization again…';
      _changed();
      await refresh();
      if (_writeReads.isNotEmpty) {
        changeProgress = 'Reading the project again…';
        _changed();
        for (final read in List.of(_writeReads)) {
          await read();
        }
      }
      return (byHand: null, refusal: null);
    } on ProjectFileByHand catch (byHand) {
      return (byHand: byHand, refusal: null);
    } on OrganizationRefused catch (refused) {
      return (byHand: null, refusal: refused.words);
    } on Exception {
      return (byHand: null, refusal: 'Porelo could not be asked for the entry. Nothing was changed.');
    } finally {
      // Nothing was changed, so a read held back while it was asked holds the project as it stands: it is read again.
      if (!written && _readHeldBack) {
        for (final read in List.of(_writeReads)) {
          await read();
        }
      }
      busy = false;
      changeProgress = null;
      _changed();
    }
  }

  String _newId() => [for (var i = 0; i < 16; i++) _random.nextInt(256).toRadixString(16).padLeft(2, '0')].join();
}
