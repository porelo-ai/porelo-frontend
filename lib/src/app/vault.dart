import 'package:flutter/foundation.dart';
import 'package:porelo_frontend/client.dart';

import 'device_key.dart';
import 'fleet_backend.dart';
import 'lost_contact.dart';
import 'vault_devices.dart';

/// What the vault's button in the machine's title does right now.
enum VaultAct {
  /// Adds this device to the machine's vault, so it can open it from here.
  enroll,

  /// Opens the vault with this device's key.
  open,

  /// Shuts it.
  shut,
}

/// The answers a machine gives of what it holds, shared by everything that shows them.
///
/// The vault and the credentials are read by the same call at different moments. Drawn on one page, an older answer
/// beside a newer one calls a value missing that is there, so each answer reaches both and an older one neither.
class StoreAnswers {
  int _begun = 0;
  int _newest = 0;
  final _takers = <Object, void Function(String machine, VaultState? answer, String? problem)>{};

  /// Has [taker], under its [owner], told every answer another reader was given, or why it was given none.
  void join(Object owner, void Function(String machine, VaultState? answer, String? problem) taker) =>
      _takers[owner] = taker;

  /// Marks the beginning of a read; the number says which of two answers is the newer one.
  int begin() => ++_begun;

  /// Drops what every read begun until now still brings: what the machine holds was changed since.
  void changed() => _newest = _begun + 1;

  /// Whether no answer to a later read is shown yet, and nothing was changed since this one began.
  bool isNewest(int order) => order >= _newest;

  /// Hands [answer] of [machine] to every reader but [from].
  void share(Object from, String machine, int order, VaultState answer) => _tell(from, machine, order, answer, null);

  /// Says that the read [order] of [machine] failed as [words] say, and answers whether that still holds.
  bool failed(Object from, String machine, int order, String words) {
    if (!isNewest(order)) return false;
    _tell(from, machine, order, null, words);
    return true;
  }

  void _tell(Object from, String machine, int order, VaultState? answer, String? problem) {
    _newest = order;
    for (final MapEntry(:key, :value) in _takers.entries) {
      if (!identical(key, from)) value(machine, answer, problem);
    }
  }
}

/// The entries that lie in a machine's vault: the credentials described as kept there, and the plain entries, each
/// name once.
({List<CredentialRecord> described, List<Credential> plain}) vaultEntries(VaultState state) => (
  described: [
    for (final each in state.records)
      if (each.source == 'VAULT') each,
  ],
  plain: [
    for (final each in state.credentials)
      if (!state.records.any((one) => one.source == 'VAULT' && one.id == each.name)) each,
  ],
);

/// Whether [each]'s value is known to be missing: a shut vault says of none of its entries whether the value is there.
bool valueMissing(CredentialRecord each, {required bool vaultOpen}) =>
    !each.present && (each.source != 'VAULT' || vaultOpen);

/// How many entries [state]'s vault holds, and how many of them have lost their value, in words.
String vaultEntriesWords(VaultState state) {
  final (:described, :plain) = vaultEntries(state);
  final missing = described.where((each) => valueMissing(each, vaultOpen: state.readable)).length;
  return entriesWords(described.length + plain.length, missing: missing);
}

/// [count] entries, [missing] of them without their value, in words.
String entriesWords(int count, {int missing = 0}) =>
    '$count ${count == 1 ? 'entry' : 'entries'}${missing == 0 ? '' : ', $missing missing'}';

/// The vault: what it holds, by name, and the shutting of it.
///
/// **Never a value.** `Credentials` answers names, kinds and lengths and nothing else, and that is
/// the whole promise of the method — on a socket that can be forwarded over ssh. Nothing here
/// asks for more, and nothing here is put where an operation record or a log could keep it.
///
/// Half of what this requirement asks for happens **at the machine** rather than here, and that is
/// a decision rather than a gap: a daemon has no terminal to take a passphrase at, so it can shut
/// the store and can never open it. The screen says where, which is a different sentence from
/// *this cannot be done*.
class Vault extends ChangeNotifier {
  /// Constructor taking where this device keeps the keys that open a vault.
  Vault({required DeviceKeyStore keys}) : devices = VaultDevices(keys);

  /// The answers it shares with the same machine's credentials; its own where it stands alone.
  StoreAnswers answers = StoreAnswers();

  /// Shows [answer] of [machine], which another reader of the same store was given, or its [problem].
  void take(String machine, VaultState? answer, String? problem) {
    if (machine != about) return;
    if (answer != null) state = answer;
    this.problem = problem;
    notifyListeners();
  }

  /// The devices that open it, this one among them.
  final VaultDevices devices;

  /// What the store says about itself, or null before it has been asked.
  VaultState? state;

  /// What the last lock did, or null.
  Locked? shut;

  /// Which machine [state] and [devices] describe, by name; empty before any was asked.
  String about = '';

  /// Whether it is being asked right now.
  bool busy = false;

  /// Why it could not be read or shut, in words.
  String? problem;

  /// Which question is outstanding.
  ///
  /// **Two parts of the interface asking at once must never leave a stale answer over a newer
  /// one.** Answers can arrive in any order, so each is stamped with the question it belongs to
  /// and an older one is dropped rather than drawn.
  int _asked = 0;

  /// Whether the list of names can be believed.
  ///
  /// A locked store and an empty one both answer with no names, and an interface must not show
  /// them the same way. Corrected on the Porelo side: an unlocked, empty store now
  /// answers `readable: true`.
  bool get readable => state?.readable ?? false;

  /// Whether the machine has said it has no store at all — one to make, not one to open.
  bool get missing => state != null && !state!.exists;

  /// What the store holds, by name.
  List<Credential> get credentials => state?.credentials ?? const <Credential>[];

