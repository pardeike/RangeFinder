#!/usr/bin/env bash
# Builds the project in Source/ and its BridgeTools companion, if it has one, and
# checks the frozen payload. The default configuration is Release.
# With RIMWORLD_MOD_DIR set, the deploy guard also installs both and writes the ZIP.
# Prints "ok", or the failed step and the log path.
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$root"
project="$(ls Source/*.csproj)"
name="$(basename "$project" .csproj)"
mkdir -p .builds
log="$root/.builds/build.log"
exec 3>&1
exec >"$log" 2>&1
step="arguments"
child=""
finish() {
	local status=$?
	if ((status == 0)); then
		printf 'ok\n' >&3
	else
		printf 'Failed: %s (exit %s). Log: %s\n' "$step" "$status" "$log" >&3
		tail -25 "$log" >&3
	fi
}
cancel() {
	if [[ -n "$child" ]]; then
		kill -TERM "$child" 2>/dev/null || true
		wait "$child" 2>/dev/null || true
	fi
	exit "$1"
}
trap finish EXIT
trap 'cancel 130' INT
trap 'cancel 143' TERM

args=()
configuration=(-c Release)
companion="artifacts/BridgeTools/$name/$name.BridgeTools.dll"
[[ -f "Source/BridgeTools/$name.BridgeTools.csproj" ]] || companion=""
for arg in "$@"; do
	case "$(printf '%s' "$arg" | tr '[:upper:]' '[:lower:]')" in
		*rimworld_mod_dir*)
			printf 'Set RIMWORLD_MOD_DIR in the environment, not as an MSBuild argument.\n'
			exit 2
			;;
		*buildbridgetools=false*) companion="" ;;
		-c | -c[:=]* | --configuration* | *configuration=*) configuration=() ;;
	esac
	args+=("$arg")
done

step="frozen payload"
shasum -a 256 -c scripts/frozen-payload.sha256
if [[ -n "${RIMWORLD_MOD_DIR:-}" ]]; then
	step="deployment preflight"
	python3 scripts/rimworld_deploy_guard.py check-stopped
	step="build and deploy"
else
	step="build"
fi
dotnet build "$project" --nologo -v:q ${configuration[@]+"${configuration[@]}"} ${args[@]+"${args[@]}"} &
child=$!
wait "$child"
child=""
step="built files"
shasum -a 256 -c scripts/frozen-payload.sha256
[[ -z "$companion" || -f "$companion" ]] || { printf 'The build did not produce %s.\n' "$companion"; exit 1; }
for forbidden in 0Harmony RimBridgeServer.Sdk RimBridgeServer.Annotations; do
	[[ ! -e "1.7/Assemblies/$forbidden.dll" ]] || { printf '1.7/Assemblies must not contain %s.dll.\n' "$forbidden"; exit 1; }
done
if [[ -n "${RIMWORLD_MOD_DIR:-}" ]]; then
	step="deployed files and ZIP"
	python3 - "$RIMWORLD_MOD_DIR" "$name" "$companion" <<'PY'
from pathlib import Path
from zipfile import ZipFile
import sys

root, mod, companion = Path(sys.argv[1]), sys.argv[2], sys.argv[3]
installed = root / mod
pairs = [(Path(name), installed / name) for name in (f'1.6/Assemblies/{mod}.dll', f'1.7/Assemblies/{mod}.dll')]
if companion:
    # The game reads companions beside the selected Mods path, which can be a symlink.
    pairs.append((Path(companion), root.parent / 'BridgeTools' / mod / Path(companion).name))
for built, deployed in pairs:
    if built.read_bytes() != deployed.read_bytes():
        raise SystemExit(f'Deployed file differs: {deployed}')
files = {str(path.relative_to(installed)): path.read_bytes() for path in installed.rglob('*') if path.is_file()}
with ZipFile(root / f'{mod}.zip') as archive:
    members = {name: archive.read(name) for name in archive.namelist() if not name.endswith('/')}
if files != members:
    raise SystemExit('ZIP does not match deployed files.')
PY
fi
