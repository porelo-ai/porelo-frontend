import 'models.dart';

/// One reply from a task launch: a line, a step, or the result.
class StartProgress {
  /// A line the launch printed, or null on the final reply.
  final String? line;

  /// A streamed step, separate from a line of output.
  final StartStep? step;

  /// What the host asks this computer to certify before it goes on; null on all other replies.
  final StartCertify? certify;

  /// Steps retained in a final reply when the caller did not stream.
  final List<StartStep> steps;

  /// Container name of the started task, set on the final reply.
  final String? container;

  /// What the launch returned; zero is success. Set on the final reply.
  final int? exitCode;

  /// What Start did, or the refusal it answered with. Set on the final reply.
  final StartAction? action;

  /// Helpers started and recorded, for a task brought back. Null for one just created.
  final int? helpersStarted;

  /// How many helpers the task is recorded as having had.
  final int? helpersRecorded;

  /// What went wrong, per helper that did not come back.
  final List<String> problems;

  /// Set when the image the container was built from has changed since.
  final String imageDrift;

  /// Everything the launch printed. The contract fills it only for a caller that did not stream;
  /// one that streamed gathers the lines itself, because on a failure they are the reason.
  final List<String> output;

  /// The branch the work started from, once settled; null where the machine did not say.
  final String? baseBranch;

  /// Where [baseBranch] came from: `CHECKOUT`, `FROM`, `PROJECT` or `DEFAULT`, or another word a later Porelo adds.
  final String? baseSource;

  /// Why a start without a task name took the repository's name with a number, in the machine's words; null where it
  /// kept the first name, or named its task.
  final String? nameNote;

  /// Why a start ended without a task, or without bringing back the one it named, as the machine's word; set on the
  /// final reply of such a start and null otherwise. A word a later Porelo adds is kept as it came.
  final String? reason;

  /// The checkout this start made, on the final reply; null where it made none.
  final MadeCheckout? checkoutMade;

  /// Constructor taking every field.
  const StartProgress({
    this.line,
    this.step,
    this.certify,
    this.steps = const <StartStep>[],
    this.container,
    this.exitCode,
    this.action,
    this.helpersStarted,
    this.helpersRecorded,
    this.problems = const <String>[],
    this.imageDrift = '',
    this.output = const <String>[],
    this.baseBranch,
    this.baseSource,
    this.nameNote,
    this.reason,
    this.checkoutMade,
  });

  /// The same reply, carrying [lines] as what the launch printed.
  StartProgress withOutput(List<String> lines) => StartProgress(
    line: line,
    step: step,
    certify: certify,
    steps: steps,
    container: container,
    exitCode: exitCode,
    action: action,
    helpersStarted: helpersStarted,
    helpersRecorded: helpersRecorded,
    problems: problems,
    imageDrift: imageDrift,
    output: List<String>.unmodifiable(lines),
    baseBranch: baseBranch,
    baseSource: baseSource,
    nameNote: nameNote,
    reason: reason,
    checkoutMade: checkoutMade,
  );

  /// Reads one from a reply.
  factory StartProgress.from(Map<String, dynamic> map) {
    final line = map['line'];
    final step = map['step'];
    final certify = map['certify'];
    final steps = map['steps'];
    final container = map['container'];
    final exitCode = map['exitCode'];
    final action = map['action'];
    final started = map['helpersStarted'];
    final recorded = map['helpersRecorded'];
    final problems = map['problems'];
    final drift = map['imageDrift'];
    final output = map['output'];
    final baseBranch = map['baseBranch'];
    final baseSource = map['baseSource'];
    final nameNote = map['nameNote'];
    final reason = map['reason'];
    return StartProgress(
      line: line is String ? line : null,
      step: step is Map<String, dynamic> ? StartStep.from(step) : null,
      certify: certify is Map<String, dynamic> ? StartCertify.from(certify) : null,
      steps: steps is List ? steps.whereType<Map<String, dynamic>>().map(StartStep.from).toList() : const <StartStep>[],
      container: container is String ? container : null,
      exitCode: exitCode is num ? exitCode.toInt() : null,
      action: action is String ? StartAction(action) : null,
      helpersStarted: started is num ? started.toInt() : null,
      helpersRecorded: recorded is num ? recorded.toInt() : null,
      problems: problems is List ? problems.whereType<String>().toList() : const <String>[],
      imageDrift: drift is String ? drift : '',
      output: output is List ? output.whereType<String>().toList() : const <String>[],
      baseBranch: baseBranch is String && baseBranch.isNotEmpty ? baseBranch : null,
      baseSource: baseSource is String && baseSource.isNotEmpty ? baseSource : null,
      nameNote: nameNote is String && nameNote.isNotEmpty ? nameNote : null,
      reason: reason is String && reason.isNotEmpty ? reason : null,
      checkoutMade: MadeCheckout.read(map['checkoutMade']),
    );
  }

  /// Whether this is the last reply, carrying the result rather than output.
  bool get isResult => container != null || exitCode != null || action != null;
}

/// One reply from a build: a line it printed, or the result.
class PrepareProgress {
  /// A line the build printed, or null on the final reply.
  final String? line;

  /// `PREPARED`, `PREVIEWED`, `NO_SUCH_PROJECT` or `FAILED`. Null while output is still arriving.
  final String? outcome;

  /// The image that was built, or empty when nothing was.
  final String image;

  /// The depth actually used.
  ///
  /// **Read rather than assumed.** It comes back so a depth this build asked for and the daemon
  /// did not recognize is visible instead of being silently defaulted.
  final String rebuild;

  /// Why it failed, naming the step. Empty otherwise.
  final String detail;

  /// Constructor taking every field.
  const PrepareProgress({this.line, this.outcome, this.image = '', this.rebuild = '', this.detail = ''});

  /// Reads one from a reply.
  factory PrepareProgress.from(Map<String, dynamic> map) {
    final line = map['line'];
    final outcome = map['outcome'];
    return PrepareProgress(
      line: line is String ? line : null,
      outcome: outcome is String ? outcome : null,
      image: map['image'] is String ? map['image']! as String : '',
      rebuild: map['rebuild'] is String ? map['rebuild']! as String : '',
      detail: map['detail'] is String ? map['detail']! as String : '',
    );
  }

  /// Whether this is the last reply, carrying the result rather than output.
  bool get isResult => outcome != null;

  /// Whether an image was built.
  bool get built => outcome == 'PREPARED';
}
