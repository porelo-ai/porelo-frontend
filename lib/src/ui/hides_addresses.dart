import 'package:flutter/widgets.dart';

import '../app/hidden_values.dart';
import '../app/machines.dart';
import '../app/settings.dart';
import 'hidden_text.dart';

/// Hides the addresses of the person's servers in everything under it while they chose *Hide addresses*.
class HidesAddresses extends StatefulWidget {
  /// Creates it.
  const HidesAddresses({required this.settings, required this.machines, required this.child, super.key});

  /// What holds the choice, the kept setups and the unfinished one.
  final Settings settings;

  /// The machines watched.
  final Machines machines;

  /// The window.
  final Widget child;

  @override
  State<HidesAddresses> createState() => _HidesAddressesState();
}

class _HidesAddressesState extends State<HidesAddresses> {
  late final void Function() _letGo;

  /// The address behind each name this window wrote into the SSH configuration.
  final _behind = <String, String?>{};

  @override
  void initState() {
    super.initState();
    _letGo = hiddenValues.follow(_addresses);
    widget.machines.addListener(_addresses);
    widget.settings.addListener(_addresses);
    _addresses();
  }

  @override
  void didUpdateWidget(HidesAddresses old) {
    super.didUpdateWidget(old);
    if (old.machines != widget.machines) {
      old.machines.removeListener(_addresses);
      widget.machines.addListener(_addresses);
    }
    if (old.settings != widget.settings) {
      old.settings.removeListener(_addresses);
      widget.settings.addListener(_addresses);
    }
  }

  /// Every address known now, kept from here on: also while nothing is hidden, since a page may still show that of a
  /// machine forgotten before the person chose to hide.
  Iterable<String?> _addresses() {
    final settings = widget.settings;
    final all = [
      for (final machine in widget.machines.all)
        if (machine.hostCard case final card?)
          card.address
        else if (machine.needsATunnel) ...[
          // A bare word is a name of the SSH configuration, which stays; what it leads to does not.
          if (machine.host.contains(RegExp('[.:]'))) machine.host,
          _behind.putIfAbsent(machine.host, () => _written(machine.host)),
        ],
      for (final record in settings.hostUps.values) record.givenAddress,
      if (settings.setupDraft?['host'] case final String host) host,
    ];
    hiddenValues.keep(all);
    return all;
  }

  /// The address the SSH configuration leads [alias] to. One that cannot be read is said and stops no frame.
  String? _written(String alias) {
    try {
      return widget.machines.setup.addressWrittenFor(alias);
    } on Exception catch (error, stack) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stack,
          library: 'hidden addresses',
          context: ErrorDescription('while reading what $alias leads to'),
        ),
      );
      return null;
    }
  }

  @override
  void dispose() {
    widget.machines.removeListener(_addresses);
    widget.settings.removeListener(_addresses);
    _letGo();
    _hide(false);
    super.dispose();
  }

  static void _hide(bool on) {
    if (WidgetsBinding.instance case final HiddenText binding) binding.hiding = on ? hiddenValues : null;
  }

  @override
  Widget build(BuildContext context) {
    _hide(widget.settings.hideAddresses);
    return widget.child;
  }
}
