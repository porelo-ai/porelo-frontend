import 'dart:async';

import 'package:flutter/material.dart';

import '../app/default_sources.dart';
import '../app/shown_address.dart';
import 'reading.dart';
import 'start_parts.dart';
import 'tokens.dart';

/// What a place Default's repository is named in is called.
String defaultPlaceWords(DefaultPlace place) => switch (place) {
  DefaultPlace.checkout => 'On this computer',
  DefaultPlace.before => 'Worked on before',
  DefaultPlace.address => 'By its address',
};

/// The one repository a start in Default works on: a checkout here, one worked on before, or its address.
class DefaultStartPanel extends StatefulWidget {
  /// Constructor taking what is chosen and the subtrees of the checkout, shown under it.
  const DefaultStartPanel({required this.sources, this.subtrees, super.key});

  /// What is chosen, and what can be.
  final DefaultSources sources;

  /// The subtrees of the checkout the work starts in; null where none are shown.
  final Widget? subtrees;

  @override
  State<DefaultStartPanel> createState() => _DefaultStartPanelState();
}

class _DefaultStartPanelState extends State<DefaultStartPanel> {
  final _address = TextEditingController();
  final _checkoutAddress = TextEditingController();
  final _name = TextEditingController();

  @override
  void dispose() {
    _address.dispose();
    _checkoutAddress.dispose();
    _name.dispose();
    super.dispose();
  }

  static TextEditingController _showing(TextEditingController field, String value) {
    if (field.text != value) field.text = value;
    return field;
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.sources,
    builder: (context, _) {
      final sources = widget.sources;
      final scheme = Theme.of(context).colorScheme;
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: Space.small,
        children: <Widget>[
          if (sources.problem case final problem? when sources.speaksOfThis)
            Text(
              problem,
              key: const Key('default-problem'),
              style: TextStyle(color: scheme.error),
            ),
          if (sources.said case final said? when sources.speaksOfThis) Text(said, key: const Key('default-said')),
          ...switch (sources.place) {
            DefaultPlace.checkout => _checkout(context),
            DefaultPlace.before => _before(context),
            DefaultPlace.address => _byAddress(context),
          },
          if (sources.busy) Text('Asking ${sources.machineName}…', key: const Key('default-asking')),
          ?widget.subtrees,
        ],
      );
    },
  );

  List<Widget> _checkout(BuildContext context) {
    final sources = widget.sources;
    final folder = sources.folder;
    final origin = sources.checkout?.origin ?? '';
    return <Widget>[
      CheckoutCard(
        folder: folder,
        checkout: sources.checkout,
        onChoose: sources.busy ? null : () => unawaited(sources.pickACheckout()),
      ),
      for (final (at, note) in sources.notes.indexed) SelectableText(note, key: ValueKey<String>('default-note $at')),
      if (folder != null && !sources.busy) ...<Widget>[
        if (origin.isEmpty || sources.checkoutAddress != origin)
          TextField(
            key: const Key('default-checkout-address'),
            controller: _showing(_checkoutAddress, sources.checkoutAddress),
            decoration: const InputDecoration(
              labelText: 'Its address, as git reaches it',
              border: OutlineInputBorder(),
            ),
            onChanged: sources.typeCheckoutAddress,
          ),
        // A machine that refuses the name git gives it leaves a person here no other way on.
        if (sources.problem != null || sources.name.isNotEmpty) _itsName(),
      ],
    ];
  }

  Widget _itsName() => TextField(
    key: const Key('default-name'),
    controller: _showing(_name, widget.sources.name),
    enabled: !widget.sources.busy,
    decoration: const InputDecoration(labelText: 'What its tasks name it (optional)', border: OutlineInputBorder()),
    onChanged: widget.sources.callIt,
  );

  List<Widget> _before(BuildContext context) {
    final sources = widget.sources;
    final repositories = sources.repositories;
    if (repositories == null) {
      return <Widget>[
        if (sources.notRead case final why?)
          Text(
            why,
            key: const Key('default-not-read'),
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        if (sources.reading)
          Reading(words: 'Asking ${sources.machineName} which repositories default holds…')
        else
          TextButton(
            key: const Key('default-again'),
            onPressed: () => unawaited(sources.read()),
            child: const Text('Try again'),
          ),
      ];
    }
    if (repositories.isEmpty) {
      return const <Widget>[Text('None was worked on in the Default project yet.', key: Key('default-none'))];
    }
    return <Widget>[
      StartCard(
        padding: const EdgeInsets.symmetric(vertical: Space.small),
        child: RadioGroup<String>(
          groupValue: sources.held,
          onChanged: (chosen) => chosen == null ? null : sources.chooseHeld(chosen),
          child: Column(
            children: <Widget>[
              for (final each in repositories)
                RadioListTile<String>(
                  key: ValueKey<String>('default-repository ${each.name}'),
                  value: each.name,
                  enabled: !sources.busy,
                  title: Text(saidShown(each.name)),
                  subtitle: Text(
                    each.claimedBy.isEmpty
                        ? each.comesFromAndGoes
                        : '${each.comesFromAndGoes} · ${each.claimedBy} names it too: its next task starts there, '
                              'so it can be taken out of default',
                  ),
                  secondary: IconButton(
                    key: ValueKey<String>('default-remove ${each.name}'),
                    tooltip: 'Take it out of default',
                    icon: const Icon(Icons.remove_circle_outline, size: Sizes.rowIcon),
                    onPressed: sources.busy ? null : () => unawaited(sources.takeOut(each)),
                  ),
                ),
            ],
          ),
        ),
      ),
    ];
  }

  List<Widget> _byAddress(BuildContext context) {
    final sources = widget.sources;
    return <Widget>[
      if (!sources.thisComputer)
        Text(
          'Nothing is detected on ${sources.machineName}: work there uses what the repository holds, and with no '
          'porelo.yml or project.yml in it, Porelo’s own settings.',
          key: const Key('default-nothing-detected'),
          style: Theme.of(context).textTheme.bodySmall,
        ),
      const SizedBox(height: Space.tight),
      // Two ways to fill the same field, side by side: typed, or picked at a forge.
      if (sources.picksAtAForge)
        WithItsButton(
          button: OutlinedButton(
            key: const Key('default-pick'),
            onPressed: sources.busy ? null : () => unawaited(sources.pickAtAForge()),
            child: const Text('or pick it at a forge'),
          ),
          child: _itsAddress(),
        )
      else
        _itsAddress(),
      const SizedBox(height: Space.tight),
      _itsName(),
    ];
  }

  Widget _itsAddress() => TextField(
    key: const Key('default-address'),
    controller: _showing(_address, widget.sources.address),
    enabled: !widget.sources.busy,
    decoration: const InputDecoration(labelText: 'Its address, as git reaches it', border: OutlineInputBorder()),
    onChanged: widget.sources.typeAddress,
  );
}
