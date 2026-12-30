import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/client.dart';

import '../app/commands.dart';
import '../app/connections.dart' show onTheMachine;
import '../app/credential_instances.dart';
import '../app/default_at_forge.dart';
import '../app/fleet_backend.dart';
import '../app/fleet_model.dart';
import '../app/forge_key_check.dart';
import '../app/forge_names.dart';
import '../app/forge_records.dart';
import '../app/forge_uses.dart';
import '../app/vault.dart' show valueMissing;
import '../app/links.dart';
import '../app/lost_contact.dart';
import '../app/machine_functions.dart';
import '../app/machines.dart';
import '../app/session.dart';
import '../app/shown_address.dart';
import '../app/start_sources.dart';
import 'command_menu.dart';
import 'expandable_list_row.dart';
import 'filtered_list_section.dart';
import 'page_explanation.dart';
import 'start_parts.dart' show MoreOrAgain;
import 'start_sources_view.dart' show forgeShown, nameShown;
import 'tokens.dart';
import 'unlock_terminal.dart';

/// What connecting a forge makes available.
const _connectingAForge =
    'Connect GitHub or Forgejo, and:\n'
    '• you pick a repository from a list in New work instead of typing its address,\n'
    '• your tasks can work on the private repositories your account can reach,\n'
    '• tasks can open pull requests where the project allows it. You approve and merge at the forge.';

/// The machine whose vault keeps the person's accounts of the forges it reaches.
@immutable
class ForgeTokenVault {
  /// Constructor taking the machine, whether it answers and the terminal opener, a stand-in in tests.
  const ForgeTokenVault({required this.machine, required this.answers, this.backend, this.open, this.afterStore});

  /// Reads the machine's credentials again once the terminal a token was stored in closed.
  final Future<void> Function()? afterStore;

  /// The machine.
  final Machine machine;

  /// Whether its daemon answers.
  final bool answers;

  /// Its daemon, which names the forge's instance there; null where it does not answer.
  final FleetBackend? backend;

  /// Opens the terminal the token is typed in.
  final OpenTerminal? open;
}

/// The accounts [held] on [machine], by name and source, and whether each is there now.
String heldAccountsWords(List<CredentialRecord> held, String machine, {required bool vaultOpen}) =>
    'held on $machine: ${[for (final each in held) '${saidShown(each.id)}, ${each.kindWords} for ${saidShown(each.accountWords)} ${saidShown(each.sourceWords)}${valueMissing(each, vaultOpen: vaultOpen) ? ' (not there now)' : ''}'].join('; ')}';

/// Every forge the watched machines' adapters serve, joined with those the accounts of the machine shown name.
class ForgesPage extends StatelessWidget {
  /// Creates the forge list with a separate page for each entry.
  const ForgesPage({
    required this.kept,
    required this.watched,
    required this.shown,
    required this.held,
    required this.vaultOpen,
    required this.onOpen,
    required this.vaultOf,
    required this.onConnect,
    this.whyNoAccounts,
    this.whyNoMachine,
    this.onReadAccounts,
    this.keyCheck,
    this.organizationForge = '',
    super.key,
  });

  /// What each watched machine's adapters serve, read for this page.
  final ForgeRecords kept;

  /// The watched machines by name, in the order they are listed: each is named here, read or not.
  final List<String> watched;

  /// The machine shown, by name.
  final String shown;

  /// The credentials [shown] holds, each by id and source and never with a value; null while they were not read.
  final List<CredentialRecord>? held;

  /// Whether the vault of [shown] was open when [held] was read: a shut one says of no value whether it is there.
  final bool vaultOpen;

  /// Why [held] was not read, in words, where that is known.
  final String? whyNoAccounts;

  /// Why there is no machine a forge could be connected on, or null where [shown] is one.
  final String? whyNoMachine;

  /// Reads [held] again.
  final VoidCallback? onReadAccounts;

  /// Opens the repositories of a forge on the machine named.
  final void Function(CentralForge forge, String machine) onOpen;

  /// Where an account of a forge is stored on the machine named, absent where that one is not watched.
  final ForgeTokenVault? Function(String machine) vaultOf;

  /// Connects a forge on the machine shown: the one at an address, its adapter chosen by name, or any where it is null.
  final Future<void> Function({String? address, String? machine}) onConnect;

  /// Whether the person's key is listed on their central forge account, absent until supplied.
  final ForgeKeyCheck? keyCheck;

