"""Check the effective configuration installed by linux-rockpi4."""

from pathlib import Path
import re
import sys

from generate import merge


def requirements():
    # Reuse the fragment validator, never the generated kernel input.
    spec = Path(__file__).with_name('rockpi4.required').read_text()
    return {line for line in merge('', spec).splitlines() if line.startswith('CONFIG_')}


def check(config):
    actual = {}
    for line in config.splitlines():
        match = re.match(r'(?:# )?(CONFIG_\w+)(?:=| is not set$)', line)
        if match:
            actual.setdefault(match[1], []).append(line)
    for setting in sorted(requirements()):
        found = actual.get(setting.partition('=')[0], [])
        if found != [setting]:
            raise SystemExit(f"Expected {setting}, got {', '.join(found) or 'missing'}")


if __name__ == '__main__':
    check(Path(sys.argv[1]).read_text())
