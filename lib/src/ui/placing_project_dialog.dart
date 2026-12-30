import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../app/declared_hand_on.dart';
import '../app/host_progress.dart';
import '../app/organization_source.dart';
import 'organization_token_words.dart';
import 'tokens.dart';
import '../wire/limit_factors.dart';

/// Gives [host] the person's forge token, answering the words to show, or null once given. [atOnce] gives the entry this
/// computer's Porelo-Vault declares straight away, where it declares one, and opens the token's page otherwise.
typedef GiveHostToken = Future<String?> Function(String host, {bool atOnce});

/// Follows a project just put on [host] until it is carried, or says why not: the connection, the
/// token where it waits for one, and the machine's own fetch, in one place.
class PlacingProjectDialog extends StatefulWidget {
  /// Constructor taking what it follows.
  const PlacingProjectDialog({
    required this.project,
    required this.host,
    required this.view,
    required this.connections,
    this.onGiveToken,
    this.every = const Duration(seconds: 20),
    this.patience = const Duration(minutes: 6),
    super.key,
  });

  /// The project put on the machine.
  final String project;

  /// The machine it was put on.
  final String host;

  /// What the organization says, for the forge's name.
  final OrganizationView? view;

  /// This computer's way to the machine.
  final HostConnections connections;

  /// Gives the machine the person's token; answers the words to show, if any. None: not offered.
  final GiveHostToken? onGiveToken;

  /// How often the machine is asked: a login each time, so not often, or sshd counts a refused one.
  final Duration every;

  /// How long this follows before it says the machine goes on alone.
  final Duration patience;

  @override
  State<PlacingProjectDialog> createState() => _PlacingProjectDialogState();
}

class _PlacingProjectDialogState extends State<PlacingProjectDialog> {
  Timer? _timer;
  String? _stopped;
  String? _tokenWhy;
  String? _lastRefusal;
  HostProgress? _progress;
  bool _giving = false;

  /// Whether the token was given from here: the machine has it, even while it has not yet read it.
  bool _handed = false;

  /// Whether the declared token is being handed on by itself, and whether that was tried once in this dialog.
  bool _handingOn = false;
  bool _handOnTried = false;
  bool _asking = false;
  int _quietAsks = 0;
  int _nextQuiet = 1;
  late final DateTime _began = DateTime.now();

  @override
  void initState() {
    super.initState();
    unawaited(_begin());
  }

  /// Ticks once a second while a hand-over runs, so its time counts up while a step holds.
  Timer? _handOnTick;

  void _stepMoved() {
    if (mounted) setState(() {});
  }

  void _followHandOn(bool on) {
    _handOnTick?.cancel();
    _handOnTick = null;
    widget.connections.handOnChanges?.removeListener(_stepMoved);
    if (!on) return;
    widget.connections.handOnChanges?.addListener(_stepMoved);
    _handOnTick = Timer.periodic(const Duration(seconds: 1), (_) => _stepMoved());
  }

  /// The step the hand-over is in and the time since it began, or nothing where this window cannot tell.
  String _handOnStep() {
    final stage = widget.connections.handOnStage?.call(widget.host);
    if (stage == null) return '…';
    final step = switch (stage.step) {
      HandOverStep.connecting => 'connecting',
      HandOverStep.readingDeclared => 'reading the entry your Porelo-Vault declares',
      HandOverStep.handingOn => 'handing it on',
      HandOverStep.waitingForAnswer => 'waiting for its answer',
    };
    final ran = stage.ran;
    final time = ran.inMinutes == 0 ? '${ran.inSeconds} s' : '${ran.inMinutes} min ${ran.inSeconds % 60} s';
    return ': $step · $time';
  }

  @override
  void dispose() {
    _timer?.cancel();
    _followHandOn(false);
    // Closed however, by its button, Escape or a tap beside it: the machine's page shows what it says now, not what it
    // said when this last asked. A read on its way is joined; nobody is left to hear a refusal.
    // While its own read, fetch or hand-over is on its way, that one tells the machine's page what it says now.
    final reading = _beginning || _asking || _giving || _handingOn;
    if (!reading && _stopped == null && !_ended && widget.connections.connected(widget.host)) {
      unawaited(widget.connections.ask(widget.host).then<void>((_) {}, onError: (Object _) {}));
    }
    super.dispose();
  }

  /// Whether [_begin] still connects or fetches.
  bool _beginning = true;

  Future<void> _begin() async {
    try {
      await _beginReads();
    } finally {
      _beginning = false;
    }
  }

