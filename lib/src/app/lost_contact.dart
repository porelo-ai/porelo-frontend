import '../wire/daemon_exception.dart';

/// What is said of [lost], of [machine] by its name where one is given: that contact was lost, or, where the machine did
/// answer, that the answer cannot be read, which never says that it is gone.
String lostContact(Disconnected lost, [String? machine]) => lost is UnreadableAnswer
    ? '${machine ?? 'The machine'} answered what this window cannot read: ${lost.message}'
    : 'Lost contact with ${machine ?? 'the machine'}: ${lost.message}';
