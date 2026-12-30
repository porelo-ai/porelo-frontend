import 'package:material_ui/material_ui.dart';

import '../app/server_advisor.dart';
import 'tokens.dart';

/// Asks what a server is to carry and says at once which one to rent, by the rule of [ServerWork].
class ServerAdvisorPage extends StatefulWidget {
  /// Constructor taking the way back.
  const ServerAdvisorPage({required this.onBack, super.key});

  /// Leads back to *My machines*.
  final VoidCallback onBack;

  @override
  State<ServerAdvisorPage> createState() => _ServerAdvisorPageState();
}

class _ServerAdvisorPageState extends State<ServerAdvisorPage> {
  int _people = 1;
  int _agents = 1;

  /// Null until the person sets them.
  int? _builds;
  int _vms = 0;
  BuildKind _kind = BuildKind.java;
  bool _forgejo = false;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final work = ServerWork(
      people: _people,
      agents: _agents,
      builds: _builds,
      vms: _vms,
      kind: _kind,
      forgejo: _forgejo,
    );
    return SingleChildScrollView(
      key: const Key('server-advisor-page'),
      padding: const EdgeInsets.all(Space.loose),
      child: Align(
        alignment: Alignment.topLeft,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: Sizes.serverAdvisor),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: Space.card,
            children: <Widget>[
              Semantics(header: true, child: Text('Which server do I need?', style: text.headlineSmall)),
              _counters(work),
              _kinds(context),
              SwitchListTile(
                key: const Key('server-advisor-forgejo'),
                contentPadding: EdgeInsets.zero,
                title: Text('The server builds my software itself', style: text.titleSmall),
                subtitle: const _Help(
                  'It gets Forgejo, a forge with its own builds. Not needed if a hosted service builds for you.',
                ),
                value: _forgejo,
                onChanged: (on) => setState(() => _forgejo = on),
              ),
              _Answer(work),
              Align(
                alignment: Alignment.centerRight,
                child: FilledButton(
                  key: const Key('server-advisor-back'),
                  onPressed: widget.onBack,
                  child: const Text('Back to My machines'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _counters(ServerWork work) {
    final people = _Counter(
      id: 'people',
      label: 'People',
      help: 'Each gets an account of their own.',
      value: work.people,
      least: 1,
      most: 50,
      onChanged: (to) => setState(() => _people = to),
    );
    final agents = _Counter(
      id: 'agents',
      label: 'Agents, all together',
      help: 'One that waits for you counts too.',
      value: work.agents,
      least: 1,
      most: 100,
      onChanged: (to) => setState(() => _agents = to),
    );
    final builds = _Counter(
      id: 'builds',
      label: 'Builds at the same time',
      help: 'Proposed: one for every three agents.',
      value: work.builds,
      least: 1,
      most: 50,
      onChanged: (to) => setState(() => _builds = to),
    );
    final vms = _Counter(
      id: 'vms',
      label: 'Virtual machines',
      help:
          'For instance to test an installer. Mostly none. ${_gb(ServerWork.runningVmGb)} of memory are counted for each.',
      value: work.vms,
      least: 0,
      most: 20,
      onChanged: (to) => setState(() => _vms = to),
    );
    Widget beside(Widget left, Widget right) => Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: Space.loose,
      children: <Widget>[
        Expanded(child: left),
        Expanded(child: right),
      ],
    );
    return LayoutBuilder(
      builder: (context, room) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: Space.loose,
        children: room.maxWidth < Sizes.sideBySide
            ? <Widget>[people, agents, builds, vms]
            : <Widget>[beside(people, agents), beside(builds, vms)],
      ),
    );
  }

  Widget _kinds(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: Space.small,
    children: <Widget>[
      Text('What do you build?', style: Theme.of(context).textTheme.titleSmall),
      Wrap(
        spacing: Space.small,
        runSpacing: Space.small,
        children: <Widget>[
          for (final kind in BuildKind.values)
            ChoiceChip(
              key: Key('server-advisor-kind ${kind.name}'),
              label: Text(_kindName(kind)),
              selected: kind == _kind,
              onSelected: (_) => setState(() => _kind = kind),
            ),
        ],
      ),
      const _Help('With several kinds, choose the heaviest: a native image needs the most.'),
      if (!_kind.measured)
        Semantics(
          liveRegion: true,
          child: const _Help(
            'This kind was not measured, so it counts as Java.',
            key: Key('server-advisor-unmeasured'),
          ),
        ),
    ],
  );
}

String _kindName(BuildKind kind) => switch (kind) {
  BuildKind.java => 'Java',
  BuildKind.nativeImage => 'Java Native (Graal)',
  BuildKind.script => 'JavaScript or TypeScript',
  BuildKind.other => 'Something else',
};

/// What explains a field, under it.
class _Help extends StatelessWidget {
  const _Help(this.words, {super.key});

  final String words;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Text(words, style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant));
  }
}

/// A number with a button on each side, which can no longer be pressed at the number's own bound.
class _Counter extends StatelessWidget {
  const _Counter({
    required this.id,
    required this.label,
    required this.help,
    required this.value,
    required this.least,
    required this.most,
    required this.onChanged,
  });

