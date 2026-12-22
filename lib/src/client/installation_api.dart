import 'dart:async';

import 'package:porelo_contracts_daemon/machine.dart' as contract;

import 'models.dart';
import 'porelo_session.dart';

/// What a machine carries of Porelo: its installation and each feature, as porelo reads them.
///
/// The window never reads the installation's records itself; porelo joins them with the holders' records.
class InstallationApi {
  /// Constructor taking the session its calls go over.
  InstallationApi(this._session);

  final PoreloSession _session;

  /// The installation and each of its features. A Porelo without the call throws `FeatureNotSupported`; a reply with
  /// a kind or state this build does not know throws a [FormatException], never read as absent.
  Future<Installation> installation() async => Installation.from(
    await _session.call(
      (transport) => contract.MachineClient(transport).installation(const contract.InstallationRequest()),
    ),
  );
}
