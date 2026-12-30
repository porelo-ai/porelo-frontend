import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'field_column.dart';
import 'dialog_scroll.dart';
import 'tokens.dart';

/// One question, whose values and controllers belong to the wizard's caller.
@immutable
class WizardStep {
  /// Declares what is asked, how it is checked, and what is reviewed before starting.
  const WizardStep({
    required this.title,
    required this.words,
    required this.panel,
    required this.check,
    required this.summary,
    this.beforeNext,
    this.shown,
    this.next,
    this.mayBeLast = false,
    this.saysWhyItself = false,
    this.foot,
  });

  /// Builds what stands between the fields and the buttons, for what arrives while the fields are used: it takes its
  /// room from their lower end, so none of them moves. Null for nothing.
  final WidgetBuilder? foot;

  /// Whether its fields say themselves what is still missing, so the reason is not said once more under *Next*.
  final bool saysWhyItself;

  /// Whether the review can be gone to from here at once, passing over the questions still to come.
  final bool mayBeLast;

  /// What going on from here is called; null for *Next*.
  final String? next;

  /// Whether the question has anything to ask now; false passes it over, its summary staying in the review. Null
  /// asks it always.
  final ValueGetter<bool>? shown;

  /// The short name in the step indicator.
  final String title;

  /// What the question is for and where its answers are found.
  final String words;

  /// Builds only this step's fields; the frame supplies scrolling and focus.
  final WidgetBuilder panel;

  /// Null when this step may advance, otherwise the reason it cannot.
  final ValueGetter<String?> check;

  /// Completes an external input check while this question is still shown.
  final Future<bool> Function()? beforeNext;

  /// Lines reviewed before an external action starts; never include secret values.
  final ValueGetter<List<String>> summary;
}

/// The external action's answer, independent of any particular service or process.
enum WizardActionState {
  /// Work is under way.
  running,

  /// Work is stopped for a person or an external answer.
  waiting,

  /// The external action confirmed completion.
  done,

  /// The action refused; its panel says why.
  refused,
}

/// A step after the review, whose owner runs and reports an external action.
@immutable
class WizardActionStep {
  /// Declares the action and the panel that explains its progress and refusals.
  const WizardActionStep({
    required this.title,
    required this.words,
    required this.panel,
    required this.run,
    required this.state,
    this.goesOnWhenLeft,
  });

  /// Whether its work now runs on by design once the wizard is left, with [words] or its panel saying where to find
  /// it; asked at the moment of leaving, as work refused or not started yet goes on nowhere.
  final ValueGetter<bool>? goesOnWhenLeft;

  /// The short name in the step indicator.
  final String title;

  /// What is happening and what the person may need to do.
  final String words;

  /// Progress, any stop, and the action's own refusal or completion.
  final WidgetBuilder panel;

  /// Starts work on entry, after the person explicitly starts or advances.
  final AsyncCallback run;

  /// The owner's current answer; only done permits advancing or finishing.
  final ValueGetter<WizardActionState> state;
}

/// Builds additional actions; [run] opens the progress panel before running one.
typedef WizardActionsBuilder = Widget Function(BuildContext context, Future<void> Function(AsyncCallback action) run);

/// A sequence of questions, a review, and optional external actions.
///
/// Rebuild this widget or notify [changes] when checks, summaries or action states change.
/// Values stay with the caller; the frame holds only navigation and confirmation state.
class Wizard extends StatefulWidget {
  /// Declares a wizard without any knowledge of the service it acts on.
  const Wizard({
    required this.title,
    required this.steps,
    required this.action,
    this.actionKey = const Key('wizard-start'),
    this.actionSteps = const [],
    this.changes,
    this.onFinish,
    this.reviewWords,
    this.actions,
    this.scrollController,
    this.goBackTo,
    this.start,
    this.canLeave,
    this.actionWords,
    this.firstStep,
    this.given,
    this.marksSteps = false,
    this.ofABlock = false,
    this.head,
    this.lead,
    this.leaveWords = 'Leave',
    this.titleAt,
    this.review,
    super.key,
  }) : assert(steps.length > 0),
       assert(actions == null || actionSteps.length > 0),
       assert(firstStep == null || firstStep < steps.length);

