import 'package:porelo_contracts_daemon/agents.dart' as contract;
import 'package:porelo_contracts_daemon/task_control.dart' as contract;

import 'wire.dart';

/// One installed agent's sign-in on a machine, as `AgentSignIns` answers it.
///
/// [state] stays the machine's word: `SIGNED_IN`, `NOT_SIGNED_IN`, `VAULT_LOCKED` (the vault is shut, so unknown
/// until it is opened, never missing), `CANNOT_SAY`, or one this build does not know, which is shown as it comes and
/// **never counts as signed in**.
class AgentSignIn {
  /// Constructor taking every field.
  const AgentSignIn({required this.agent, this.state = '', this.running});

  /// The agent, by the name `Agents` reports.
  final String agent;

  /// Its state, verbatim; empty where the machine said none.
  final String state;

  /// The container of its sign-in that runs now, `""` while one is being prepared; null where none runs.
  final String? running;

  /// Whether the machine says it is signed in, and nothing else does.
  bool get signedIn => state == 'SIGNED_IN';

  /// Reads one from a reply, field by field.
  factory AgentSignIn.from(contract.AgentSignIn said) =>
      AgentSignIn(agent: said.agent, state: said.state, running: said.running);
}

/// What `AgentSignInStart` answered: the login's container, whether this call started it rather than finding one
/// running, and what to run **on that machine** to attach to it.
class SignInStarted {
  /// Constructor taking every field.
  const SignInStarted({required this.container, required this.started, this.attach = const <String>[]});

  /// The login's container; empty where the machine named none.
  final String container;

  /// Whether this call started it; false where one was running already, which was answered instead.
  final bool started;

  /// The command, as arguments, that attaches a terminal to it on that machine; empty where none was given.
  final List<String> attach;

  /// Reads one from a reply, field by field.
  factory SignInStarted.from(contract.AgentSignInStartAnswer said) =>
      SignInStarted(container: said.container, started: said.started, attach: said.attach);
}

/// What `AgentSignInWait` answered once the sign-in ended: whether the vault holds the agent's credential, and why
/// not.
class SignInWaited {
  /// Constructor taking both.
  const SignInWaited({required this.stored, this.reason = ''});

  /// Whether the vault holds the agent's credential now. **Only `true` reads as signed in.**
  final bool stored;

  /// Why not (`NOTHING_TO_COLLECT`, `FAILED`, `VAULT_LOCKED`, `TIMED_OUT`, or one this build does not know), verbatim;
  /// empty when stored.
  final String reason;

  /// Reads one from a reply.
  factory SignInWaited.from(contract.AgentSignInWaitAnswer said) =>
      SignInWaited(stored: said.stored, reason: said.reason);
}

/// An agent binary installed on the machine.
class Agent {
  /// Name the binary calls itself by, which is what starting a task takes.
  final String name;

  /// Human-readable name.
  final String label;

  /// The command it runs inside the container.
  final String binary;

  /// The build this agent pins, from `install.version` in its own manifest.
  ///
  /// **Not what the binary says about itself** — nothing executes an agent to ask. The IDL said
  /// otherwise once, which is how this was recorded as a gap when it was the answer.
  final String version;

  /// Where the binary was found.
  final String from;

  /// Hosts this agent needs, on top of the project's own.
  final List<String> allowedDomains;

  /// Hosts this agent declares and is **deliberately not given**.
  ///
  /// A decision, not an omission — and a dropped packet cannot tell the two apart, which is why
  /// it is worth saying out loud wherever the allowed list is shown.
  final List<String> refusedDomains;

  /// What this agent fetches when it is installed into an image.
  ///
  /// Empty is a normal answer: an agent that writes its tool into the image fetches nothing, so
  /// it has a pinned version and no digest at all.
  final List<InstallArtifact> artifacts;

  /// The identity this agent's commits carry, from its own manifest.
  ///
  /// **This is what tells somebody looking at a commit whether an agent or a person wrote it**,
  /// and it is what the pre-push guard on an operator's own checkout matches on. Until it was on
  /// the wire there was nowhere to look that up.
  ///
  /// The field is `commitsAs`, not `gitIdentity` — the second is what an agent's manifest calls
  /// it internally, and reading that name here would have found nothing and drawn a blank.
  final GitIdentity commitsAs;

  /// Whether the agent declares a login of its own, run on the machine by `porelo vault login`.
  final bool canLogIn;

  /// What the agent is started with to log in, inside the login's container. Said, never run here.
  final List<String> loginArguments;

  /// Where the agent documents its login, or empty.
  final String loginDocumentation;

  /// What to run on the machine to log in with it, as arguments, named by the machine; empty when it
  /// cannot log in, and from a Porelo older than the field.
  final List<String> loginCommand;

  /// How its sign-in hands the answer back, from `login.flow` in its definition: [LoginFlow.pasteCode],
  /// [LoginFlow.deviceCode] or [LoginFlow.loopback]; null when the definition names none, when the value
  /// is one this build does not know, and from a Porelo older than the field.
  final LoginFlow? loginFlow;

