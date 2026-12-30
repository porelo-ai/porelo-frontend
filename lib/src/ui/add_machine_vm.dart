import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:porelo_contracts_daemon/setup.dart' show OperatingSystem;

import '../app/add_machine.dart';
import '../app/lima.dart';
import '../app/lima_setup.dart';
import 'setup_parts.dart';

/// What a person answers about the VM on this Mac: a new one with its memory, or one Lima has already. **Nothing is made
/// here**: that is the installation's.
class VmAnswers extends ChangeNotifier {
  /// Constructor taking the setup, which this disposes, and the VMs on the list of machines already.
  VmAnswers(this.setup, {this.watched = const <String>{}}) {
    setup.addListener(_followed);
  }

  /// Asks Lima, and later makes the VM.
  final LimaSetup setup;

  /// The VMs not offered.
  final Set<String> watched;

  /// The memory typed for a new VM, in GB.
  final memory = TextEditingController();
  bool _proposed = false;
  String? _there;
  bool _lookedAt = false;
  bool _disposed = false;

  /// The VM chosen of those Lima has, or null for a new one.
  String? get there => _there;

  set there(String? value) {
    if (value == _there) return;
    _there = value;
    _lookedAt = false;
    setup.choose(null);
    notifyListeners();
  }

  /// Which VM this is about: the one chosen, or the one that is made.
  String get vm => _there ?? setup.vmName;

  /// Takes the VM a setup that was left was about, once Lima said which there are: a VM made by it is there by now, and
  /// is never made a second time.
  void takeLeft(String vm, String memoryTyped) {
    if (memoryTyped.isNotEmpty) memory.text = memoryTyped;
    there = others.any((each) => each.name == vm) ? vm : null;
  }

  /// Whether Lima or the VM is asked now.
  bool get busy => setup.busy || setup.checks.busy;

  /// Whether Lima said which VMs there are, so there is something to answer.
  bool get asksForAVm => setup.vms != null;

  /// The VMs that can be chosen.
  List<LimaVm> get others => [
    for (final each in setup.vms ?? const <LimaVm>[])
      if (!watched.contains(each.name)) each,
  ];

  /// Whether the VM chosen was looked at and cannot be used as it is.
  bool get refused => _lookedAt && !busy && ready == null && !setup.offersTheSetup;

  /// The VM chosen, where Porelo runs in it already.
  ({String vm, String hostKey})? get ready => _lookedAt ? setup.ready : null;

  /// Why this cannot be gone on with, or null.
  String? get whyNot => _there == null ? setup.memoryRefused(memory.text) : null;

  /// The memory of a new VM in GB, or null where what is typed is refused.
  int? get memoryGb => whyNot == null ? int.tryParse(memory.text.trim()) : null;

  /// What the VM runs: a new one the image it is made from, one that is there what it said.
  OperatingSystem? get system {
    if (_there == null) {
      return OperatingSystem(id: 'ubuntu', version: '26.04', name: 'Ubuntu 26.04', processor: setup.processor);
    }
    final said = setup.checks.system;
    return said == null
        ? null
        : OperatingSystem(id: said.id, version: said.version, name: said.name, processor: setup.processor);
  }

  void _followed() {
    final has = setup.macMemoryGb;
    if (!_proposed && has != null) {
      _proposed = true;
      memory.text = '${has < 2 ? 1 : has ~/ 2}';
    }
    if (!_disposed) notifyListeners();
  }

  /// Says that the memory typed changed.
  void typed() => notifyListeners();

  /// Asks Lima which VMs there are.
  Future<void> look() async {
    _lookedAt = false;
    await setup.look();
    if (!_disposed && setup.vms != null) await setup.readMemory();
  }

  /// Looks at the VM chosen, and changes nothing in it.
  Future<void> lookAtIt() async {
    final vm = _there;
    if (vm == null) return;
    setup.choose(vm);
    _lookedAt = true;
    await setup.check();
  }