  /// Whether the steps stand as marks in a row under the title, in a wider dialog, in place of one line of words.
  final bool marksSteps;

  /// Whether it is a block's wizard, drawn in the approved look: the page named in the title with its step's number
  /// small beside it, [head] under it, a card 900 wide, and on the last page [lead] above one box with a row a step.
  final bool ofABlock;

  /// The line under the title that says what the work is; null or empty for none. Only a block's wizard draws it.
  final String Function()? head;

  /// What stands above the rows of the last page; null for nothing. Only a block's wizard draws it.
  final WidgetBuilder? lead;

  /// The title on the step of an index, the review's being the number of [steps]; null for [title] on every one.
  final String Function(int index)? titleAt;

  /// The review's content in place of every step's summary with its *Change*, for a wizard whose marks lead back.
  final WidgetBuilder? review;

  /// What leaving is called.
  final String leaveWords;

  /// The dialog's title.
  final String title;

  /// Introduces the review in the caller's own words.
  final String? reviewWords;

  /// Questions shown one at a time, followed by the generated review.
  final List<WizardStep> steps;

  /// The explicit decision on the review's start button.
  final String action;

  /// A caller's established handle for the review's start button.
  final Key actionKey;

  /// External steps run only after Check and start.
  final List<WizardActionStep> actionSteps;

  /// Optional notifications from controllers and external action owners.
  final Listenable? changes;

  /// Called after the final confirmed completion; otherwise the dialog closes.
  final VoidCallback? onFinish;

  /// Additional actions belonging to the caller, beside the frame's navigation.
  final WizardActionsBuilder? actions;

  /// Lets an action owner scroll its stop into view inside the current panel.
  final ScrollController? scrollController;

  /// Set by the caller to a question's index when what that question proved no longer holds; the wizard goes there.
  final ValueListenable<int?>? goBackTo;

  /// The review's start decision where no [actionSteps] follow: run on [action]'s button, the wizard closing with
  /// true once it answers true, and staying on the review, its caller saying why, when it answers false.
  final Future<bool> Function()? start;

  /// Whether *Leave* is offered now; null offers it always.
  final ValueGetter<bool>? canLeave;

  /// The review's start button's words, read on each redraw, in place of [action] where given.
  final ValueGetter<String>? actionWords;

  /// The question shown first, where the caller already holds the answers before it; null for the first one asked.
  final int? firstStep;

  /// Whether the person gave anything leaving would drop, where answers also fill in by themselves; null compares the
  /// summaries with those the wizard opened with.
  final ValueGetter<bool>? given;

  @override
  State<Wizard> createState() => _WizardState();
}

class _WizardState extends State<Wizard> {
  int _index = 0;
  bool _executing = false;

  /// Told to close, it keeps the picture it had while it fades: its caller lets go at once of what it is drawn from.
  bool _closing = false;
  Widget? _shown;
  final _startedActions = <int>{};
  bool _asking = false;
  bool _checking = false;
  String? _failed;

  /// Whether the question shown was reached by *Change* in the review, so Next goes back to the review.
  bool _changing = false;
  final _panel = GlobalKey();
  late final List<List<String>> _initial;

  @override
  void initState() {
    super.initState();
    _initial = [for (final step in widget.steps) List.of(step.summary())];
    _index = widget.firstStep ?? _shownFrom(0, 1);
    widget.changes?.addListener(_changed);
    widget.goBackTo?.addListener(_goBack);
    _focusFirst();
  }

  void _goBack() {
    final index = widget.goBackTo?.value;
    if (index == null || !mounted || index >= widget.steps.length) return;
    _startedActions.clear();
    _changing = false;
    _go(index);
  }

  /// The review's *Change* beside [index]'s answers: that question, and the review again on Next.
  void _change(int index) {
    if (_busy || _checking || index >= widget.steps.length) return;
    _changing = true;
    _go(index);
  }

  @override
  void didUpdateWidget(Wizard oldWidget) {
    super.didUpdateWidget(oldWidget);
    _index = _where(oldWidget.steps);
    if (oldWidget.changes != widget.changes) {
      oldWidget.changes?.removeListener(_changed);
      widget.changes?.addListener(_changed);
    }
  }

  @override
  void dispose() {
    widget.changes?.removeListener(_changed);
    widget.goBackTo?.removeListener(_goBack);
    super.dispose();
  }

