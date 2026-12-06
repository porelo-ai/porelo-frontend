import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/keyboard_home.dart';

class _Window {
  bool open = true;
  bool anythingOpen = false;
  bool frameHasFocus = false;
  final queued = <void Function()>[];
  final focused = <String>[];

  late final home = KeyboardHome(
    open: () => open,
    anythingOpen: () => anythingOpen,
    afterTheFrame: queued.add,
    focusOpened: () => focused.add('opened'),
    frameHasFocus: () => frameHasFocus,
    focusFrame: () => focused.add('frame'),
  );
}

void main() {
  // Harm: a closed window schedules focus work against objects it has released.
  test('a closed window queues nothing', () {
    final window = _Window()..open = false;
    window.home.move();
    expect(window.queued, isEmpty);
    expect(window.focused, isEmpty);
  });

  // Harm: a dialog loses the keyboard to the frame or takes focus before it is drawn.
  test('an opened view receives focus only after the frame', () {
    final window = _Window()..anythingOpen = true;
    window.home.move();
    expect(window.focused, isEmpty);
    expect(window.queued, hasLength(1));
    window.queued.single();
    expect(window.focused, <String>['opened']);
  });

  // Harm: the keyboard stays on a closed dialog instead of returning to the frame.
  test('an unfocused frame receives the keyboard after the frame', () {
    final window = _Window();
    window.home.move();
    expect(window.focused, isEmpty);
    window.queued.single();
    expect(window.focused, <String>['frame']);
  });

  // Harm: a field already in use loses its keyboard focus.
  test('a frame that gains focus before the callback keeps it', () {
    final window = _Window();
    window.home.move();
    window.frameHasFocus = true;
    window.queued.single();
    expect(window.focused, isEmpty);
  });

  // Harm: a late callback focuses a view after the window has closed.
  test('closing the window before the callback focuses nothing', () {
    for (final opened in <bool>[false, true]) {
      final window = _Window()..anythingOpen = opened;
      window.home.move();
      window.open = false;
      window.queued.single();
      expect(window.focused, isEmpty);
    }
  });
}
