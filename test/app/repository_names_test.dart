import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/repository_names.dart';

void main() {
  test('the host and owner/name of a repository are read from each way git writes its address', () {
    expect(hostOf('git@github.com:acme/api.git'), 'github.com');
    expect(hostOf('ssh://git@git.example.org/acme/api.git'), 'git.example.org');
    expect(hostOf('https://github.com/acme/api'), 'github.com');
    expect(hostOf('/srv/repos/api'), isNull);
    expect(fullNameOf('git@github.com:acme/api.git'), 'acme/api');
    expect(fullNameOf('https://github.com/acme/api'), 'acme/api');
    expect(fullNameOf('ssh://git@git.example.org/acme/api.git'), 'acme/api');
    expect(fullNameOf('/srv/repos/api'), isNull);
  });
}
