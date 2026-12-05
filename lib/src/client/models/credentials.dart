import 'authorizations.dart';
import 'start.dart';
import 'wire.dart';

/// One entry in the vault. Never its value.
class Credential {
  /// What it is called.
  final String name;

  /// What kind it is, or empty.
  final String type;

  /// Length of the stored value, so an interface can show that something is there.
  final int characters;

  /// What goes with the secret and is not secret, by name: a client id, a token URL. Shown whole.
  final Map<String, String> settings;

  /// Who granted the authorization it names, and when; null when none is granted, or for an entry
  /// that is not one a person grants.
  final Authorization? grant;

  /// Constructor taking every field.
  const Credential({
    required this.name,
    required this.type,
    required this.characters,
    this.settings = const <String, String>{},
    this.grant,
  });

  /// How a vault entry's name appears inside a task, after `PORELO_TOKEN_` and `PORELO_URL_`:
  /// upper-cased, anything but a letter or digit as `_`. Measured: `f56-api` is `PORELO_TOKEN_F56_API`.
  static String variableOf(String entry) => entry.toUpperCase().replaceAll(RegExp('[^A-Z0-9]'), '_');

  /// Whether it names a service a person grants an authorization for, once, in a browser.
  bool get isGranted => type == 'oauth-device' || type == 'oauth-code';

  /// Reads one from a reply.
  factory Credential.from(Map<String, dynamic> map) => Credential(
    name: wireString(map, 'name'),
    type: wireString(map, 'type'),
    characters: wireInt(map, 'characters'),
    settings: wireStringMap(map, 'settings'),
    grant: Authorization.of(map['grant']),
  );
}

/// One sign-in an installed agent holds on this machine, by name only.
class ImportableCredential {
  /// The agent, as `Agents` names it.
  final String agent;

  /// The provider it is for, as `Providers` names it; empty for an agent that is not brokered.
  final String provider;

  /// Its kind, empty for none.
  final String kind;

  /// Constructor taking every field.
  const ImportableCredential({required this.agent, required this.provider, required this.kind});

  /// Reads one from a reply.
  factory ImportableCredential.from(Map<String, dynamic> map) => ImportableCredential(
    agent: wireString(map, 'agent'),
    provider: wireString(map, 'provider'),
    kind: wireString(map, 'kind'),
  );
}

/// A host's one-use key to seal a credential to, held for a few minutes.
class CredentialReceiver {
  /// `READY`, or `VAULT_LOCKED` when the host's vault is shut and could take nothing.
  final String outcome;

  /// The X25519 public half, base64. The private half never leaves the host's daemon.
  final String key;

  /// Until when the host holds it, ISO-8601 UTC.
  final String until;

  /// Constructor taking both.
  const CredentialReceiver({required this.key, required this.until, this.outcome = 'READY'});

  /// Whether the host waits for a credential.
  bool get isReady => outcome == 'READY';

  /// Reads one from a reply.
  factory CredentialReceiver.from(Map<String, dynamic> map) => CredentialReceiver(
    outcome: wireString(map, 'outcome'),
    key: wireString(map, 'key'),
    until: wireString(map, 'until'),
  );
}

/// One credential sealed here to a host's key.
class SealedCredential {
  /// `SEALED`, `NO_SUCH_ENTRY`, `VAULT_LOCKED`, `BAD_KEY`, `NO_SUCH_AGENT`, `NO_CONFIG_DIRECTORY`,
  /// `NOTHING_TO_IMPORT`, `WRONG_PROVIDER`, `TOO_LARGE` or `FAILED`.
  final String outcome;

  /// The ciphertext, only the host can open it. Carried once to the host, never kept or shown.
  final String sealed;

  /// The vault key it goes under on the host.
  final String name;

  /// The entry's type, empty when it has none.
  final String kind;

  /// One sentence for a person.
  final String detail;

  /// Constructor taking every field.
  const SealedCredential({
    required this.outcome,
    required this.sealed,
    required this.name,
    required this.kind,
    required this.detail,
  });

  /// Whether there is something to carry.
  bool get isSealed => outcome == 'SEALED';

  /// Reads one from a reply.
  factory SealedCredential.from(Map<String, dynamic> map) => SealedCredential(
    outcome: wireString(map, 'outcome'),
    sealed: wireString(map, 'sealed'),
    name: wireString(map, 'name'),
    kind: wireString(map, 'kind'),
    detail: wireString(map, 'detail'),
  );

