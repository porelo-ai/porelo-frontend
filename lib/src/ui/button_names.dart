import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter/semantics.dart' show SemanticsBinding;

import '../app/desk.dart';

/// Names each button that has only a tooltip by that tooltip, for a screen reader on Linux: Flutter's engine there hands
/// on a node's label and never its tooltip. On Windows the engine hands on the tooltip too, which would be read twice.
///
/// On Linux it also says of each control whether it can be used in the words that engine reads: it reports one as
/// usable as soon as anything is said of its being enabled, also that it is not, and one that says nothing of it, such
/// as a tab or a list to choose from, as not usable. One that nobody can do anything with is not usable either.
/// A Mac's engine reads the words as they are meant, so there one that cannot be used is said to be so.
///
/// It stands where the window's whole semantics leave for the engine, so it holds for every button, also one of a
/// package or in a dialog, and nothing on screen changes.
mixin ButtonNames on SemanticsBinding {
  @override
  SemanticsUpdateBuilder createSemanticsUpdateBuilder() {
    final builder = super.createSemanticsUpdateBuilder();
    return desk.isWindows ? builder : _NamingBuilder(builder, saysNotUsable: desk.isMac);
  }
}

class _NamingBuilder implements SemanticsUpdateBuilder {
  _NamingBuilder(this._engine, {required this.saysNotUsable});

  final SemanticsUpdateBuilder _engine;

  /// Whether the engine is told that a control cannot be used, rather than nothing of it.
  final bool saysNotUsable;

  /// What a person does with a control: presses it, raises or lowers it, or types into it.
  static final _uses =
      SemanticsAction.tap.index |
      SemanticsAction.longPress.index |
      SemanticsAction.increase.index |
      SemanticsAction.decrease.index |
      SemanticsAction.setText.index;

  /// How an edge that is dragged, said to be a slider, is moved.
  static final _drags = SemanticsAction.scrollLeft.index | SemanticsAction.scrollUp.index;

  @override
  void updateNode({
    required int id,
    required SemanticsFlags flags,
    required int actions,
    required int maxValueLength,
    required int currentValueLength,
    required int textSelectionBase,
    required int textSelectionExtent,
    required int platformViewId,
    required int scrollChildren,
    required int scrollIndex,
    required int traversalParent,
    required double scrollPosition,
    required double scrollExtentMax,
    required double scrollExtentMin,
    required Rect rect,
    required String identifier,
    required String label,
    required List<StringAttribute> labelAttributes,
    required String value,
    required List<StringAttribute> valueAttributes,
    required String increasedValue,
    required List<StringAttribute> increasedValueAttributes,
    required String decreasedValue,
    required List<StringAttribute> decreasedValueAttributes,
    required String hint,
    required List<StringAttribute> hintAttributes,
    required String tooltip,
    required TextDirection? textDirection,
    required Float64List transform,
    required Float64List hitTestTransform,
    required Int32List childrenInTraversalOrder,
    required Int32List childrenInHitTestOrder,
    required Int32List additionalActions,
    int headingLevel = 0,
    String linkUrl = '',
    SemanticsRole role = SemanticsRole.none,
    required List<String>? controlsNodes,
    SemanticsValidationResult validationResult = SemanticsValidationResult.none,
    SemanticsHitTestBehavior hitTestBehavior = SemanticsHitTestBehavior.defer,
    required SemanticsInputType inputType,
    required Locale? locale,
    required String minValue,
    required String maxValue,
  }) {
    final pressed = flags.isButton || actions & SemanticsAction.tap.index != 0;
    final name = label.isEmpty && pressed ? tooltip : label;
    // What lies under a page that takes no press still says that it is enabled, but keeps none of its actions.
    final usable =
        flags.isEnabled != Tristate.isFalse && (actions & _uses != 0 || flags.isSlider && actions & _drags != 0)
        ? Tristate.isTrue
        : saysNotUsable && flags.isEnabled == Tristate.isFalse
        ? Tristate.isFalse
        : Tristate.none;
    _engine.updateNode(
      id: id,
      flags: usable == flags.isEnabled ? flags : flags.copyWith(isEnabled: usable),
      actions: actions,
      maxValueLength: maxValueLength,
      currentValueLength: currentValueLength,
      textSelectionBase: textSelectionBase,
      textSelectionExtent: textSelectionExtent,
      platformViewId: platformViewId,
      scrollChildren: scrollChildren,
      scrollIndex: scrollIndex,
      traversalParent: traversalParent,
      scrollPosition: scrollPosition,
      scrollExtentMax: scrollExtentMax,
      scrollExtentMin: scrollExtentMin,
      rect: rect,
      identifier: identifier,
      label: name,
      labelAttributes: labelAttributes,
      value: value,
      valueAttributes: valueAttributes,
      increasedValue: increasedValue,
      increasedValueAttributes: increasedValueAttributes,
      decreasedValue: decreasedValue,
      decreasedValueAttributes: decreasedValueAttributes,
      hint: hint,
      hintAttributes: hintAttributes,
      tooltip: tooltip,
      textDirection: textDirection,
      transform: transform,
      hitTestTransform: hitTestTransform,
      childrenInTraversalOrder: childrenInTraversalOrder,
      childrenInHitTestOrder: childrenInHitTestOrder,
      additionalActions: additionalActions,
      headingLevel: headingLevel,
      linkUrl: linkUrl,
      role: role,
      controlsNodes: controlsNodes,
      validationResult: validationResult,
      hitTestBehavior: hitTestBehavior,
      inputType: inputType,
      locale: locale,
      minValue: minValue,
      maxValue: maxValue,
    );
  }

  @override
  void updateCustomAction({required int id, String? label, String? hint, int overrideId = -1}) =>
      _engine.updateCustomAction(id: id, label: label, hint: hint, overrideId: overrideId);

  @override
  SemanticsUpdate build() => _engine.build();
}
