"""Count APIs, selected 32-bit status returns and Objective-C receiver classes; never collect argument values."""

import gdb
import json
from pathlib import Path
import signal
import struct
import threading


inferior = gdb.selected_inferior()
assert inferior.pid == PID
assert Path(f'/proc/{PID}/stat').read_text().rsplit(')', 1)[1].split()[19] == STARTTIME
counts = {}
receivers = {}
sequence = []
statuses = {}
status_callers = {}
status_skipped = {}
pending = {}
stop_reason = 'stopped'


def stopped(event):
    global stop_reason
    if isinstance(event, gdb.SignalEvent):
        stop_reason = 'timeout' if event.stop_signal == 'SIGINT' else event.stop_signal


class StatusReturn(gdb.FinishBreakpoint):
    def __init__(self, stack_pointer, name, return_address):
        self.stack_pointer = stack_pointer + 8
        self.name = name
        self.return_address = return_address
        # GDB manages recursion, thread ownership and temporary removal. Deleting
        # a firing ordinary breakpoint from stop() can crash GDB itself.
        super().__init__(gdb.newest_frame(), internal=True)
        pending[self.number] = self

    def stop(self):
        pending.pop(self.number, None)
        # Guard the unwind result as well as GDB's frame identity, especially
        # for stripped Mach-O images. A mismatch must never record a value.
        if int(gdb.parse_and_eval('$rsp')) != self.stack_pointer:
            status_skipped[self.name] = status_skipped.get(self.name, 0) + 1
            return False
        # Only the reviewed HRESULT/OSStatus allowlist reaches here. No object,
        # argument register, out-parameter, or arbitrary return value is read.
        code = int(gdb.parse_and_eval('$eax')) & 0xffffffff
        histogram = statuses.setdefault(self.name, {})
        label = f'0x{code:08x}'
        if label not in histogram and len(histogram) >= 32:
            label = 'other'
        histogram[label] = histogram.get(label, 0) + 1
        # Reuse the already validated return PC, never an argument or object.
        callers = status_callers.setdefault(self.name, {})
        caller = hex(self.return_address)
        if caller not in callers and len(callers) >= 16:
            caller = 'other'
        caller_histogram = callers.setdefault(caller, {})
        caller_histogram[label] = caller_histogram.get(label, 0) + 1
        return False

    def out_of_scope(self):
        pending.pop(self.number, None)
        status_skipped[self.name] = status_skipped.get(self.name, 0) + 1


def receiver_class():
    # Read only the receiver's isa word; x86-64 tagged pointers set the low bit.
    try:
        receiver = int(gdb.parse_and_eval('$rdi'))
        if not receiver or receiver & 1:
            return 'tagged-or-nil'
        isa, = struct.unpack('<Q', bytes(inferior.read_memory(receiver, 8)))
        return hex(isa & 0x00007ffffffffff8)
    except gdb.error:
        return 'unreadable'


class Counter(gdb.Breakpoint):
    def __init__(self, address, name):
        super().__init__('*' + hex(address), internal=True)
        self.name = name

    def stop(self):
        counts[self.name] = counts.get(self.name, 0) + 1
        # An extra C function's first argument is often an object too, such as objc_exception_throw's exception.
        if self.name.startswith(('-[', '+[')) or self.name in EXTRA:
            classes = receivers.setdefault(self.name, {})
            isa = receiver_class()
            classes[isa] = classes.get(isa, 0) + 1
            if len(sequence) < 64 and self.name in EXTRA:
                entry = [self.name, isa]
                if self.name.endswith(' hitTest:]'):
                    # An NSPoint argument arrives in xmm0 and xmm1.
                    entry.append([float(gdb.parse_and_eval(f'$xmm{i}.v2_double[0]')) for i in (0, 1)])
                if self.name in EXTRA:
                    pointer = int(gdb.parse_and_eval('$rsp'))
                    entry.append(hex(struct.unpack('<Q', bytes(inferior.read_memory(pointer, 8)))[0]))
                sequence.append(entry)
        if self.name in STATUS_APIS:
            try:
                if len(pending) >= 64:
                    raise ValueError('Status observer limit reached')
                pointer = int(gdb.parse_and_eval('$rsp'))
                # At x86-64 function entry this slot contains only the return PC.
                address, = struct.unpack('<Q', bytes(inferior.read_memory(pointer, 8)))
                if not any(start <= address < end for start, end in EXECUTABLE):
                    raise ValueError('Return PC is outside executable mappings')
                StatusReturn(pointer, self.name, address)
            except (gdb.error, ValueError):
                status_skipped[self.name] = status_skipped.get(self.name, 0) + 1
        return False


gdb.events.stop.connect(stopped)
gdb.execute('handle SIGINT stop nopass')
timer = None
try:
    for name, address in PROBES.items():
        Counter(address, name)
    print('Trace armed', flush=True)
    # Direct SIGINT to GDB's main thread; a timer-thread signal can reenter GDB.
    timer = threading.Timer(SECONDS, lambda: signal.pthread_kill(threading.main_thread().ident, signal.SIGINT))
    timer.daemon = True
    timer.start()
    gdb.execute('continue')
finally:
    if timer is not None:
        timer.cancel()
    result = dict(pid=PID, seconds=SECONDS, stop=stop_reason, probes=sorted(PROBES),
                  counts=counts, receivers=receivers, sequence=sequence, statuses=statuses, status_callers=status_callers,
                  status_skipped=status_skipped,
                  status_pending=len(pending))
    Path(RESULT).write_text(json.dumps(result, indent=2) + '\n')
    if inferior.is_valid() and inferior.pid:
        gdb.execute('detach')