  // Never the ciphertext, wherever this ends up printed.
  @override
  String toString() => 'SealedCredential($outcome, $name)';
}

/// What a host did with a credential carried to it.
class ReceivedCredential {
  /// `STORED`, `EXISTS`, `VAULT_LOCKED`, `NO_RECEIVER` or `REFUSED`.
  final String outcome;

  /// One sentence for a person.
  final String detail;

  /// Constructor taking both.
  const ReceivedCredential({required this.outcome, required this.detail});

  /// Reads one from a reply.
  factory ReceivedCredential.from(Map<String, dynamic> map) =>
      ReceivedCredential(outcome: wireString(map, 'outcome'), detail: wireString(map, 'detail'));
}

/// What importing an agent's own credential did.
class Imported {
  /// `IMPORTED`, `NO_SUCH_AGENT`, `NO_CONFIG_DIRECTORY`, `NOTHING_TO_IMPORT`, `VAULT_LOCKED` or
  /// `FAILED`.
  final String outcome;

  /// The key it went under.
  final String name;

  /// What kind it is.
  final String type;

  /// How long it is. **Never the value** — this is how somebody sees it worked without seeing
  /// what worked.
  final int length;

  /// Where it was read from.
  final String source;

  /// Why, in words, for an outcome that needs one.
  final String detail;

  /// Constructor taking every field.
  const Imported({
    required this.outcome,
    required this.name,
    required this.type,
    required this.length,
    required this.source,
    required this.detail,
  });

  /// Reads one from a reply.
  factory Imported.from(Map<String, dynamic> map) => Imported(
    outcome: wireString(map, 'outcome'),
    name: wireString(map, 'name'),
    type: wireString(map, 'type'),
    length: wireInt(map, 'length'),
    source: wireString(map, 'source'),
    detail: wireString(map, 'detail'),
  );

  /// Whether a credential is now in the vault.
  bool get stored => outcome == 'IMPORTED';

  /// Whether nobody has logged in with that agent here yet.
  ///
  /// **Ordinary, not a fault.** The agent is installed and nothing has been done with it, which
  /// is a sentence with a next step rather than a failure.
  bool get nothingYet => outcome == 'NOTHING_TO_IMPORT';

  /// Whether the store was shut. **Not a missing credential**, and must not be drawn as one.
  bool get shut => outcome == 'VAULT_LOCKED';
}

/// Where a credential is used: an adapter's instance at an address, optionally below a path there.
class CredentialInstance {
  /// The adapter's name, as its describe answers it; `git` is Porelo's own.
  final String adapter;

  /// Scheme, host and port, ending in `/`.
  final String address;

  /// A path below [address] without a leading `/`, or empty for the whole instance.
  final String path;

  /// Constructor taking every field.
  const CredentialInstance({this.adapter = '', this.address = '', this.path = ''});

  /// Reads one from a reply.
  factory CredentialInstance.from(Map<String, dynamic> map) => CredentialInstance(
    adapter: wireString(map, 'adapter'),
    address: wireString(map, 'address'),
    path: wireString(map, 'path'),
  );

  /// As the wire takes it.
  Map<String, dynamic> toWire() => <String, dynamic>{
    'adapter': adapter,
    'address': address,
    if (path.isNotEmpty) 'path': path,
  };

  /// The address with its path, for a person.
  String get where => path.isEmpty ? address : '$address$path';

  /// Whether this names no instance at all.
  bool get isEmpty => adapter.isEmpty && address.isEmpty;

  @override
  bool operator ==(Object other) =>
      other is CredentialInstance && other.adapter == adapter && other.address == address && other.path == path;

  @override
  int get hashCode => Object.hash(adapter, address, path);
}

/// The one service, and some of its functions, a credential serves in place of every service of its instance.
class CredentialException {
  /// The service's name, lower case: `review`, `build`, `git`, …
  final String service;

  /// The functions of [service] it serves.
  final List<String> functions;

  /// Constructor taking every field.
  const CredentialException({required this.service, this.functions = const <String>[]});

  /// Reads one from a reply.
  factory CredentialException.from(Map<String, dynamic> map) =>
      CredentialException(service: wireString(map, 'service'), functions: wireStrings(map, 'functions'));

  /// As the wire takes it.
  Map<String, dynamic> toWire() => <String, dynamic>{'service': service, 'functions': functions};

