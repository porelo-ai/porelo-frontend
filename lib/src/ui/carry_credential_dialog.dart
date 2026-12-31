import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/client.dart';

import '../app/credential_carry.dart';
import 'tokens.dart';

/// Carries a source; [wanted] says until the host is given it whether the person still wants it, and [handing] is told
/// right before that.
typedef CarriesOne = Future<CarryOutcome> Function(
  CarrySource source, {
  required bool replace,
  required bool Function() wanted,
  required VoidCallback handing,
});

/// Lets a person carry one of this computer's credentials for [provider] to the host [hostName].
///
/// [offers] reads what this computer offers; [carry] carries the one chosen. Neither shows a value: the rows say what
/// each source is, and the carrying passes only ciphertext, porelo to porelo. Answers whose sign-in on the host the
/// person chose instead, or null.
Future<HostSignIn?> showCarryCredential(
  BuildContext context, {
  required Provider provider,
  required String hostName,
  required Future<CarryOffers> Function() offers,
  required CarriesOne carry,
}) => showDialog<HostSignIn>(
  context: context,
  builder: (_) => CarryCredentialDialog(provider: provider, hostName: hostName, offers: offers, carry: carry),
);

/// The dialog itself: this computer's vault entries and local agents' API keys side by side, one picked and carried, and
/// below them the sign-in on the host for a subscription sign-in, which stays here.
class CarryCredentialDialog extends StatefulWidget {
  /// Constructor taking what it carries for, to where, and how.
  const CarryCredentialDialog({
    required this.provider,
    required this.hostName,
    required this.offers,
    required this.carry,
    super.key,
  });

  /// The provider whose credential goes.
  final Provider provider;

  /// The host it goes to, by name.
  final String hostName;

  /// Reads what this computer offers.
  final Future<CarryOffers> Function() offers;

  /// Carries one.
  final CarriesOne carry;

  @override
  State<CarryCredentialDialog> createState() => _CarryCredentialDialogState();
}

class _CarryCredentialDialogState extends State<CarryCredentialDialog> {
  late final Future<CarryOffers> _offers = widget.offers();
  CarrySource? _chosen;
  bool _carrying = false;
  CarryOutcome? _said;
  String? _failed;

  /// Whether the dialog was put away. It stands for a moment more while it fades.
  bool _left = false;

  /// Whether the host was given the one carried, and did not answer yet.
  bool _handed = false;

  /// Whether the person wanted to cancel after that.
  bool _tooLate = false;

  Future<void> _carry({required bool replace}) async {
    final chosen = _chosen;
    // A second tap before the first answered carries nothing more.
    if (chosen == null || _carrying) return;
    setState(() {
      _carrying = true;
      _said = null;
      _failed = null;
      _tooLate = false;
    });
    try {
      final said = await widget.carry(
        chosen,
        replace: replace,
        wanted: () => mounted && !_left,
        handing: () => setState(() => _handed = true),
      );
      if (mounted) setState(() => _said = said);
    } on Object catch (ex) {
      // A call that failed says so; it never leaves the person guessing whether it went.
      if (!mounted) return;
      setState(
        () => _failed = _handed && ex is Disconnected && ex is! NotNow
            ? 'The host was given it and may hold it; its answer did not arrive: $ex'
            : 'It could not be carried: $ex',
      );
    } finally {
      if (mounted) setState(() => _carrying = _handed = false);
    }
  }

  /// Puts the dialog away, after which nothing more is carried, or says that it is too late for that.
  void _leave() {
    if (_handed) return setState(() => _tooLate = true);
    if (_left) return;
    _left = true;
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope<HostSignIn>(
      // Always asked: the host may have been given it since the last frame.
      canPop: false,
      onPopInvokedWithResult: (popped, _) => popped ? null : _leave(),
      child: _dialog(context),
    );
  }

