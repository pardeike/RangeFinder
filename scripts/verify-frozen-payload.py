#!/usr/bin/env python3
"""Refuse to deploy over an installed legacy payload that differs from this checkout."""
from pathlib import Path
import sys

FROZEN = (*(f'1.{minor}' for minor in range(7)), 'Assemblies', 'Defs', 'Features', 'Languages',
          'Patches', 'Resources', 'Sounds', 'Textures')
repo = Path(__file__).resolve().parents[1]
target = Path(sys.argv[1])


def files(root):
    if not root.is_dir():
        return {}
    return {p.relative_to(root): p.read_bytes() for p in root.rglob('*')
            if p.is_file() and p.name != '.DS_Store' and not p.name.startswith('._')
            and p.suffix.lower() not in {'.pdb', '.mdb'}
            and 'BridgeTools' not in p.relative_to(root).parts}


if target.exists():
    for name in FROZEN:
        installed = target / name
        if installed.is_symlink() or files(repo / name) != files(installed):
            sys.exit(f'Installed frozen payload differs: {installed}. No files were changed.')
