import 'package:material_ui/material_ui.dart';

import '../../app/machines.dart';
import '../../app/product.dart';
import '../tokens.dart';

/// Says what this is, what every machine it watches runs and, in [blocksAbout], what each building block says of
/// itself.
void showAbout(BuildContext context, {required String version, required Machines machines, Widget? blocksAbout}) {
  showAboutDialog(
    context: context,
    applicationName: productName,
    applicationVersion: version,
    applicationLegalese:
        'The interface to Porelo: agent work in guarded containers, on '
        'machines you watch from here.',
    children: <Widget>[
      const SizedBox(height: Space.normal),
      for (final machine in machines.all)
        Text(
          '${machine.name}: ${switch (machines.watching(machine)?.info) {
            final info? => '${info.product} ${info.version}',
            null => 'not connected',
          }}',
        ),
      ?blocksAbout,
    ],
  );
}
