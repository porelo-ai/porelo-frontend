# porelo_mock

A daemon stand-in that acts on what it is told: `MockDaemon` serves varlink on a unix socket, and `MockMachine`
answers it the way a real machine would. The interface's tests and `tool/mock_daemon.dart` take it; the shipped
app never imports it, which is why it lives outside `lib/`. It depends on nothing of the interface and on no Flutter.