  /// The Porelo organization's forge, by host; empty where no organization was read.
  final String organizationForge;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: kept,
    builder: (context, _) {
      final forges = centralForges(kept.kept, watched, held ?? const <CredentialRecord>[], on: shown);
      final names = forgeNamesFrom(
        instances: [
          for (final forge in forges)
            for (final each in forge.on) each.forge.instance,
        ],
        records: held ?? const <CredentialRecord>[],
      );
      final notRead = <(String, KeptForges?)>[
        for (final name in watched)
          if (kept.kept[name] case final standing when standing?.standing != KeptStanding.read) (name, standing),
      ];
      final whyNoConnect = _whyNoConnect();
      final empty = held == null
          ? 'No project names a forge, and the accounts on $shown were not read.'
          : 'No project names a forge, and $shown holds no account of one.';
      return ListView(
        key: const Key('forges-page'),
        padding: const EdgeInsets.all(Space.normal),
        children: [
          FilteredListSection(
            title: 'Central forges',
            titleInAppBar: true,
            beforeRows: [
              if (whyNoAccounts case final why?) Text(saidShown(why), key: const Key('forges-no-accounts')),
              if (keyCheck case final check?) ForgeKeyRow(check: check),
              if (forges.any((each) => each.held.isNotEmpty))
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: Space.small),
                  child: Text(
                    usesExplained,
                    key: const Key('uses-explained'),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
            ],
            leaf: true,
            emptyWords: '$empty\n\n$_connectingAForge',
            subtitle: [
              // A count of none says so only where everything was read.
              if (forges.isNotEmpty || notRead.isEmpty && held != null) counted(forges.length, 'forge', 'forges'),
              if (notRead.isNotEmpty) '${counted(notRead.length, 'machine', 'machines')} not read',
              if (held == null) 'accounts on $shown not read',
            ].join(' · '),
            onRetry: () {
              kept.askAgain();
              onReadAccounts?.call();
            },
            storageId: 'forges',
            greyWords: [if (whyNoConnect != null) 'Connect a forge: $whyNoConnect'],
            actions: [
              FilledButton.icon(
                key: const Key('forge-add'),
                onPressed: whyNoConnect == null ? () => unawaited(onConnect()) : null,
                icon: const Icon(Icons.add),
                label: const Text('Connect a forge…'),
              ),
            ],
            rows: [
              for (final forge in forges)
                (
                  words: '${forge.host} ${forge.on.map((each) => each.words).join(' ')} ${_accountWords(forge)}',
                  child: _row(context, forge, forgeShown(forge.host, names)),
                ),
              for (final (name, standing) in notRead)
                (
                  words: '$name ${standing?.words ?? ''}',
                  child: ItemListRow(
                    key: ValueKey('forges-row machine $name'),
                    bodyKey: ValueKey('machine-forges $name'),
                    title: name,
                    state: switch (standing?.standing) {
                      KeptStanding.unreadable => 'not readable',
                      KeptStanding.older => 'cannot list its adapters',
                      _ when !(vaultOf(name)?.answers ?? true) => 'not answering',
                      _ => 'not read yet',
                    },
                    subtitle: switch (standing?.standing) {
                      KeptStanding.unreadable => standing!.words ?? '$name refused to list its adapters.',
                      KeptStanding.older => '$name cannot list its adapters: its Porelo is older.',
                      KeptStanding.notReached => standing!.words ?? '$name was not reached yet.',
                      _ => 'The forges $name serves were not read yet.',
                    },
                    subtitleMaxLines: null,
                    leading: const Icon(Icons.dns_outlined),
                    onOpen: null,
                    menu: const SizedBox.shrink(),
                  ),
                ),
            ],
          ),
        ],
      );
    },
  );

  Widget _row(BuildContext context, CentralForge forge, String name) {
    final machine = forge.machineFor(shown);
    // Known only of the machine shown: another one's accounts are its own to say, once its page asks it.
    final none = machine == shown && held != null && forge.held.isEmpty;
    return _ForgeEntry(
      vaultOpen: vaultOpen,
      key: ValueKey('forges-row ${forge.host}'),
      forge: forge,
      name: name,
      adapters: kept.kept[machine]?.adapters ?? const <AdapterInfo>[],
      state: none
          ? 'no account'
          : forge.held.isEmpty
          ? 'account not read'
          : vaultOf(machine)?.answers ?? true
          ? 'on $machine'
          : 'as last read',
      more: [
        saidShown(forge.host),
        if (forge.on.isNotEmpty) 'kept by ${forge.on.map((each) => saidShown(each.words)).join('; ')}',
        if (organizationForge.isNotEmpty && forgeHostOf(organizationForge) == forge.host)
          "your Porelo organization's forge",
      ].join(' · '),
      accounts: forge.held.isEmpty ? _accountWords(forge) : null,
      onOpen: none ? null : () => onOpen(forge, machine),
      menu: forgeMenu(
        context,
        host: forge.host,
        name: name,
        address: forge.address,
        vault: vaultOf(machine),
        open: none ? null : () => onOpen(forge, machine),
        chooseAdapter: () => onConnect(address: forge.address, machine: machine),
      ),
    );
  }

  String _accountWords(CentralForge forge) {
    final machine = forge.machineFor(shown);
    if (forge.held.isNotEmpty) return heldAccountsWords(forge.held, shown, vaultOpen: vaultOpen);
    if (machine != shown || held == null) return 'accounts on $machine not read here';
    return 'no account on $shown yet: sign in from its menu';
  }

  /// Why no forge can be connected on the machine shown, or null where one can.
  String? _whyNoConnect() {
    if (whyNoMachine case final why?) return why;
    final vault = vaultOf(shown);
    if (vault == null || !vault.answers) return '$shown does not answer.';
    if (!offeredBy(vault.backend, PoreloFunction.vault)) return 'the Porelo on $shown keeps no credentials.';
    return null;
  }
}