  /// What the lock in the machine's title does when pressed: shuts an open store, opens a shut one.
  VaultAct get lockDoes => (state?.readable ?? false) ? VaultAct.shut : VaultAct.open;

  /// Whether the lock can do it now.
  bool get lockWorks => whyNot(lockDoes) == null;

  /// What the lock says about the store, and why it does nothing when it does nothing.
  String get lockSays {
    final state = this.state;
    if (state == null) return problem ?? 'Asking the machine about its vault…';
    if (!state.exists) return 'There is no vault on this machine yet.';
    if (state.readable) return 'The vault is open. Shut it.';
    if (devices.enrolledHere) return 'The vault is shut. Open it with this device.';
    return devices.canEnroll
        ? '${devices.keyGone == null ? 'The vault is shut, and this device is not enrolled.' : 'The vault is shut. ${devices.keyGone}'} '
              'Unlock it at the machine with `porelo vault unlock`, then enroll this device.'
        : 'The vault is shut. Unlock it at the machine with `porelo vault unlock`.';
  }

  /// Whether enrolling is offered beside the lock: **only while this device is not enrolled** on a
  /// machine that knows devices, and then it stays there, because until it is done the lock cannot
  /// open the store from here.
  bool get offersEnrolling => devices.canEnroll && !devices.enrolledHere;

  /// What enrolling says, and why it cannot happen yet when it cannot.
  String get enrollSays => whyNot(VaultAct.enroll) == null
      ? 'This device cannot open the vault yet. Enroll it so it can.'
      : 'Enrolling needs the vault open. Unlock it at the machine with `porelo vault unlock` first.';

  /// Why [what] cannot be done now, or null when it can.
  String? whyNot(VaultAct what) {
    final state = this.state;
    if (state == null) return problem ?? 'the machine has not said yet';
    if (!state.exists) return 'there is no vault on this machine yet';
    return switch (what) {
      VaultAct.enroll =>
        !devices.canEnroll
            ? devices.problem ?? 'this machine has not said whether it can'
            : devices.enrolledHere
            ? 'this device is enrolled already'
            : !state.readable
            ? 'the vault is shut, and a device is enrolled into an open one'
            : null,
      VaultAct.open =>
        !devices.enrolledHere
            ? 'this device is not enrolled on this machine'
            : state.readable
            ? 'it is open already'
            : null,
      VaultAct.shut => state.readable ? null : 'it is shut already',
    };
  }

  /// Reads the store and its devices for the machine called [machine].
  ///
  /// **Another machine's answer is forgotten first**, so the button never shows one machine's
  /// store on another machine's title while the new answer is on its way.
  Future<void> lookAt(FleetBackend backend, String machine) async {
    _turnTo(machine);
    await Future.wait(<Future<void>>[look(backend), _lookAtDevices(backend)]);
  }

  /// Reads only the devices of the machine called [machine], where another reader of [answers] reads the store.
  Future<void> lookAtDevices(FleetBackend backend, String machine) async {
    _turnTo(machine);
    await _lookAtDevices(backend);
  }

  void _turnTo(String machine) {
    if (machine == about) return;
    about = machine;
    state = null;
    shut = null;
    devices.forget();
  }

  Future<void> _lookAtDevices(FleetBackend backend) async {
    // A device's key is kept by the machine's node, so one that does not say it enrolls none.
    if (offeredBy(backend, PoreloFunction.vault) && offeredBy(backend, PoreloFunction.machine)) {
      await devices.look(backend);
    }
  }

  /// Reads what the store says about itself; a machine that offers no vault is not asked, and none is said to be there.
  Future<void> look(FleetBackend backend) async {
    final mine = ++_asked;
    if (!offeredBy(backend, PoreloFunction.vault)) {
      state = null;
      problem = null;
      busy = false;
      return notifyListeners();
    }
    busy = true;
    problem = null;
    notifyListeners();
    final order = answers.begin();
    try {
      final answer = await backend.credentials();
      if (mine != _asked || !answers.isNewest(order)) return;
      state = answer;
      answers.share(this, about, order, answer);
    } on DaemonRefusal catch (refusal) {
      _notRead(mine, order, 'Refused: ${refusal.name}.');
    } on Disconnected catch (ex) {
      _notRead(mine, order, lostContact(ex));
    } on FeatureNotSupported catch (ex) {
      _notRead(mine, order, '$ex');
    } finally {
      if (mine == _asked) {
        busy = false;
        notifyListeners();
      }
    }
  }

  void _notRead(int mine, int order, String words) {
    if (mine != _asked || !answers.failed(this, about, order, words)) return;
    problem = words;
  }

  /// Shuts the store, and reads it again so what is on screen is what is true.
  Future<void> lock(FleetBackend backend) async {
    final mine = ++_asked;
    busy = true;
    problem = null;
    notifyListeners();
    try {
      final answer = await backend.lock();
      if (mine != _asked) return;
      shut = answer;
      answers.changed();
      final order = answers.begin();
      final read = await backend.credentials();
      if (mine != _asked || !answers.isNewest(order)) return;
      state = read;
      answers.share(this, about, order, read);
    } on DaemonRefusal catch (refusal) {
      if (mine != _asked) return;
      problem = 'Refused: ${refusal.name}.';
    } on Disconnected catch (ex) {
      if (mine != _asked) return;
      problem = '${lostContact(ex)}. The vault may or may not be shut.';
    } on FeatureNotSupported catch (ex) {
      if (mine != _asked) return;
      problem = '$ex';
    } finally {
      if (mine == _asked) {
        busy = false;
        notifyListeners();
      }
    }
  }

  /// Puts the result of a lock away.
  void letItBe() {
    shut = null;
    notifyListeners();
  }
}
