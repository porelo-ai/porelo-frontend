# xterm 4.0.0, patched

This is `xterm` 4.0.0 from pub.dev with five changes, in `lib/src/ui/custom_text_edit.dart` with
`lib/src/ui/keyboard_listener.dart`, `lib/src/core/mouse/button.dart`, and `lib/src/core/buffer/buffer.dart` with
`lib/src/core/reflow.dart`, and in the imports of four files. Nothing else differs.

It is based on the package whose archive has the SHA-256
`168dfedca77cba33fdb6f52e2cd001e9fde216e398e89335c19b524bb22da3a2`, from https://github.com/TerminalStudio/xterm.dart.
Its `lib`, `LICENSE` and `pubspec.yaml` are kept as published, under that MIT license; `example`, `test` and the like
are left out.

**Why.** The package answered each typed character by resetting the engine's text, which is asynchronous. A key pressed
before the reset arrived was added to the old text, and the whole of it was sent again: typing fast into a terminal gave
`RReRep...`. Key events alone would avoid it, but lose dead keys, such as the backtick on a German keyboard.

**The change.** The engine's text is kept, and only what was added since the last answer is sent. It is reset only when
it has grown long and typing has paused, or when the connection opens.

Drop this copy, and the override in the root `pubspec.yaml`, when a released `xterm` fixes it.

**The wheel.** The package reported the mouse wheel to a program that asked for the mouse as button 68 and 69, which is
the wheel with Shift held: the wheel's bit (64) plus the Shift bit (4). tmux binds no Shift+wheel, so the wheel did
nothing in a task's terminal. The wheel is reported as xterm does, 64 to 67, so tmux scrolls.

**A narrower terminal.** The package wrapped the text anew for the new width, but kept every empty row below the cursor
and left the cursor at its old row and column. The rows gained at the top scrolled out of sight though the screen was
nearly empty, so a question lost its beginning, and what was typed next overwrote its middle. Empty rows below the
cursor now give way first, and the cursor stays behind the text it stood behind.

**The keyboard node given on.** Flutter leaves a key handler on a focus node that outlives the widget that set it. A
page given the node of a terminal shown before handed its keys to that terminal, so a shortcut or Return did nothing. A
terminal taken away takes its handler off the node.

**The widgets' library.** Flutter's own material library is deprecated. `lib/src/terminal_view.dart`,
`lib/src/ui/controller.dart` and `lib/src/ui/custom_text_edit.dart` need only `widgets.dart` and import that;
`lib/src/utils/debugger_view.dart` takes its colors from `material_ui`, in the version the window names.
