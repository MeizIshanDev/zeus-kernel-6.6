#!/usr/bin/env python3
"""Check that a built payload is complete and comes from one build.

usage: check_payload.py <payload dir> <required_modules.txt>
"""
import re
import sys
from pathlib import Path

DTB_MAGIC = b"\xd0\x0d\xfe\xed"
DTBO_MAGIC = b"\xd7\xb7\xab\x1e"
MODULE_DIRS = ("vendor_boot_modules", "vendor_dlkm_modules")


def norm(name):
    """Module name as the kernel sees it: no path, no .ko, dashes are underscores."""
    return name.strip().rsplit("/", 1)[-1].removesuffix(".ko").replace("-", "_")


def read_list(path):
    lines = (line.split("#", 1)[0].strip() for line in path.read_text().splitlines())
    return [line for line in lines if line]


def check_image(payload, problems):
    """Return the kernel release, e.g. 6.6.163-4k."""
    image = payload / "Image"
    if not image.is_file():
        problems.append("Image is missing")
        return None
    # The first hits can be format strings, so require a version number.
    match = re.search(rb"Linux version (\d+\.\d+\.\S+)", image.read_bytes())
    release = match.group(1).decode() if match else None
    if not release or not release.startswith("6.6."):
        problems.append(f"Image is not a 6.6 kernel (found {release})")
    return release


def check_magic(payload, name, magic, problems):
    path = payload / name
    if not path.is_file():
        problems.append(f"{name} is missing")
    elif path.read_bytes()[:4] != magic:
        problems.append(f"{name} has the wrong file header")


def check_modules(folder, release, problems):
    """Return (built, loaded) module names."""
    label = folder.name
    built = {norm(p.name): p for p in sorted(folder.glob("*.ko"))}
    if not built:
        problems.append(f"{label} has no modules")

    for name, path in built.items():
        match = re.search(rb"vermagic=(\S+)", path.read_bytes())
        found = match.group(1).decode() if match else None
        if found is None:
            problems.append(f"{label}: {name} has no vermagic")
        elif release and found != release:
            problems.append(f"{label}: {name} was built for {found}, Image is {release}")

    loaded = set()
    if (folder / "modules.load").is_file():
        loaded = {norm(n) for n in read_list(folder / "modules.load")}
        for name in sorted(loaded - built.keys()):
            problems.append(f"{label}: modules.load lists {name}, which was not built")
    else:
        problems.append(f"{label}/modules.load is missing")

    if (folder / "modules.dep").is_file():
        for line in read_list(folder / "modules.dep"):
            module, _, deps = line.partition(":")
            for dep in deps.split():
                if norm(dep) not in built:
                    problems.append(f"{label}: {norm(module)} needs {norm(dep)}, which is not there")
    else:
        problems.append(f"{label}/modules.dep is missing")
    return set(built), loaded


def check(payload, required):
    """Return a list of problems; empty means the payload is good."""
    payload = Path(payload)
    problems = []
    release = check_image(payload, problems)
    check_magic(payload, "dtb", DTB_MAGIC, problems)
    check_magic(payload, "dtbo.img", DTBO_MAGIC, problems)

    built, loaded = set(), set()
    for name in MODULE_DIRS:
        b, l = check_modules(payload / name, release, problems)
        built |= b
        loaded |= l
    for name in map(norm, required):
        if name not in built:
            problems.append(f"{name} is needed by the phone's hardware but was not built")
        elif name not in loaded:
            problems.append(f"{name} was built but is in no load list")
    return problems


def main():
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    problems = check(Path(sys.argv[1]), read_list(Path(sys.argv[2])))
    for problem in problems:
        print(f"PROBLEM: {problem}")
    if problems:
        sys.exit(f"{len(problems)} problem(s) found")
    print("Payload is complete.")


if __name__ == "__main__":
    main()