/// What can be done with the forge at [host], shown as [name] and named [address] by a machine: opened, and signed in to on [vault]'s
/// machine. [chooseAdapter] asks for its adapter by name where that machine finds two for the address.
Widget forgeMenu(
  BuildContext context, {
  required String host,
  required String name,
  required String address,
  required ForgeTokenVault? vault,
  required Future<void> Function() chooseAdapter,
  VoidCallback? open,
  VoidCallback? onStored,
}) {
  final commands = <Command>[
    if (open != null) listOpenCommand(label: 'Open the forge', home: Home.forgeRow, open: open),
    if (offeredBy(vault?.backend, PoreloFunction.vault))
      Command(
        id: 'forge.storeToken',
        label: vault == null ? 'Sign in…' : 'Sign in on ${vault.machine.name}…',
        group: 'Forges',
        home: Home.forgeRow,
        unavailable: _whyNoTokenStored(vault),
        run: () => unawaited(() async {
          if (await _signIn(context, name, address, vault, chooseAdapter)) onStored?.call();
        }()),
      ),
  ];
  if (commands.isEmpty) return const SizedBox.shrink();
  return CommandMenu(key: ValueKey('forges-menu $host'), commands: commands, tooltip: 'What can be done with $name');
}

/// The command that stores the person's token for [instance] on [machine], typed at Porelo's prompt there; under [own],
/// their record of that instance, where there is one, else under a name none of [records] has.
List<String>? _storeTokenCommand(
  CredentialInstance instance,
  Machine machine,
  String? own,
  List<CredentialRecord> records,
) => onTheMachine(machine, storeTokenCommand(instance, id: own, records: records), terminal: true);

String? _whyNoTokenStored(ForgeTokenVault? vault) {
  if (vault == null) return 'The machine is not watched here.';
  if (!vault.answers || vault.backend == null) return '${vault.machine.name} does not answer.';
  if (onTheMachine(vault.machine, const <String>['porelo'], terminal: true) == null) {
    return 'No terminal can be opened on ${vault.machine.name} from here.';
  }
  return null;
}

/// Signs the person in at [forge] on [vault]'s machine, or has them type a token at Porelo's prompt there, as their
/// credential of the forge's instance: never in a form of this interface. Answers whether a terminal was opened for it.
Future<bool> _signIn(
  BuildContext context,
  String forge,
  String address,
  ForgeTokenVault? vault,
  Future<void> Function() chooseAdapter,
) async {
  if (vault == null || _whyNoTokenStored(vault) != null) return false;
  final backend = vault.backend!;
  final name = vault.machine.name;
  final messenger = ScaffoldMessenger.maybeOf(context);
  bool say(String words) {
    messenger?.showSnackBar(SnackBar(content: Text(saidShown(words))));
    return false;
  }

  final InstanceAnswer mapped;
  try {
    // A token: an ssh key also serves git, but the forge's list takes only a token.
    mapped = await instanceOf(backend, address, kind: 'token');
  } on Exception catch (ex) {
    return say('$name could not be asked: $ex');
  }
  final checked = mapped.checked;
  // Porelo's own git answers where no single forge adapter does, and a token kept there reads no repository list.
  if (checked.outcome == 'INSTANCE_AMBIGUOUS' || checked.instance?.adapter == 'git') {
    if (context.mounted) await chooseAdapter();
    return false;
  }
  if (checked.outcome == 'COLLIDES') {
    return say(
      'Two credentials on $name answer for $forge equally: ${checked.collidesWith.join(' and ')}. Forget one of them '
      'under Credentials first.',
    );
  }
  final instance = mapped.instance;
  if (instance == null) return say(mapped.problem ?? 'No instance is known for $forge.');
  final own = switch (checked.record) {
    final record?
        when record.holder.kind == 'PERSON' &&
            record.exception == null &&
            record.instance == instance &&
            instance.path.isEmpty =>
      record.id,
    _ => null,
  };
  var readiness = SignInReadiness.notServed;
  try {
    readiness = signInReadiness(await backend.adapters(), instance);
  } on FeatureNotSupported {
    // A machine that cannot list its adapters offers no sign-in; the token is pasted, as there.
  } on Exception catch (ex) {
    return say('$name could not say how to sign in: $ex');
  }
  if (!context.mounted) return false;
  final signIn = switch (readiness) {
    SignInReadiness.ready => true,
    SignInReadiness.unknown => await askSignInOrPaste(context, forge),
    SignInReadiness.noClientId || SignInReadiness.notServed => false,
  };
  if (signIn == null || !context.mounted) return false;
  if (signIn) {
    await _signInOnTheMachine(context, forge, instance, vault, own);
  } else {
    final List<CredentialRecord> records;
    try {
      records = (await backend.credentials()).records;
    } on Exception catch (ex) {
      return say('$name could not say what it holds: $ex');
    }
    if (!context.mounted) return false;
    final command = _storeTokenCommand(instance, vault.machine, own, records);
    if (command == null) return false;
    await runInATerminal(
      context,
      title: 'Store the token of $forge on $name',
      explanation:
          '${readiness == SignInReadiness.noClientId ? 'No client id is entered for $forge, so its sign-in '
                    'cannot run until its administrator enters one. ' : ''}'
          'Enter your own forge token at Porelo’s prompt in this terminal. It goes straight to the vault on '
          '$name, for its repositories and for Git transfers, and never through this program.',
      machine: vault.machine,
      command: command,
      open: vault.open,
    );
  }
  await vault.afterStore?.call();
  return true;
}

