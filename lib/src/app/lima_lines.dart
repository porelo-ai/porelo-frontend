import 'package:porelo_host/porelo_host.dart' show quoteForAShell;

import 'add_machine.dart';
import 'first_start.dart';
import 'host_session.dart' show poreloHost;
import 'installation_commands.dart' show installationEntry;
import 'lima_setup.dart';
import 'parts_there.dart' show featureOf;
import 'setup_options.dart';

const _script = '/root/porelo-setup.sh';

/// The lines that set Porelo up in a VM on this Mac, for a person who runs them in a terminal of the Mac themselves: the
/// VM [vm] is made first where it [isNew]. They do what the installation of this window does, with the same script and the
/// same [options], and end with the passphrase, which the person types there.
List<String> linesOnThisMac(
  AddMachine adding, {
  required String vm,
  required bool isNew,
  required SetupOptions options,
  String? porelo,
}) {
  final inside = 'limactl shell --workdir / ${quoteForAShell(vm)}';
  // The VM's own account, which a VM that is still to be made has no name for here yet.
  const user = r'"$(id -un)"';
  final arguments = options.besideTheUser().map(quoteForAShell).join(' ');
  final features = [for (final part in adding.wantedParts) ?featureOf(part)];
  return [
    if (isNew) ...LimaSetup.makesFor(vm),
    // It lies where only root writes. Where it could not be read, nothing arrives and the next line does not run.
    '${quoteForAShell(porelo ?? poreloHost())} setup-script | '
        "$inside sudo sh -c 'umask 077; cat > $_script && test -s $_script'",
    '$inside sh -c ${quoteForAShell('sudo sh $_script --user $user $arguments')}',
    if (features.isNotEmpty)
      '$inside sh -c ${quoteForAShell('sudo $installationEntry install ${features.join(' ')} --person $user')}',
    '$inside ${FirstStart.command.join(' ')}',
  ];
}
