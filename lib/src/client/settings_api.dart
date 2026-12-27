import 'dart:async';

import 'package:porelo_contracts_daemon/projects.dart' as contract;
import 'package:porelo_contracts_daemon/vault.dart' as contract;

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
    final said = await _session.call(
      (transport) =>
          contract.ProjectsClient(transport).defaultRepositories(const contract.DefaultRepositoriesRequest()),
    );
    return said.repositories.map(DefaultRepository.from).toList();
  }

  /// Adds a repository to [defaultProject], under [name] where one is given: the one at the address [upstream], or the
  /// checkout at the path [checkout] on the machine, exactly one of the two. The same one again answers the entry
  /// already there, which is why the answer is the entry, never looked for by what was sent.
  ///
  /// What is kept for a checkout's subtrees is then kept for its entry too, also for one already there. Refused as
  /// `NoSuchCheckout`, and as `InvalidParameter` naming `checkout` for one that holds no commit.
  Future<DefaultRepository> addToDefault({String? upstream, String? checkout, String? name}) async {
    assert((upstream == null) != (checkout == null), 'an address or a checkout, never both');
    final said = await _session.call(
      (transport) => contract.ProjectsClient(transport).addToDefault(
        contract.AddToDefaultRequest(
          upstream: upstream,
          name: name == null || name.trim().isEmpty ? null : name.trim(),
          checkout: checkout,
        ),
      ),
    );
    return DefaultRepository.from(said.repository);
  }

  /// Takes [name] out of [defaultProject]. Its mirror, and anything waiting in it, stay; the deploy
  /// key the machine had for it is forgotten there and answered, to be removed at its forge.
  Future<({bool removed, List<MachineDeployKey> keys})> removeFromDefault(String name) async {
    final said = await _session.call(
      (transport) =>
          contract.ProjectsClient(transport).removeFromDefault(contract.RemoveFromDefaultRequest(name: name)),
    );
    return (removed: said.removed, keys: said.keys.map(MachineDeployKey.from).toList());
  }

  /// Takes [name], which a project of the organization names now, out of [defaultProject], through the removal
  /// [removeFromDefault] makes; refused with `DefaultRepositoryInUse` while a task of it works on the repository, and
  /// with `NoSuchDefaultRepository` for a name it does not have. A Porelo without LeaveDefault is asked
  /// RemoveFromDefault instead.
  Future<({bool removed, List<MachineDeployKey> keys})> leaveDefault(String name) async {
    try {
      final said = await _session.call(
        (transport) => contract.ProjectsClient(transport).leaveDefault(contract.LeaveDefaultRequest(name: name)),
      );
      return (removed: true, keys: said.keys.map(MachineDeployKey.from).toList());
    } on FeatureNotSupported {
      return removeFromDefault(name);
    }
  }

  /// The keys a project file may hold, as this machine's Porelo knows them.
  Future<ProjectFileSchema> projectFileSchema() async => ProjectFileSchema.from(
    await _session.call(
      (transport) => contract.ProjectsClient(transport).projectFileSchema(const contract.ProjectFileSchemaRequest()),
    ),
  );

  /// Checks a draft `project.yml` against this machine.
  Future<ProjectFileCheck> checkProjectFile(String text) async => ProjectFileCheck.from(
    await _session.call(
      (transport) => contract.ProjectsClient(transport).checkProjectFile(contract.CheckProjectFileRequest(text: text)),
    ),
  );

  /// Every destination declared on this machine, the one in force for each name first.
  Future<List<Destination>> destinations() async {
    final said = await _session.call(
      (transport) => contract.VaultClient(transport).destinations(const contract.DestinationsRequest()),
    );
    return said.destinations.map(Destination.from).toList();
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
    final said = await _session.call(
      (transport) => contract.VaultClient(transport).writeDestination(
        contract.WriteDestinationRequest(
          name: name,
          upstream: upstream,
          label: label,
          authHeader: authHeader,
          authPrefix: authPrefix,
          authQuery: authQuery,
          dryRun: dryRun ? true : null,
        ),
      ),
    );
    return (destination: Destination.from(said.destination), written: said.written);
  }

  /// Removes the user's own declaration of a destination.
  Future<({bool removed, String file})> removeDestination(String name) async {
    final said = await _session.call(
      (transport) => contract.VaultClient(transport).removeDestination(contract.RemoveDestinationRequest(name: name)),
    );
    return (removed: said.removed, file: said.file);
  }

  /// What a person has to authorize before work can use it: first what is open, then what changes.
  Stream<AuthorizationNeeded> authorizations() => _session
      .stream(
        (transport) => contract.VaultClient(transport).authorizationsStream(const contract.AuthorizationsRequest()),
      )
      .map(AuthorizationNeeded.from);

  /// Grants the authorization the vault entry [name] names, once, for this account's later tasks.
  /// Streams until it is settled: `needed` with the link, then granted, refused, expired or failed.
  Stream<AuthorizeProgress> authorize(String name) => _session
      .stream((transport) => contract.VaultClient(transport).authorizeStream(contract.AuthorizeRequest(name: name)))
      .map(AuthorizeProgress.from);
}