/// Asks whether to sign in at [forge] or paste a token, where the machine cannot say yet whether the forge's sign-in
/// has its client there: true to sign in, false to paste, null where the person left it.
Future<bool?> askSignInOrPaste(BuildContext context, String forge) => showDialog<bool>(
  context: context,
  builder: (dialog) => AlertDialog(
    key: const Key('forge-sign-in-or-paste'),
    title: Text('Store a credential for $forge'),
    content: const Text(
      'Signing in needs no token: the forge shows an address and a code, and you confirm in your browser. '
      'It works where the forge has a client for Porelo; otherwise, paste a token you made at the forge.',
    ),
    actions: <Widget>[
      TextButton(onPressed: () => Navigator.pop(dialog), child: const Text('Cancel')),
      TextButton(
        key: const Key('forge-paste-instead'),
        onPressed: () => Navigator.pop(dialog, false),
        child: const Text('Paste a token'),
      ),
      FilledButton(
        key: const Key('forge-sign-in'),
        onPressed: () => Navigator.pop(dialog, true),
        child: Text('Sign in to $forge'),
      ),
    ],
  ),
);

/// Signs the person in at [instance] on [vault]'s machine, in a terminal there: the forge's address and code
/// show there, the person confirms in the browser, and Porelo stores what the forge grants, under [own] where they
/// have a record of it already. No token passes here.
Future<void> _signInOnTheMachine(
  BuildContext context,
  String forge,
  CredentialInstance instance,
  ForgeTokenVault vault,
  String? own,
) async {
  final command = onTheMachine(vault.machine, forgeSignInCommand(instance, id: own), terminal: true);
  final backend = vault.backend;
  if (command == null || backend == null) return;
  final messenger = ScaffoldMessenger.maybeOf(context);
  void say(String words) => messenger?.showSnackBar(SnackBar(content: Text(saidShown(words))));
  // The ids before it tell the record the sign-in made from one that was there; without them nothing is named.
  final Set<String> before;
  try {
    before = <String>{for (final each in (await backend.credentials()).records) each.id};
  } on Exception catch (ex) {
    return say('${vault.machine.name} could not list its credentials: $ex');
  }
  if (!context.mounted) return;
  final end = await runInATerminal(
    context,
    title: 'Sign in to $forge on ${vault.machine.name}',
    explanation:
        'Follow the address the terminal shows and confirm there, in your browser. ${vault.machine.name} stores '
        'what $forge grants as your credential; no token is typed, and none passes through this program.',
    machine: vault.machine,
    command: command,
    open: vault.open,
    forwardsALoginReply: true,
  );
  if (!context.mounted) return;
  if (end.code != 0) {
    if (end.started) say('The sign-in to $forge ended without a credential, so nothing was stored.');
    return;
  }
  String said;
  try {
    said =
        signedInWords((await backend.credentials()).records, instance, before: before, id: own) ??
        '${vault.machine.name} names no new credential of yours for $forge.';
  } on Exception catch (ex) {
    said = '${vault.machine.name} could not say what the sign-in stored: $ex';
  }
  if (context.mounted) say(said);
}

/// The repositories the person's accounts on one machine reach at one forge.
class ForgePage extends StatefulWidget {
  /// Creates the page of the forge at [host], which reads and acts on [machine] alone.
  const ForgePage({
    required this.host,
    required this.address,
    required this.machineName,
    required this.machine,
    required this.vault,
    required this.usedOn,
    required this.inDefault,
    required this.chooseAdapter,
    this.accounts = '',
    this.fleet,
    this.onStartWork,
    this.onOpenProject,
    this.onDefaultChanged,
    this.onChangesWaiting,
    this.onBack,
    super.key,
  });

  /// What tells the forge from another, as [forgeHostOf] reads it.
  final String host;

  /// The forge's address, as a machine spells it.
  final String address;

  /// The machine the page reads and acts on, by name.
  final String machineName;

  /// That machine; null while it is not reached, and then no repository is shown.
  final FleetBackend? machine;

  /// Where an account of the forge is stored on that machine, absent where it is not watched.
  final ForgeTokenVault? vault;

  /// The machines working on a repository.
  final List<String> Function(ReachedRepository repository) usedOn;

  /// Whether a repository is worked on in the Default project on this machine.
  final bool Function(ReachedRepository repository) inDefault;

  /// Asks for the forge's adapter by name.
  final Future<void> Function() chooseAdapter;

  /// The accounts that machine holds of the forge, in words; empty where they are not known.
  final String accounts;

  /// What the machine offers; null where it is not watched.
  final FleetModel? fleet;

  /// Starts work in the Default project once the machine confirmed the repository there.
  final Future<void> Function(String repository)? onStartWork;

  /// Opens a repository's project.
  final void Function(ReachedRepository repository)? onOpenProject;

  /// Refreshes the daemon after its default repositories change.
  final VoidCallback? onDefaultChanged;

  /// Shows the changes waiting in a repository at this machine.
  final Future<void> Function(ReachedRepository repository)? onChangesWaiting;

  /// Returns to the containing list.
  final VoidCallback? onBack;

  @override
  State<ForgePage> createState() => _ForgePageState();
}

class _ForgePageState extends State<ForgePage> {
  String? _said;

