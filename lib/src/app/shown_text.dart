import 'package:porelo_block/shown_text.dart';

export 'package:porelo_block/shown_text.dart';

/// The most characters of the machine's sentence on a push's end shown, counted as shown: after every unsafe
/// character is written out, so a sentence of escapes is bounded as one of letters.
const mostEndUnkeptCharacters = 300;

/// What a forward, a drop or a landed merge adds to its result line when the machine said the push's end could not
/// be kept: the machine's [sentence] on one line, after a space; empty where it said nothing. The action is still
/// done; this only says that the task's record of where its push ended is missing.
String endUnkeptSaid(String? sentence) => switch (sentence?.trim()) {
  null || '' => '',
  final said => " The push's end could not be kept: ${lineShownWithin(said, mostEndUnkeptCharacters)}",
};
