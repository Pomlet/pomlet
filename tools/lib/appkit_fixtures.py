"""Builds tests/appkit fixtures and runs them in the Darling cohort a test profile names.

The profile's `build` section names the toolchain environment, and optionally an `image` (with `mounts`) to
build in; without one, fixtures build on the host. Its `runtime` section names a `container` or a host `prefix`.
"""

from concurrent.futures import ThreadPoolExecutor
import json
import os
from pathlib import Path
import re
import shlex
import shutil
import subprocess
import sys
import tomllib
import uuid

REPO = Path(__file__).resolve().parents[2]
FIXTURES = REPO / "tests/appkit"
NEEDS = ("network", "x11", "wayland", "driver", "intree")
FIXTURE_NAME = re.compile(r"[A-Za-z][A-Za-z0-9_]*")
ENVIRONMENT_NAME = re.compile(r"[A-Za-z_][A-Za-z0-9_]*")


class ProfileError(ValueError):
    pass


class RunError(RuntimeError):
    pass


def xdg_home(variable, fallback):
    """An XDG base directory; empty and relative values are ignored, as the specification says."""
    path = Path(os.environ.get(variable, ""))
    return path if path.is_absolute() else Path.home() / fallback


def default_profile():
    config_home = xdg_home("XDG_CONFIG_HOME", ".config")
    return Path(os.environ.get("POMLET_TEST_PROFILE", config_home / "pomlet/appkit-test.json"))


def load_profile(path):
    with Path(path).open() as stream:
        profile = json.load(stream)
    build, runtime = profile["build"], profile["runtime"]

    flags = build.get("clang_flags", [])
    if not isinstance(flags, list) or any(not isinstance(flag, str) for flag in flags):
        raise ProfileError("build.clang_flags must be a list of compiler arguments")
    for section in (build.get("environment", {}), runtime["environment"]):
        for key, value in section.items():
            if not ENVIRONMENT_NAME.fullmatch(key) or not isinstance(value, str):
                raise ProfileError("environments must map variable names to strings")
    if not runtime.get("container") and not runtime.get("prefix"):
        raise ProfileError("runtime needs a container or a prefix")
    return profile


def load_manifest():
    with (FIXTURES / "suites.toml").open("rb") as stream:
        manifest = tomllib.load(stream)
    owners = {}
    for suite, names in manifest["suites"].items():
        for name in names:
            owners[name] = suite
    unlisted = sorted({path.stem for path in FIXTURES.glob("*.m")} - owners.keys())
    if unlisted:
        raise ProfileError(f"fixtures missing from tests/appkit/suites.toml: {', '.join(unlisted)}")
    manifest["owners"] = owners
    return manifest


def needs_of(manifest, name):
    return {need for need, names in manifest.get("needs", {}).items()
            if name in names or manifest["owners"][name] in names}


def compiler_flags(profile, manifest, name, override=None):
    """The profile's flags (or OVERRIDE in their place), then the fixture's own."""
    base = override if override is not None else profile["build"].get("clang_flags", [])
    return [*base, *manifest.get("flags", {}).get(name, [])]


def build(profile, manifest, names, output, jobs=2, override=None):
    """Builds NAMES into OUTPUT/NAME-sdk-test; returns {name: compiler output} for failures."""
    output.mkdir(parents=True, exist_ok=True)
    plan = {name: compiler_flags(profile, manifest, name, override) for name in names}
    settings = profile["build"]
    if not settings.get("image"):
        return build_here(plan, output, jobs, settings.get("environment", {}))

    plan_file = output / "build-plan.json"
    plan_file.write_text(json.dumps(plan))
    command = ["podman", "run", "--rm", "--pull=never", "--network=none", "--user", "0",
               f"--cpus={jobs}", "--memory=2g", "--memory-swap=2g", "-w", "/src/mnt",
               "-v", f"{REPO}:/src/mnt:ro", "-v", f"{output}:/work:rw"]
    for target, source in settings.get("mounts", {}).items():
        command += ["-v", f"{source}:{target}:ro"]
    for key, value in settings.get("environment", {}).items():
        command += ["-e", f"{key}={value}"]
    command += [settings["image"], "python3", "/src/mnt/tools/lib/appkit_fixtures.py",
                "/work/build-plan.json", "/work", str(jobs)]
    subprocess.run(command, check=True)
    return json.loads((output / "build-failures.json").read_text())


def build_here(plan, output, jobs, environment=None):
    environment = dict(os.environ, POMLET_SWIFT_MODE="build-tests", **(environment or {}))

    def compile_one(name):
        result = subprocess.run(["bash", REPO / "tools/build-appkit-fixture", name, output, *plan[name]],
                                cwd=REPO, env=environment, capture_output=True, text=True)
        return name, None if result.returncode == 0 else result.stdout + result.stderr

    with ThreadPoolExecutor(jobs) as pool:
        return {name: log for name, log in pool.map(compile_one, plan) if log is not None}


