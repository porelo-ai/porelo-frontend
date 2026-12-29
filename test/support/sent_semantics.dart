import 'dart:ui';

import 'package:flutter/semantics.dart' show SemanticsBinding;
import 'package:flutter_test/flutter_test.dart' show WidgetTester;

/// What the engine was last sent of one node, which is what a screen reader gets.
typedef SentNode = ({int id, SemanticsFlags flags, int actions, String label, String tooltip, List<int> children});

/// Keeps what is sent to the engine, below everything that changes it on its way.
mixin SentSemantics on SemanticsBinding {
  final _sent = <int, SentNode>{};

  @override
  SemanticsUpdateBuilder createSemanticsUpdateBuilder() => _KeepingBuilder(super.createSemanticsUpdateBuilder(), _sent);

  /// Every node of the window as sent, from its root on.
  Iterable<SentNode> get sentNodes sync* {
    final open = [0];
    while (open.isNotEmpty) {
      final node = _sent[open.removeLast()];
      if (node == null) continue;
      yield node;
      open.addAll(node.children);
    }
  }

  /// The buttons, and whatever else can be pressed, that were sent without a name.
  List<SentNode> get namelessButtons => [
    for (final node in sentNodes)
      if (node.label.isEmpty &&
          !node.flags.isTextField &&
          (node.flags.isButton || node.actions & SemanticsAction.tap.index != 0))
        node,
  ];

  /// What Flutter's bridge on Linux reports otherwise than it is: it calls a control `sensitive` as soon as anything is
  /// said of its being enabled, also that it is not, and one of which nothing is said it does not.
  List<SentNode> get wronglyUsable => [
    for (final node in sentNodes)
      if (node.flags.isEnabled != (node.canBeUsed ? Tristate.isTrue : Tristate.none)) node,
  ];
}

/// What a person can do with a node.
extension UsedBy on SentNode {
  /// Whether it can be pressed, raised, lowered, dragged or typed into.
  bool get canBeUsed =>
      actions &
              (SemanticsAction.tap.index |
                  SemanticsAction.longPress.index |
                  SemanticsAction.increase.index |
                  SemanticsAction.decrease.index |
                  SemanticsAction.setText.index) !=
          0 ||
      flags.isSlider && actions & (SemanticsAction.scrollLeft.index | SemanticsAction.scrollUp.index) != 0;
}

class _KeepingBuilder implements SemanticsUpdateBuilder {
  _KeepingBuilder(this._engine, this._sent);

  final SemanticsUpdateBuilder _engine;
  final Map<int, SentNode> _sent;

  // Stands in for updateNode, whose many arguments pass through as they come.
  @override
  dynamic noSuchMethod(Invocation invocation) {
    final node = invocation.namedArguments;
    _sent[node[#id] as int] = (
      id: node[#id] as int,
      flags: node[#flags] as SemanticsFlags,
      actions: node[#actions] as int,
      label: node[#label] as String,
      tooltip: node[#tooltip] as String,
      children: node[#childrenInTraversalOrder] as List<int>,
    );
    return Function.apply(_engine.updateNode, const [], node);
  }

  @override
  void updateCustomAction({required int id, String? label, String? hint, int overrideId = -1}) =>
      _engine.updateCustomAction(id: id, label: label, hint: hint, overrideId: overrideId);

  @override
  SemanticsUpdate build() => _engine.build();
}

/// What the window of a test sent to the engine.
extension SentToTheEngine on WidgetTester {
  /// The buttons sent without a name.
  List<SentNode> get namelessButtons => (binding as SentSemantics).namelessButtons;

  /// The controls sent so that Linux reports them as usable while they are not, or the other way round.
  List<SentNode> get wronglyUsable => (binding as SentSemantics).wronglyUsable;

  /// Whether Linux reports the control named [label] as usable.
  bool sentAsUsable(String label) =>
      (binding as SentSemantics).sentNodes.singleWhere((node) => node.label == label).flags.isEnabled != Tristate.none;

  /// The names of the buttons sent.
  Iterable<String> get sentButtons =>
      (binding as SentSemantics).sentNodes.where((node) => node.flags.isButton).map((node) => node.label);

  /// Every name sent.
  Iterable<String> get sentNames => (binding as SentSemantics).sentNodes.map((node) => node.label);
}
