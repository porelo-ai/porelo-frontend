/// Where the keyboard goes after the window changed: to what is open over the frame, else back to the frame.
class KeyboardHome {
  /// Constructor taking whether the window is open and whether anything is open over the frame, what runs after the
  /// next frame, and the two places the keyboard goes to.
  KeyboardHome({
    required this.open,
    required this.anythingOpen,
    required this.afterTheFrame,
    required this.focusOpened,
    required this.frameHasFocus,
    required this.focusFrame,
  });

  /// Whether the window is still open.
  final bool Function() open;

  /// Whether something is open over the frame, a session on screen included.
  final bool Function() anythingOpen;

  /// Runs its argument after the frame being drawn.
  final void Function(void Function() run) afterTheFrame;

  /// Gives what is opened the keyboard.
  final void Function() focusOpened;

  /// Whether the frame holds the keyboard now.
  final bool Function() frameHasFocus;

  /// Gives the frame the keyboard.
  final void Function() focusFrame;

  /// Moves the keyboard to what is open now, or back to the frame, once the frame is drawn.
  void move() {
    if (!open()) return;
    final opened = anythingOpen();
    afterTheFrame(() {
      if (!open()) return;
      if (opened) {
        focusOpened();
      } else if (!frameHasFocus()) {
        focusFrame();
      }
    });
  }
}
