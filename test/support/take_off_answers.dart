/// The contract's own example of what a machine answers before Porelo is taken off it.
const contractsAnswer =
    '{"v":1,"blocks":[{"kind":"commits","account":"anna","project":"shop","task":"fix-7","count":3},'
    '{"kind":"task","account":"anna","name":"fix-7"}],"lost":[{"kind":"vault","account":"anna"},'
    '{"kind":"account","name":"agents"}],"goes":[{"kind":"package","name":"porelo"},{"kind":"source"},'
    '{"kind":"linger","account":"agents"}],"stays":[{"kind":"package","name":"podman","why":"before"}],'
    '"undo":["firewall","ssh"]}';

/// [contractsAnswer] once nothing blocks it any more.
final settledAnswer = takeOffAnswer(
  lost: '{"kind":"vault","account":"anna"},{"kind":"account","name":"agents"}',
  goes: '{"kind":"package","name":"porelo"},{"kind":"source"},{"kind":"linger","account":"agents"}',
  stays: '{"kind":"package","name":"podman","why":"before"}',
  undo: '"firewall","ssh"',
);

/// An answer with what each list holds, as the machine writes it.
String takeOffAnswer({String blocks = '', String lost = '', String goes = '', String stays = '', String undo = ''}) =>
    '{"v":1,"blocks":[$blocks],"lost":[$lost],"goes":[$goes],"stays":[$stays],"undo":[$undo]}';