  /// For a person: `review: comment, open`.
  String get words => functions.isEmpty ? service : '$service: ${functions.join(', ')}';
}

/// Whose a credential is: `PERSON`, `TASK`, `PROJECT`, `HOST` or `ORGANIZATION`, with the task's id or the
/// project's name where the kind needs one. A kind this build does not know is shown, never refused.
class CredentialHolder {
  /// The holder's kind.
  final String kind;

  /// The task's id or the project's name, or empty.
  final String identity;

  /// Constructor taking every field.
  const CredentialHolder({this.kind = '', this.identity = ''});

  /// The person themselves, as every credential the window stores for a person is held.
  static const CredentialHolder person = CredentialHolder(kind: 'PERSON');

  /// Reads one from a reply.
  factory CredentialHolder.from(Map<String, dynamic> map) =>
      CredentialHolder(kind: wireString(map, 'kind'), identity: wireString(map, 'identity'));

  /// As the wire takes it.
  Map<String, dynamic> toWire() => <String, dynamic>{'kind': kind, if (identity.isNotEmpty) 'identity': identity};

  /// For a person.
  String get words {
    final base = switch (kind) {
      'PERSON' => 'you',
      'TASK' => 'the task',
      'PROJECT' => 'the project',
      'HOST' => 'the host',
      'ORGANIZATION' => 'the organization',
      _ => kind.toLowerCase(),
    };
    return identity.isEmpty ? base : '$base $identity';
  }
}

/// The account a credential logs in as at its instance: the system's id once it answered, and the login.
class CredentialAccount {
  /// The system's own id of the account, or empty until the system answered it.
  final String id;

  /// The login.
  final String login;

  /// Constructor taking every field.
  const CredentialAccount({this.id = '', required this.login});

  /// Reads one from a reply.
  factory CredentialAccount.from(Map<String, dynamic> map) =>
      CredentialAccount(id: wireString(map, 'id'), login: wireString(map, 'login'));
}

/// One credential a machine may use, described without its secret: its instance, the services it serves, whose it
/// is, the account and the kind.
///
/// **The description is not secret**, so it may be written over the socket; the value never is.
class CredentialRecord {
  /// The id the person gave it, `[a-z][a-z0-9-]{0,62}`.
  final String id;

  /// Where it is used.
  final CredentialInstance instance;

  /// The one service it serves in place of all the instance's, or null for all of them.
  final CredentialException? exception;

  /// Whose it is.
  final CredentialHolder holder;

  /// The account it logs in as, or null where it has none.
  final CredentialAccount? account;

  /// As adapters spell it in their `credentialKinds`: `token`, `ssh-key`, `basic`, `header`, … Read as a string.
  final String kind;

  /// The kind's values that are no secret, by name.
  final Map<String, String> parameters;

  /// The names of the values a call carries beside the secret.
  final List<String> carried;

  /// `VAULT`, `FILE`, `ENVIRONMENT` or `AGENT`.
  final String source;

  /// Where a value outside the vault lies: the path for `FILE`, the variable for `ENVIRONMENT`, the key's
  /// fingerprint for `AGENT`; empty for `VAULT`.
  final String location;

  /// Whether the secret is somewhere the machine encrypts and can shut. **Shown, never refused.**
  final bool protected;

  /// Whether the secret is there right now. With a shut vault this only says the vault is shut.
  final bool present;

  /// When it stops working, RFC 3339, or empty.
  final String expires;

  /// Whether the system said the account is the one named.
  final bool confirmed;

  /// Constructor taking every field.
  const CredentialRecord({
    this.id = '',
    this.instance = const CredentialInstance(),
    this.exception,
    this.holder = const CredentialHolder(),
    this.account,
    this.kind = '',
    this.parameters = const <String, String>{},
    this.carried = const <String>[],
    this.source = '',
    this.location = '',
    this.protected = false,
    this.present = false,
    this.expires = '',
    this.confirmed = false,
  });

  /// Reads one from a reply.
  factory CredentialRecord.from(Map<String, dynamic> map) => CredentialRecord(
    id: wireString(map, 'id'),
    instance: CredentialInstance.from(wireObject(map, 'instance')),
    exception: map['exception'] is Map ? CredentialException.from(wireObject(map, 'exception')) : null,
    holder: CredentialHolder.from(wireObject(map, 'holder')),
    account: map['account'] is Map ? CredentialAccount.from(wireObject(map, 'account')) : null,
    kind: wireString(map, 'kind'),
    parameters: wireStringMap(map, 'parameters'),
    carried: wireStrings(map, 'carried'),
    source: wireString(map, 'source'),
    location: wireString(map, 'location'),
    protected: map['protected'] == true,
    present: map['present'] == true,
    expires: wireString(map, 'expires'),
    confirmed: map['confirmed'] == true,
  );

