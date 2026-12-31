import 'package:porelo_contracts_daemon/gate.dart' as contract;
import 'package:porelo_contracts_daemon/gate.dart' as gate show AdapterService;
import 'package:porelo_contracts_daemon/projects.dart' as contract;
import 'package:porelo_contracts_daemon/vault.dart' as contract;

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
  factory Credential.from(contract.Credential said) => Credential(
    name: said.name,
    type: said.type,
    characters: said.characters,
    settings: said.settings,
    grant: readOrNull(said.grant, Authorization.from),
  );
}

/// One API key an installed agent holds on this machine, by name only.
class ImportableCredential {
  /// The agent, as `Agents` names it.
  final String agent;

  /// The provider it is for, as `Providers` names it; empty for an agent that is not brokered.
  final String provider;

  /// Its kind: `api-key`, the only one that is taken over or carried.
  final String kind;

  /// Whether it is an API key; **anything else is no credential to take over**.
  bool get isApiKey => kind == 'api-key';

  /// Constructor taking every field.
  const ImportableCredential({required this.agent, required this.provider, required this.kind});

  /// Reads one from a reply.
  factory ImportableCredential.from(contract.ImportableCredential said) =>
      ImportableCredential(agent: said.agent, provider: said.provider, kind: said.kind);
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
  factory CredentialReceiver.from(contract.CredentialReceiverAnswer said) =>
      CredentialReceiver(outcome: said.outcome, key: said.key, until: said.until);
}

/// One credential sealed here to a host's key.
class SealedCredential {
  /// `SEALED`, `SIGN_IN_INSTEAD`, `NO_SUCH_ENTRY`, `VAULT_LOCKED`, `BAD_KEY`, `NO_SUCH_AGENT`, `NO_CONFIG_DIRECTORY`,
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

  /// Whether nothing was sealed because it is a subscription sign-in: the person signs in on the host instead.
  bool get signInInstead => outcome == 'SIGN_IN_INSTEAD';

  /// Reads one from a reply.
  factory SealedCredential.from(contract.SealCredentialAnswer said) => SealedCredential(
    outcome: said.outcome,
    sealed: said.sealed,
    name: said.name,
    kind: said.kind,
    detail: said.detail,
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
  factory ReceivedCredential.from(contract.ReceiveCredentialAnswer said) =>
      ReceivedCredential(outcome: said.outcome, detail: said.detail);
}

/// What importing an agent's own credential did.
class Imported {
  /// `IMPORTED`, `SIGN_IN_INSTEAD`, `NO_SUCH_AGENT`, `NO_CONFIG_DIRECTORY`, `NOTHING_TO_IMPORT`, `VAULT_LOCKED` or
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
  factory Imported.from(contract.ImportCredentialAnswer said) => Imported(
    outcome: said.outcome,
    name: said.name,
    type: said.type,
    length: said.length,
    source: said.source,
    detail: said.detail,
  );

  /// Whether nothing was stored because the agent holds a subscription sign-in: the person signs in instead.
  bool get signInInstead => outcome == 'SIGN_IN_INSTEAD';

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
  factory CredentialInstance.from(contract.CredentialInstance said) =>
      CredentialInstance(adapter: said.adapter, address: said.address, path: said.path ?? '');

  /// As the wire takes it.
  contract.CredentialInstance toWire() =>
      contract.CredentialInstance(adapter: adapter, address: address, path: path.isEmpty ? null : path);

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
  factory CredentialException.from(contract.CredentialException said) =>
      CredentialException(service: said.service, functions: said.functions);

  /// As the wire takes it.
  contract.CredentialException toWire() => contract.CredentialException(service: service, functions: functions);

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
  factory CredentialHolder.from(contract.CredentialHolder said) =>
      CredentialHolder(kind: said.kind, identity: said.identity ?? '');

  /// As the wire takes it.
  contract.CredentialHolder toWire() =>
      contract.CredentialHolder(kind: kind, identity: identity.isEmpty ? null : identity);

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
  factory CredentialAccount.from(contract.CredentialAccount said) =>
      CredentialAccount(id: said.id ?? '', login: said.login);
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

  /// The name of the forge's product at [instance], as its adapter gives it; null where none is known.
  final String? forgeName;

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
    this.forgeName,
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
  factory CredentialRecord.from(contract.CredentialRecord said) => CredentialRecord(
    id: said.id,
    instance: CredentialInstance.from(said.instance),
    forgeName: said.forgeName,
    exception: readOrNull(said.exception, CredentialException.from),
    holder: CredentialHolder.from(said.holder),
    account: readOrNull(said.account, CredentialAccount.from),
    kind: said.kind,
    parameters: said.parameters,
    carried: said.carried,
    source: said.source,
    location: said.location ?? '',
    protected: said.protected,
    present: said.present,
    expires: said.expires ?? '',
    confirmed: said.confirmed,
  );

