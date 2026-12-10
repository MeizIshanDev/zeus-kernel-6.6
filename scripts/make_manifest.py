#!/usr/bin/env python3
"""Turn LineageOS's kernel-6.6 snippet into a standalone repo manifest.

usage: make_manifest.py <kernel-6.6.xml> <out.xml>

The snippet lists the build tools (Kleaf, clang, Bazel dependencies). It relies
on remotes defined by the full Android manifest, so add the one it needs.
"""
import sys
import xml.etree.ElementTree as ET


def main():
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    projects = ET.parse(sys.argv[1]).getroot().findall("project")
    if not projects:
        sys.exit("no projects in the snippet")
    out = ET.Element("manifest")
    ET.SubElement(out, "remote", name="aosp", fetch="https://android.googlesource.com")
    ET.SubElement(out, "default", remote="aosp", revision="main")
    for project in projects:
        if project.get("remote") != "aosp":
            sys.exit(f"unexpected remote: {project.get('path')} uses {project.get('remote')}")
        out.append(project)
    ET.ElementTree(out).write(sys.argv[2], encoding="UTF-8", xml_declaration=True)


if __name__ == "__main__":
    main()