  /// Whether it serves [service], all of the instance's or as its exception.
  bool serves(String service) => exception == null || exception!.service == service;

  /// The kind, for a person.
  String get kindWords => switch (kind) {
    'ssh-key' => 'an ssh key',
    'token' => 'a token',
    'basic' => 'a login and password',
    'header' => 'a header',
    'oauth' => 'an OAuth token',
    'api-key' => 'an API key',
    _ => kind.replaceAll('-', ' '),
  };

  /// The services it serves, for a person.
  String get servicesWords => exception == null ? 'every service' : exception!.words;

  /// The account and whether the system confirmed it, for a person.
  String get accountWords {
    final login = account?.login ?? '';
    if (login.isEmpty) return 'no account';
    return confirmed ? '$login, confirmed' : '$login, not confirmed';
  }

  /// Where the value is, for a person.
  String get sourceWords => switch (source) {
    'VAULT' => 'in the vault',
    'FILE' => location.isEmpty ? 'in a file' : 'in the file $location',
    'ENVIRONMENT' => location.isEmpty ? 'in a variable' : 'in the variable $location',
    'AGENT' => "from the account's own ssh agent",
    _ => source.toLowerCase(),
  };
}

/// What a use of a credential needs: the instance (or an address the daemon maps to it), the service and
/// function, the holder, and the account and kind where they matter.
class CredentialNeed {
  /// The instance, or empty where [address] is given.
  final CredentialInstance instance;

  /// A repository's address, for the daemon to map to its instance, or empty where [instance] is given.
  final String address;

  /// The service, lower case.
  final String service;

  /// The function, or empty for the whole service.
  final String function;

  /// Whose use it is.
  final CredentialHolder holder;

  /// The login the use depends on, or empty.
  final String account;

  /// The kind asked for, or empty for any the service takes.
  final String kind;

  /// Constructor taking every field; exactly one of [instance] and [address] is given.
  const CredentialNeed({
    this.instance = const CredentialInstance(),
    this.address = '',
    required this.service,
    this.function = '',
    this.holder = CredentialHolder.person,
    this.account = '',
    this.kind = '',
  }) : assert((address == '') != (instance == const CredentialInstance()), 'exactly one of an instance and an address');

  /// One from a reply, or null where it is no map, names no service, names neither an instance nor an address, or
  /// holds a word that is no plain text: a need is shown in words, and such a word is never shown.
  static CredentialNeed? fromWire(Object? wire) {
    if (wire is! Map<String, dynamic>) return null;
    String? plain(Object? word) => switch (word) {
      null => '',
      final String text when text == MissingCredential.plainWord(text) => text,
      _ => null,
    };
    final instance = wire['instance'];
    final holder = wire['holder'];
    final words = <String?>[
      plain(wire['address']),
      plain(wire['service']),
      plain(wire['function']),
      plain(wire['account']),
      plain(wire['kind']),
      if (instance is Map<String, dynamic>) ...[
        plain(instance['adapter']),
        plain(instance['address']),
        plain(instance['path']),
      ],
      if (holder is Map<String, dynamic>) ...[plain(holder['kind']), plain(holder['identity'])],
    ];
    if (words.contains(null)) return null;
    final at = instance is Map<String, dynamic> ? CredentialInstance.from(instance) : const CredentialInstance();
    final address = words[0]!;
    final service = words[1]!;
    // Exactly one of an instance, with its adapter and address both, and a repository's address; and a holder named.
    final named = at.adapter.isNotEmpty && at.address.isNotEmpty;
    if (service.isEmpty || holder is! Map<String, dynamic> || wireString(holder, 'kind').isEmpty) return null;
    if (named == address.isNotEmpty || (!named && at != const CredentialInstance())) return null;
    return CredentialNeed(
      instance: at,
      address: address,
      service: service,
      function: words[2]!,
      holder: CredentialHolder.from(holder),
      account: words[3]!,
      kind: words[4]!,
    );
  }