  /// Where the step shown stands now that questions may have come or gone before it. One that went itself leaves the
  /// next in its place.
  int _where(List<WizardStep> before) {
    if (_index >= before.length) return _index + widget.steps.length - before.length;
    final title = before[_index].title;
    if (_index < widget.steps.length && widget.steps[_index].title == title) return _index;
    final at = widget.steps.indexWhere((each) => each.title == title);
    return at < 0 ? _index : at;
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  WizardActionStep? get _actionStep {
    final action = _index - widget.steps.length - 1;
    return action < 0 ? null : widget.actionSteps[action];
  }

  bool get _busy =>
      _executing ||
      _startedActions.any(
        (index) => switch (widget.actionSteps[index].state()) {
          WizardActionState.running || WizardActionState.waiting => true,
          _ => false,
        },
      );

  /// Whether the step shown is an action at work: going back has no meaning there, as the action goes on.
  bool get _actionRuns {
    final step = _actionStep;
    return step != null && (_executing || step.state() == WizardActionState.running);
  }

  /// Whether everything started goes on by design once the wizard is left, so leaving drops nothing.
  bool get _leavesFreely =>
      _startedActions.isNotEmpty &&
      _startedActions.every((index) => widget.actionSteps[index].goesOnWhenLeft?.call() ?? false);

  bool get _given =>
      _startedActions.isNotEmpty ||
      (widget.given?.call() ??
          !listEquals(_initial.expand((lines) => lines).toList(), [
            for (final step in widget.steps) ...step.summary(),
          ]));

  String? get _inputProblem {
    for (final step in widget.steps) {
      final reason = step.check();
      if (reason != null) return reason;
    }
    return null;
  }

  String? get _reason {
    if (_checking) return 'Wait for the input check to answer.';
    if (_executing && _actionStep == null) return 'Wait for the start to answer.';
    if (_index < widget.steps.length) return widget.steps[_index].check();
    if (_actionStep case final step?) {
      if (_failed != null) return _failed;
      if (_executing) return 'Wait for the action to answer.';
      return switch (step.state()) {
        WizardActionState.running => 'Wait for the action to answer.',
        WizardActionState.waiting => 'Complete what this step asks before going on.',
        WizardActionState.refused => 'This action was refused. Read its answer before trying again.',
        WizardActionState.done => null,
      };
    }
    return _inputProblem;
  }

  void _focusFirst() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!mounted) return;
    // Focus traversal alone may choose a picker before the first editable field.
    EditableTextState? first;
    void visit(Element element) {
      if (first != null) return;
      if (element is StatefulElement && element.state is EditableTextState) {
        final field = element.state as EditableTextState;
        if (field.widget.focusNode.canRequestFocus && !field.widget.readOnly) first = field;
      }
      element.visitChildren(visit);
    }

