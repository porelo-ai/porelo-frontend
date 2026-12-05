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
  Future<bool> get startsSteps => _startSteps ??= _declaresStartInput('steps');

  /// Whether Start declares `certify`, asked once.
  Future<bool> get startsCertify => _startCertify ??= _declaresStartInput('certify');

  /// Whether Start declares `from`, asked once.
  Future<bool> get startsFrom => _startFrom ??= _declaresStartInput('from');

  final _startDeclared = <String, Future<bool>>{};

  /// Whether Start declares [input], asked once; a read that failed is forgotten, so the next ask reads again.
  Future<bool> startDeclares(String input) async {
    final asked = _startDeclared[input] ??= _declaresStartInput(input);
    try {
      return await asked;
    } on Object {
      if (identical(_startDeclared[input], asked)) _startDeclared.remove(input);
      rethrow;
    }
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

  Future<bool> _declaresStartInput(String input) async {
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
    final start = RegExp(r'\bmethod\s+Start\s*\(').firstMatch(idl);
    if (start == null) return false;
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
