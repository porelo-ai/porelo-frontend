import 'package:flutter/widgets.dart';
import 'package:xterm/src/ui/custom_text_edit.dart';

class CustomKeyboardListener extends StatefulWidget {
  final Widget child;

  final FocusNode focusNode;

  final bool autofocus;

  final void Function(String) onInsert;

  final void Function(String?) onComposing;

  final KeyEventResult Function(FocusNode, KeyEvent) onKeyEvent;

  const CustomKeyboardListener({
    super.key,
    required this.child,
    required this.focusNode,
    this.autofocus = false,
    required this.onInsert,
    required this.onComposing,
    required this.onKeyEvent,
  });

  @override
  State<CustomKeyboardListener> createState() => _CustomKeyboardListenerState();
}

class _CustomKeyboardListenerState extends State<CustomKeyboardListener> {
  @override
  void didUpdateWidget(CustomKeyboardListener oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.focusNode != oldWidget.focusNode) {
      leaveKeys(oldWidget.focusNode, _onKeyEvent);
    }
  }

  @override
  void dispose() {
    leaveKeys(widget.focusNode, _onKeyEvent);
    super.dispose();
  }

  KeyEventResult _onKeyEvent(FocusNode focusNode, KeyEvent keyEvent) {
    // First try to handle the key event directly.
    final handled = widget.onKeyEvent(focusNode, keyEvent);
    if (handled == KeyEventResult.ignored) {
      // If it was not handled, but the key corresponds to a character,
      // insert the character.
      if (keyEvent.character != null && keyEvent.character != "") {
        widget.onInsert(keyEvent.character!);
        return KeyEventResult.handled;
      }
    }
    return handled;
  }

  @override
  Widget build(BuildContext context) {
    return Focus(
      focusNode: widget.focusNode,
      autofocus: widget.autofocus,
      onKeyEvent: _onKeyEvent,
      child: widget.child,
    );
  }
}
