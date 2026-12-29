// Each member is Windows' own call of that name.
// ignore_for_file: public_member_api_docs
import 'dart:ffi';

/// A job object that kills [process], and whatever it starts, when the job's handle closes; 0
/// where Windows would not make one, and the program then only ends as its console closes.
int killedWithUs(Kernel32 k, int process) {
  final job = jobKilledWithUs(k);
  if (job == 0 || k.assignProcessToJobObject(job, process) != 0) return job;
  k.closeHandle(job);
  return 0;
}

/// An empty job object that kills whatever is in it when its handle closes, so with this window however that ends; 0
/// where Windows would not make one.
int jobKilledWithUs(Kernel32 k) {
  final job = k.createJobObject(nullptr, nullptr);
  if (job == 0) return 0;
  final limits = k.alloc(_extendedLimitBytes);
  (limits.cast<Uint8>() + _limitFlagsOffset).cast<Uint32>().value = _killOnJobClose;
  final set = k.setInformationJobObject(job, _extendedLimitInformation, limits, _extendedLimitBytes);
  k.free(limits);
  if (set != 0) return job;
  k.closeHandle(job);
  return 0;
}

/// [value] as Windows reads a string: UTF-16, ended by a zero; freed by who asked.
Pointer<Uint16> wideString(Kernel32 k, String value) {
  final units = value.codeUnits;
  final buffer = k.alloc((units.length + 1) * 2).cast<Uint16>();
  buffer.asTypedList(units.length + 1)
    ..setAll(0, units)
    ..[units.length] = 0;
  return buffer;
}

// JOBOBJECT_EXTENDED_LIMIT_INFORMATION on 64-bit Windows, and its LimitFlags after two LARGE_INTEGERs.
const int _extendedLimitInformation = 9;
const int _extendedLimitBytes = 144;
const int _limitFlagsOffset = 16;
const int _killOnJobClose = 0x00002000;
const int _heapZeroMemory = 0x00000008;

/// The handful of `kernel32` calls a terminal and the programs this window starts are made of.
class Kernel32 {
  factory Kernel32() => _instance ??= Kernel32._(DynamicLibrary.open('kernel32.dll'));

  Kernel32._(DynamicLibrary k)
    : createPipe = k
          .lookupFunction<
            Int32 Function(Pointer<IntPtr>, Pointer<IntPtr>, Pointer<Void>, Uint32),
            int Function(Pointer<IntPtr>, Pointer<IntPtr>, Pointer<Void>, int)
          >('CreatePipe'),
      createPseudoConsole = k
          .lookupFunction<
            Int32 Function(Uint32, IntPtr, IntPtr, Uint32, Pointer<IntPtr>),
            int Function(int, int, int, int, Pointer<IntPtr>)
          >('CreatePseudoConsole'),
      resizePseudoConsole = k.lookupFunction<Int32 Function(IntPtr, Uint32), int Function(int, int)>(
        'ResizePseudoConsole',
      ),
      closePseudoConsole = k.lookupFunction<Void Function(IntPtr), void Function(int)>('ClosePseudoConsole'),
      initializeProcThreadAttributeList = k
          .lookupFunction<
            Int32 Function(Pointer<Void>, Uint32, Uint32, Pointer<IntPtr>),
            int Function(Pointer<Void>, int, int, Pointer<IntPtr>)
          >('InitializeProcThreadAttributeList'),
      updateProcThreadAttribute = k
          .lookupFunction<
            Int32 Function(Pointer<Void>, Uint32, IntPtr, Pointer<Void>, IntPtr, Pointer<Void>, Pointer<IntPtr>),
            int Function(Pointer<Void>, int, int, Pointer<Void>, int, Pointer<Void>, Pointer<IntPtr>)
          >('UpdateProcThreadAttribute'),
      deleteProcThreadAttributeList = k.lookupFunction<Void Function(Pointer<Void>), void Function(Pointer<Void>)>(
        'DeleteProcThreadAttributeList',
      ),
      createProcess = k
          .lookupFunction<
            Int32 Function(
              Pointer<Uint16>,
              Pointer<Uint16>,
              Pointer<Void>,
              Pointer<Void>,
              Int32,
              Uint32,
              Pointer<Void>,
              Pointer<Uint16>,
              Pointer<Void>,
              Pointer<Void>,
            ),
            int Function(
              Pointer<Uint16>,
              Pointer<Uint16>,
              Pointer<Void>,
              Pointer<Void>,
              int,
              int,
              Pointer<Void>,
              Pointer<Uint16>,
              Pointer<Void>,
              Pointer<Void>,
            )
          >('CreateProcessW'),
      readFile = k
          .lookupFunction<
            Int32 Function(IntPtr, Pointer<Void>, Uint32, Pointer<Uint32>, Pointer<Void>),
            int Function(int, Pointer<Void>, int, Pointer<Uint32>, Pointer<Void>)
          >('ReadFile'),
      writeFile = k
          .lookupFunction<
            Int32 Function(IntPtr, Pointer<Void>, Uint32, Pointer<Uint32>, Pointer<Void>),
            int Function(int, Pointer<Void>, int, Pointer<Uint32>, Pointer<Void>)
          >('WriteFile'),
      waitForSingleObject = k.lookupFunction<Uint32 Function(IntPtr, Uint32), int Function(int, int)>(
        'WaitForSingleObject',
      ),
      getExitCodeProcess = k
          .lookupFunction<Int32 Function(IntPtr, Pointer<Uint32>), int Function(int, Pointer<Uint32>)>(
            'GetExitCodeProcess',
          ),
      closeHandle = k.lookupFunction<Int32 Function(IntPtr), int Function(int)>('CloseHandle'),
      createJobObject = k
          .lookupFunction<
            IntPtr Function(Pointer<Void>, Pointer<Uint16>),
            int Function(Pointer<Void>, Pointer<Uint16>)
          >('CreateJobObjectW'),
      setInformationJobObject = k
          .lookupFunction<
            Int32 Function(IntPtr, Int32, Pointer<Void>, Uint32),
            int Function(int, int, Pointer<Void>, int)
          >('SetInformationJobObject'),
      assignProcessToJobObject = k.lookupFunction<Int32 Function(IntPtr, IntPtr), int Function(int, int)>(
        'AssignProcessToJobObject',
      ),
      terminateJobObject = k.lookupFunction<Int32 Function(IntPtr, Uint32), int Function(int, int)>(
        'TerminateJobObject',
      ),
      queryInformationJobObject = k
          .lookupFunction<
            Int32 Function(IntPtr, Int32, Pointer<Void>, Uint32, Pointer<Uint32>),
            int Function(int, int, Pointer<Void>, int, Pointer<Uint32>)
          >('QueryInformationJobObject'),
      openProcess = k.lookupFunction<IntPtr Function(Uint32, Int32, Uint32), int Function(int, int, int)>(
        'OpenProcess',
      ),
      terminateProcess = k.lookupFunction<Int32 Function(IntPtr, Uint32), int Function(int, int)>('TerminateProcess'),
      sleep = k.lookupFunction<Void Function(Uint32), void Function(int)>('Sleep'),
      getLastError = k.lookupFunction<Uint32 Function(), int Function()>('GetLastError'),
      _heap = k.lookupFunction<IntPtr Function(), int Function()>('GetProcessHeap')(),
      _heapAlloc = k
          .lookupFunction<Pointer<Void> Function(IntPtr, Uint32, IntPtr), Pointer<Void> Function(int, int, int)>(
            'HeapAlloc',
          ),
      _heapFree = k
          .lookupFunction<Int32 Function(IntPtr, Uint32, Pointer<Void>), int Function(int, int, Pointer<Void>)>(
            'HeapFree',
          );

