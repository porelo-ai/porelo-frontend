/// The server a person has already and gives: where it is, and the SSH host key they compared on it.
class GivenServer {
  /// Constructor taking where the server is and its host key.
  const GivenServer({required this.address, required this.hostKey});

  /// Where ssh reaches it.
  final String address;

  /// Its host key, as `<type> <base64>`.
  final String hostKey;
}
