#!/usr/bin/env python3
"""Verify the real GDB status observer on owned calls, recursion and threads."""

import json
from pathlib import Path
import select
import subprocess
import sys
import time


repo = Path(__file__).resolve().parents[2]
destination = Path(sys.argv[1]).resolve()
destination.mkdir(parents=True, exist_ok=True)
binary = destination / 'owned-trace-status'
subprocess.run(['cc', '-O0', '-g', '-fno-omit-frame-pointer', '-fno-optimize-sibling-calls',
                '-fno-pie', '-no-pie', '-pthread', str(Path(__file__).with_suffix('.c')),
                '-o', str(binary)], check=True)
symbols = {}
for line in subprocess.check_output(['nm', '-n', str(binary)], text=True).splitlines():
    fields = line.split()
    if len(fields) == 3 and fields[2] in {'owned_leaf', 'owned_outer', 'owned_recursive'}:
        symbols[fields[2]] = int(fields[0], 16)
assert len(symbols) == 3

fixture = subprocess.Popen([str(binary)], stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True)
debugger = None
try:
    assert select.select([fixture.stdout], [], [], 5)[0], 'Owned fixture readiness expired'
    assert fixture.stdout.readline().strip() == 'OWNED_TRACE_READY'
    start = Path(f'/proc/{fixture.pid}/stat').read_text().rsplit(')', 1)[1].split()[19]
    ranges = []
    for line in Path(f'/proc/{fixture.pid}/maps').read_text().splitlines():
        fields = line.split()
        if 'x' in fields[1]:
            ranges.append([int(value, 16) for value in fields[0].split('-')])
    result = destination / 'result.json'
    script = destination / 'trace.py'
    script.write_text(f'PID={fixture.pid!r}\nSTARTTIME={start!r}\nPROBES={symbols!r}\n'
                      f'STATUS_APIS={set(symbols)!r}\nEXTRA=set()\nEXECUTABLE={ranges!r}\nSECONDS=1\nRESULT={str(result)!r}\n' +
                      (repo / 'tools/app_trace_gdb.py').read_text())
    debugger = subprocess.Popen(['gdb', '-nx', '-q', '-batch', '-p', str(fixture.pid),
        '-ex', 'set pagination off', '-ex', 'set print frame-arguments none',
        '-ex', 'set print entry-values no', '-ex', 'source ' + str(script)],
        stdout=subprocess.PIPE, stderr=subprocess.STDOUT, bufsize=0)
    deadline = time.monotonic() + 8
    with (destination / 'gdb.log').open('wb') as log:
        while time.monotonic() < deadline:
            if not select.select([debugger.stdout], [], [], 1)[0]:
                continue
            line = debugger.stdout.readline()
            assert line, 'Debugger exited before readiness'
            log.write(line)
            if b'Trace armed' in line:
                fixture.stdin.write('g')
                fixture.stdin.flush()
                break
        else:
            raise RuntimeError('Debugger readiness expired')
        remainder, _ = debugger.communicate(timeout=8)
        log.write(remainder)
    assert debugger.returncode == 0, 'Debugger failed; see gdb.log'
    observed = json.loads(result.read_text())
    common = {'0x00000000': 2, '0x803d0013': 1, '0x80004005': 1}
    expected = {'owned_outer': common, 'owned_recursive': {'0x80070057': 3},
                'owned_leaf': {**common, '0x80070005': 1, '0x80072f8f': 1}}
    assert observed['statuses'] == expected, observed['statuses']
    callers = observed['status_callers']
    # The outer path and both worker threads have distinct leaf call sites.
    # Their return codes must stay associated with the correct code address.
    assert len(callers['owned_leaf']) == 2, callers
    assert common in callers['owned_leaf'].values(), callers
    assert {'0x80070005': 1, '0x80072f8f': 1} in callers['owned_leaf'].values(), callers
    for values in callers.values():
        for address in values:
            assert any(a <= int(address, 16) < b for a, b in ranges), address
    assert observed['counts'] == {'owned_leaf': 6, 'owned_outer': 4, 'owned_recursive': 3}
    assert observed['status_pending'] == 0 and observed['status_skipped'] == {}, observed
    fixture.stdin.write('x')
    fixture.stdin.flush()
    assert fixture.wait(timeout=3) == 0
    print(json.dumps({'status_observer': 'PASS', 'calls': 13, 'recursion': True, 'threads': True}))
finally:
    if debugger is not None and debugger.poll() is None:
        debugger.kill()
        debugger.wait(timeout=3)
    if fixture.poll() is None:
        fixture.kill()
        fixture.wait(timeout=3)