  final String id;
  final String label;
  final String help;
  final int value;
  final int least;
  final int most;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: Space.small,
      children: <Widget>[
        Text(label, style: text.titleSmall),
        Row(
          mainAxisSize: MainAxisSize.min,
          spacing: Space.small,
          children: <Widget>[
            IconButton.outlined(
              key: Key('server-advisor-less $id'),
              tooltip: 'Fewer: $label',
              onPressed: value > least ? () => onChanged(value - 1) : null,
              icon: const Icon(Icons.remove),
            ),
            ConstrainedBox(
              constraints: const BoxConstraints(minWidth: Sizes.counterNumber),
              child: Semantics(
                liveRegion: true,
                label: '$label: $value',
                excludeSemantics: true,
                child: Text(
                  '$value',
                  key: Key('server-advisor-count $id'),
                  textAlign: TextAlign.center,
                  style: text.headlineSmall,
                ),
              ),
            ),
            IconButton.outlined(
              key: Key('server-advisor-more $id'),
              tooltip: 'More: $label',
              onPressed: value < most ? () => onChanged(value + 1) : null,
              icon: const Icon(Icons.add),
            ),
          ],
        ),
        _Help(help),
      ],
    );
  }
}

/// Which server carries [work], and why, read out as one whenever it changes.
class _Answer extends StatelessWidget {
  const _Answer(this.work);

  final ServerWork work;

