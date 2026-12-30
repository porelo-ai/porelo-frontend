import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

/// Keeps each field and its explanation farther from the next field than from each other.
class FieldColumn extends Column {
  /// Places a form's field groups, or its introduction and groups, at the common distance.
  const FieldColumn({
    required super.children,
    super.key,
    super.mainAxisSize = MainAxisSize.min,
    super.crossAxisAlignment = CrossAxisAlignment.start,
  }) : super(spacing: Space.fieldGroup);
}

/// Holds an explanation under a field that cannot carry it in its own decoration.
class FieldGroup extends StatelessWidget {
  /// Uses [explanation] where the field cannot use Material's helper text.
  const FieldGroup({required this.field, required this.explanation, super.key});

  /// The input the explanation belongs to.
  final Widget field;

  /// The field's own words, with their style and any existing key; null where none apply.
  final Widget? explanation;

  /// Keeps the field's own words close while the surrounding form separates the next group.
  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: Space.tight,
    children: [field, ?explanation],
  );
}
