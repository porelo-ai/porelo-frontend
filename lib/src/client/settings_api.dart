import 'dart:async';

import 'models.dart';
import 'porelo_session.dart';
import 'refusals.dart';

/// What a machine and its projects are set to: default repositories, the project file, and destinations.
///
/// Every call goes over the one [PoreloSession] it was given, and none opens a session of its own.
class SettingsApi {
  /// Constructor taking the session its calls go over.
  SettingsApi(this._session);

  final PoreloSession _session;

  /// The repositories worked on in the Default project, in [defaultProject].
  Future<List<DefaultRepository>> defaultRepositories() async {
    final reply = await _session.call('DefaultRepositories');
    final listed = reply['repositories'];
    return listed is List
        ? listed.whereType<Map<String, dynamic>>().map(DefaultRepository.from).toList()
        : const <DefaultRepository>[];
  }

  /// The repositories of [defaultProject] that a project of the organization names, each with that project and its
  /// key there; empty where the organization names none. A Porelo without it throws [FeatureNotSupported].
  Future<List<NamedDefaultRepository>> namedDefaultRepositories() async {
    final reply = await _session.call('NamedDefaultRepositories');
    final listed = reply['repositories'];
    return listed is List
        ? listed.whereType<Map<String, dynamic>>().map(NamedDefaultRepository.from).toList()
        : const <NamedDefaultRepository>[];
  }

  /// Adds the repository at [upstream] to [defaultProject], under [name] where one is given. The
  /// same address again answers the one already there.
  ///
  /// [checkout] is the path, on the machine, of the checkout it was found by: what is kept for that checkout's subtrees
  /// is then kept for the repository too, also for one already there. Refused as `NoSuchCheckout` or `NotThatCheckout`.
  Future<DefaultRepository> addToDefault(String upstream, {String? name, String? checkout}) async {
    final reply = await _session.call('AddToDefault', <String, dynamic>{
      'upstream': upstream,
      if (name != null && name.trim().isNotEmpty) 'name': name.trim(),
      'checkout': ?checkout,
    });
    final repository = reply['repository'];
    return DefaultRepository.from(repository is Map<String, dynamic> ? repository : const <String, dynamic>{});
  }

  /// Takes [name] out of [defaultProject]. Its mirror, and anything waiting in it, stay; the deploy
  /// key the machine had for it is forgotten there and answered, to be removed at its forge.
  Future<({bool removed, List<MachineDeployKey> keys})> removeFromDefault(String name) async {
    final reply = await _session.call('RemoveFromDefault', <String, dynamic>{'name': name});
    final keys = reply['keys'];
    return (
      removed: reply['removed'] == true,
      keys: keys is List
          ? keys.whereType<Map<String, dynamic>>().map(MachineDeployKey.from).toList()
          : const <MachineDeployKey>[],
    );
  }

  /// Takes [name], which a project of the organization names now, out of [defaultProject], through the removal
  /// [removeFromDefault] makes; refused with `DefaultRepositoryInUse` while a task of it works on the repository, and
  /// with `NoSuchDefaultRepository` for a name it does not have. A Porelo without LeaveDefault is asked
  /// RemoveFromDefault instead.
  Future<({bool removed, List<MachineDeployKey> keys})> leaveDefault(String name) async {
    final Map<String, dynamic> reply;
    try {
      reply = await _session.call('LeaveDefault', <String, dynamic>{'name': name});
    } on FeatureNotSupported {
      return removeFromDefault(name);
    }
    final keys = reply['keys'];
    return (
      removed: reply['removed'] is Map,
      keys: keys is List
          ? keys.whereType<Map<String, dynamic>>().map(MachineDeployKey.from).toList()
          : const <MachineDeployKey>[],
    );
  }

  /// The keys a project file may hold, as this machine's Porelo knows them.
  Future<ProjectFileSchema> projectFileSchema() async =>
      ProjectFileSchema.from(await _session.call('ProjectFileSchema'));

  /// Checks a draft `project.yml` against this machine.
  Future<ProjectFileCheck> checkProjectFile(String text) async =>
      ProjectFileCheck.from(await _session.call('CheckProjectFile', <String, dynamic>{'text': text}));

  /// Every destination declared on this machine, the one in force for each name first.
  Future<List<Destination>> destinations() async {
    final reply = await _session.call('Destinations', const <String, dynamic>{});
    final list = reply['destinations'];
    return list is List ? list.whereType<Map<String, dynamic>>().map(Destination.from).toList() : const <Destination>[];
  }

  /// Declares a destination in the user's own directory; with [dryRun], says what would be written.
  Future<({Destination destination, bool written})> writeDestination({
    required String name,
    required String upstream,
    String? label,
    String? authHeader,
    String? authPrefix,
    String? authQuery,
    bool dryRun = false,
  }) async {
    final reply = await _session.call('WriteDestination', <String, dynamic>{
      'name': name,
      'upstream': upstream,
      'label': ?label,
      'authHeader': ?authHeader,
      'authPrefix': ?authPrefix,
      'authQuery': ?authQuery,
      if (dryRun) 'dryRun': true,
    });
    final destination = reply['destination'];
    return (
      destination: Destination.from(destination is Map<String, dynamic> ? destination : const <String, dynamic>{}),
      written: reply['written'] == true,
    );
  }

  /// Removes the user's own declaration of a destination.
  Future<({bool removed, String file})> removeDestination(String name) async {
    final reply = await _session.call('RemoveDestination', <String, dynamic>{'name': name});
    return (removed: reply['removed'] == true, file: reply['file'] is String ? reply['file'] as String : '');
  }

  /// What a person has to authorize before work can use it: first what is open, then what changes.
  Stream<AuthorizationNeeded> authorizations() => _session.callMore('Authorizations').map(AuthorizationNeeded.from);

  /// Grants the authorization the vault entry [name] names, once, for this account's later tasks.
  /// Streams until it is settled: `needed` with the link, then granted, refused, expired or failed.
  Stream<AuthorizeProgress> authorize(String name) =>
      _session.callMore('Authorize', <String, dynamic>{'name': name}).map(AuthorizeProgress.from);
}