  @override
  Widget build(BuildContext context) {
    final size = work.size;
    return Card(
      margin: EdgeInsets.zero,
      color: Theme.of(context).colorScheme.surfaceContainerLowest,
      child: Padding(
        padding: const EdgeInsets.all(Space.card),
        child: SizedBox(
          width: double.infinity,
          child: MergeSemantics(
            key: const Key('server-advisor-answer'),
            child: Semantics(
              liveRegion: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: Space.wide,
                children: size == null ? _tooMuch(context) : _fits(context, size),
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _tooMuch(BuildContext context) {
    final needs =
        'This work needs about ${_whole(work.memoryGb.ceil())} GB of memory, ${work.cpus} CPUs and '
        '${_whole(work.diskGb)} GB of disk';
    const tooSmall = 'share of the memory would be too small even on the largest size here.';
    final why = switch (work.sizeReason) {
      SizeReason.sharePerPerson => ", and each person's $tooSmall",
      SizeReason.shareOfVms => ", and the VMs' $tooSmall",
      _ => ', more than the sizes here cover.',
    };
    return <Widget>[
      Text('More than one size can carry', style: Theme.of(context).textTheme.titleLarge),
      Text('$needs$why Use several servers, or work out your own case in the documentation.'),
    ];
  }

  List<Widget> _fits(BuildContext context, ServerSize size) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final (:kind, :why, :look) = _kindOfServer(work.reason);
    final figures = <Widget>[
      _Figure(icon: Icons.memory_outlined, figure: '${size.cpus}', of: 'CPUs'),
      _Figure(icon: Icons.developer_board_outlined, figure: '${size.memoryGb} GB', of: 'memory'),
      _Figure(icon: Icons.storage_outlined, figure: '${_whole(size.diskGb)} GB', of: 'NVMe SSD'),
    ];
    return <Widget>[
      Row(
        spacing: Space.normal,
        children: <Widget>[
          DecoratedBox(
            decoration: ShapeDecoration(color: scheme.primary, shape: const StadiumBorder()),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: Space.wide, vertical: Space.small),
              child: Text(
                size.label,
                style: theme.textTheme.titleMedium?.copyWith(color: scheme.onPrimary, fontWeight: FontWeight.bold),
              ),
            ),
          ),
          Expanded(child: Text(kind, style: theme.textTheme.titleLarge)),
        ],
      ),
      LayoutBuilder(
        builder: (context, room) => room.maxWidth < Sizes.sideBySide
            ? Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: Space.small, children: figures)
            : Row(children: <Widget>[for (final figure in figures) Expanded(child: figure)]),
      ),
      _Said('Counted', _counted()),
      _Said('Kind', why),
      _Said('Look for', '$look Take Ubuntu 26.04.'),
    ];
  }

  String _counted() {
    final parts = <String>[
      'the system ${_gb(work.systemGb)}',
      '${_some(work.agents, 'agent')} ${_gb(work.agentsGb)}',
      '${_some(work.builds, 'build')} ${_gb(work.buildsGb)}',
      if (work.vms > 0) '${_some(work.vms, 'VM')} ${_gb(work.vmsGb)}',
      if (work.forgejo) 'Forgejo with its builds ${_gb(ServerWork.forgejoGb)}',
    ];
    final why = switch (work.sizeReason) {
      SizeReason.sharePerPerson => " Each person's share of the memory would be too small on a smaller server.",
      SizeReason.shareOfVms => " The VMs' share of the memory would be too small on a smaller server.",
      SizeReason.cpus => ' A smaller server would have too few CPUs.',
      SizeReason.disk => ' A smaller server would have too small a disk.',
      SizeReason.memory || null => '',
    };
    return '${parts.join(', ')}.$why';
  }
}

/// One of the three numbers to rent by.
class _Figure extends StatelessWidget {
  const _Figure({required this.icon, required this.figure, required this.of});

  final IconData icon;
  final String figure;
  final String of;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: Space.small,
      children: <Widget>[
        Icon(icon, size: Sizes.startMark, color: theme.colorScheme.onSurfaceVariant),
        Flexible(
          child: Text.rich(
            TextSpan(
              children: <InlineSpan>[
                TextSpan(
                  text: figure,
                  style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
                ),
                TextSpan(text: ' $of'),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// A line of the answer behind its bold name.
class _Said extends StatelessWidget {
  const _Said(this.name, this.words);

  final String name;
  final String words;

  @override
  Widget build(BuildContext context) => Text.rich(
    TextSpan(
      children: <InlineSpan>[
        TextSpan(
          text: '$name: ',
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        TextSpan(text: words),
      ],
    ),
  );
}

({String kind, String why, String look}) _kindOfServer(ServerReason reason) {
  const physical = (
    kind: 'A physical server of your own',
    look: '“dedicated server” or “bare metal”, with an x86-64 processor.',
  );
  const ownCpus = (kind: 'A virtual server with CPUs of its own', look: '“dedicated CPU” or “dedicated vCPU”.');
  const sharedCpus = (kind: 'A virtual server with shared CPUs', look: '“cloud server” or “VPS”.');
  final (server, why) = switch (reason) {
    ServerReason.vms => (
      physical,
      'virtual machines need hardware virtualization, which many rented virtual servers do not offer.',
    ),
    ServerReason.largest => (physical, 'virtual servers of this size are rare, and a physical one is all yours.'),
    ServerReason.nativeImage => (
      ownCpus,
      'a native image keeps every CPU busy for minutes, and shared CPUs slow down then.',
    ),
    ServerReason.severalBuilds => (
      ownCpus,
      'several builds at once keep the CPUs busy, and shared ones slow down then.',
    ),
    ServerReason.oneBuild => (sharedCpus, 'one build at a time rarely needs every CPU, so sharing them does no harm.'),
  };
  return (kind: server.kind, why: why, look: server.look);
}

String _some(int count, String what) => count == 1 ? '1 $what' : '$count ${what}s';

/// Up to two decimals, and only those that say something.
String _gb(double gb) => '${gb.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '')} GB';

/// With a comma before the last three digits, as every figure here stays below a million.
String _whole(int number) => number < 1000 ? '$number' : '${number ~/ 1000},${'${number % 1000}'.padLeft(3, '0')}';
