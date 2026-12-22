import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_contracts_daemon/task_control.dart' as contract;
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/shell_model.dart';
import 'package:porelo_frontend/src/app/start_work.dart';
import 'package:porelo_frontend/src/ui/command_menu.dart';

import '../features/step/i_select_the_project.dart';
import '../features/support/world.dart';
import '../support/said.dart';

/// Work starts in a project whose file the machine does not have, where it lists repositories for it; what reads the
/// file is not offered there.
void main() {
  Project listed(String name, {List<String> repositories = const [], bool carried = false, String file = ''}) =>
      Project.from(
        said(contract.Project.fromJson, <String, dynamic>{
          'name': name,
          'file': file,
          'carried': carried,
          'repositories': [
            for (final each in repositories) {'name': each},
          ],
        }),
      );

  // Harm: work that would start is refused by the window, or work is offered where the machine refuses it.
  test('a project without its file can be started where it has repositories', () {
    final started = [
      listed('filed', file: '/srv/x/project.yml'),
      listed('listed', repositories: ['one']),
      listed('left-behind'),
    ];
    expect([for (final each in started) StartWork.whyNot(each) == null], [true, true, false]);
    // One the machine only carries is taken first, and is started after that.
    expect(listed('carried', repositories: ['one'], carried: true).canStartWork, isFalse);
    expect([for (final each in started) each.canBeActedOn], [true, false, false]);
  });

  // Harm: a machine is asked for the gate, the backups or the egress of a project it can only refuse them for.
  testWidgets('its page starts work and offers nothing that reads its file', (tester) async {
    await World.startBackend(World.work);
    World.backend.theProjectsItHas = [
      listed('listed', repositories: ['one', 'two']),
      listed('left-behind'),
    ];
    await World.startApp(tester);
    await iSelectTheProject(tester, 'listed');
    World.shell.goTo(Section.project);
    await World.settle(tester);
    expect(find.textContaining('not on this machine'), findsNothing);
    Map<String, String?> why() => {
      for (final each in tester.widget<CommandMenu>(find.byKey(const Key('project-menu'))).commands)
        each.id: each.unavailable,
    };

    final here = why();
    expect(here['work.check'], isNull);
    for (final each in ['gate.open', 'project.backups', 'egress.open', 'project.sync']) {
      expect(here[each], 'listed has no project file on this machine', reason: each);
    }
    await iSelectTheProject(tester, 'left-behind');
    World.shell.goTo(Section.project);
    await World.settle(tester);
    expect(why()['work.check'], 'left-behind is not on this machine');
  });
}