  /// As the wire takes it.
  Map<String, dynamic> toWire() => <String, dynamic>{
    if (!instance.isEmpty) 'instance': instance.toWire(),
    if (address.isNotEmpty) 'address': address,
    'service': service,
    if (function.isNotEmpty) 'function': function,
    'holder': holder.toWire(),
    if (account.isNotEmpty) 'account': account,
    if (kind.isNotEmpty) 'kind': kind,
  };
}

/// One service an adapter offers, as its describe names it.
class AdapterService {
  /// The service's name, lower case: `review`, `build`, `git`.
  final String name;

  /// The contract's name: `Review`, `Build`, …
  final String contract;

  /// The contract's version.
  final int version;

  /// Every function it serves, mandatory and optional.
  final List<String> functions;

  /// The kinds of credential it takes, as a record's [CredentialRecord.kind] spells them.
  final List<String> credentialKinds;

  /// Constructor taking every field.
  const AdapterService({
    required this.name,
    this.contract = '',
    this.version = 0,
    this.functions = const <String>[],
    this.credentialKinds = const <String>[],
  });

  /// Reads one from a reply.
  factory AdapterService.from(Map<String, dynamic> map) => AdapterService(
    name: wireString(map, 'name'),
    contract: wireString(map, 'contract'),
    version: wireInt(map, 'version'),
    functions: wireStrings(map, 'functions'),
    credentialKinds: wireStrings(map, 'credentialKinds'),
  );
}

/// An instance of an adapter's service that a project file on the machine names.
class AdapterInstance {
  /// The service it is named for.
  final String service;

  /// Its address.
  final String address;

  /// The projects that name it.
  final List<String> projects;

  /// Where the adapter serves the sign-in: `READY`, or `NO_CLIENT_ID` while the instance has no client id; empty
  /// where it serves none.
  final String signIn;

  /// How the tasks of a review instance read its comments, `TRUSTED` or `EXTENDED`, as the project file chose or by
  /// default; empty where the machine did not say, which is neither.
  final String comments;

  /// Constructor taking every field.
  const AdapterInstance({
    required this.service,
    required this.address,
    this.projects = const <String>[],
    this.signIn = '',
    this.comments = '',
  });

  /// Reads one from a reply.
  factory AdapterInstance.from(Map<String, dynamic> map) => AdapterInstance(
    service: wireString(map, 'service'),
    address: wireString(map, 'address'),
    projects: wireStrings(map, 'projects'),
    signIn: wireString(map, 'signIn'),
    comments: wireString(map, 'comments'),
  );
}

/// One adapter the machine has, as its describe answered, with the instances its project files name.
class AdapterInfo {
  /// Its name.
  final String adapter;

  /// Whether it is Porelo's own (`git`), with no executable.
  final bool builtIn;

  /// What it serves.
  final List<AdapterService> services;

  /// The address forms under which its instances host git.
  final List<String> gitAddresses;

  /// The instances the machine's project files name.
  final List<AdapterInstance> instances;

  /// Why its describe was refused, in the daemon's words, or empty.
  final String refused;

  /// Constructor taking every field.
  const AdapterInfo({
    required this.adapter,
    this.builtIn = false,
    this.services = const <AdapterService>[],
    this.gitAddresses = const <String>[],
    this.instances = const <AdapterInstance>[],
    this.refused = '',
  });

  /// Reads one from a reply.
  factory AdapterInfo.from(Map<String, dynamic> map) => AdapterInfo(
    adapter: wireString(map, 'adapter'),
    builtIn: map['builtIn'] == true,
    services: wireList(map, 'services').map(AdapterService.from).toList(),
    gitAddresses: wireStrings(map, 'gitAddresses'),
    instances: wireList(map, 'instances').map(AdapterInstance.from).toList(),
    refused: wireString(map, 'refused'),
  );

  /// Every adapter an `Adapters` reply lists.
  static List<AdapterInfo> allIn(Map<String, dynamic> reply) =>
      wireList(reply, 'adapters').map(AdapterInfo.from).toList();

  /// The service of that name, or null.
  AdapterService? service(String name) => services.where((each) => each.name == name).firstOrNull;

  /// Whether its review service serves the forge's sign-in.
  bool get servesSignIn => service('review')?.functions.contains('sign-in') ?? false;
}

/// What declaring a credential wrote, and how its value is stored.
class CredentialDeclared {
  /// The record as it was written, or would be.
  final CredentialRecord record;