  /// What the agent finds of itself on the machine, presence only: `SIGNED_IN`, `NOT_SIGNED_IN` or
  /// `CANNOT_SAY`, which **never reads as signed out**; empty from a Porelo older than the field.
  final String found;

  /// The provider it was found signed in to, or empty.
  final String foundProvider;

  /// Where its sign-in was found: `vault` where the Porelo-Vault holds the provider's credential; null where the
  /// agent's own sign-in files on the machine were found, and from a Porelo older than the field.
  final String? foundVia;

  /// Whether it was found signed in through the Porelo-Vault rather than by its own files on the machine.
  bool get signedInThroughTheVault => found == 'SIGNED_IN' && foundVia == 'vault';

  /// The paths found on the machine.
  final List<String> foundPaths;

  /// The reasoning efforts it takes, in its definition's order; empty where it takes none, null from a Porelo older
  /// than the field, where they are not known.
  final List<String>? efforts;

  /// Constructor taking every field.
  const Agent({
    this.efforts,
    this.found = '',
    this.foundProvider = '',
    this.foundVia,
    this.foundPaths = const <String>[],
    this.loginFlow,
    this.canLogIn = false,
    this.loginArguments = const <String>[],
    this.loginDocumentation = '',
    this.loginCommand = const <String>[],
    required this.name,
    required this.label,
    required this.binary,
    required this.version,
    required this.from,
    required this.allowedDomains,
    this.refusedDomains = const <String>[],
    this.artifacts = const <InstallArtifact>[],
    this.commitsAs = const GitIdentity(name: '', email: ''),
  });

  /// This agent once the machine has said, after it was listed, whether its vault holds a sign-in for it: [inTheVault],
  /// or null where it has not said so since.
  ///
  /// **What the agent holds in files of its own stands**: the vault's answer is not about them. Nor does it name a
  /// provider or paths, so those of the list go with the sign-in they were about.
  Agent asTheVaultSays({required bool? inTheVault}) {
    if (inTheVault == null) return this;
    final changes = inTheVault ? found == 'NOT_SIGNED_IN' || found == 'CANNOT_SAY' : signedInThroughTheVault;
    if (!changes) return this;
    return Agent(
      efforts: efforts,
      found: inTheVault ? 'SIGNED_IN' : 'NOT_SIGNED_IN',
      foundVia: inTheVault ? 'vault' : null,
      loginFlow: loginFlow,
      canLogIn: canLogIn,
      loginArguments: loginArguments,
      loginDocumentation: loginDocumentation,
      loginCommand: loginCommand,
      name: name,
      label: label,
      binary: binary,
      version: version,
      from: from,
      allowedDomains: allowedDomains,
      refusedDomains: refusedDomains,
      artifacts: artifacts,
      commitsAs: commitsAs,
    );
  }

  /// Reads one from a reply.
  factory Agent.from(contract.Agent said) => Agent(
    name: said.name,
    label: said.label,
    binary: said.binary,
    version: said.version,
    from: said.from,
    allowedDomains: said.allowedDomains,
    refusedDomains: said.refusedDomains,
    artifacts: said.artifacts.map(InstallArtifact.from).toList(),
    commitsAs: GitIdentity.from(said.commitsAs),
    canLogIn: said.canLogIn,
    loginArguments: said.loginArguments,
    loginDocumentation: said.loginDocumentation,
    loginCommand: said.loginCommand,
    loginFlow: LoginFlow.named(said.loginFlow),
    found: said.found,
    foundProvider: said.foundProvider,
    foundVia: wireOptional(said.foundVia),
    foundPaths: said.foundPaths,
    efforts: said.efforts,
  );
}

/// One model a provider offers a machine, for a start's model.
class OfferedModel {
  /// Constructor taking every field.
  const OfferedModel({required this.id, required this.label, this.efforts});

  /// Reads one from a reply.
  factory OfferedModel.from(contract.Model said) {
    final id = said.id;
    final label = said.label;
    return OfferedModel(id: id, label: label.isEmpty ? id : label, efforts: said.efforts);
  }

  /// The id a start's model takes.
  final String id;

  /// What a person is shown for it; the id where the provider names none.
  final String label;

  /// The efforts the provider says the model takes; null where it does not say.
  final List<String>? efforts;
}

/// The models a provider offers a machine, and which list answered: `provider`, `agent`, or `none` where neither can
/// be asked there, with no models.
typedef OfferedModels = ({List<OfferedModel> models, String from});

/// How an agent's sign-in hands its answer back, as its definition's `login.flow` names it.
enum LoginFlow {
  /// The page shows a code, which is pasted into the terminal.
  pasteCode('paste-code'),

  /// The terminal shows a code, which is confirmed on the provider's device page.
  deviceCode('device-code'),

  /// The page sends the answer back to a port on the machine that started the sign-in.
  loopback('loopback');