    (_panel.currentContext as Element?)?.visitChildren(visit);
    first?.widget.focusNode.requestFocus();
  });

  bool _asks(int index) => widget.steps[index].shown?.call() ?? true;

  /// The first question from [index] on, going by [by], that asks something now; the review where none after it does,
  /// and [index] itself where none before it does.
  int _shownFrom(int index, int by) {
    for (var at = index; at >= 0 && at < widget.steps.length; at += by) {
      if (_asks(at)) return at;
    }
    return by > 0 ? widget.steps.length : index;
  }

  void _go(int index) {
    // Only what holds the focus inside: taken from the dialog itself, it would go to the window behind.
    FocusScope.of(context).focusedChild?.unfocus();
    setState(() {
      _index = index;
      _failed = null;
    });
    _focusFirst();
  }

  /// Whether the mark of step [to] can be pressed: a step back always, one further on only where every answer before it
  /// holds, as [_next] asks it step by step.
  bool _mayGoTo(int to) {
    if (_busy || _checking || _executing || _actionStep != null) return false;
    if (to == _index || to > widget.steps.length || (to < widget.steps.length && !_asks(to))) return false;
    return to < _index || _problemBefore(to) == null;
  }

  /// Why the questions before [to] hold it, or null where none does.
  String? _problemBefore(int to) {
    for (var at = 0; at < to; at++) {
      if (!_asks(at)) continue;
      if (widget.steps[at].check() case final why?) return why;
    }
    return null;
  }

  Future<void> _goTo(int to) async {
    if (!_mayGoTo(to)) return;
    final from = _index;
    for (var at = from; at < to; at++) {
      if (_asks(at) && !await _accepted(at)) return;
      if (!mounted || _index != from) return;
    }
    // Asked again: what the checks found may have changed an answer.
    if (_mayGoTo(to)) _go(to);
  }

  /// Whether the external check of question [at] lets it go on.
  Future<bool> _accepted(int at) async {
    final check = widget.steps[at].beforeNext;
    if (check == null) return true;
    setState(() => _checking = true);
    try {
      return await check();
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  Future<bool> _confirm(String navigation) async {
    if (_asking) return false;
    _asking = true;
    try {
      return await showDialog<bool>(
            context: context,
            builder: (context) => AlertDialog(
              title: Text(navigation == 'back' ? 'Go back while work is unfinished?' : 'Leave this wizard?'),
              content: Text(
                _busy
                    ? 'The action is unfinished and may keep running. Keep track of its progress before leaving this step.'
                    : 'The values you gave will be dropped.',
              ),
              actions: [
                TextButton(
                  key: const Key('wizard-stay'),
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text('Stay'),
                ),
                FilledButton(
                  key: Key('wizard-confirm $navigation'),
                  onPressed: () => Navigator.pop(context, true),
                  child: Text(navigation == 'back' ? 'Go back' : 'Leave'),
                ),
              ],
            ),
          ) ??
          false;
    } finally {
      _asking = false;
    }
  }

  Future<void> _back() async {
    if (_index == 0 || _checking || _actionRuns) return;
    if (_busy && !await _confirm('back')) return;
    _changing = false;
    final to = _index <= widget.steps.length ? _shownFrom(_index - 1, -1) : _index - 1;
    if (mounted && (to < _index && (to >= widget.steps.length || _asks(to)))) _go(to);
  }

  /// Whether *Leave* is offered: never while the review's start runs, whose answer closes the wizard.
  bool get _mayLeave => (widget.canLeave?.call() ?? true) && !(_executing && widget.start != null);

  Future<void> _leave() async {
    if (!_mayLeave) return;
    if ((_given || _busy) && !_leavesFreely && !await _confirm('leave')) return;
    if (mounted) _close();
  }

  void _finish() {
    if (widget.onFinish case final finish?) {
      finish();
    } else {
      _close();
    }
  }

  void _close([bool? started]) {
    _closing = true;
    Navigator.of(context).pop(started);
  }

  Future<void> _next(int shownIndex) async {
    // A second pointer on an old Next button must never accept the unseen start decision.
    if (_index != shownIndex) return;
    // Recheck at the decision too, so a changed answer never bypasses its check.
    if (_reason != null) {
      _changed();
      return;
    }
    if (_index < widget.steps.length && widget.steps[_index].beforeNext != null) {
      final accepted = await _accepted(_index);
      if (!mounted || !accepted || _index != shownIndex || _reason != null) return;
    }
    // A question reached by Change goes back to the review, which checks every answer again before the start.
    if (_changing && _index < widget.steps.length) {
      _changing = false;
      _go(widget.steps.length);
      return;
    }
    if (_index == widget.steps.length && widget.actionSteps.isEmpty && widget.start != null) {
      await _startOnTheReview();
      return;
    }
    final last = widget.steps.length + widget.actionSteps.length;
    if (_index < widget.steps.length) {
      _go(_shownFrom(_index + 1, 1));
      return;
    }
    if (_index == last) {
      _finish();
      return;
    }
    _go(_index + 1);
    final action = _actionStep;
    if (action != null &&
        !(_startedActions.contains(_index - widget.steps.length - 1) &&
            (action.state() == WizardActionState.running || action.state() == WizardActionState.waiting))) {
      await _run(action.run);
    }
  }

  Future<void> _startOnTheReview() async {
    if (_executing) return;
    setState(() {
      _executing = true;
      _failed = null;
    });
    bool started;
    try {
      started = await widget.start!();
    } on Exception catch (error) {
      started = false;
      if (mounted) setState(() => _failed = 'The start failed: $error');
    } finally {
      if (mounted) setState(() => _executing = false);
    }
    if (started && mounted) _close(true);
  }

  Future<void> _run(AsyncCallback run) async {
    if (_executing) return;
    if (_actionStep == null) _go(widget.steps.length + 1);
    setState(() {
      _executing = true;
      _startedActions.add(_index - widget.steps.length - 1);
      _failed = null;
    });
    try {
      await run();
    } on Exception {
      if (mounted) setState(() => _failed = 'The action could not complete. Check its progress before trying again.');
    } finally {
      if (mounted) setState(() => _executing = false);
    }
  }

  /// The block's line under the title, or null where it hands none or an empty one.
  String? _head() {
    final head = widget.head?.call().trim() ?? '';
    return head.isEmpty ? null : head;
  }

  /// *Change* for the step at [index] on the last page, or null where the step is not asked or work runs; [inLine] makes
  /// it no taller than a line of text, as a block's row has it beside its title.
  Widget? _changeOf(int index, {bool inLine = false}) => !_busy && _asks(index)
      ? TextButton(
          key: Key('wizard-change $index'),
          style: inLine
              ? TextButton.styleFrom(
                  padding: EdgeInsets.zero,
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  visualDensity: VisualDensity.compact,
                )
              : null,
          onPressed: _checking ? null : () => _change(index),
          child: const Text('Change'),
        )
      : null;

  /// A block's last page: its lead, then one box with a row for each step, a line between two rows.
  Widget _blockReview(BuildContext context) {
    final rows = <Widget>[
      for (final (index, step) in widget.steps.indexed)
        _ReviewRow(title: step.title, lines: step.summary(), change: _changeOf(index, inLine: true)),
    ];
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Space.normal,
      children: [
        if (widget.lead case final lead?) lead(context),
        DecoratedBox(
          key: const Key('wizard-review-rows'),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(Radii.small),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (index, row) in rows.indexed) ...[
                if (index > 0) const Divider(height: Sizes.divider, indent: Space.wide, endIndent: Space.wide),
                row,
              ],
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => _closing ? _shown ?? _draw(context) : _shown = _draw(context);

  Widget _draw(BuildContext context) {
    final question = _index < widget.steps.length ? widget.steps[_index] : null;
    final action = _actionStep;
    final review = question == null && action == null;
    final title = question?.title ?? action?.title ?? (widget.ofABlock ? 'Review' : 'Check and start');
    final state = action == null
        ? null
        : _failed != null
        ? WizardActionState.refused
        : _executing
        ? WizardActionState.running
        : action.state();
    final words =
        question?.words ??
        action?.words ??
        widget.reviewWords ??
        (widget.ofABlock ? '' : 'Check every answer before starting.');
    final reason = _reason;
    final toReview = question?.mayBeLast ?? false;
    final said =
        (question?.saysWhyItself ?? false ? null : reason) ??
        (review ? _failed : null) ??
        (toReview ? _problemBefore(widget.steps.length) : null);
    final shownIndex = _index;
    final steps = widget.steps.length + widget.actionSteps.length + 1;
    // A block's card is 900 wide, narrower where the window is.
    final width = widget.ofABlock
        ? math.max(
            0.0,
            math.min(Sizes.blockWizard, MediaQuery.sizeOf(context).width - 2 * Space.wide - 2 * Space.loose),
          )
        : widget.marksSteps
        ? Sizes.startWizard
        : Sizes.dialogMedium;
    final back = _index > _shownFrom(0, 1) && !_actionRuns && !_executing
        ? TextButton(key: const Key('wizard-back'), onPressed: _back, child: const Text('Back'))
        : null;
    final buttons = Wrap(
      alignment: WrapAlignment.end,
      spacing: Space.small,
      runSpacing: Space.small,
      children: [
        if (widget.actions case final actions?) actions(context, _run),
        if (_mayLeave) TextButton(key: const Key('wizard-leave'), onPressed: _leave, child: Text(widget.leaveWords)),
        if (!widget.marksSteps) ?back,
        if (toReview)
          OutlinedButton(
            key: const Key('wizard-next'),
            onPressed: reason == null ? () => _next(shownIndex) : null,
            child: Text(question?.next ?? 'Next'),
          ),
        if (toReview)
          FilledButton(
            key: const Key('wizard-to-review'),
            onPressed: _mayGoTo(widget.steps.length) ? () => _goTo(widget.steps.length) : null,
            child: const Text('Check and start'),
          )
        else
          FilledButton(
            key: review ? widget.actionKey : const Key('wizard-next'),
            onPressed: reason == null ? () => _next(shownIndex) : null,
            child: Text(
              review
                  ? (widget.actionWords?.call() ?? widget.action)
                  : action != null && _index == widget.steps.length + widget.actionSteps.length
                  ? 'Finish'
                  : question?.next ?? 'Next',
            ),
          ),
      ],
    );
    return WizardFrame(
      title: widget.ofABlock
          ? _BlockTitle(title: '${widget.title} — $title', step: 'Step ${_index + 1} of $steps', head: _head())
          : Text(widget.titleAt?.call(_index) ?? widget.title),
      at: widget.marksSteps
          ? StepMarks(
              titles: <String>[
                for (final step in widget.steps) step.title,
                'Check and start',
                for (final step in widget.actionSteps) step.title,
              ],
              at: _index,
              onPressed: (index) => _mayGoTo(index) ? () => _goTo(index) : null,
            )
          : widget.ofABlock
          ? null
          : Text('Step ${_index + 1} of $steps — $title'),
      marksSteps: widget.marksSteps,
      width: width,
      scrollKey: ValueKey<int>(_index),
      scrollController: widget.scrollController,
      foot: question?.foot,
      back: widget.marksSteps ? back : null,
      buttons: buttons,
      said: said,
      onLeave: () => unawaited(_leave()),
      children: [
        if (words.isNotEmpty) Text(words, style: widget.marksSteps ? Theme.of(context).textTheme.bodySmall : null),
        // A step without words says itself why it was refused.
        if (state != null && !(state == WizardActionState.refused && words.isEmpty)) Text(state.name),
        KeyedSubtree(
          key: _panel,
          child:
              question?.panel(context) ??
              action?.panel(context) ??
              widget.review?.call(context) ??
              (widget.ofABlock ? _blockReview(context) : null) ??
              Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: Space.small,
                children: [
                  for (final (index, step) in widget.steps.indexed) ...[
                    Row(
                      children: [
                        Expanded(child: Text(step.title, style: Theme.of(context).textTheme.titleSmall)),
                        ?_changeOf(index),
                      ],
                    ),
                    for (final line in step.summary()) Text(line),
                  ],
                ],
              ),
        ),
      ],
    );
  }
}

/// What every wizard looks like: the title, where it stands, what scrolls, and the buttons with the reason why one of
/// them cannot be pressed.
class WizardFrame extends StatelessWidget {
  /// Declares what stands in each place.
  const WizardFrame({
    required this.title,
    required this.at,
    required this.scrollKey,
    required this.children,
    required this.buttons,
    required this.onLeave,
    this.width = Sizes.dialogMedium,
    this.marksSteps = false,
    this.scrollController,
    this.foot,
    this.back,
    this.said,
    super.key,
  });

  /// The dialog's title.
  final Widget title;

  /// The step shown among all; null where the title says it.
  final Widget? at;

  /// Another one for each step, so that each begins at its top.
  final Key scrollKey;

  /// What the step shows, under each other.
  final List<Widget> children;

  /// The buttons, the one that goes on last.
  final Widget buttons;

  /// Asked where the person puts the dialog away.
  final VoidCallback onLeave;

  /// How wide the content is.
  final double width;

  /// Whether [at] is a row of marks, in a dialog of one height.
  final bool marksSteps;

  /// Scrolls what the step shows.
  final ScrollController? scrollController;

  /// What stands between the content and the buttons.
  final WidgetBuilder? foot;

  /// *Back* at the far side from [buttons], where it does not stand among them.
  final Widget? back;

  /// Why the button that goes on cannot be pressed, or null.
  final String? said;

  /// How much of the dialog's height [foot] takes at most, and scrolls beyond: the fields keep the larger part.
  static const _footShare = 0.3;

  @override
  Widget build(BuildContext context) {
    final said = this.said;
    final at = this.at;
    // A low window keeps its room for the fields, not for the space around them.
    final low = marksSteps && MediaQuery.sizeOf(context).height < Sizes.startWizardHeight;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) onLeave();
      },
      child: AlertDialog(
        insetPadding: EdgeInsets.symmetric(horizontal: Space.wide, vertical: low ? Space.small : Space.wide),
        // One height for every step, or each answer that arrives would move what the person is about to click.
        constraints: marksSteps ? const BoxConstraints(maxHeight: Sizes.startWizardHeight) : null,
        title: title,
        // The scrollbar stands in the dialog's margin, so that what scrolls ends flush with the steps and the buttons.
        contentPadding: marksSteps
            ? EdgeInsets.fromLTRB(
                Space.loose,
                low ? Space.small : Space.wide,
                Space.loose - Space.normal,
                low ? 0 : Space.loose,
              )
            : null,
        content: SizedBox(
          width: marksSteps ? width + Space.normal : width,
          child: Column(
            mainAxisSize: marksSteps ? MainAxisSize.max : MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: Space.normal,
            children: [
              if (at != null)
                marksSteps
                    ? Padding(
                        padding: const EdgeInsets.only(right: Space.normal),
                        child: at,
                      )
                    : at,
              Flexible(
                fit: marksSteps ? FlexFit.tight : FlexFit.loose,
                child: DialogScroll(
                  key: scrollKey,
                  controller: scrollController,
                  child: FieldColumn(children: children),
                ),
              ),
              if (foot case final foot?)
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: math.min(Sizes.startWizardHeight, MediaQuery.sizeOf(context).height) * _footShare,
                  ),
                  // As wide as the fields, which keep clear of their scrollbar.
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.only(right: Space.normal),
                    child: foot(context),
                  ),
                ),
            ],
          ),
        ),
        actions: [
          SizedBox(
            width: width,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                if (marksSteps) ...[
                  // Above the buttons, which then stay at the dialog's foot when it comes or goes.
                  if (said != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: Space.small),
                      child: Text(said, textAlign: TextAlign.end),
                    ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      back ?? const SizedBox.shrink(),
                      Flexible(child: buttons),
                    ],
                  ),
                ] else
                  buttons,
                if (said != null && !marksSteps)
                  Padding(
                    padding: const EdgeInsets.only(top: Space.small),
                    child: Text(said, textAlign: TextAlign.end),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A wizard's steps in a row, each a numbered mark that leads to it: those behind ticked, the one shown filled. Up to
/// [_beside] steps stand named beside their marks, more of them under their marks.
class StepMarks extends StatelessWidget {
  /// Constructor taking the steps' names, the one shown and what pressing a mark does.
  const StepMarks({required this.titles, required this.at, required this.onPressed, super.key});

  static const _beside = 5;

  /// What the steps are called.
  final List<String> titles;

  /// The step shown.
  final int at;

  /// What pressing the mark of a step does; null where it cannot be gone to now.
  final VoidCallback? Function(int index) onPressed;

  @override
  Widget build(BuildContext context) => Semantics(
    key: ValueKey<String>('wizard-at ${at + 1}'),
    container: true,
    label: 'Step ${at + 1} of ${titles.length}: ${titles[at]}',
    child: LayoutBuilder(
      builder: (context, room) {
        if (titles.length > _beside) return _namesBelow(context);
        final every = _every(context) <= room.maxWidth;
        return Row(
          spacing: Space.small,
          children: <Widget>[
            for (var index = 0; index < titles.length; index++) ...<Widget>[
              if (index > 0) const Expanded(child: Divider()),
              if (every || index != at)
                _step(context, index, named: every)
              else
                Flexible(flex: titles.length, child: _step(context, index, named: true)),
            ],
          ],
        );
      },
    ),
  );

  Widget _namesBelow(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: <Widget>[
      for (final (index, title) in titles.indexed)
        Expanded(
          child: _pressed(
            index,
            Column(
              spacing: Space.tight,
              children: <Widget>[
                Row(
                  spacing: Space.small,
                  children: <Widget>[
                    Expanded(child: index == 0 ? const SizedBox.shrink() : const Divider()),
                    _mark(context, index),
                    Expanded(child: index == titles.length - 1 ? const SizedBox.shrink() : const Divider()),
                  ],
                ),
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: _style(context, index)?.copyWith(fontSize: Theme.of(context).textTheme.bodySmall?.fontSize),
                ),
              ],
            ),
          ),
        ),
    ],
  );

  Widget _step(BuildContext context, int index, {required bool named}) => _pressed(
    index,
    Row(
      mainAxisSize: MainAxisSize.min,
      spacing: Space.small,
      children: <Widget>[
        _mark(context, index),
        if (named)
          Flexible(
            child: Text(titles[index], overflow: TextOverflow.ellipsis, style: _style(context, index)),
          ),
      ],
    ),
  );

  /// The mark of the step [index] with its name, leading to it.
  Widget _pressed(int index, Widget child) {
    final go = onPressed(index);
    return Semantics(
      button: index != at,
      enabled: index == at ? null : go != null,
      label: 'Step ${index + 1}: ${titles[index]}',
      excludeSemantics: true,
      onTap: go,
      child: InkWell(
        key: ValueKey<String>('wizard-step ${index + 1}'),
        onTap: go,
        borderRadius: BorderRadius.circular(Sizes.wizardMarkRadius),
        child: child,
      ),
    );
  }

  TextStyle? _style(BuildContext context, int index) => Theme.of(context).textTheme.bodyMedium?.copyWith(
    // Without it five steps stand named in one line.
    letterSpacing: 0,
    fontWeight: index == at ? FontWeight.w500 : null,
    color: index == at ? null : Theme.of(context).colorScheme.onSurfaceVariant,
  );

  /// How wide the row is with every step named, each line between two of them at its shortest.
  double _every(BuildContext context) {
    var width =
        titles.length * (Sizes.wizardMark + Space.small) + (titles.length - 1) * (Space.small * 2 + Space.normal);
    for (final (index, title) in titles.indexed) {
      final words = TextPainter(
        text: TextSpan(text: title, style: _style(context, index)),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
      )..layout();
      width += words.width;
      words.dispose();
    }
    return width;
  }

  Widget _mark(BuildContext context, int index) {
    final scheme = Theme.of(context).colorScheme;
    final reached = index <= at;
    return CircleAvatar(
      radius: Sizes.wizardMarkRadius,
      backgroundColor: reached ? scheme.primary : scheme.outlineVariant,
      foregroundColor: reached ? scheme.onPrimary : scheme.onSurfaceVariant,
      child: index < at
          ? const Icon(Icons.check, size: Sizes.mark)
          : Text('${index + 1}', style: const TextStyle(fontSize: Sizes.mark * 0.8)),
    );
  }
}