  Future<void> _beginReads() async {
    // Not while the dialog is being built: what the connections tell would mark the screen below it while it builds.
    await Future<void>.value();
    if (!mounted) return;
    try {
      if (!widget.connections.connected(widget.host)) await widget.connections.connect(widget.host);
    } on OrganizationRefused catch (refused) {
      if (mounted) setState(() => _stopped = 'This computer did not connect to ${widget.host}: ${refused.words}');
      return;
    }
    try {
      await _take(widget.connections.refresh(widget.host));
    } on OrganizationRefused catch (refused) {
      // A first fetch may refuse before its account exists; asking still tells how it stands, and if
      // that refuses too, the machine's words are what there is to say.
      try {
        await _take(widget.connections.ask(widget.host));
      } on OrganizationRefused {
        if (mounted) setState(() => _lastRefusal = refused.words);
      }
    }
    if (!mounted || _stopped != null || _ended) return;
    _timer = Timer.periodic(pollEvery(widget.every), (_) => unawaited(_ask()));
  }

  Future<void> _ask() async {
    if (_asking || _giving || _ended) return;
    if (DateTime.now().difference(_began) > pollEvery(widget.patience)) {
      _timer?.cancel();
      setState(() {
        _stopped =
            '${widget.host} has not taken ${widget.project} yet, and goes on by itself. Its page says how it stands.';
      });
      return;
    }
    if (_quietAsks > 0) {
      _quietAsks--;
      return;
    }
    _asking = true;
    try {
      await _take(widget.connections.ask(widget.host));
      _nextQuiet = 1;
    } on OrganizationRefused catch (refused) {
      // A machine that does not answer now is asked again, less and less often, as each refused login
      // counts against this address; the patience above ends this.
      _quietAsks = _nextQuiet;
      _nextQuiet = _nextQuiet >= 8 ? 8 : _nextQuiet * 2;
      if (mounted) setState(() => _lastRefusal = refused.words);
    } finally {
      _asking = false;
    }
  }

  Future<void> _take(Future<HostProgress> asked) async {
    final progress = await asked;
    if (!mounted) return;
    setState(() {
      _progress = progress;
      _lastRefusal = null;
    });
    if (_ended) _timer?.cancel();
    if ((_mine?.waitsForToken ?? false) && !_handed && !_handOnTried && !_giving) unawaited(_handOn());
  }

  /// Hands the machine the token this computer's Porelo-Vault declares, by itself, once: where none is declared, one
  /// handed on did not help, now or by the window before, or it could not run, the button asks as before, saying why
  /// where there are words; one that could not run is tried again on the machine's next word.
  Future<void> _handOn() async {
    final handOn = widget.connections.handOnDeclared;
    if (handOn == null) return;
    _handOnTried = true;
    setState(() => _handingOn = true);
    _followHandOn(true);
    final HandOn done;
    try {
      done = await handOn(widget.host, {widget.project});
    } on Exception {
      if (mounted) setState(() => _handingOn = false);
      return;
    } finally {
      if (mounted) _followHandOn(false);
    }
    if (!mounted) return;
    setState(() {
      _handingOn = false;
      if (done case HandOn(outcome: HandOnOutcome.refused || HandOnOutcome.notRun, :final words?)) _tokenWhy = words;
      if (done.outcome == HandOnOutcome.handedOn) _handed = true;
      // One that could not run answered nothing: the button asks, and the machine's next word tries it again.
      if (done.outcome == HandOnOutcome.notRun) _handOnTried = false;
    });
    if (done.outcome != HandOnOutcome.handedOn) return;
    // Handed on before, by the window for the same wait: the machine's word already followed it.
    if (done.earlier) {
      if (mounted && (_mine?.waitsForToken ?? false)) setState(_notHelped);
      return;
    }
    try {
      await _take(widget.connections.ask(widget.host));
    } on OrganizationRefused catch (refused) {
      if (mounted) setState(() => _lastRefusal = refused.words);
      return;
    }
    // The hand-over ran the machine's read: a project still waiting was not helped by it, and is asked for as before.
    if (mounted && (_mine?.waitsForToken ?? false)) setState(_notHelped);
  }

  /// The declared token was handed on and the machine still waits: the button asks, saying so.
  void _notHelped() {
    _handed = false;
    _tokenWhy =
        '${widget.host} still waits for a token after the one your Porelo-Vault declares. Check that it may read '
        '${widget.project}\'s repositories, then give it again.';
  }

  HostProjectProgress? get _mine =>
      _progress?.projects.where((project) => project.project == widget.project).firstOrNull;

  bool get _ended =>
      _mine?.state == 'carried' || _mine?.state == 'held' || _mine?.state == 'refused' || _mine?.hasNoAddress == true;

  bool get _wantsToken => (_mine?.waitsForToken ?? false) || (_progress?.waitsForToken ?? false);

