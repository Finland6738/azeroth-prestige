"""Copies the addon (AzerothPrestige/, including the fetched Libs) into the WoW AddOns folder, as a development build.

Adapted from Azeroth Accord (tools/install_addon.py), same owner, GPL-3.0 (ADR 0013).

The folder is read from tools/local.ini (git-ignored); see tools/local.example.ini. Run tools/fetch_libs.py first.
An AzerothPrestige folder already there is replaced; the saved data (in the WTF folder) is not touched.
Usage: python -I -X utf8 tools/install_addon.py

Its offline self-test, on temporary folders, runs with tools/check_addon.py.
"""
import configparser
import contextlib
import io
import os
import shutil
import sys
import tempfile

TOOLS = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(TOOLS)
SOURCE = os.path.join(ROOT, "AzerothPrestige")
INI = os.path.join(TOOLS, "local.ini")
NAME = "AzerothPrestige"


def main(ini=INI, source=SOURCE):
    if not os.path.isfile(ini):
        print("tools/local.ini is missing: copy tools/local.example.ini to tools/local.ini and set [paths] addons "
              "to your AddOns folder.")
        return 1
    cfg = configparser.ConfigParser(interpolation=None)
    cfg.read(ini, encoding="utf-8")
    addons = cfg.get("paths", "addons", fallback="").strip()
    if not addons or "<" in addons:
        print("tools/local.ini has no real [paths] addons value (still the placeholder?).")
        return 1
    if not os.path.isdir(addons):
        print(f"The AddOns folder does not exist: {addons}")
        return 1
    if not os.path.isfile(os.path.join(source, "Libs", "Ace3", "LibStub", "LibStub.lua")):
        print("The libraries are missing: run python -I -X utf8 tools/fetch_libs.py first.")
        return 1
    target = os.path.join(addons, NAME)
    if os.path.isdir(target):
        shutil.rmtree(target)
    shutil.copytree(source, target, ignore=shutil.ignore_patterns(".fetched", "*.md", "tests", ".git*"))
    print(f"Installed {NAME} into {target}. In game: /reload, then /azp help.")
    return 0


def self_test(problems):
    """A placeholder or missing libraries are refused; a good install replaces the old folder without the stamps."""
    def write(path, text=""):
        os.makedirs(os.path.dirname(path), exist_ok=True)
        with open(path, "w", encoding="utf-8") as f:
            f.write(text)

    with tempfile.TemporaryDirectory() as tmp, contextlib.redirect_stdout(io.StringIO()):
        ini, source, addons = (os.path.join(tmp, n) for n in ("local.ini", "src", "AddOns"))
        os.makedirs(addons)
        write(os.path.join(source, NAME + ".toc"))
        write(ini, "[paths]\naddons = <WoW folder>/Interface/AddOns\n")
        if main(ini, source) == 0:
            problems.append("tools/install_addon.py: the placeholder folder was accepted")
        write(ini, f"[paths]\naddons = {addons}\n")
        if main(ini, source) == 0:
            problems.append("tools/install_addon.py: an install without the libraries was accepted")
        write(os.path.join(source, "Libs", "Ace3", "LibStub", "LibStub.lua"))
        write(os.path.join(source, "Libs", "Ace3", ".fetched"))
        old = os.path.join(addons, NAME, "old.lua")
        write(old)
        installed = os.path.join(addons, NAME)
        if (main(ini, source) != 0 or os.path.exists(old)
                or not os.path.isfile(os.path.join(installed, NAME + ".toc"))
                or os.path.exists(os.path.join(installed, "Libs", "Ace3", ".fetched"))):
            problems.append("tools/install_addon.py: the install did not replace the folder with a clean copy")


if __name__ == "__main__":
    sys.exit(main())
