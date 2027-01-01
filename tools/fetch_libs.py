"""The libraries pinned in .pkgmeta: their list, and the command that fetches them (ADR 0022).

Adapted from Azeroth Accord (tools/fetch_libs.py), same owner, GPL-3.0 (ADR 0013).

It downloads nothing itself: `tools/kit.py fetch` is the one fetcher, for the libraries and for azeroth-kit, because two
of them would each delete what the other put there. This file keeps the old command, which the checklists, the tests and
the messages of the tools name, and the list in the shape tools/check_package.py reads.
Usage: python -I -X utf8 tools/fetch_libs.py [--force]      (the same as tools/kit.py fetch [--force])

Its offline self-test runs with tools/check_addon.py (no network).
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))   # isolated mode (-I) leaves it out
import kit  # noqa: E402  (the copy of azeroth-kit, never edited here)


def parse_externals(text):
    """Returns {path: (url, tag)} from the `externals:` block, read by kit.py; ValueError when an entry is wrong."""
    try:
        return {e.target: (e.url, e.tag) for e in kit.parse_externals(text)}
    except kit.KitError as e:
        raise ValueError(str(e)) from None


def self_test(problems):
    """The list has the shape the checks read, and an entry that cannot be fetched or packaged is refused."""
    sample = "externals:\n  # pin\n  A/Libs/X:\n    url: https://github.com/o/x\n    tag: v1\nignore:\n  - docs\n"
    if parse_externals(sample) != {"A/Libs/X": ("https://github.com/o/x", "v1")}:
        problems.append("tools/fetch_libs.py: the externals block was not read")
    for label, wrong in (("without a tag", sample.replace("    tag: v1\n", "")),
                         ("with a comment after its tag", sample.replace("tag: v1", "tag: v1   # pin"))):
        try:
            parse_externals(wrong)
            problems.append(f"tools/fetch_libs.py: an external {label} was accepted")
        except ValueError:
            pass


def main():
    return kit.main(["fetch", *sys.argv[1:]])


if __name__ == "__main__":
    sys.exit(main())