  static Kernel32? _instance;

  final int Function(Pointer<IntPtr>, Pointer<IntPtr>, Pointer<Void>, int) createPipe;
  final int Function(int, int, int, int, Pointer<IntPtr>) createPseudoConsole;
  final int Function(int, int) resizePseudoConsole;
  final void Function(int) closePseudoConsole;
  final int Function(Pointer<Void>, int, int, Pointer<IntPtr>) initializeProcThreadAttributeList;
  final int Function(Pointer<Void>, int, int, Pointer<Void>, int, Pointer<Void>, Pointer<IntPtr>)
  updateProcThreadAttribute;
  final void Function(Pointer<Void>) deleteProcThreadAttributeList;
  final int Function(
    Pointer<Uint16>,
    Pointer<Uint16>,
    Pointer<Void>,
    Pointer<Void>,
    int,
    int,
    Pointer<Void>,
    Pointer<Uint16>,
    Pointer<Void>,
    Pointer<Void>,
  )
  createProcess;
  final int Function(int, Pointer<Void>, int, Pointer<Uint32>, Pointer<Void>) readFile;
  final int Function(int, Pointer<Void>, int, Pointer<Uint32>, Pointer<Void>) writeFile;
  final int Function(int, int) waitForSingleObject;
  final int Function(int, Pointer<Uint32>) getExitCodeProcess;
  final int Function(int) closeHandle;
  final int Function(Pointer<Void>, Pointer<Uint16>) createJobObject;
  final int Function(int, int, Pointer<Void>, int) setInformationJobObject;
  final int Function(int, int) assignProcessToJobObject;
  final int Function(int, int) terminateJobObject;
  final int Function(int, int, Pointer<Void>, int, Pointer<Uint32>) queryInformationJobObject;
  final int Function(int, int, int) openProcess;
  final int Function(int, int) terminateProcess;
  final void Function(int) sleep;
  final int Function() getLastError;
  final int _heap;
  final Pointer<Void> Function(int, int, int) _heapAlloc;
  final int Function(int, int, Pointer<Void>) _heapFree;

  /// Zeroed memory from the process heap, which every structure here is expected to start as.
  Pointer<Void> alloc(int bytes) => _heapAlloc(_heap, _heapZeroMemory, bytes);

  void free(Pointer<Void> pointer) => _heapFree(_heap, 0, pointer);
}