  /// What to run on that machine to store the value, as arguments; empty when there is nothing to
  /// store because the value is already somewhere.
  final List<String> storeCommand;

  /// What that command needs on its standard input, in words, or empty when it asks for the value
  /// itself. An ssh key is a file and cannot be typed at a prompt.
  final String storeStdin;

  /// Whether it replaced a record of the same id — *updated* rather than *added*.
  final bool replaced;

  /// Whether anything was written: false for a dry run, and for a value still to be stored, which
  /// [storeCommand] writes together with its record.
  final bool recorded;

  /// `READY`, `MISSING_VALUE`, `ACCOUNT_DIFFERS`, `COLLIDES`, `ADAPTER_UNKNOWN`, `SERVICE_UNKNOWN`,
  /// `FUNCTION_UNKNOWN`, `KIND_REFUSED` or `ID_INVALID`. Not an enum: a value added later is shown, never thrown on.
  final String outcome;

  /// The id of the credential that already answers the same need, for `COLLIDES`, or empty.
  final String collidesWith;

  /// The account the system found, for `ACCOUNT_DIFFERS` and a dry run of an ssh key, or empty. The machine's words.
  final String identity;

  /// One sentence for a person. The machine's; never parsed.
  final String detail;

  /// Constructor taking every field.
  const CredentialDeclared({
    required this.record,
    this.storeCommand = const <String>[],
    this.storeStdin = '',
    this.replaced = false,
    this.recorded = false,
    this.outcome = '',
    this.collidesWith = '',
    this.identity = '',
    this.detail = '',
  });

  /// Whether a dry run leaves nothing in the way of adding it: ready, or a value still to be stored
  /// by the command it names — which is what the step after adding does.
  bool get canBeAdded => outcome == 'READY' || (outcome == 'MISSING_VALUE' && storeCommand.isNotEmpty);

  /// Reads one from a reply.
  factory CredentialDeclared.from(Map<String, dynamic> map) => CredentialDeclared(
    record: CredentialRecord.from(wireObject(map, 'record')),
    storeCommand: wireStrings(map, 'storeCommand'),
    storeStdin: wireString(map, 'storeStdin'),
    replaced: map['replaced'] == true,
    recorded: map['recorded'] == true,
    outcome: wireString(map, 'outcome'),
    collidesWith: wireString(map, 'collidesWith'),
    identity: wireString(map, 'identity'),
    detail: wireString(map, 'detail'),
  );
}

/// What forgetting a connection did. **The secret is not removed.**
class CredentialForgotten {
  /// Whether there was a record to forget.
  final bool forgotten;

  /// What still holds a value, or empty — so the second step is offered, not implied done.
  final String leftBehind;

  /// Constructor taking every field.
  const CredentialForgotten({required this.forgotten, this.leftBehind = ''});

  /// Reads one from a reply.
  factory CredentialForgotten.from(Map<String, dynamic> map) =>
      CredentialForgotten(forgotten: map['forgotten'] == true, leftBehind: wireString(map, 'leftBehind'));
}

/// One key a host offers: what a person compares with what they were told, out of band.
class HostKey {
  /// Its algorithm, as ssh names it.
  final String type;

  /// `SHA256:…`, the form ssh prints and the form a host publishes.
  final String fingerprint;

  /// Constructor taking every field.
  const HostKey({this.type = '', this.fingerprint = ''});

  /// Reads one from a reply.
  factory HostKey.from(Map<String, dynamic> map) =>
      HostKey(type: wireString(map, 'type'), fingerprint: wireString(map, 'fingerprint'));
}

/// What trusting a host key did: recorded only if the host still offered the key a person confirmed.
class HostKeyTrusted {
  /// Whether it was written down.
  final bool recorded;

  /// The type of the key that was recorded, or empty.
  final String type;

  /// The fingerprint of the key that was recorded, or empty.
  final String fingerprint;

  /// The machine's own words. Never parsed.
  final String detail;

  /// Constructor taking every field.
  const HostKeyTrusted({this.recorded = false, this.type = '', this.fingerprint = '', this.detail = ''});

  /// Reads one from a reply.
  factory HostKeyTrusted.from(Map<String, dynamic> map) => HostKeyTrusted(
    recorded: map['recorded'] == true,
    type: wireString(map, 'type'),
    fingerprint: wireString(map, 'fingerprint'),
    detail: wireString(map, 'detail'),
  );
}