  /// The forges' names as last read, so that the page keeps its title once contact is lost.
  Map<String, String> _names = const <String, String>{};

  /// What the machine was asked; another connection to it is asked anew.
  StartSources? _sources;

  @override
  void initState() {
    super.initState();
    _begin();
  }

  @override
  void didUpdateWidget(ForgePage old) {
    super.didUpdateWidget(old);
    if (!identical(old.machine, widget.machine) || old.host != widget.host) _begin();
  }

  @override
  void dispose() {
    _sources?.dispose();
    super.dispose();
  }

  void _begin() {
    _sources?.dispose();
    final sources = _sources = switch (widget.machine) {
      final machine? => StartSources(machine),
      null => null,
    };
    if (sources == null) return;
    // Not while this frame is built: what the list says first would mark the page built now as changed.
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_read(sources)));
  }

  /// Reads the machine's list to its end, since it holds every forge's rows and this forge's may come last.
  Future<void> _read(StartSources sources, {bool afresh = false}) async {
    bool current() => mounted && identical(sources, _sources);
    if (!current()) return;
    unawaited(sources.readTheForgeNames());
    final reached = sources.reached;
    await reached.read(afresh: afresh);
    while (current() && reached.more && reached.problem == null) {
      final before = reached.rows.length;
      await reached.readOn();
      if (reached.rows.length == before) return;
    }
  }

  void _again() {
    if (_sources case final sources?) unawaited(_read(sources, afresh: true));
  }

  @override
  Widget build(BuildContext context) {
    final sources = _sources;
    return sources == null
        ? _page(context, null)
        : ListenableBuilder(
            listenable: Listenable.merge(<Listenable>[sources.reached, sources.forgeNames]),
            builder: (context, _) => _page(context, sources.reached),
          );
  }

  Widget _page(BuildContext context, SearchedRows<ForgeListing, ReachedRepository>? reached) {
    final machine = widget.machineName;
    if (_sources?.forgeNames.value case final read? when read.isNotEmpty) _names = read;
    final name = forgeShown(widget.host, _names);
    final seen = <String>{};
    final rows = <ReachedRepository>[
      for (final each in reached?.rows ?? const <ReachedRepository>[])
        // Two accounts of one forge may both reach it.
        if (forgeHostOf(each.instance) == widget.host && seen.add(each.fullName)) each,
    ];
    final refused = <ForgeRefusal>[
      for (final each in reached?.answer?.refused ?? const <ForgeRefusal>[])
        if (each.instance.isEmpty || forgeHostOf(each.instance) == widget.host) each,
    ];
    final whole = reached != null && reached.answer != null && !reached.more && reached.problem == null;
    final rest = whole && refused.isEmpty ? '' : ', the rest not read';
    return ListView(
      key: ValueKey('forge-page ${widget.host}'),
      padding: const EdgeInsets.all(Space.normal),
      children: [
        FilteredListSection(
          key: ValueKey('forge-repositories ${widget.host}'),
          title: name,
          read: reached?.answer != null,
          emptyWords: whole && refused.isEmpty
              ? 'This forge serves no repository to the accounts kept on $machine.'
              : refused.isNotEmpty
              ? 'No repository could be listed.'
              : 'None of its repositories was found yet; the list was not read to its end.',
          searchHint: 'Filter repositories',
          onRetry: reached == null ? null : _again,
          titleKey: const Key('forge-title'),
          beforeRows: [
            Text(
              [saidShown(widget.host), 'on $machine', if (widget.accounts.isNotEmpty) widget.accounts].join(' · '),
              key: const Key('forge-account'),
            ),
            Text(
              "Whether tasks trust this forge's comments is each project's choice, in its project file; "
              'Central forges says what each machine reads.',
              key: const Key('forge-comments'),
            ),
            for (final (at, each) in refused.indexed)
              Text(
                forgeRefusalWords(each),
                key: ValueKey('forge-refused $at'),
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            if (_said case final said?) Text(saidShown(said), key: const Key('forge-said')),
          ],
          leaf: true,
          path: [(label: 'Central forges', go: widget.onBack)],
          subtitle: rows.isEmpty && rest.isNotEmpty
              ? 'not read to its end'
              : '${counted(rows.length, 'repository', 'repositories')}$rest',
          busy: reached?.asking ?? false,
          problem: reached == null
              ? '$machine is not reached, so none of the repositories it reaches here is shown.'
              : reached.answer == null
              ? reached.problem
              : null,
          actions: [
            forgeMenu(
              context,
              host: widget.host,
              name: name,
              address: widget.address,
              vault: widget.vault,
              chooseAdapter: widget.chooseAdapter,
              onStored: _again,
            ),
          ],
          storageId: 'forge-repositories ${widget.host}',
          collapsible: true,
          rows: [for (final repository in rows) (words: repository.fullName, child: _row(repository))],
          afterRows: [
            if (reached != null && reached.answer != null) MoreOrAgain(anew: false, list: reached, id: 'forge-list'),
          ],
        ),
      ],
    );
  }

  Widget _row(ReachedRepository repository) {
    final name = repository.fullName;
    final shown = nameShown(name);
    final on = widget.usedOn(repository);
    final right = switch (repository.push) {
      true => 'can push',
      false => 'read access',
      null => 'right to push not said',
    };
    final page = _pageOf(repository);
    void open() => unawaited(openLink(page!));
    return ItemListRow(
      key: ValueKey('forge-repository $name'),
      bodyKey: ValueKey('repository $name'),
      title: shown,
      state: on.isNotEmpty ? 'on the machine' : right,
      subtitle: [
        if (on.isNotEmpty) ...['a project on ${on.join(', ')}', right],
        if (repository.private) 'private' else 'public',
      ].join(' · '),
      leading: Icon(repository.private ? Icons.lock_outline : Icons.public),
      onOpen: on.isNotEmpty && widget.onOpenProject != null
          ? () => widget.onOpenProject!(repository)
          : page == null
          ? null
          : open,
      menu: CommandMenu(
        key: ValueKey('forge-repository-menu $name'),
        tooltip: 'What can be done with $shown',
        commands: [
          if (on.isNotEmpty)
            Command(
              id: 'repository.project',
              label: 'Open the project',
              group: 'Forges',
              home: Home.forgeRow,
              unavailable: widget.onOpenProject == null ? 'The project is not watched in this window.' : null,
              run: () => widget.onOpenProject?.call(repository),
            ),
          Command(
            id: 'repository.open',
            label: 'Open it at the forge',
            group: 'Forges',
            home: Home.forgeRow,
            unavailable: page == null ? 'The forge named no page of its own for it.' : null,
            run: open,
          ),
          Command(
            id: 'repository.default',
            label: 'Work on it in the Default project',
            group: 'Forges',
            home: Home.forgeRow,
            run: () => unawaited(_workOnIt(repository)),
          ),
          if (widget.inDefault(repository))
            Command(
              id: 'repository.defaultRemove',
              label: 'Stop working on it in the Default project',
              group: 'Forges',
              home: Home.forgeRow,
              run: () => unawaited(_stopWorkingOnIt(repository)),
            ),
          Command(
            id: 'repository.tools',
            label: 'Changes waiting…',
            group: 'Forges',
            home: Home.forgeRow,
            unavailable: widget.onChangesWaiting == null ? 'This needs a connected machine.' : null,
            run: () => unawaited(widget.onChangesWaiting?.call(repository)),
          ),
        ].servedBy(widget.fleet),
      ),
    );
  }

  /// The repository's page at this forge; null where its address leads anywhere else.
  Uri? _pageOf(ReachedRepository repository) {
    final uri = Uri.tryParse(repository.https);
    if (uri == null || uri.userInfo.isNotEmpty || forgeHostOf(repository.https) != widget.host) return null;
    if (uri.scheme != 'https' && uri.scheme != 'http') return null;
    return Uri(
      scheme: uri.scheme,
      host: uri.host,
      port: uri.hasPort ? uri.port : null,
      path: uri.path.replaceFirst(RegExp(r'\.git$'), ''),
    );
  }

  Future<void> _workOnIt(ReachedRepository repository) async {
    DefaultRepository? entered;
    final done = await _asked((there) async => entered = await there.add(repository));
    if (done && mounted && entered != null) await widget.onStartWork?.call(entered!.name);
  }

  Future<void> _stopWorkingOnIt(ReachedRepository repository) async {
    String? said;
    if (await _asked((there) async => said = await there.remove(repository)) && mounted) setState(() => _said = said);
  }

  /// Does [act] on the machine's Default project; says why where it was refused, and answers whether it was done.
  Future<bool> _asked(Future<void> Function(DefaultAtForge there) act) async {
    final machine = widget.machine;
    final name = widget.machineName;
    if (machine == null) return false;
    String? why;
    try {
      await act(DefaultAtForge(machine, machineName: name));
    } on DaemonRefusal catch (refused) {
      why = '$name refused it: ${refused.parameters['message'] ?? refused.name}.';
    } on FeatureNotSupported {
      why = '$name runs a Porelo with no default project yet. Update Porelo there.';
    } on Disconnected catch (lost) {
      why = lostContact(lost, name);
    }
    if (!mounted) return false;
    setState(() => _said = why);
    widget.onDefaultChanged?.call();
    return why == null;
  }
}

