/// Reads [arguments] of [verb]: each of [known] with its value, each of [flags] without one, nothing twice.
///
/// What is wrong never repeats a value, since a person may have written a secret there by mistake.
Map<String, String> readOptions(
  String verb,
  List<String> arguments,
  Set<String> known, {
  Set<String> flags = const {},
}) {
  final given = <String, String>{};
  for (var at = 0; at < arguments.length; at++) {
    final name = arguments[at];
    final flag = flags.contains(name);
    if (!flag && !known.contains(name)) throw FormatException('$verb has an unknown option');
    if (!flag && at + 1 == arguments.length) throw FormatException('$name needs a value');
    if (given.containsKey(name)) throw FormatException('$name is given twice');
    given[name] = flag ? '' : arguments[++at];
  }
  return given;
}
