# Third-party code

## Plomada (`plomada/`)

- Upstream: https://github.com/Mats2208/plomada-sketchup-mcp
- Version: 0.6.1 plus 8 commits on main (`v0.6.1-8-gdefcac2`): commit
  `defcac28de80960023247ce4914b386b002d8ba1`, 2 Nov 2026, which adds macOS support (checked on SketchUp 2026)
- Licence: MIT, see `plomada/LICENSE`. Copyright stays with its author.
- Vendored unchanged, except:
  - the upstream `.git` history isn't included;
  - `docs/img/hotel_*.jpg` are left out. Upstream marks them as **not** covered by the MIT licence
    (a student's project, shown with permission; see `plomada/docs/img/NOTICE.md`). The upstream
    README still links to them, so those images show as broken here.

To update to a newer upstream version: `bash scripts/update-plomada.sh <tag-or-commit>`, then run
the installer again and redo the smoke test (type `onboard` and pick repair).