  /// From the press until the machine has been asked whether it took the token, one running state: the button turns
  /// and cannot be pressed, and once the token is given it does not come back, whatever the machine answers then.
  Future<void> _give() async {
    final first = _progress?.waitsForToken ?? false;
    setState(() {
      _giving = true;
      _tokenWhy = null;
    });
    String? words;
    try {
      words = await widget.onGiveToken?.call(widget.host, atOnce: true);
    } on Exception {
      // Its own words are not said here: they are no one's to read for what a token may have been.
      words = 'The token was not given. Close this and give it from the machine\'s page.';
    }
    if (!mounted) return;
    if (words != null) {
      // Not given: the refusal is said, and the button is there to try again.
      setState(() {
        _giving = false;
        _tokenWhy = words;
      });
      return;
    }
    setState(() => _handed = true);
    try {
      await _take(widget.connections.refresh(widget.host));
      // Asked to fetch at once and still waiting: the token given did not let it read, so it can be given again.
      if (mounted && _wantsToken) {
        setState(() {
          _handed = false;
          _tokenWhy =
              '${widget.host} still waits for a token after this one. Check that it may read '
              '${widget.project}\'s repositories, then give it again.';
        });
        return;
      }
      // The machine has made the account it could not make before: the connection can come up now.
      if (mounted && first && !(_progress?.waitsForToken ?? true)) await widget.connections.connect(widget.host);
    } on OrganizationRefused catch (refused) {
      if (mounted) setState(() => _lastRefusal = refused.words);
    } finally {
      if (mounted) setState(() => _giving = false);
    }
  }

  String get _words {
    if (_stopped case final stopped?) return stopped;
    final mine = _mine;
    final why = mine?.why;
    return switch (mine?.state) {
      'carried' => '${widget.host} carries ${widget.project}.',
      'held' || 'refused' =>
        '${widget.host} did not take ${widget.project}${why == null ? '' : ': $why'}. Its page says what to do.',
      _ when mine?.hasNoAddress == true =>
        '${widget.project} has no address yet: its Project Admin creates its Git repository first, and ${widget.host} takes it then.',
      _ when _handingOn =>
        'Handing on the token your Porelo-Vault declares for ${organizationForgeName(widget.view)} to '
            '${widget.host}${_handOnStep()}',
      _ when _handed && _lastRefusal != null => '${widget.host} did not answer: $_lastRefusal It goes on by itself.',
      _ when _wantsToken && _handed =>
        '${widget.host} has your token and takes ${widget.project} when it next reads the organization, within five '
            'minutes.',
      _ when _wantsToken => switch (widget.view) {
        final view? => organizationTokenWords(view, widget.host, project: widget.project),
        null => '${widget.host} waits for a token.',
      },
      _ when _progress?.refused != null =>
        '${widget.host} refused its last fetch and stays on what it took before: ${_progress!.refused}.',
      _ when _lastRefusal != null => '${widget.host} did not answer: $_lastRefusal It goes on by itself.',
      _ when _progress == null => 'Connecting to ${widget.host}…',
      _ => '${widget.host} takes ${widget.project} when it next reads the organization, within five minutes.',
    };
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final carried = _stopped == null && _mine?.state == 'carried';
    return AlertDialog(
      key: const Key('placing-project'),
      title: Text('Putting ${widget.project} on ${widget.host}'),
      content: SizedBox(
        width: Sizes.dialog,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (carried)
                Row(
                  key: const Key('placing-project.done'),
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.check, size: Sizes.mark, color: StateColours.of(scheme).working),
                    const SizedBox(width: Space.small),
                    const Text('Done · '),
                    Flexible(child: Text(_words, key: const Key('placing-project.words'))),
                  ],
                )
              else
                Text(_words, key: const Key('placing-project.words')),
              if (_tokenWhy case final why?) Text(why, key: const Key('placing-project.tokenWhy')),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Close')),
        if (_stopped == null &&
            !_ended &&
            !_handingOn &&
            (_giving || _wantsToken && !_handed) &&
            widget.onGiveToken != null)
          FilledButton(
            key: const Key('placing-project.giveToken'),
            onPressed: _giving ? null : () => unawaited(_give()),
            // While it runs it keeps its colour: greyed, it read as a button that had simply stopped working.
            style: FilledButton.styleFrom(
              disabledBackgroundColor: scheme.primary,
              disabledForegroundColor: scheme.onPrimary,
            ),
            child: _giving
                ? Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox.square(
                        dimension: Sizes.mark,
                        child: CircularProgressIndicator(strokeWidth: Sizes.spinnerStroke, color: scheme.onPrimary),
                      ),
                      const SizedBox(width: Space.small),
                      const Text('Handing the token over…'),
                    ],
                  )
                : Text('Give it my ${organizationForgeName(widget.view)} token…'),
          ),
      ],
    );
  }
}