  /// Whether the next step can be shown: at once for a new VM, for one that is there once it was looked at.
  Future<bool> goOn() async {
    if (_there == null) return whyNot == null;
    await lookAtIt();
    return !_disposed && setup.offersTheSetup;
  }

  @override
  void dispose() {
    _disposed = true;
    setup
      ..removeListener(_followed)
      ..dispose();
    memory.dispose();
    super.dispose();
  }
}

/// The step *The VM* on a Mac.
List<Widget> vmPage(BuildContext context, VmAnswers vm, AddMachine adding) {
  final setup = vm.setup;
  Widget words(String said) => Text(said, style: Theme.of(context).textTheme.bodySmall);
  if (!vm.busy && setup.lima.limactl == null) {
    return <Widget>[
      words(
        'The VM is made with the program Lima, which is not installed on this Mac yet. Run this line in a terminal, '
        'then check again:',
      ),
      const CopiedLines('brew install lima', linesKey: Key('lima-install'), copyKey: Key('lima-copy-install')),
    ];
  }
  if (!vm.asksForAVm) {
    return <Widget>[
      if (vm.busy)
        const ShortWait('Asking Lima which VMs there are…')
      else ...<Widget>[
        words('Lima did not say which VMs there are.'),
        for (final finding in setup.findings) _finding(finding),
      ],
    ];
  }
  final has = setup.macMemoryGb;
  final gb = vm.memoryGb;
  final definition = setup.definition(gb ?? 0);
  return <Widget>[
    words('The VM is made on this Mac with the program Lima, which is installed.'),
    TextFormField(
      key: const Key('machine-name'),
      initialValue: adding.name,
      onChanged: (value) => adding.name = value,
      decoration: const InputDecoration(
        labelText: 'Name',
        helperText: 'The machine stands under this name in My machines.',
        border: OutlineInputBorder(),
      ),
    ),
    if (vm.others.isNotEmpty) _choice(vm),
    if (vm.there == null) ...<Widget>[
      TextField(
        key: const Key('lima-memory'),
        controller: vm.memory,
        keyboardType: TextInputType.number,
        onChanged: (_) => vm.typed(),
        decoration: InputDecoration(
          labelText: 'Memory for the VM, in GB',
          helperText: has == null ? null : 'This Mac has $has GB. Half of it is proposed.',
          border: const OutlineInputBorder(),
        ),
      ),
      Folded(
        what: 'the definition it is made from',
        foldKey: const Key('lima-show-definition'),
        child: ShellLines(
          // A refused number stands in no definition.
          (gb == null ? definition.replaceFirst('memory: 0GiB', 'memory: ?GiB') : definition).trimRight(),
          key: const Key('lima-definition'),
        ),
      ),
    ] else if (vm.busy)
      ShortWait('Looking at ${vm.there}…')
    else
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          for (final finding in setup.checks.findings) _finding(finding),
          if (setup.checks.noUser case final why?) SelectableText(why),
        ],
      ),
  ];
}

Widget _choice(VmAnswers vm) => RadioGroup<String>(
  groupValue: vm.there ?? '',
  onChanged: (chosen) => vm.there = chosen == '' ? null : chosen,
  child: Column(
    children: <Widget>[
      const RadioListTile<String>(
        key: Key('setup-new-vm'),
        contentPadding: EdgeInsets.zero,
        dense: true,
        value: '',
        title: Text('Make a new VM'),
      ),
      for (final each in vm.others)
        RadioListTile<String>(
          key: Key('setup-vm ${each.name}'),
          contentPadding: EdgeInsets.zero,
          dense: true,
          value: each.name,
          title: Text('Use ${each.name}, which Lima has already (${each.status.toLowerCase()})'),
        ),
    ],
  ),
);

Widget _finding(LimaFinding finding) => CheckLine(
  mark: CheckMark.of(passed: finding.passed),
  words: checkWords(finding.check.title, finding.words, passed: finding.passed),
  wordsKey: Key('lima-finding ${finding.check.name}'),
);