/// An ssh key the machine's account already has, described without its value.
///
/// **The machine decides what is a key**: telling a private key from its public half takes reading
/// the file, and the file stays there.
class SshKey {
  /// Where it is on the machine.
  final String path;

  /// Its algorithm, as ssh names it: `ssh-ed25519`, `ssh-rsa`, ….
  final String type;

  /// Its `SHA256:` fingerprint.
  final String fingerprint;

  /// The comment of its public half, often who it belongs to; empty when there is none.
  final String comment;

  /// Whether a passphrase protects it, which nothing on the machine can ask for.
  final bool encrypted;

  /// Whether the private file is there; without it the key cannot sign anything.
  final bool privateHalf;

  /// Whether the machine itself can sign with it. One it cannot may still serve ssh where it lies.
  final bool usable;

  /// `DIRECTORY`, `CONFIGURED` — an `IdentityFile` in `~/.ssh/config` named it — or `AGENT`, held by the
  /// account's ssh-agent. Not an enum.
  final String found;

  /// What stands in the way of using it, and what to do, in the machine's words; empty when nothing.
  final String obstacle;

  /// The public half of a key the agent holds; empty for a file and from an older Porelo.
  final String publicKey;

  /// Constructor taking every field.
  const SshKey({
    required this.path,
    this.type = '',
    this.fingerprint = '',
    this.comment = '',
    this.encrypted = false,
    this.privateHalf = false,
    this.usable = false,
    this.found = '',
    this.obstacle = '',
    this.publicKey = '',
  });

  /// Reads one from a reply.
  factory SshKey.from(Map<String, dynamic> map) => SshKey(
    path: wireString(map, 'path'),
    type: wireString(map, 'type'),
    fingerprint: wireString(map, 'fingerprint'),
    comment: wireString(map, 'comment'),
    encrypted: map['encrypted'] == true,
    privateHalf: map['privateHalf'] == true,
    usable: map['usable'] == true,
    found: wireString(map, 'found'),
    obstacle: wireString(map, 'obstacle'),
    publicKey: wireString(map, 'publicKey'),
  );

  /// Whether the account's ssh-agent holds it, so it is named by its fingerprint rather than a path.
  bool get fromTheAgent => found == 'AGENT';

  /// Whether it can be named as a key kept where it lies: ssh signs with the private file itself.
  bool get servesWhereItLies => privateHalf;
}

/// Which credential a need would use, and whether it would work — asked before anything is tried, without
/// touching the network.
class CredentialChecked {
  /// `READY`, `NO_CREDENTIAL`, `COLLIDES`, `INSTANCE_UNKNOWN`, `INSTANCE_AMBIGUOUS`, `VAULT_LOCKED`,
  /// `MISSING_VALUE`, `EXPIRED`, `FIELDS_CHANGED` or `NOT_NEEDED`. Not an enum: a value added later is rendered,
  /// never thrown on.
  final String outcome;

  /// The record that would be used, or null.
  final CredentialRecord? record;

  /// The instance the need's address mapped to, or null where none or two did.
  final CredentialInstance? instance;

  /// For `COLLIDES`, the ids of the credentials that answer the need equally.
  final List<String> collidesWith;

  /// What to run on that machine to fix it, as arguments; empty when nothing here would help.
  final List<String> storeCommand;

  /// What that command needs on its standard input, or empty.
  final String storeStdin;

  /// One sentence for a person. The daemon's; never parsed.
  final String detail;

  /// Constructor taking every field.
  const CredentialChecked({
    required this.outcome,
    this.record,
    this.instance,
    this.collidesWith = const <String>[],
    this.storeCommand = const <String>[],
    this.storeStdin = '',
    this.detail = '',
  });

  /// Reads one from a reply.
  factory CredentialChecked.from(Map<String, dynamic> map) => CredentialChecked(
    outcome: wireString(map, 'outcome'),
    record: map['record'] is Map ? CredentialRecord.from(wireObject(map, 'record')) : null,
    instance: map['instance'] is Map ? CredentialInstance.from(wireObject(map, 'instance')) : null,
    collidesWith: wireStrings(map, 'collidesWith'),
    storeCommand: wireStrings(map, 'storeCommand'),
    storeStdin: wireString(map, 'storeStdin'),
    detail: wireString(map, 'detail'),
  );

  /// Whether nothing stands in the way — including a local path, which needs nothing.
  bool get clear => outcome == 'READY' || outcome == 'NOT_NEEDED';
}