/// Whether the person's key is listed on their central forge account; only a listed key on a good card reads as good.
class ForgeKeyRow extends StatefulWidget {
  /// Reads [check] once shown, and again from the row's menu.
  const ForgeKeyRow({required this.check, super.key});

  /// Core's identity read, reduced to the forge's key check.
  final ForgeKeyCheck check;

  @override
  State<ForgeKeyRow> createState() => _ForgeKeyRowState();
}

class _ForgeKeyRowState extends State<ForgeKeyRow> {
  ForgeKeyReading? _reading;
  bool _busy = true;

  @override
  void initState() {
    super.initState();
    unawaited(_read());
  }

  void _again() {
    setState(() => _busy = true);
    unawaited(_read());
  }

  Future<void> _read() async {
    final reading = await widget.check.read();
    if (!mounted) return;
    setState(() {
      _reading = reading;
      _busy = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final reading = _reading;
    final forge = reading is ForgeKeyAnswered ? reading.forge : null;
    final words = switch (reading) {
      null => 'Checking whether your key is listed on your forge account…',
      ForgeKeyNoIdentity(:final words) => '$words Create your identity in Settings.',
      ForgeKeyUnavailable(:final words) => 'Whether your key is listed is not known. $words',
      ForgeKeyAnswered(forge: null, :final cardProblem) =>
        '${cardProblem == null ? '' : '$cardProblem '}No forge is known yet: no Porelo organization has been read here.',
      ForgeKeyAnswered(forge: final forge?, :final cardProblem) =>
        '${cardProblem == null ? '' : '$cardProblem '}'
            '${switch (forge.listed) {
              ForgeKeyListed.listed => 'Your key is listed on ${forge.login}\'s forge account.',
              ForgeKeyListed.notListed => 'Your key is not listed on ${forge.login}\'s forge account. Add it there.',
              ForgeKeyListed.unknown => 'Whether your key is listed on ${forge.login}\'s forge account could not be asked.',
            }}',
    };
    final good = reading?.good ?? false;
    return ItemListRow(
      key: const Key('forge-key-check'),
      title: 'My key on the forge',
      state: _busy || reading is! ForgeKeyAnswered
          ? 'not read'
          : good
          ? 'OK'
          : 'Needs you',
      subtitle: words,
      leading: good
          ? const Icon(Icons.check_circle_outline, key: Key('forge-key-listed'))
          : const Icon(Icons.key_outlined, key: Key('forge-key-not-good')),
      onOpen: null,
      menu: CommandMenu(
        key: const Key('forge-key-menu'),
        tooltip: 'My key on the forge',
        commands: [
          if (forge == null || forge.accountUrl != null)
            Command(
              id: 'forge.keyAdd',
              label: 'Add my key on the forge…',
              group: 'Forges',
              home: Home.forgeRow,
              run: () => unawaited(openLink(forge!.accountUrl!)),
              unavailable: forge == null ? 'No forge is known yet.' : null,
            ),
          if (forge == null || forge.keysUrl != null)
            Command(
              id: 'forge.keyList',
              label: 'See the keys the forge lists',
              group: 'Forges',
              home: Home.forgeRow,
              run: () => unawaited(openLink(forge!.keysUrl!)),
              unavailable: forge == null ? 'No forge is known yet.' : null,
            ),
          Command(
            id: 'forge.keyCheck',
            label: 'Check again',
            group: 'Forges',
            home: Home.forgeRow,
            run: _again,
            unavailable: _busy ? 'Still checking.' : null,
          ),
        ],
      ),
    );
  }
}

