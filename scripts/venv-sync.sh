#!/bin/sh
# venv-sync.sh - keep src/backend/.venv in step with the Python that mise provides.
#
# mise.toml asks for python = "3.15", which floats to the newest 3.15.x patch.
# When mise upgrades the patch, .venv/bin/python (a symlink into mise's
# installs/python/3.15) starts running the new patch while .venv/pyvenv.cfg
# still records the old one. pre-commit/virtualenv then fails with
# "virtualenv python version did not match created version".
#
# This script is run by the mise [hooks] enter hook. When the recorded and
# actual versions match it is silent. Otherwise it clears virtualenv's
# interpreter cache, rebuilds the venv with uv, and refreshes pre-commit's
# hook environments. It never touches git state.

set -u

root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd) || exit 0
backend="$root/src/backend"
venv="$backend/.venv"
cfg="$venv/pyvenv.cfg"

[ -d "$backend" ] || exit 0

recorded=""
if [ -f "$cfg" ]; then
	recorded=$(sed -n 's/^version_info[[:space:]]*=[[:space:]]*//p' "$cfg" | head -n 1 | tr -d ' \r')
fi

actual=""
if [ -x "$venv/bin/python" ]; then
	actual=$("$venv/bin/python" -c 'import platform; print(platform.python_version())' 2>/dev/null) || actual=""
fi

# Healthy: venv exists, its python runs, and the versions agree.
if [ -n "$recorded" ] && [ -n "$actual" ] && [ "$recorded" = "$actual" ]; then
	exit 0
fi

if [ ! -d "$venv" ]; then
	reason="src/backend/.venv is missing"
	old="none"
elif [ -z "$actual" ]; then
	reason="src/backend/.venv/bin/python does not run"
	old="${recorded:-unknown}"
else
	reason="Python changed"
	old="${recorded:-unknown}"
fi

command -v uv >/dev/null 2>&1 || {
	echo "venv-sync: $reason, but uv is not on PATH; skipping rebuild" >&2
	exit 0
}

echo "venv-sync: $reason (venv recorded $old, python runs ${actual:-unknown}); rebuilding src/backend/.venv" >&2

rm -rf "$HOME/Library/Caches/virtualenv/py_info" "$HOME/.cache/virtualenv/py_info"

if ! (cd "$backend" && rm -rf .venv && uv sync --quiet) >&2; then
	echo "venv-sync: rebuild failed; run 'cd src/backend && uv sync' by hand" >&2
	exit 0
fi

new=$("$venv/bin/python" -c 'import platform; print(platform.python_version())' 2>/dev/null) || new="unknown"

if [ -x "$venv/bin/pre-commit" ] && [ -f "$root/.pre-commit-config.yaml" ]; then
	(cd "$root" && "$venv/bin/pre-commit" clean && "$venv/bin/pre-commit" install-hooks) >&2 \
		|| echo "venv-sync: pre-commit clean/install-hooks reported a problem" >&2
fi

echo "venv-sync: src/backend/.venv rebuilt, Python $old -> $new" >&2
exit 0
