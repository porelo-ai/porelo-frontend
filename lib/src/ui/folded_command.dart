import 'package:material_ui/material_ui.dart';

import 'fact_rows.dart' show codeText;

/// A command line behind one line that opens it, selectable and whole once it is.
class FoldedCommand extends StatefulWidget {
  /// Shows [line] under [commandKey] once [foldKey] was pressed.
  const FoldedCommand({required this.line, required this.commandKey, required this.foldKey, super.key});

  /// What a person would type.
  final String line;

  /// The line's automation target.
  final Key commandKey;

  /// The automation target of what opens and folds it.
  final Key foldKey;

  @override
  State<FoldedCommand> createState() => _FoldedCommandState();
}

class _FoldedCommandState extends State<FoldedCommand> {
  bool _open = false;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: <Widget>[
      TextButton(
        key: widget.foldKey,
        // Its words begin where the lines around it do.
        style: TextButton.styleFrom(padding: EdgeInsets.zero),
        onPressed: () => setState(() => _open = !_open),
        child: Text(_open ? 'Hide the command' : 'Show the command'),
      ),
      if (_open) SelectableText(widget.line, key: widget.commandKey, style: codeText),
    ],
  );
}