/// One forge: its head, and a row for each key and token held for it with what its kind can be used for there.
class _ForgeEntry extends StatelessWidget {
  const _ForgeEntry({
    required this.forge,
    required this.name,
    required this.adapters,
    required this.state,
    required this.more,
    required this.accounts,
    required this.vaultOpen,
    required this.onOpen,
    required this.menu,
    super.key,
  });

  final CentralForge forge;
  final String name;
  final List<AdapterInfo> adapters;
  final String state;

  /// What the head leaves out: which machines keep it, how its comments are read and whether it is the organization's.
  final String more;

  /// Why no row stands here, or null where one does.
  final String? accounts;

  /// Whether the vault was open when the credentials were read.
  final bool vaultOpen;
  final VoidCallback? onOpen;
  final Widget menu;

  /// The narrowest an entry shows its table.
  static const _table = 640.0;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final quiet = text.bodySmall?.copyWith(color: scheme.onSurfaceVariant);
    final offers = forgeOffers(
      forge.host,
      named: [for (final each in forge.on) each.forge.adapter, for (final each in forge.held) each.instance.adapter],
      adapters: adapters,
    );
    final unknown = offers.values.any((each) => each == null);
    final offered = [
      for (final (service, head) in forgeServices)
        if (offers[service] ?? false) head.toLowerCase(),
    ];
    final missing = [
      for (final (service, head) in forgeServices)
        if (offers[service] == false) head.toLowerCase(),
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= _table;
        final address = Text(saidShown(forge.host), style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant));
        final chip = StateChip(state);
        return Padding(
          padding: EdgeInsets.fromLTRB(wide ? Space.wide : Space.normal, Space.small, Space.small, Space.normal),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              InkWell(
                key: ValueKey('forge ${forge.host}'),
                onTap: onOpen,
                child: Row(
                  crossAxisAlignment: wide ? CrossAxisAlignment.center : CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: EdgeInsets.only(top: wide ? 0 : Space.small),
                      child: const Icon(Icons.hub_outlined),
                    ),
                    const SizedBox(width: Space.normal),
                    Expanded(
                      child: Tooltip(
                        message: more,
                        child: wide
                            ? Row(
                                children: [
                                  Text(name, style: text.titleMedium),
                                  if (name != forge.host) ...[
                                    const SizedBox(width: Space.normal),
                                    Flexible(child: address),
                                  ],
                                ],
                              )
                            : Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(name, style: text.titleMedium),
                                  if (name != forge.host) address,
                                  chip,
                                ],
                              ),
                      ),
                    ),
                    if (wide) chip,
                    menu,
                  ],
                ),
              ),
              if (accounts case final why?) ...[
                Text('${why[0].toUpperCase()}${why.substring(1)}.', style: text.bodyMedium),
                Padding(
                  padding: const EdgeInsets.only(top: Space.small),
                  child: Text('Offered here: ${offered.join(', ')}', style: quiet),
                ),
              ] else if (wide)
                _wide(context, offers, quiet)
              else
                for (final each in forge.held) _narrow(context, each, quiet),
              if ((!wide || accounts != null) && missing.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: Space.small),
                  child: Text('Not offered here: ${missing.join(', ')}', style: quiet),
                ),
              if (unknown)
                Padding(
                  padding: const EdgeInsets.only(top: Space.small),
                  child: Text('What else it offers is not known: no adapter on this machine serves it.', style: quiet),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _mark(CredentialRecord each) =>
      Icon(each.kind == 'ssh-key' ? Icons.key_outlined : Icons.password_outlined, size: Sizes.rowIcon);

  /// Where the value lies, in a word or two.
  String _liesIn(CredentialRecord each) => switch (each.source) {
    'VAULT' => 'vault',
    'FILE' => 'file',
    'AGENT' => 'ssh agent',
    'ENVIRONMENT' => 'variable',
    final other => other.toLowerCase(),
  };

  Widget _place(BuildContext context, CredentialRecord each, TextStyle? quiet) =>
      valueMissing(each, vaultOpen: vaultOpen)
      ? Text('${_liesIn(each)}, missing', style: quiet?.copyWith(color: Theme.of(context).colorScheme.error))
      : Text(_liesIn(each), style: quiet);

  Widget _wide(BuildContext context, Map<String, bool?> offers, TextStyle? quiet) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final head = text.labelMedium?.copyWith(color: scheme.onSurfaceVariant, fontWeight: FontWeight.w600);
    const services = forgeServices;
    Widget cell(Widget child, {bool middle = false}) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: Space.small, vertical: Space.small),
      child: middle ? Center(child: child) : child,
    );
    return Table(
      defaultVerticalAlignment: TableCellVerticalAlignment.middle,
      columnWidths: {
        0: const FlexColumnWidth(2.8),
        1: const FlexColumnWidth(1.8),
        for (final (at, (service, _)) in services.indexed) at + 2: FlexColumnWidth(service == 'review' ? 1.4 : 1),
        services.length + 2: const FlexColumnWidth(1.1),
      },
      children: [
        TableRow(
          children: [
            cell(Text('Key', style: head)),
            cell(Text('For', style: head)),
            for (final (service, title) in services)
              cell(
                Column(
                  children: [
                    if (offers[service] != null) Text(title, style: head, textAlign: TextAlign.center),
                    if (offers[service] == false) Text('not offered', style: quiet, textAlign: TextAlign.center),
                  ],
                ),
                middle: true,
              ),
            cell(Text('Lies in', style: head)),
          ],
        ),
        for (final each in forge.held)
          TableRow(
            key: ValueKey('forge-credential ${each.id}'),
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: scheme.outlineVariant)),
            ),
            children: [
              cell(
                Row(
                  children: [
                    _mark(each),
                    const SizedBox(width: Space.small),
                    Expanded(child: Text(saidShown(each.id), style: text.bodyMedium)),
                  ],
                ),
              ),
              cell(Text(saidShown(credentialFor(each, name)), style: text.bodyMedium)),
              for (final (service, title) in services)
                cell(
                  offers[service] != true
                      ? const SizedBox.shrink()
                      : switch (forgeUse(each, service, adapters)) {
                          ForgeUse.whole => Icon(
                            Icons.check,
                            size: Sizes.rowIcon,
                            color: scheme.primary,
                            semanticLabel: '$title: yes',
                          ),
                          ForgeUse.part => _some(context, each, 'some', text.bodyMedium),
                          ForgeUse.none => Text('–', semanticsLabel: '$title: no', style: quiet),
                        },
                  middle: true,
                ),
              cell(_place(context, each, quiet)),
            ],
          ),
      ],
    );
  }

  /// A part of a service, with the functions' names on demand.
  Widget _some(BuildContext context, CredentialRecord each, String words, TextStyle? style) => Tooltip(
    message: 'Only ${each.exception!.functions.join(', ')}',
    triggerMode: TooltipTriggerMode.tap,
    child: Text(
      words,
      style: style?.copyWith(
        color: Theme.of(context).colorScheme.primary,
        decoration: TextDecoration.underline,
        decorationStyle: TextDecorationStyle.dotted,
      ),
    ),
  );

  Widget _narrow(BuildContext context, CredentialRecord each, TextStyle? quiet) {
    final text = Theme.of(context).textTheme;
    final uses = [
      for (final (service, title) in forgeServices)
        if (forgeUse(each, service, adapters) case final use when use != ForgeUse.none)
          use == ForgeUse.part
              ? _some(context, each, 'some ${title.toLowerCase()}', text.bodyMedium)
              : Text(title.toLowerCase(), style: text.bodyMedium),
    ];
    return Padding(
      key: ValueKey('forge-credential ${each.id}'),
      padding: const EdgeInsets.only(top: Space.normal),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _mark(each),
          const SizedBox(width: Space.small),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(saidShown(each.id), style: text.bodyMedium?.copyWith(fontWeight: FontWeight.w500)),
                Wrap(
                  children: [
                    Text('${saidShown(credentialFor(each, name))} · ', style: quiet),
                    _place(context, each, quiet),
                  ],
                ),
                Wrap(
                  children: [
                    for (final (at, use) in uses.indexed) ...[if (at > 0) Text(' · ', style: text.bodyMedium), use],
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
