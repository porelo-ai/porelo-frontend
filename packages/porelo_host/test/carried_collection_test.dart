import 'package:path/path.dart' as path;
import 'package:porelo_host/porelo_host.dart';
import 'package:test/test.dart';

void main() {
  // Harm: a server is not set up from a Mac, since the collection inside the app is looked for beside the program,
  // where macOS lets only code stand.
  test('the collection of a macOS app is taken from its resources, and any other from beside the command', () {
    String place(String executable, String system) =>
        carriedCollection('c.tar.gz', executable: executable, system: system);
    const app = '/Applications/Porelo Control Tower.app/Contents';
    expect(place('$app/Helpers/porelo-host', 'macos'), path.join(app, 'Resources', 'porelo-host', 'c.tar.gz'));
    expect(place('/opt/tools/porelo-host', 'macos'), path.join('/opt/tools', 'c.tar.gz'));
    expect(place('/usr/lib/porelo-frontend/porelo-host', 'linux'), path.join('/usr/lib/porelo-frontend', 'c.tar.gz'));
  });
}
