"""Run explicitly: exercise actual GDB trace timers against an owned Linux target."""

import ast
from pathlib import Path
import subprocess
import tempfile


TARGET = '''#include <stdio.h>
#include <unistd.h>
#include <sys/prctl.h>

__attribute__((noinline)) void timer_tick(void) {
    __asm__ volatile("" ::: "memory");
}

int main(void) {
    if (prctl(PR_SET_PTRACER, PR_SET_PTRACER_ANY))
        return 1;
    puts("READY");
    fflush(stdout);
    for (;;) {
        timer_tick();
        usleep(100);
    }
}
'''

HARNESS = '''import gdb, json
from pathlib import Path

for iteration in range(30):
    if iteration:
        gdb.execute('attach ' + str(PID))
    pc = int(gdb.parse_and_eval('&timer_tick'))
    parameters = (f'PROBES={{"timer_tick":{pc}}}\\nSECONDS=.025\\n'
                  f'RESULT={RESULT!r}\\nPID={PID}\\n')
    exec(parameters + TEMPLATE)
    result = json.loads(Path(RESULT).read_text())
    assert result['stop'] == 'timeout', result
    assert result['counts'].get('timer_tick', 0) > 0, result
    for breakpoint in gdb.breakpoints():
        breakpoint.delete()
print('GDB TIMER PASS')
'''


def main():
    repo = Path(__file__).resolve().parents[2]
    tree = ast.parse((repo / 'tools/word-session').read_text())
    trace = next(node for node in ast.walk(tree)
                 if isinstance(node, ast.FunctionDef) and node.name == 'trace')
    template = next(node.value.value for node in ast.walk(trace)
                    if isinstance(node, ast.Assign) and any(
                        isinstance(target, ast.Name) and target.id == 'script'
                        for target in node.targets))

    with tempfile.TemporaryDirectory(prefix='oriel-gdb-timer-') as scratch:
        folder = Path(scratch)
        (folder / 'target.c').write_text(TARGET)
        target = folder / 'target'
        subprocess.run(['cc', '-g', str(folder / 'target.c'), '-o', str(target)], check=True)
        child = subprocess.Popen([str(target)], stdout=subprocess.PIPE,
                                 stderr=subprocess.DEVNULL, text=True)
        try:
            assert child.stdout.readline().strip() == 'READY'
            script = folder / 'test.py'
            result = str(folder / 'result.json')
            script.write_text(f'PID={child.pid}\nRESULT={result!r}\nTEMPLATE={template!r}\n' + HARNESS)
            log = folder / 'gdb.log'
            with log.open('w') as stream:
                debugger = subprocess.run([
                    'gdb', '-nx', '-q', '-batch', str(target), '-p', str(child.pid),
                    '-ex', 'set print frame-arguments none', '-ex', 'source ' + str(script)],
                    stdout=stream, stderr=subprocess.STDOUT, timeout=30)
            assert debugger.returncode == 0, log.read_text()[-1800:]
            assert 'GDB TIMER PASS' in log.read_text(), log.read_text()[-1800:]
            assert child.poll() is None
            assert 'TracerPid:\t0' in Path(f'/proc/{child.pid}/status').read_text()
            print('GDB TIMER PASS: 30 interrupts, positive counts, target alive, debugger detached')
        finally:
            child.terminate()
            child.wait(timeout=5)


if __name__ == '__main__':
    main()