  Widget _dialog(BuildContext context) {
    final theme = Theme.of(context);
    final said = _said;
    final stored = said?.stored ?? false;
    return AlertDialog(
      title: Text('Import ${widget.provider.label} from this computer'),
      content: SizedBox(
        width: Sizes.dialogMedium,
        child: FutureBuilder<CarryOffers>(
          future: _offers,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return Text(
                "This computer's credentials could not be read: ${snapshot.error}",
                key: const Key('carry-sources-failed'),
                style: TextStyle(color: theme.colorScheme.error),
              );
            }
            final offers = snapshot.data;
            if (offers == null) return const Text('Reading what this computer holds…');
            final vault = offers.sources.whereType<VaultEntrySource>().toList();
            final keys = offers.sources.whereType<AgentKeySource>().toList();
            final signIns = signInsOnce(<HostSignIn>[
              ...offers.signIns,
              // The one picked turned out to be a subscription sign-in: the way on is the same.
              if (said?.signInInstead ?? false) ...?_chosen?.instead,
            ]);
            return SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Text(
                    'The one you pick goes to the vault of ${widget.hostName}, sealed so that only that host can open '
                    'it. Its value is never shown.',
                    style: theme.textTheme.bodySmall,
                  ),
                  _kind(context, "This computer's porelo vault", vault, 'No entry for this provider.'),
                  _kind(
                    context,
                    "Local agents' API keys",
                    keys,
                    offers.agentKeysRead
                        ? 'No local agent holds an API key for this provider.'
                        : 'Which API keys the local agents hold was not read.',
                  ),
                  for (final label in offers.staying)
                    Padding(
                      padding: const EdgeInsets.only(top: Space.normal),
                      child: Text(
                        '$label is signed in here with a subscription. That sign-in stays on this computer, since a copy '
                        'could not be renewed.',
                      ),
                    ),
                  if (_handed && _tooLate)
                    const Padding(
                      padding: EdgeInsets.only(top: Space.normal),
                      child: Text(
                        'The host was given it already, so this cannot be canceled. Waiting for its answer…',
                        key: Key('carry-says'),
                      ),
                    ),
                  if (said != null)
                    Padding(
                      padding: const EdgeInsets.only(top: Space.normal),
                      child: Text(
                        stored && _tooLate ? 'Too late to cancel. ${said.words}' : said.words,
                        key: const Key('carry-says'),
                        style: said.stored || said.exists ? null : TextStyle(color: theme.colorScheme.error),
                      ),
                    ),
                  if (_failed != null)
                    Padding(
                      padding: const EdgeInsets.only(top: Space.normal),
                      child: Text(
                        _failed!,
                        key: const Key('carry-says'),
                        style: TextStyle(color: theme.colorScheme.error),
                      ),
                    ),
                  for (final signIn in signIns) _signIn(context, signIn),
                ],
              ),
            );
          },
        ),
      ),
      actions: <Widget>[
        TextButton(onPressed: _handed && _tooLate ? null : _leave, child: Text(stored ? 'Close' : 'Cancel')),
        if (!stored)
          FilledButton(
            key: const Key('carry-it'),
            onPressed: _chosen == null || _carrying ? null : () => _carry(replace: said?.exists ?? false),
            child: Text((said?.exists ?? false) ? 'Replace it on the host' : 'Carry to ${widget.hostName}'),
          ),
      ],
    );
  }

  /// The way for a subscription sign-in: the agent's own sign-in on the host, where the host has it.
  Widget _signIn(BuildContext context, HostSignIn signIn) => Padding(
    padding: const EdgeInsets.only(top: Space.normal),
    child: switch (signIn.installed) {
      true => Align(
        alignment: Alignment.centerLeft,
        child: OutlinedButton.icon(
          key: Key('carry-sign-in ${signIn.agent}'),
          onPressed: _carrying ? null : () => Navigator.of(context).pop(signIn),
          icon: const Icon(Icons.login, size: Sizes.rowIcon),
          label: Text('Sign in to ${signIn.agentLabel} on ${widget.hostName}…'),
        ),
      ),
      false => Text('To sign in there, install ${signIn.agentLabel} on ${widget.hostName} first.'),
      null => Text('Whether ${widget.hostName} has ${signIn.agentLabel} was not read.'),
    },
  );

  Widget _kind(BuildContext context, String heading, List<CarrySource> sources, String none) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.only(top: Space.normal, bottom: Space.tight),
          child: Text(heading, style: theme.textTheme.labelLarge),
        ),
        if (sources.isEmpty) Text(none, style: theme.textTheme.bodySmall),
        for (final source in sources)
          ListTile(
            key: Key('carry-source ${source.id}'),
            dense: true,
            enabled: source.whyNot == null && !_carrying,
            selected: _chosen?.id == source.id,
            leading: Icon(_chosen?.id == source.id ? Icons.radio_button_checked : Icons.radio_button_unchecked),
            title: Text(source.label),
            subtitle: Text(source.whyNot ?? source.facts),
            onTap: () => setState(() {
              _chosen = source;
              // Another source is another carry: what the last one said is not this one's.
              _said = null;
              _failed = null;
            }),
          ),
      ],
    );
  }
}
