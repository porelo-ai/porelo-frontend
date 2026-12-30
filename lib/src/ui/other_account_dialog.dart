import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../app/desk.dart';
import '../app/machines.dart';
import '../app/run_here.dart';
import '../wire/backend.dart' show NotNow;
import 'choice_field.dart';
import 'dialog_scroll.dart';
import 'setup_parts.dart';
import 'tokens.dart';

/// Asks in which account of a Lima VM or, on Windows, a WSL distribution a person set Porelo up, and has this window sign in as that one: of the VMs the last
/// look found, or for [instead] of that entry's VM. Whether they chose to set up a new Porelo instead is answered.
Future<bool> openOtherAccountDialog(BuildContext context, {required Machines machines, Machine? instead}) async =>
    (await _ask(context, OtherAccountDialog(machines: machines, instead: instead)))?.anew ?? false;

/// What the dialog was answered: whether a new Porelo is set up instead, and the machine in the account chosen.
typedef OtherAccountAnswer = ({bool anew, Machine? machine});

/// Asks the same of the WSL [distribution], which is not on the list yet, and adds it as [name] in the account chosen;
/// null where the person left it.
Future<OtherAccountAnswer?> askForTheOtherAccount(
  BuildContext context, {
  required Machines machines,
  required String name,
  required String distribution,
}) => _ask(context, OtherAccountDialog(machines: machines, adding: (name: name, distribution: distribution)));

Future<OtherAccountAnswer?> _ask(BuildContext context, OtherAccountDialog dialog) =>
    showDialog<OtherAccountAnswer>(context: context, barrierDismissible: false, builder: (_) => dialog);

/// The question which account of a VM this window signs in as. Only its yes has that account looked at.
class OtherAccountDialog extends StatefulWidget {
  /// Constructor taking the machines, and the entry that needs another account where there is one, or the machine that
  /// is being added.
  const OtherAccountDialog({required this.machines, this.instead, this.adding, super.key});

  /// The machines, which take the account.
  final Machines machines;

  /// The entry whose account lets nobody in any more, or null where no VM is this computer yet.
  final Machine? instead;

  /// The WSL distribution that is being added, and the name it gets; null where the list itself takes the account.
  final ({String name, String distribution})? adding;

  @override
  State<OtherAccountDialog> createState() => _OtherAccountDialogState();
}

class _OtherAccountDialogState extends State<OtherAccountDialog> {
  // The window reaches a distribution as any account by itself, and a VM only with a key that account accepts.
  final bool _inWsl = desk.isWindows;
  late final String _what = _inWsl ? 'WSL distribution' : 'VM';
  late final List<String> _vms = switch (widget.instead) {
    _ when widget.adding != null => [widget.adding!.distribution],
    final kept? => [_inWsl ? kept.distribution : kept.vm],
    null => [for (final each in widget.machines.porelosElsewhere) each.vm],
  };
  late String _vm = _vms.first;

  /// The accounts of the VM, or null while they are read or could not be.
  List<String>? _accounts;
  String? _account;
  String? _notRead;
  String? _refused;
  bool _trying = false;

  @override
  void initState() {
    super.initState();
    unawaited(_read());
  }

  Future<void> _read() async {
    final vm = _vm;
    setState(() {
      _accounts = null;
      _account = _notRead = _refused = null;
    });
    try {
      final found = await widget.machines.otherAccountsOf(vm, instead: widget.instead);
      if (!mounted || vm != _vm) return;
      setState(() {
        _accounts = found;
        _account = found.length == 1 ? found.single : null;
      });
    } on Exception catch (failed) {
      if (mounted && vm == _vm) setState(() => _notRead = _words(failed));
    }
  }

  Future<void> _use(String account) async {
    setState(() {
      _trying = true;
      _refused = null;
    });
    try {
      final machine = switch (widget.adding) {
        (:final name, :final distribution) => await widget.machines.addInAccount(
          name: name,
          distribution: distribution,
          account: account,
        ),
        null => await widget.machines.useAccount(vm: _vm, account: account, instead: widget.instead),
      };
      if (mounted) Navigator.of(context).pop((anew: false, machine: machine));
    } on Exception catch (failed) {
      if (mounted) setState(() => _refused = _words(failed));
    } finally {
      if (mounted) setState(() => _trying = false);
    }
  }

  static String _words(Exception failed) => switch (failed) {
    WorkspaceRefused(:final words) => words,
    NotNow(:final message) => message,
    _ => '$failed',
  };

  @override
  Widget build(BuildContext context) {
    final accounts = _accounts;
    final account = _account;
    final none = accounts != null && accounts.isEmpty;
    return AlertDialog(
      key: const Key('other-account-dialog'),
      title: const Text('Use Porelo in another account'),
      content: SizedBox(
        width: Sizes.dialogMedium,
        child: DialogScroll(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: Space.normal,
            children: [
              if (_vms.length > 1)
                ChoiceField<String>(
                  id: const Key('account-vm'),
                  label: _what,
                  choices: [for (final each in _vms) Choice(each, each)],
                  value: _vm,
                  onChanged: (chosen) {
                    if (chosen == null || chosen == _vm || _trying) return;
                    _vm = chosen;
                    unawaited(_read());
                  },
                ),
              if (_notRead case final why?)
                Text(
                  why,
                  key: const Key('accounts-not-read'),
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                )
              else if (accounts == null)
                ShortWait('Reading the accounts of $_vm…')
              else if (none)
                Text(
                  'The $_what $_vm has no other account of a person. '
                  '${_inWsl ? 'You can set up a new Porelo there; the next page says what it needs.' : 'You can set up a new Porelo in the account Lima signs in with.'}',
                  key: const Key('no-other-account'),
                )
              else ...[
                Text('In which account of the $_what $_vm did you set Porelo up?'),
                ChoiceField<String>(
                  id: const Key('account-name'),
                  label: 'Account in $_vm',
                  choices: [for (final each in accounts) Choice(each, each)],
                  value: account,
                  // Whole, however long: it may name the line that stayed in the account.
                  refused: switch (_refused) {
                    final why? => Text(
                      why,
                      key: const Key('account-refused'),
                      style: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(color: Theme.of(context).colorScheme.error),
                    ),
                    null => null,
                  },
                  onChanged: (chosen) {
                    if (_trying) return;
                    setState(() {
                      _account = chosen;
                      _refused = null;
                    });
                  },
                ),
                Text(
                  'If you say yes, this window looks whether Porelo is set up in that account, and in no other. Then it '
                  '${_inWsl ? 'works as that account in $_vm from now on.' : 'adds the key Lima signs in with to the keys '
                            'that account accepts, and signs in as that account from now on.'}',
                ),
                Text(
                  _inWsl
                      ? 'The WSL distribution keeps running, and so do its tasks. WSL goes on starting with the same '
                            'account as before.'
                      : 'The VM keeps running, and so do its tasks. Lima goes on signing in as before.',
                ),
                if (_trying) ShortWait('Signing in as $account…'),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          key: const Key('account-cancel'),
          onPressed: _trying ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        if (_notRead != null)
          FilledButton(
            key: const Key('accounts-again'),
            onPressed: () => unawaited(_read()),
            child: const Text('Try again'),
          )
        else if (none)
          FilledButton(
            key: const Key('account-new'),
            onPressed: () => Navigator.of(context).pop((anew: true, machine: null)),
            child: const Text('Set up a new one…'),
          )
        else
          FilledButton(
            key: const Key('account-yes'),
            onPressed: account == null || _trying ? null : () => unawaited(_use(account)),
            child: const Text('Yes, use this account'),
          ),
      ],
    );
  }
}