  const LoginFlow(this.wire);

  /// The value on the wire.
  final String wire;

  /// The flow [value] names, or null for a missing value or one this build does not know.
  static LoginFlow? named(String? value) => values.where((each) => each.wire == value).firstOrNull;
}

/// Who an agent's commits are attributed to.
class GitIdentity {
  /// Author name on its commits.
  final String name;

  /// Author address on its commits.
  final String email;

  /// Constructor taking both.
  const GitIdentity({required this.name, required this.email});

  /// Reads one from a reply.
  factory GitIdentity.from(contract.GitIdentity said) => GitIdentity(name: said.name, email: said.email);

  /// Whether anything was recorded. False for an agent installed by a Porelo older than the field.
  bool get recorded => name.isNotEmpty || email.isNotEmpty;

  /// How it reads on a commit, which is the form somebody is comparing against.
  String get words => email.isEmpty ? name : '$name <$email>';
}

/// One file an agent fetches when it is installed.
///
/// **There are two states and not three.** Either it carries a `sha256`, or it is `unverified`
/// with a stated `reason` — the daemon's own constructor refuses to build one with neither, so
/// nothing here has to render a blank digest with no explanation.
class InstallArtifact {
  /// Where it is fetched from.
  final String url;

  /// Its digest, lower case and 64 characters, or empty when [unverified].
  final String sha256;

  /// Where it lands in the image, or empty.
  final String target;

  /// Whether it is knowingly fetched without a digest.
  final bool unverified;

  /// Why it is unverified. **Never empty when [unverified]**, by the daemon's own rule.
  final String reason;

  /// Constructor taking every field.
  const InstallArtifact({
    required this.url,
    required this.sha256,
    required this.target,
    required this.unverified,
    required this.reason,
  });

  /// Reads one from a reply.
  factory InstallArtifact.from(contract.InstallArtifact said) => InstallArtifact(
    url: said.url,
    sha256: said.sha256,
    target: said.target,
    unverified: said.unverified,
    reason: said.reason,
  );
}

/// An installed agent binary that is never started, because another copy wins.
///
/// **A list rather than a flag on [Agent].** A shadowed binary is never executed, so it has no
/// `Agent` entry to mark — it is resolved away before anything is listed. The rule is that
/// locations are searched most specific first and the first filename wins.
class ShadowedAgent {
  /// The binary that does not run.
  final String path;

  /// The one that runs instead. Named rather than implied: *"not in use"* on its own leaves
  /// somebody asking where to look.
  final String usedInstead;

  /// Constructor taking both paths.
  const ShadowedAgent({required this.path, required this.usedInstead});

  /// Reads one from a reply.
  factory ShadowedAgent.from(contract.ShadowedAgent said) =>
      ShadowedAgent(path: said.path, usedInstead: said.usedInstead);
}

/// One provider an agent can authenticate against.
class Provider {
  /// As an agent names it, and as `vault put` takes it.
  final String name;

  /// Human-readable name.
  final String label;

  /// Where it authenticates against.
  final String upstream;

  /// The ways of authenticating it supports.
  final List<String> dialects;

  /// Whether the vault holds a credential for it.
  ///
  /// **Meaningless unless [Providers.readable]** — the same trap as the credential list, where a
  /// locked store and an empty one answered alike.
  final bool authenticated;

  /// `api-key`, `oauth`, or empty when none is stored or none was recorded.
  final String credentialType;

  /// The name a credential for this provider is stored under.
  ///
  /// The provider's own name, never an agent's, as the machine says it. The vault keeps the credential as a record that
  /// names the provider, so no plain entry of this name has to be there.
  final String credentialName;

  /// The exact line to run at the machine to store one. **Rendered verbatim.**
  final String storeCommand;

  /// Constructor taking every field.
  const Provider({
    required this.name,
    required this.label,
    required this.upstream,
    required this.dialects,
    required this.authenticated,
    required this.credentialType,
    required this.credentialName,
    required this.storeCommand,
  });

  /// Reads one from a reply.
  factory Provider.from(contract.Provider said) => Provider(
    name: said.name,
    label: said.label,
    upstream: said.upstream,
    dialects: said.dialects,
    authenticated: said.authenticated,
    credentialType: said.credentialType,
    credentialName: said.credentialName,
    storeCommand: said.storeCommand,
  );
}

/// What providers a machine has, and whether the answer can be believed.
class Providers {
  /// Every provider, in the order it came.
  final List<Provider> providers;

  /// Whether the vault could be read.
  ///
  /// **A vault that does not exist is readable and empty.** There is nothing to unlock, and
  /// telling somebody to unlock it is the one instruction that cannot help them.
  final bool readable;

  /// Constructor taking both.
  const Providers({required this.providers, required this.readable});

  /// Reads one from a reply.
  factory Providers.from(contract.ProvidersAnswer said) =>
      Providers(providers: said.providers.map(Provider.from).toList(), readable: said.readable);
}
