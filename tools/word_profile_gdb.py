"""GDB sampling helper for word-session; records code locations, never arguments."""

import bisect
from collections import Counter
import gdb
import json
import os
from pathlib import Path
import signal
import struct
import threading
import time


config = json.loads(Path(CONFIG_PATH).read_text())
inferior = gdb.selected_inferior()
assert inferior.pid == config['pid']
assert Path(f'/proc/{inferior.pid}/stat').read_text().rsplit(')', 1)[1].split()[19] == config['starttime']
hz = os.sysconf('SC_CLK_TCK')
reason = None
samples = []
idle_stacks = []
bases = {}
for start, _, _, path in config['maps']:
    bases[path] = min(start, bases.get(path, start))


def stopped(event):
    global reason
    reason = event.stop_signal if isinstance(event, gdb.SignalEvent) else 'stopped'


def cpu(path):
    fields = path.read_text().rsplit(')', 1)[1].split()
    return (int(fields[11]) + int(fields[12])) / hz


def threads_cpu():
    result = {}
    for path in Path(f'/proc/{inferior.pid}/task').glob('*/stat'):
        try:
            result[int(path.parent.name)] = cpu(path)
        except OSError:
            pass
    return result


def describe(pc):
    for start, end, _, path in config['maps']:
        if start <= pc < end:
            symbols = config['images'].get(path, [])
            index = bisect.bisect_right(symbols, [pc, chr(0x10ffff)]) - 1
            name = symbols[index][1] if index >= 0 else f'<unresolved>+0x{pc - bases[path]:x}'
            return Path(path).name + ':' + name
    return '<unmapped>'


def stack(thread):
    thread.switch()
    frames = [describe(int(gdb.parse_and_eval('$rip')))]
    pointer = int(gdb.parse_and_eval('$rbp'))
    seen = set()
    for _ in range(256):
        pointer &= ~(1 << 60)  # Swift marks asynchronous frame pointers.
        if not pointer or pointer & 7 or pointer in seen:
            break
        seen.add(pointer)
        try:
            parent, pc = struct.unpack('<QQ', bytes(inferior.read_memory(pointer, 16)))
        except gdb.MemoryError:
            break
        if not any(start <= pc < end for start, end in config['executable']):
            break
        frames.append(describe(pc))
        if frames[-1] == 'libsystem_kernel.dylib:_sig_restorer':
            # Darling suspends and signals threads through Linux handlers on an
            # alternate stack. The return address is the rt_sigframe's pretcode; the interrupted
            # rbp and rip are the mcontext's 11th and 17th registers, after uc_flags, uc_link and
            # uc_stack.
            try:
                registers = struct.unpack('<17Q', bytes(inferior.read_memory(pointer + 56, 17 * 8)))
            except gdb.MemoryError:
                break
            frames.append(describe(registers[16]))
            pointer = registers[10]
            continue

        parent &= ~(1 << 60)
        if parent <= pointer or parent - pointer > 0x100000:
            break
        pointer = parent
    return frames


gdb.events.stop.connect(stopped)
gdb.execute('handle SIGINT stop nopass')
process_stat = Path(f'/proc/{inferior.pid}/stat')
start_cpu = cpu(process_stat)
start = time.monotonic()
try:
    for _ in range(config['seconds'] * config['rate']):
        before = threads_cpu()
        reason = None
        # A process-directed SIGINT can reach the timer thread and reenter GDB there.
        timer = threading.Timer(1 / config['rate'], lambda: signal.pthread_kill(threading.main_thread().ident, signal.SIGINT))
        timer.daemon = True
        timer.start()
        try:
            gdb.execute('continue')
        finally:
            timer.cancel()
        if reason != 'SIGINT' or not inferior.is_valid() or not inferior.pid:
            break

        after = threads_cpu()
        active = sorted(((tid, value - before.get(tid, 0)) for tid, value in after.items()),
                        key=lambda item: -item[1])[:3]
        weights = {tid: value for tid, value in active if value > 0}
        for thread in inferior.threads():
            tid = thread.ptid[1]
            if tid in weights:
                try:
                    frames = stack(thread)
                except gdb.error:
                    continue
                samples.append(dict(thread=tid, cpu_seconds=weights[tid], frames=frames))
    elapsed = time.monotonic() - start
    consumed = cpu(process_stat) - start_cpu
    if not samples:
        # CPU weighting intentionally excludes sleeping threads. Preserve a
        # bounded code-only snapshot when diagnosing an idle startup stall.
        for thread in sorted(inferior.threads(), key=lambda item: item.num)[:3]:
            try:
                idle_stacks.append(dict(thread=thread.ptid[1], frames=stack(thread)))
            except gdb.error:
                continue
finally:
    if inferior.is_valid() and inferior.pid:
        gdb.execute('detach')

stacks = Counter()
for sample in samples:
    stacks[tuple(sample['frames'][:12])] += sample['cpu_seconds']
result = dict(pid=config['pid'], seconds=round(elapsed, 3),
              cpu_seconds=round(consumed, 3), cpu_percent=round(100 * consumed / elapsed, 1),
              stop='timeout' if reason == 'SIGINT' else reason,
              hot_stacks=[dict(cpu_weight=round(weight, 3), frames=list(frames))
                          for frames, weight in stacks.most_common(4)],
              idle_stacks=idle_stacks,
              samples=config['detail'])
Path(config['detail']).write_text(json.dumps(samples, indent=2) + '\n')
Path(config['result']).write_text(json.dumps(result, indent=2) + '\n')
