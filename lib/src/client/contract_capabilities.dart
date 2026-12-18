import '../wire/varlink_exception.dart';
import 'porelo_session.dart';
import 'refusals.dart';

/// What the contract of the running daemon declares, read off its interface description and asked once for each input.
///
/// A daemon is routinely older than the interface pointed at it, so a feature is offered only where its input is there.
class ContractCapabilities {
  /// Constructor taking the session whose daemon is asked.
  ContractCapabilities(this._session);

  final PoreloSession _session;

  Future<bool>? _startSteps;
  Future<bool>? _startCertify;
  Future<bool>? _startFrom;

  /// Whether Start declares `steps`, asked once.
  Future<bool> get startsSteps => _startSteps ??= _declares('Start', 'steps');

  /// Whether Start declares `certify`, asked once.
  Future<bool> get startsCertify => _startCertify ??= _declares('Start', 'certify');

  /// Whether Start declares `from`, asked once.
  Future<bool> get startsFrom => _startFrom ??= _declares('Start', 'from');

  final _asked = <(String, String?), Future<bool>>{};

  /// Whether Start declares [input], asked once; a read that failed is forgotten, so the next ask reads again.
  Future<bool> startDeclares(String input) => _once('Start', input);

  /// Whether CanStart declares [input]; asked as for [startDeclares].
  Future<bool> canStartDeclares(String input) => _once('CanStart', input);

  /// Whether the machine declares [method] at all; asked as for [startDeclares].
  Future<bool> declaresMethod(String method) => _once(method, null);

  Future<bool> _once(String method, String? input) async {
    final key = (method, input);
    final asked = _asked[key] ??= _declares(method, input);
    try {
      return await asked;
    } on Object {
      if (identical(_asked[key], asked)) _asked.remove(key);
      rethrow;
    }
  }

  /// Why this machine's Porelo cannot start work on several repositories whose rows [methods] list, in words, or null
  /// where it can: what it lacks is said before anything is chosen, and never left out of a start.
  Future<String?> whyNoSources(List<String> methods) async {
    final has = await Future.wait(<Future<bool>>[
      for (final input in const <String>['sources', 'checkout']) ...<Future<bool>>[
        startDeclares(input),
        canStartDeclares(input),
      ],
      for (final method in methods) declaresMethod(method),
    ]);
    return has.every((each) => each)
        ? null
        : "This machine's Porelo cannot start work on several repositories at once; it needs a newer Porelo.";
  }

  /// Why this machine's Porelo cannot start a discussion of an idea - every repository of a project read only - in
  /// words, or null where it can.
  Future<String?> whyNoDiscussion() async {
    if (!await startDeclares('allRepositories')) {
      return "This machine's Porelo cannot read every repository of a project for a discussion; it needs a newer "
          'Porelo.';
    }
    // Asked before the person chooses an agent: a start it would refuse for its rights is said here, not after.
    if (!await startDeclares('rights') || !await startDeclares('projectServices')) {
      return "This machine's Porelo cannot start a discussion with the rights its order names; it needs a "
          'newer Porelo.';
    }
    return null;
  }

  Future<bool> _declares(String method, String? input) async {
    final String description;
    try {
      description = await _session.contract();
    } on FeatureNotSupported {
      return false;
    } on VarlinkException catch (error) {
      if (error.name == 'org.varlink.service.InterfaceNotFound') return false;
      rethrow;
    }
    final idl = description.replaceAll(RegExp(r'#[^\n]*'), '');
    final start = RegExp('\\bmethod\\s+$method\\s*\\(').firstMatch(idl);
    if (start == null) return false;
    if (input == null) return true;
    var depth = 1;
    final inputs = StringBuffer();
    for (var at = start.end; at < idl.length; at++) {
      final character = idl[at];
      if (character == '(') depth++;
      if (character == ')') depth--;
      if (depth == 0) return RegExp('(?:^|,)\\s*$input\\s*:').hasMatch(inputs.toString());
      if (depth == 1) inputs.write(character);
    }
    return false;
  }
}