  /// Whether it is a sign-in the machine renews on the host with the next request, once it has ended: its description
  /// says where and as whom, which is what the machine itself decides by.
  bool get renewedWhenUsed => (parameters['tokenUrl'] ?? '').isNotEmpty && (parameters['clientId'] ?? '').isNotEmpty;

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
  static CredentialNeed? from(contract.Need said) {
    final contract.Need(:instance, :holder) = said;
    final words = [
      said.address,
      said.service,
      said.function,
      said.account,
      said.kind,
      instance?.adapter,
      instance?.address,
      instance?.path,
      holder.kind,
      holder.identity,
    ];
    if (words.nonNulls.any((word) => word != MissingCredential.plainWord(word))) return null;
    final at = instance == null ? const CredentialInstance() : CredentialInstance.from(instance);
    final address = said.address ?? '';
    // Exactly one of an instance, with its adapter and address both, and a repository's address; and a holder named.
    final named = at.adapter.isNotEmpty && at.address.isNotEmpty;
    if (said.service.isEmpty || holder.kind.isEmpty) return null;
    if (named == address.isNotEmpty || (!named && at != const CredentialInstance())) return null;
    return CredentialNeed(
      instance: at,
      address: address,
      service: said.service,
      function: said.function ?? '',
      holder: CredentialHolder.from(holder),
      account: said.account ?? '',
      kind: said.kind ?? '',
    );
  }

  /// As the wire takes it.
  contract.Need toWire() => contract.Need(
    instance: instance.isEmpty ? null : instance.toWire(),
    address: address.isEmpty ? null : address,
    service: service,
    function: function.isEmpty ? null : function,
    holder: holder.toWire(),
    account: account.isEmpty ? null : account,
    kind: kind.isEmpty ? null : kind,
  );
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
  factory AdapterService.from(gate.AdapterService said) => AdapterService(
    name: said.name,
    contract: said.contract,
    version: said.version,
    functions: said.functions,
    credentialKinds: said.credentialKinds,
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

  /// The name of the forge's product there, as the adapter gives it; null where none is known.
  final String? forgeName;

  /// Constructor taking every field.
  const AdapterInstance({
    required this.service,
    required this.address,
    this.projects = const <String>[],
    this.signIn = '',
    this.comments = '',
    this.forgeName,
  });

  /// Reads one from a reply.
  factory AdapterInstance.from(contract.AdapterInstance said) => AdapterInstance(
    service: said.service,
    address: said.address,
    projects: said.projects,
    signIn: said.signIn ?? '',
    comments: said.comments ?? '',
    forgeName: said.forgeName,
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
  factory AdapterInfo.from(contract.AdapterInfo said) => AdapterInfo(
    adapter: said.adapter,
    builtIn: said.builtIn,
    services: said.services.map(AdapterService.from).toList(),
    gitAddresses: said.gitAddresses,
    instances: said.instances.map(AdapterInstance.from).toList(),
    refused: said.refused ?? '',
  );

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
  factory CredentialDeclared.from(contract.CredentialDeclareAnswer said) => CredentialDeclared(
    record: CredentialRecord.from(said.record),
    storeCommand: said.storeCommand,
    storeStdin: said.storeStdin,
    replaced: said.replaced,
    recorded: said.recorded,
    outcome: said.outcome,
    collidesWith: said.collidesWith ?? '',
    identity: said.identity,
    detail: said.detail,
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
  factory CredentialForgotten.from(contract.CredentialForgetAnswer said) =>
      CredentialForgotten(forgotten: said.forgotten, leftBehind: said.leftBehind);
}

/// One key a host offers: what a person compares with what they were told, out of band.
class HostKey {
  /// Its algorithm, as ssh names it.
  final String type;

  /// `SHA256:…`, the form ssh prints and the form a host publishes.
  final String fingerprint;

  /// Whether the forge at this very host publishes it, asked by the machine over https: false where it publishes others,
  /// null where nothing is known. Only true confirms the key.
  final bool? published;

  /// Constructor taking every field.
  const HostKey({this.type = '', this.fingerprint = '', this.published});

  /// Reads one from a reply.
  factory HostKey.from(contract.HostKey said) =>
      HostKey(type: said.type, fingerprint: said.fingerprint, published: said.published);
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
  factory HostKeyTrusted.from(contract.TrustHostKeyAnswer said) =>
      HostKeyTrusted(recorded: said.recorded, type: said.type, fingerprint: said.fingerprint, detail: said.detail);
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
  factory SshKey.from(contract.SshKey said) => SshKey(
    path: said.path,
    type: said.type,
    fingerprint: said.fingerprint,
    comment: said.comment,
    encrypted: said.encrypted,
    privateHalf: said.privateHalf,
    usable: said.usable,
    found: said.found,
    obstacle: said.obstacle,
    publicKey: said.publicKey ?? '',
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
  factory CredentialChecked.from(contract.CredentialCheckAnswer said) => CredentialChecked(
    outcome: said.outcome,
    record: readOrNull(said.record, CredentialRecord.from),
    instance: readOrNull(said.instance, CredentialInstance.from),
    collidesWith: said.collidesWith,
    storeCommand: said.storeCommand,
    storeStdin: said.storeStdin,
    detail: said.detail,
  );

  /// Whether nothing stands in the way — including a local path, which needs nothing.
  bool get clear => outcome == 'READY' || outcome == 'NOT_NEEDED';
}
