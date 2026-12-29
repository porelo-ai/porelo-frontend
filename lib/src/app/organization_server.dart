import 'package:porelo_host/porelo_host.dart' show HostPreparationSettings;

import 'add_machine.dart';
import 'host_token_sources.dart' show HostTokenStep;
import 'parts_there.dart' show featuresWith;
import 'server_setup.dart';
import 'wanted_parts.dart';

/// The server of an organization that is added: what [AddMachine] was answered, handed to the [setup] that hands root's
/// login over and runs `porelo-host up`.
class OrganizationServer {
  /// Constructor taking the setup, whether this computer trusts a server's key already, and who gives it its token.
  OrganizationServer({required this.setup, required this.trusts, required this.token});

  /// Hands root's login over and sets the server up.
  final ServerSetup setup;

  /// Whether this computer trusts exactly this key for an address.
  final Future<bool> Function(String address, String key) trusts;

  /// Makes the step that gives a machine its forge token.
  final HostTokenStep Function(String host) token;

  HostTokenStep? _token;

  /// The step that gives it its forge token.
  HostTokenStep get tokenStep => _token ??= token(setup.name);

  /// Says to [adding] which organization this computer knows and which of its machines can be set up.
  void sayTo(AddMachine adding) {
    final name = setup.access?.organizationName;
    adding.organization = OrganizationHere(
      name: name ?? 'your organization',
      machines: setup.choices,
      whyNone: setup.choices.isEmpty ? setup.whyNotMachine : null,
    );
  }

  /// Takes what [adding] was answered on the steps before the login.
  Future<void> reach(AddMachine adding) async {
    setup
      ..name = adding.organizationMachine ?? ''
      ..address = adding.address
      ..firstLogin = adding.login;
    if (!setup.compared) await setup.fetchKnownKey(trusts);
  }

  /// Takes what it gets and for how many people.
  void choose(AddMachine adding) {
    // What this wizard does not ask, as the forge's limits, stays what it was.
    final before = setup.chosenBefore ?? const HostPreparationSettings();
    final chosen = before
        .withPeople(adding.people)
        .withFeatures(featuresWith([for (final part in adding.wantedParts) _features[part]!]));
    if (chosen.arguments.join(' ') != setup.chosen.arguments.join(' ')) setup.chosen = chosen;
  }

  static const _features = {
    WantedPart.filter: 'filter',
    WantedPart.chat: 'matrix',
    WantedPart.forge: 'forge',
    WantedPart.vms: 'vm-pool',
    WantedPart.gvisor: 'gvisor',
  };

  String? _filledFor;

  /// The number of people nobody typed: the wizard's own first one, or the one filled in here.
  String _filledPeople = AddMachine.onePerson;

  /// Goes on with a setup that was left for [machine] with [identity]: what was answered then stands, and nothing of an
  /// earlier setup is filled in over it.
  void goOnWith(String machine, IdentityWay identity) {
    _filledFor = machine;
    setup
      ..name = machine
      ..identityWay = identity;
  }

  /// Fills [adding] with what the machine chosen was set up with before, once for each machine.
  void fill(AddMachine adding) {
    final machine = adding.organizationMachine;
    if (machine == null || machine == _filledFor) return;
    _filledFor = machine;
    setup.name = machine;
    final before = setup.chosenBefore;
    if (before == null) return;
    // A number somebody typed stays.
    if (before.people case final people? when adding.peopleTyped == _filledPeople) {
      adding.peopleTyped = _filledPeople = '$people';
    }
    for (final MapEntry(key: part, value: feature) in _features.entries) {
      adding.want(part, wanted: before.has(feature));
    }
  }

  /// What runs on this computer for it, in one line.
  String get line => ['porelo-host up', setup.name, 'at', setup.address, ...setup.chosen.arguments].join(' ');

  /// Lets go of what was opened; a setup that runs goes on.
  void dispose() {
    _token?.dispose();
    setup.dispose();
  }
}
