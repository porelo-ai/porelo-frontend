import 'dart:async';

import 'package:porelo_block/trace.dart';

/// Makes of [body] a callback that runs apart from every press, under [name], each time it is called: for a timer that
/// comes again by itself, which would else belong to the press that once set it.
void Function() apart(String name, void Function() body) =>
    () => Trace.apart(name, body);

/// Listening that belongs to no press.
extension ListenApart<T> on Stream<T> {
  /// Listens as [listen] does, apart from the press that began it: what a watch says later, nobody pressed for.
  StreamSubscription<T> listenApart(
    void Function(T event) onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) => Trace.apart('watch', () => listen(onData, onError: onError, onDone: onDone, cancelOnError: cancelOnError));
}
