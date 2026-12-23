import 'dart:async';

import 'package:flutter/material.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_host/porelo_host.dart' show forgeAddress;

import '../app/default_at_forge.dart';
import '../app/commands.dart';
import '../app/connections.dart' show onTheMachine;
import '../app/credential_instances.dart';
import 'expandable_list_row.dart';
import '../app/fleet_backend.dart';
import '../app/fleet_model.dart';
import '../app/forge.dart';
import '../app/forge_connection.dart';
import '../app/forge_key_check.dart';
import '../app/forge_records.dart';
import '../app/forge_saving.dart';
import '../app/links.dart';
import '../app/machine_binding.dart';
import '../app/machine_functions.dart';
import '../app/machines.dart';
import '../app/session.dart';
import 'forges_view.dart';
import 'page_explanation.dart';
import 'project_forge_view.dart';
import 'filtered_list_section.dart';
import 'command_menu.dart';
import 'tokens.dart';
import 'unlock_terminal.dart';

/// The selected machine, whose vault keeps a forge's token for its Git transfers.
@immutable
class ForgeTokenVault {
  /// Constructor taking the machine, whether it answers and the terminal opener, a stand-in in tests.
  const ForgeTokenVault({required this.machine, required this.answers, this.backend, this.open, this.afterStore});

  /// Reads the machine's credentials again once the terminal a token was stored in closed.
  final Future<void> Function()? afterStore;

  /// The machine selected now.
  final Machine machine;

  /// Whether its daemon answers.
  final bool answers;

  /// Its daemon, which names the forge's instance there; null where it does not answer.
  final FleetBackend? backend;

  /// Opens the terminal the token is typed in.
  final OpenTerminal? open;
}

/// Central forges where work is brought, with the credentials and machines that reach them.
class ForgesPage extends StatefulWidget {
  /// Creates the forge list with a separate page for each entry.
  const ForgesPage({
    required this.forges,
    required this.usedBy,
    required this.onOpen,
    this.onMachine,
    this.keyCheck,
    this.tokenVault,
    this.held = const <CredentialRecord>[],
    this.heldOn = '',
    this.organizationForge = '',
    this.kept,
    this.watched = const <String>[],
    super.key,
  });

  /// What each watched machine keeps of its own forges, read for this page; absent where none is asked.
  final ForgeRecords? kept;

  /// The watched machines by name, in the order they are listed: each is named here, read or not.
  final List<String> watched;

  /// The configured forges and current access state.
  final ForgeConnection forges;

  /// The credentials the machine [heldOn] holds, each by id and source and never with a value.
  final List<CredentialRecord> held;

  /// The machine whose declarations [held] are, by name.
  final String heldOn;

  /// The Porelo organization's forge, by host; empty where no organization was read.
  final String organizationForge;

  /// Lists projects using this forge before forgetting it.
  final List<String> Function(ForgeEntry entry) usedBy;

  /// Opens this exact item.
  final void Function(ForgeEntry entry) onOpen;

  /// Opens the machine belonging to this item.
  final void Function(String name)? onMachine;

  /// Whether the person's key is listed on their central forge account, absent until supplied.
  final ForgeKeyCheck? keyCheck;

  /// Where a forge's token is stored, absent when no machine answers here.
  final ForgeTokenVault? tokenVault;

  @override
  State<ForgesPage> createState() => _ForgesPageState();
}

