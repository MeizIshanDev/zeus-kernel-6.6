# Phase 1: repo and stock 6.6 build

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A public repo whose "Run workflow" button builds the RisingOS zeus 6.6 kernel, unchanged, and proves the result is complete.

**Architecture:** `sources.lock` pins every source. `scripts/sync.sh` lays them out as a Kleaf platform tree, `scripts/build.sh` runs Bazel, `scripts/pack.sh` turns the output into a payload folder, and `scripts/check_payload.py` fails the build if anything is missing. The workflow only calls these scripts.

**Tech Stack:** GitHub Actions (ubuntu), Kleaf/Bazel, bash, Python 3 standard library, kmod.

**Spec:** `docs/design.md`

Later phases (restore rehearsal, 6.6 on HyperOS 4, ColorOS 17) get their own plans.

## Global Constraints
- MeizIshanDev writes every commit message. Stage, summarise, ask. Workflows never commit.
- No proprietary files, partition backups, `zeus_vrrd` source or serial numbers in the repo.
- Kernel source is unmodified in this phase: `patches/` stays empty.
- No `system_dlkm` partition: its modules go into `vendor_dlkm`.
- Nothing is flashed in this phase.

## Review Focus
- A module in a load list that wasn't built: the build fails and names it.
- A module whose dependency is missing: the build fails and names both.
- Modules and `Image` from different builds: the version check fails.
- A source branch that moves: the pinned commit is still what gets built.
- The runner running out of disk or memory: the log shows both over time, and logs are uploaded even on failure.

---

### Task 1: Payload checker
**Files:** Create `scripts/check_payload.py`, `scripts/required_modules.txt`, `tests/test_check_payload.py`

**Interfaces:** Produces `check(payload: Path, required: list[str]) -> list[str]` (problems, empty = good); CLI `check_payload.py <payload> <required_modules.txt>`, exit 1 on problems.

Payload layout: `Image`, `dtb`, `dtbo.img`, `vendor_boot_modules/`, `vendor_dlkm_modules/` (each with `*.ko`, `modules.load`, `modules.dep`).

- [x] Write tests: a good payload gives `[]`; each Review Focus fault gives a problem naming the module; wrong dtbo magic and a non-6.6 Image are reported.
- [x] Run `python -m unittest discover tests`. Expected: FAIL (module missing).
- [x] Implement `check`. Dashes and underscores in module names are equal.
- [x] Run the tests again. Expected: OK.

### Task 2: Sync, build, pack
**Files:** Create `sources.lock`, `scripts/sync.sh`, `scripts/build.sh`, `scripts/pack.sh`, `scripts/make_manifest.py`

**Interfaces:**
- `sources.lock`: whitespace columns `name repo commit path`.
- `sync.sh <workdir>`, `build.sh <workdir> <dist>`, `pack.sh <workdir> <dist> <payload>`.

- [x] Write the scripts. `pack.sh` fails if `depmod` reports an unknown symbol.
- [x] Run `bash -n` on each. Expected: no output.
- [x] Check every pinned commit exists on GitHub. Expected: all found.

### Task 3: Workflow, log and docs
**Files:** Create `.github/workflows/build.yml`, `.devcontainer/devcontainer.json`, `README.md`, `LOG.md`, `docs/design.md`, `.gitattributes`, `.gitignore`

- [x] Write them. Workflow: manual trigger, read-only token, uploads payload and logs.
- [x] Scan staged files for serial numbers, emails and blobs. Expected: none.
- [x] Ask MeizIshanDev for the commit message; commit; create the public repo; push.

### Task 4: First build
- [x] Run the workflow. Expected: green, with `check_payload.py` passing.
- [x] If it fails, find the cause from the log before changing anything, and record it in `LOG.md`.
- [x] Record the run, kernel version and checksums in `LOG.md`; ask for the commit message.