/// A block's wizard's title: the page named in it with its step's number small beside it, the block's head under it.
class _BlockTitle extends StatelessWidget {
  const _BlockTitle({required this.title, required this.step, required this.head});

  final String title;
  final String step;
  final String? head;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: Space.small,
      children: [
        Wrap(
          spacing: Space.normal,
          runSpacing: Space.tight,
          crossAxisAlignment: WrapCrossAlignment.end,
          children: [
            Text(title, key: const Key('wizard-title')),
            Text(step, key: const Key('wizard-step'), style: theme.textTheme.bodySmall),
          ],
        ),
        if (head case final head?)
          Text(
            head,
            key: const Key('wizard-head'),
            style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
      ],
    );
  }
}

/// One step's row on a block's last page: its title at the left, its lines in the middle, the first normal and the
/// others smaller and muted, *Change* at the right; where the box is narrow, title and *Change* share a line above them.
class _ReviewRow extends StatelessWidget {
  const _ReviewRow({required this.title, required this.lines, required this.change});

  final String title;
  final List<String> lines;
  final Widget? change;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    final text = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: Space.tight,
      children: [for (final (index, line) in lines.indexed) Text(line, style: index == 0 ? null : muted)],
    );
    final heading = Text(title);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Space.wide, vertical: Space.normal),
      child: LayoutBuilder(
        builder: (context, constraints) => constraints.maxWidth < Sizes.reviewRowNarrow
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: Space.tight,
                children: [
                  Row(
                    children: [
                      Expanded(child: heading),
                      ?change,
                    ],
                  ),
                  text,
                ],
              )
            : Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: Space.normal,
                children: [
                  SizedBox(width: Sizes.reviewRowTitle, child: heading),
                  Expanded(child: text),
                  ?change,
                ],
              ),
      ),
    );
  }
}