class _ForgesPageState extends State<ForgesPage> {
  String? _said;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(widget.forges.readList());
    });
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: Listenable.merge(<Listenable>[widget.forges, ?widget.kept]),
    builder: (context, _) {
      final forges = widget.forges;
      final listed = listedForges(forges.entries, widget.held);
      final keptBy = forgesKeptByMachines(widget.kept?.kept ?? const <String, KeptForges>{}, widget.watched);
      final machinesOnly = forgesOnlyMachinesKeep(keptBy, listed);
      final notRead = <(String, KeptForges?)>[
        for (final name in widget.watched)
          if (widget.kept?.kept[name] case final standing when standing?.standing != KeptStanding.read)
            (name, standing),
      ];
      return ListView(
        key: const Key('forges-page'),
        padding: const EdgeInsets.all(Space.normal),
        children: [
          FilteredListSection(
            title: 'Central forges',
            titleInAppBar: true,
            read: forges.loaded,
            beforeRows: [
              if (_said case final said?) Text(said),
              if (widget.keyCheck case final check?) ForgeKeyRow(check: check),
            ],
            leaf: true,
            subtitle: !forges.loaded
                ? 'not read'
                : [
                    // Said as this window's own where machines' are shown too, so "0" is not taken for all of them.
                    '${counted(listed.length, 'forge', 'forges')}${machinesOnly > 0 || notRead.isNotEmpty ? ' set up here' : ''}',
                    if (machinesOnly > 0) '$machinesOnly more kept by machines',
                    // A machine not read is not counted as keeping none.
                    if (notRead.isNotEmpty) '${counted(notRead.length, 'machine', 'machines')} not read',
                  ].join(' · '),
            busy: forges.busy,
            problem: forges.problem,
            onRetry: () {
              unawaited(forges.readList());
              widget.kept?.askAgain();
            },
            storageId: 'forges',
            actions: [
              FilledButton.icon(
                key: const Key('forge-add'),
                onPressed: forges.busy ? null : () => unawaited(showForgeForm(context, forges)),
                icon: const Icon(Icons.add),
                label: const Text('Connect a forge…'),
              ),
            ],
            rows: [
              for (final ListedForge(:address, :entry, :held) in listed)
                if (entry == null)
                  (
                    words: '$address ${_heldWords(held)}',
                    // Only the machine holds it: nothing here asks for a token it already has.
                    child: ItemListRow(
                      key: ValueKey('forges-row held $address'),
                      bodyKey: ValueKey('forge $address'),
                      title: address,
                      state: 'not read',
                      subtitle: [
                        _heldWords(held),
                        ?_organizationWords(address),
                        ?_keptWords(keptBy[address.toLowerCase()], both: false),
                      ].join(' · '),
                      subtitleMaxLines: null,
                      leading: const Icon(Icons.hub_outlined),
                      onOpen: null,
                      menu: const SizedBox.shrink(),
                    ),
                  )
                else
                  (
                    words: '${entry.name} ${entry.address} ${entry.hostMachine ?? ''}',
                    child: ItemListRow(
                      key: ValueKey('forges-row ${entry.id}'),
                      bodyKey: ValueKey('forge ${entry.name}'),
                      title: entry.name,
                      state: forges.current?.id == entry.id && forges.connected ? 'Connected' : 'not read',
                      subtitle: entry.isHost
                          ? 'Through ${entry.hostMachine} · ${entry.browserAddress ?? 'tunnel not reached'}'
                          : [
                              entry.address,
                              _accessWords(entry),
                              if (held.isNotEmpty) _heldWords(held),
                              ?_organizationWords(entry.address),
                              ?_keptWords(keptBy[keptHostOf(entry)], both: true),
                            ].join(' · '),
                      subtitleMaxLines: null,
                      leading: const Icon(Icons.hub_outlined),
                      onOpen: () => widget.onOpen(entry),
                      menu: forgeMenu(
                        context,
                        forges,
                        entry,
                        widget.usedBy,
                        open: () => widget.onOpen(entry),
                        onMachine: widget.onMachine,
                        tokenVault: widget.tokenVault,
                        said: (words) => setState(() => _said = words),
                      ),
                    ),
                  ),
              // What machines keep that this window did not set up: shown, never acted on from these rows.
              for (final MapEntry(key: host, value: on) in keptBy.entries)
                if (!listedHosts(listed).contains(host))
                  (
                    words: '$host ${on.map((each) => each.words).join(' ')}',
                    child: ItemListRow(
                      key: ValueKey('forges-row kept $host'),
                      bodyKey: ValueKey('kept-forge $host'),
                      title: host,
                      state: 'kept by ${on.map((each) => each.machine).join(', ')}',
                      // The host and the machines stand whole here, since a title is cut to one line.
                      subtitle: '$host · ${_keptWords(on, both: false)!}',
                      subtitleMaxLines: null,
                      leading: const Icon(Icons.dns_outlined),
                      onOpen: null,
                      menu: const SizedBox.shrink(),
                    ),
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

  /// The machines that keep a forge, each with its adapter and how its comments are read; null where none does.
  /// [both] marks a forge this window also set up.
  String? _keptWords(List<KeptOn>? on, {required bool both}) {
    if (on == null || on.isEmpty) return null;
    final marks = 'kept by ${on.map((each) => each.words).join('; ')}';
    return both ? 'set up here and $marks' : marks;
  }

  /// Where the machine's credentials for a forge come from, by name and source, and whether each is there now.
  String _heldWords(List<CredentialRecord> held) {
    final on = widget.heldOn.isEmpty ? 'the machine' : widget.heldOn;
    return 'held on $on: ${[for (final each in held) '${each.id}, ${each.kindWords} for ${each.accountWords} ${each.sourceWords}${each.present ? '' : ' (not there now)'}'].join('; ')}';
  }

  /// Marks the Porelo organization's forge, or null on any other.
  String? _organizationWords(String address) =>
      widget.organizationForge.isNotEmpty && widget.organizationForge.toLowerCase() == address.toLowerCase()
      ? "your Porelo organization's forge"
      : null;
}

/// How git reaches [entry], and with what its page is read.
String _accessWords(ForgeEntry entry) => entry.authentication != 'ssh'
    ? 'token chosen explicitly'
    : entry.pageToken
    ? 'git by SSH key · page by token'
    : 'git by SSH key · page needs a token';

/// The forge's own operations, with token entry offered only as an explicit terminal alternative.
Widget forgeMenu(
  BuildContext context,
  ForgeConnection forges,
  ForgeEntry entry,
  List<String> Function(ForgeEntry entry) usedBy, {
  required void Function(String said) said,
  VoidCallback? open,
  void Function(String name)? onMachine,
  ForgeTokenVault? tokenVault,
}) {
  final commands = <Command>[
    if (open != null) listOpenCommand(label: 'Open the forge', home: Home.forgeRow, open: open),
    Command(
      id: 'forge.checkAccess',
      label: 'Check my access',
      group: 'Forges',
      home: Home.forgeRow,
      run: () => unawaited(forges.choose(entry)),
      unavailable: forges.busy ? 'Still checking access.' : null,
    ),
    if (entry.isHost) ...[
      Command(
        id: 'forge.browser',
        label: 'Open in the browser',
        group: 'Forges',
        home: Home.forgeRow,
        unavailable: entry.browserAddress == null ? 'The tunnel has not confirmed an address.' : null,
        run: () {
          if (entry.browserAddress case final address?) unawaited(openLink(address));
        },
      ),
      Command(
        id: 'forge.machine',
        label: 'Open the machine',
        group: 'Forges',
        home: Home.forgeRow,
        run: () => onMachine?.call(entry.hostMachine!),
        unavailable: onMachine == null ? 'The machine is not watched here.' : null,
      ),
    ] else ...[
      Command(
        id: 'forge.rename',
        label: 'Rename this forge…',
        group: 'Forges',
        home: Home.forgeRow,
        unavailable: forges.busy ? 'Still checking access.' : null,
        run: () => unawaited(showForgeForm(context, forges, editing: entry)),
      ),
      if (entry.gitByKey && !entry.pageToken)
        Command(
          id: 'forge.addPageToken',
          label: 'Add a token for the page…',
          group: 'Forges',
          home: Home.forgeRow,
          unavailable: forges.busy ? 'Still checking access.' : null,
          run: () => unawaited(() async {
            final saved = await ForgeSaving(forges).addPageToken(
              entry: entry,
              askForToken: (address) => askForForgeToken(
                context,
                address,
                byToken: true,
                open: forges.openTerminal,
                explanation: pageTokenRightsWords('GitHub'),
              ),
              stillHere: () => context.mounted,
            );
            if (saved.done ?? saved.problem case final words?) said(words);
          }()),
        ),
      if (entry.gitByKey && entry.pageToken)
        Command(
          id: 'forge.removePageToken',
          label: 'Stop reading the page with a token',
          group: 'Forges',
          home: Home.forgeRow,
          unavailable: forges.busy ? 'Still checking access.' : null,
          run: () => unawaited(() async {
            await forges.removePageToken(entry);
            said(forges.problem ?? keyOnlyWords(entry));
          }()),
        ),
      Command(
        id: 'forge.useToken',
        label: entry.gitByKey ? 'Use a token for git too, instead of the SSH key…' : 'Use a token instead…',
        group: 'Forges',
        home: Home.forgeRow,
        run: () => unawaited(showForgeForm(context, forges, editing: entry, useToken: true)),
      ),
      if (offeredBy(tokenVault?.backend, PoreloFunction.vault))
        Command(
          id: 'forge.storeToken',
          label: 'Store its token in this machine’s vault…',
          group: 'Forges',
          home: Home.forgeRow,
          unavailable: _whyNoTokenStored(entry, tokenVault),
          run: () => unawaited(_storeToken(context, entry, tokenVault)),
        ),
      Command(
        id: 'forge.remove',
        label: 'Forget this forge…',
        group: 'Forges',
        home: Home.forgeRow,
        run: () => unawaited(() async {
          final words = await removeForge(context, forges, entry, usedBy(entry));
          if (words != null) said(words);
        }()),
      ),
    ],
  ];
  return CommandMenu(
    key: ValueKey('forges-menu ${entry.name}'),
    commands: commands,
    tooltip: 'What can be done with ${entry.name}',
  );
}

/// The command that stores the person's token for [instance] on [machine], typed at Porelo's prompt there.
List<String>? _storeTokenCommand(CredentialInstance instance, Machine machine) => onTheMachine(machine, <String>[
  'porelo',
  'credentials',
  'declare',
  '--id=${credentialIdFor(instance, prefix: 'token')}',
  '--instance=${instance.adapter}@${instance.address}',
  '--holder=PERSON',
  '--kind=token',
], terminal: true);

String? _whyNoTokenStored(ForgeEntry entry, ForgeTokenVault? vault) {
  if (entry.instanceAddress == null) {
    return '“${entry.address}” is no plain server name, so no machine can name its instance.';
  }
  if (vault == null) return 'No machine answers here.';
  if (!vault.answers || vault.backend == null) return '${vault.machine.name} does not answer.';
  if (onTheMachine(vault.machine, const <String>['porelo'], terminal: true) == null) {
    return 'No terminal can be opened on ${vault.machine.name} from here.';
  }
  return null;
}

/// Stores the forge's token on the selected machine as the person's credential of the forge's instance there: typed
/// in a terminal there, and never in a form of this interface.
Future<void> _storeToken(BuildContext context, ForgeEntry entry, ForgeTokenVault? vault) async {
  if (vault == null || _whyNoTokenStored(entry, vault) != null) return;
  final messenger = ScaffoldMessenger.maybeOf(context);
  final InstanceAnswer mapped;
  try {
    mapped = await instanceOf(vault.backend!, entry.instanceAddress!);
  } on Exception catch (ex) {
    messenger?.showSnackBar(SnackBar(content: Text('${vault.machine.name} could not be asked: $ex')));
    return;
  }
  final instance = mapped.instance;
  if (instance == null) {
    messenger?.showSnackBar(SnackBar(content: Text(mapped.problem ?? 'No instance is known for ${entry.name}.')));
    return;
  }
  var readiness = SignInReadiness.notServed;
  try {
    readiness = signInReadiness(await vault.backend!.adapters(), instance);
  } on FeatureNotSupported {
    // A machine that cannot list its adapters offers no sign-in; the token is pasted, as there.
  } on Exception catch (ex) {
    messenger?.showSnackBar(SnackBar(content: Text('${vault.machine.name} could not say how to sign in: $ex')));
    return;
  }
  if (!context.mounted) return;
  final signIn = switch (readiness) {
    SignInReadiness.ready => true,
    SignInReadiness.unknown => await askSignInOrPaste(context, entry.name),
    SignInReadiness.noClientId || SignInReadiness.notServed => false,
  };
  if (signIn == null || !context.mounted) return;
  if (signIn) {
    await _signInOnTheMachine(context, entry, instance, vault);
  } else {
    final command = _storeTokenCommand(instance, vault.machine);
    if (command == null) return;
    await runInATerminal(
      context,
      title: 'Store the token of ${entry.name} on ${vault.machine.name}',
      explanation:
          '${readiness == SignInReadiness.noClientId ? 'No client id is entered for ${entry.name}, so its sign-in '
                    'cannot run until its administrator enters one. ' : ''}'
          'Enter your own forge token at Porelo’s prompt in this terminal. It goes straight to the vault on '
          '${vault.machine.name}, for opening a project and for Git transfers, and never through this program.',
      machine: vault.machine,
      command: command,
      open: vault.open,
    );
  }
  await vault.afterStore?.call();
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

/// Signs the person in at [instance] on the selected machine, in a terminal there: the forge's address and code
/// show there, the person confirms in the browser, and Porelo stores what the forge grants. No token passes here.
Future<void> _signInOnTheMachine(
  BuildContext context,
  ForgeEntry entry,
  CredentialInstance instance,
  ForgeTokenVault vault,
) async {
  final command = onTheMachine(vault.machine, forgeSignInCommand(instance), terminal: true);
  final backend = vault.backend;
  if (command == null || backend == null) return;
  final messenger = ScaffoldMessenger.maybeOf(context);
  // The ids before it tell the record the sign-in made from one that was there; without them nothing is named.
  final Set<String> before;
  try {
    before = <String>{for (final each in (await backend.credentials()).records) each.id};
  } on Exception catch (ex) {
    messenger?.showSnackBar(SnackBar(content: Text('${vault.machine.name} could not list its credentials: $ex')));
    return;
  }
  if (!context.mounted) return;
  final end = await runInATerminal(
    context,
    title: 'Sign in to ${entry.name} on ${vault.machine.name}',
    explanation:
        'Follow the address the terminal shows and confirm there, in your browser. ${vault.machine.name} stores '
        'what ${entry.name} grants as your credential; no token is typed, and none passes through this program.',
    machine: vault.machine,
    command: command,
    open: vault.open,
    forwardsALoginReply: true,
  );
  if (!context.mounted) return;
  if (end.code != 0) {
    if (end.started) {
      messenger?.showSnackBar(
        SnackBar(content: Text('The sign-in to ${entry.name} ended without a credential, so nothing was stored.')),
      );
    }
    return;
  }
  String said;
  try {
    said =
        signedInWords((await backend.credentials()).records, instance, before: before) ??
        '${vault.machine.name} names no new credential of yours for ${entry.name}.';
  } on Exception catch (ex) {
    said = '${vault.machine.name} could not say what the sign-in stored: $ex';
  }
  if (!context.mounted) return;
  messenger?.showSnackBar(SnackBar(content: Text(said)));
}

/// Sets up a forge, or changes [editing], in a dialog of its own; answers what happened, or null.
Future<String?> showForgeForm(
  BuildContext context,
  ForgeConnection forges, {
  ForgeEntry? editing,
  bool useToken = false,
}) => showDialog<String>(
  context: context,
  builder: (context) => AlertDialog(
    key: const Key('forge-form-dialog'),
    title: Text(editing == null ? 'Add a forge' : 'Change ${editing.name}'),
    content: SizedBox(
      width: Sizes.dialog,
      child: SingleChildScrollView(
        child: AnimatedBuilder(
          animation: forges,
          builder: (context, _) => Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              if (forges.problem != null)
                Text(
                  forges.problem!,
                  key: const Key('forge-problem'),
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ForgeForm(
                key: Key(editing == null ? 'forge-add-form' : 'forge-edit ${editing.id}'),
                forges: forges,
                editing: editing,
                useToken: useToken,
                onDone: (said) => Navigator.of(context).pop(said),
              ),
            ],
          ),
        ),
      ),
    ),
  ),
);

/// A forge's filtered Repositories list.
class ForgePage extends StatefulWidget {
  /// Creates one forge page without prompting for credentials on entry.
  const ForgePage({
    required this.forges,
    required this.usedBy,
    required this.usedOn,
    this.inDefault,
    this.fleet,
    this.machine,
    this.machineName = 'the machine',
    this.onStartWork,
    this.onOpenProject,
    this.usedOnAt,
    this.onDefaultChanged,
    this.onBack,
    this.onMachine,
    this.tokenVault,
    this.notKnown,
    super.key,
  });

  /// Why each watched machine that does not know a forge's host as a forge does not, in words.
  final List<String> Function(String host)? notKnown;

  /// The configured forges and current access state.
  final ForgeConnection forges;

  /// Lists projects using this forge before forgetting it.
  final List<String> Function(ForgeEntry entry) usedBy;

  /// Lists the machines working on a repository.
  final List<String> Function(String fullName) usedOn;

  /// Whether a repository is worked on in the Default project on this machine.
  final bool Function(String fullName)? inDefault;

  /// What the machine offers; null where it is not watched.
  final FleetModel? fleet;

  /// The machine this item belongs to.
  final FleetBackend? machine;

  /// The display name of the machine an operation targets.
  final String machineName;

  /// Starts work after the backend confirms the project.
  final Future<void> Function(String project)? onStartWork;

  /// Opens a repository's project on its explicitly selected machine.
  final void Function(ForgeEntry entry, String fullName)? onOpenProject;

  /// Lists use on this forge without matching equal names on other forges.
  final List<String> Function(ForgeEntry entry, String fullName)? usedOnAt;

  /// Refreshes the daemon after its default repositories change.
  final VoidCallback? onDefaultChanged;

  /// Returns to the containing list.
  final VoidCallback? onBack;

  /// Opens the machine belonging to this item.
  final void Function(String name)? onMachine;

  /// Where a forge's token is stored, absent when no machine answers here.
  final ForgeTokenVault? tokenVault;

  @override
  State<ForgePage> createState() => _ForgePageState();
}

class _ForgePageState extends State<ForgePage> {
  String? _said;

  static String _hostOf(ForgeEntry entry) {
    try {
      return forgeAddress(entry.address);
    } on FormatException {
      return entry.address;
    }
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: widget.forges,
    builder: (context, _) {
      final forges = widget.forges;
      final entry = forges.current;
      return ListView(
        key: ValueKey('forge-page ${entry?.id}'),
        padding: const EdgeInsets.all(Space.normal),
        children: [
          FilteredListSection(
            key: ValueKey('forge-repositories ${entry?.id}'),
            title: entry?.name ?? 'Forge',
            read: forges.repositories != null,
            emptyWords: 'No repositories yet.',
            searchHint: 'Filter repositories',
            onRetry: () => unawaited(forges.refresh()),
            titleKey: const Key('forge-title'),
            beforeRows: [
              if (entry != null)
                Text(
                  '${entry.address} · ${entry.isHost ? 'through the machine connection' : _accessWords(entry)}'
                  '${forges.account == null ? '' : ' · login ${forges.account!.login}'}',
                  key: const Key('forge-account'),
                ),
              if (entry != null && !entry.isHost)
                Text(
                  "Whether tasks trust this forge's comments is each project's choice, in its project file; the "
                  'Central forges says what each machine reads.',
                  key: const Key('forge-comments'),
                ),
              if (entry != null && !entry.isHost)
                for (final words in widget.notKnown?.call(_hostOf(entry)) ?? const <String>[])
                  Text(words, key: const Key('forge-not-known')),
              if (_said case final said?) Text(said, key: const Key('forge-said')),
              if (!forges.connected && !forges.busy)
                const Text('Access has not been confirmed. Check my access from the menu.'),
            ],
            leaf: true,
            path: [(label: 'Central forges', go: widget.onBack)],
            subtitle: forges.repositories == null
                ? 'not read'
                : counted(forges.repositories!.length, 'repository', 'repositories'),
            busy: forges.busy,
            problem: forges.problem,
            actions: [
              if (entry != null)
                forgeMenu(
                  context,
                  forges,
                  entry,
                  widget.usedBy,
                  onMachine: widget.onMachine,
                  tokenVault: widget.tokenVault,
                  said: (words) => setState(() => _said = words),
                ),
            ],
            storageId: 'forge-repositories ${entry?.id}',
            collapsible: true,
            rows: [
              for (final repository in forges.repositories ?? <ForgeRepository>[])
                (words: repository.fullName, child: _row(context, forges, repository)),
            ],
          ),
        ],
      );
    },
  );

  Widget _row(BuildContext context, ForgeConnection forges, ForgeRepository repository) {
    final name = repository.fullName;
    final isProject = forges.isProject[name];
    final entry = forges.current;
    final on = entry == null ? <String>[] : widget.usedOnAt?.call(entry, name) ?? widget.usedOn(name);
    return ItemListRow(
      key: ValueKey('forge-repository $name'),
      bodyKey: ValueKey('repository $name'),
      title: name,
      state: on.isNotEmpty
          ? 'on the machine'
          : isProject == null
          ? 'not read'
          : repository.push
          ? 'can push'
          : 'read access',
      subtitle: [
        if (on.isNotEmpty) 'a project on ${on.join(', ')}',
        if (on.isNotEmpty || isProject == null)
          if (repository.push) 'can push' else 'read access',
        if (isProject == true)
          'has a project.yml'
        else if (isProject == false)
          'no project.yml yet'
        else
          'project state unknown',
      ].join(' · '),
      leading: Icon(repository.private ? Icons.lock_outline : Icons.public),
      onOpen: on.isNotEmpty && widget.onOpenProject != null
          ? () => widget.onOpenProject!(entry!, name)
          : () => unawaited(_act(context, forges, repository, 'open')),
      menu: CommandMenu(
        key: ValueKey('forge-repository-menu $name'),
        tooltip: 'What can be done with $name',
        commands: [
          if (on.isNotEmpty)
            Command(
              id: 'repository.project',
              label: 'Open the project',
              group: 'Forges',
              home: Home.forgeRow,
              unavailable: widget.onOpenProject == null ? 'The project is not watched in this window.' : null,
              run: () => widget.onOpenProject?.call(entry!, name),
            ),
          Command(
            id: 'repository.open',
            label: 'Open it at the forge',
            group: 'Forges',
            home: Home.forgeRow,
            run: () => unawaited(_act(context, forges, repository, 'open')),
          ),
          if (widget.machine != null && forges.connected && repository.push && isProject != true)
            Command(
              id: 'repository.default',
              label: 'Work on it in the Default project',
              group: 'Forges',
              home: Home.forgeRow,
              run: () => unawaited(_act(context, forges, repository, 'default-start')),
            ),
          if (widget.machine != null && widget.inDefault?.call(name) == true)
            Command(
              id: 'repository.defaultRemove',
              label: 'Stop working on it in the Default project',
              group: 'Forges',
              home: Home.forgeRow,
              run: () => unawaited(_act(context, forges, repository, 'default-remove')),
            ),
          Command(
            id: 'repository.tools',
            label: 'Changes waiting…',
            group: 'Forges',
            home: Home.forgeRow,
            unavailable: widget.machine != null && forges.workspace(repository) != null
                ? null
                : 'This needs a connected machine and a working repository adapter.',
            run: () => unawaited(_act(context, forges, repository, 'tools')),
          ),
        ].servedBy(widget.fleet),
      ),
    );
  }

  Future<void> _act(BuildContext context, ForgeConnection forges, ForgeRepository repository, String chosen) async {
    switch (chosen) {
      case 'tools':
        await _tools(context, forges, repository);
      case 'default-start':
        final machine = widget.machine;
        final start = widget.onStartWork;
        if (machine == null || !forges.connected) return;
        try {
          await DefaultAtForge(machine, machineName: widget.machineName).add(repository);
          widget.onDefaultChanged?.call();
          if (mounted && start != null) await start(defaultProject);
        } on ForgeRefused catch (refused) {
          if (mounted) setState(() => _said = refused.words);
        } on DaemonRefusal catch (refused) {
          if (mounted) setState(() => _said = 'The machine refused it: ${refused.name}.');
        }
      case 'default-add' || 'default-remove':
        final machine = widget.machine;
        final forge = forges.forge;
        if (machine == null || forge == null) return;
        final helper = DefaultAtForge(machine, machineName: widget.machineName);
        try {
          final said = chosen == 'default-add' ? await helper.add(repository) : await helper.remove(repository);
          if (mounted) setState(() => _said = said);
        } on ForgeRefused catch (refused) {
          if (mounted) setState(() => forges.problem = refused.words);
        } on DaemonRefusal catch (refusal) {
          if (mounted) {
            setState(
              () => _said = '${widget.machineName} refused it: ${refusal.parameters['message'] ?? refusal.name}.',
            );
          }
        }
        widget.onDefaultChanged?.call();
      case 'rights':
        await openLink(Uri.parse('https://${forges.current!.address}/settings/personal-access-tokens'));
      case 'open':
        final base = forges.current?.browserAddress;
        if (base != null && RegExp(r'^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$').hasMatch(repository.fullName)) {
          await openLink(base.replace(path: '/${repository.fullName}'));
        }
    }
  }

  /// The project's changes waiting at the machine.
  Future<void> _tools(BuildContext context, ForgeConnection forges, ForgeRepository repository) async {
    final workspace = forges.workspace(repository);
    final machine = widget.machine;
    final forge = forges.forge;
    if (workspace == null || machine == null || forge == null) return;
    await showProjectForge(
      context,
      MachineBinding(forge, workspace, machine, machineName: widget.machineName, login: forges.account?.login ?? ''),
    );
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