class Cohort:
    """The profile's Darling, holding the fixtures of one run under /private/var/pomlet-tests/fixtures."""

    def __init__(self, profile):
        self.runtime = profile["runtime"]
        self.directory = f"/private/var/pomlet-tests/fixtures/{uuid.uuid4().hex}"
        if self.runtime.get("prefix"):
            self.prefix = Path(self.runtime["prefix"])
            self.darling = self.runtime.get("darling") or shutil.which("darling")
            # Fixture windows must reach only the display the profile names, never the caller's desktop.
            self.host_environment = {key: value for key, value in os.environ.items()
                                     if key not in ("DISPLAY", "WAYLAND_DISPLAY", "WAYLAND_SOCKET", "SWAYSOCK")}
            self.host_environment["DPREFIX"] = str(self.prefix)
            for key in ("DISPLAY", "WAYLAND_DISPLAY", "XDG_RUNTIME_DIR"):
                if key in self.runtime["environment"]:
                    self.host_environment[key] = self.runtime["environment"][key]
            if not os.stat(self.darling).st_mode & 0o4000:
                self.host_environment["DARLING_ROOTLESS"] = "1"
        else:
            self.prefix = None
            self.container = self.runtime["container"]

    def __enter__(self):
        return self

    def __exit__(self, *_):
        if self.prefix:
            shutil.rmtree(self.prefix / self.directory.removeprefix("/"), ignore_errors=True)
        else:
            subprocess.run(["podman", "exec", self.container, "rm", "-rf", "/prefix" + self.directory], check=False)

    def install(self, binaries):
        if self.prefix:
            # Darling refuses to initialize a prefix that already has files in it.
            if not (self.prefix / "private").exists():
                subprocess.run([self.darling, "shell", "/usr/bin/true"], env=self.host_environment, check=True)
            target = self.prefix / self.directory.removeprefix("/")
            target.mkdir(parents=True)
            for binary in binaries:
                shutil.copy2(binary, target / binary.name)
            return
        target = "/prefix" + self.directory
        subprocess.run(["podman", "exec", self.container, "mkdir", "-p", target], check=True)
        for binary in binaries:
            subprocess.run(["podman", "cp", str(binary), f"{self.container}:{target}/{binary.name}"], check=True)

    def run(self, binary, arguments, timeout, log):
        """Runs an installed fixture; returns its exit status, or None when it timed out."""
        log.flush()
        token = uuid.uuid4().hex[:8]
        status_path = f"{self.directory}/{token}.status"
        invocation = ["/usr/bin/env", *(f"{key}={value}" for key, value in self.runtime["environment"].items()),
                      f"{self.directory}/{binary}", *arguments]
        # Darling's shell may report success for failed programs, and a stuck fixture must not outlive
        # its run, so the program's own status and the time limit are handled inside the prefix. The watcher
        # holds no output open and stops its sleep with it, or the shell would wait the whole limit.
        script = ('"$@" & child=$!\n'
                  "(trap 'kill $sleeper; exit' TERM\n"
                  f' sleep {timeout} & sleeper=$!; wait $sleeper\n'
                  f' kill -9 $child && : > {shlex.quote(status_path)}.timeout) </dev/null >/dev/null 2>&1 &\n'
                  'watcher=$!\n'
                  'wait $child; status=$?\n'
                  'kill $watcher 2>/dev/null\n'
                  f'printf "%s\\n" "$status" > {shlex.quote(status_path)}\n')
        shell = ["darling", "shell", "/bin/bash", "-c", script, "appkit-test", *invocation]
        if self.prefix:
            command, environment = [self.darling, *shell[1:]], self.host_environment
        else:
            command = ["podman", "exec", "-e", "DPREFIX=/prefix", "-e", "DARLING_NOOVERLAYFS=1",
                       self.container, *shell]
            environment = None
        try:
            subprocess.run(command, env=environment, stdout=log, stderr=subprocess.STDOUT,
                           timeout=timeout + 60, check=False)
        except subprocess.TimeoutExpired:
            return None

        if self.read(status_path + ".timeout") is not None:
            return None
        text = self.read(status_path)
        if text is None:
            raise RunError(f"{binary} left no exit status; Darling did not run it")
        return int(text)

    def read(self, path):
        if self.prefix:
            file = self.prefix / path.removeprefix("/")
            return file.read_text().strip() if file.exists() else None
        result = subprocess.run(["podman", "exec", self.container, "cat", "/prefix" + path],
                                capture_output=True, text=True, check=False)
        return result.stdout.strip() if result.returncode == 0 else None


if __name__ == "__main__":
    # Inside the build image: PLAN OUTPUT JOBS, as build() invokes it.
    plan_path, output, jobs = sys.argv[1:]
    failures = build_here(json.loads(Path(plan_path).read_text()), Path(output), int(jobs))
    (Path(output) / "build-failures.json").write_text(json.dumps(failures))
