/// What Porelo's window offers a building block compiled into it, and what a block offers the window.
///
/// Interfaces, plain types and shared words only. A block is no security boundary: it runs in the window's own process.
library;

export 'src/block.dart';
export 'src/block_host.dart';
export 'src/block_starts.dart';
export 'src/block_types.dart';
export 'src/file_names.dart' show mostFileNameBytes, whyNotFileName;
export 'src/protection_words.dart';
