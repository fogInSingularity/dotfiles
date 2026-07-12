#!/usr/bin/env python3
"""Installer entry point embedded in the offline Neovim zip application."""

import argparse
import os
from pathlib import Path
import shutil
import sys
import tarfile
import tempfile
import zipfile


BUNDLE_NAME = "nvim-bundle"
MARKER_FILE = ".nvim-bundle"


def parse_args():
    home = Path.home()
    parser = argparse.ArgumentParser(
        description="Install or remove the bundled offline Neovim environment."
    )
    parser.add_argument(
        "--prefix",
        type=Path,
        default=Path(os.environ.get("NVIM_BUNDLE_PREFIX", home / ".local/opt" / BUNDLE_NAME)),
        help="installation directory (default: ~/.local/opt/nvim-bundle)",
    )
    parser.add_argument(
        "--bin-dir",
        type=Path,
        default=Path(os.environ.get("NVIM_BUNDLE_BIN_DIR", home / ".local/bin")),
        help="launcher directory (default: ~/.local/bin)",
    )
    parser.add_argument("--uninstall", action="store_true", help="remove the bundle")
    return parser.parse_args()


def normalized(path):
    return path.expanduser().absolute()


def points_inside(link, prefix):
    if not link.is_symlink():
        return False
    target = Path(os.readlink(str(link)))
    if not target.is_absolute():
        target = link.parent / target
    try:
        target.absolute().relative_to(prefix)
        return True
    except ValueError:
        return False


def remove_managed_link(link, prefix):
    if points_inside(link, prefix):
        link.unlink()


def uninstall(prefix, bin_dir):
    remove_managed_link(bin_dir / "nvim", prefix)
    remove_managed_link(bin_dir / "nvim-bundle-uninstall", prefix)

    if prefix.exists():
        if not (prefix / MARKER_FILE).is_file():
            raise RuntimeError("refusing to remove unrecognized directory: {}".format(prefix))
        shutil.rmtree(str(prefix))
    print("Removed {} from {}".format(BUNDLE_NAME, prefix))


def validate_archive(archive):
    for member in archive.getmembers():
        path = Path(member.name)
        if path.is_absolute() or ".." in path.parts:
            raise RuntimeError("unsafe path in bundle payload: {}".format(member.name))


def extract_payload(destination):
    try:
        application_name = sys.argv[0]
        if os.sep not in application_name:
            application_name = shutil.which(application_name) or application_name
        application = Path(application_name).resolve()
        with zipfile.ZipFile(str(application)) as bundle:
            with bundle.open("payload.tar.gz") as payload:
                with tarfile.open(fileobj=payload, mode="r:gz") as archive:
                    validate_archive(archive)
                    archive.extractall(str(destination))
    except (KeyError, tarfile.TarError, zipfile.BadZipFile) as error:
        raise RuntimeError("invalid bundle payload: {}".format(error)) from error


def validate_collision(link, prefix):
    if not link.exists() and not link.is_symlink():
        return
    if not link.is_symlink():
        raise RuntimeError("refusing to replace existing file: {}".format(link))
    if not points_inside(link, prefix):
        raise RuntimeError(
            "refusing to replace unrelated symlink: {} -> {}".format(
                link, os.readlink(str(link))
            )
        )


def install(prefix, bin_dir):
    links = {
        bin_dir / "nvim": prefix / "bin/nvim",
        bin_dir / "nvim-bundle-uninstall": prefix / "bin/uninstall",
    }
    for link in links:
        validate_collision(link, prefix)

    prefix.parent.mkdir(parents=True, exist_ok=True)
    bin_dir.mkdir(parents=True, exist_ok=True)
    temporary = Path(tempfile.mkdtemp(prefix=".nvim-bundle.", dir=str(prefix.parent)))
    backup = Path("{}.previous.{}".format(prefix, os.getpid()))
    moved_old_install = False
    installed_new_payload = False

    try:
        extract_payload(temporary)
        payload = temporary / "payload"
        if not (payload / "bin/nvim").is_file():
            raise RuntimeError("bundle payload does not contain a launcher")

        if prefix.exists():
            if not (prefix / MARKER_FILE).is_file():
                raise RuntimeError("refusing to replace unrecognized directory: {}".format(prefix))
            prefix.replace(backup)
            moved_old_install = True

        payload.replace(prefix)
        installed_new_payload = True
        for link, target in links.items():
            if link.is_symlink():
                link.unlink()
            link.symlink_to(target)

        if moved_old_install:
            shutil.rmtree(str(backup))
            moved_old_install = False
    except Exception:
        if installed_new_payload and prefix.exists():
            shutil.rmtree(str(prefix), ignore_errors=True)
        if moved_old_install and backup.exists():
            backup.replace(prefix)
        raise
    finally:
        shutil.rmtree(str(temporary), ignore_errors=True)

    print("Installed {} in {}".format(BUNDLE_NAME, prefix))
    print("Launcher: {}".format(bin_dir / "nvim"))
    if str(bin_dir) not in os.environ.get("PATH", "").split(os.pathsep):
        print("Add {} to PATH to run nvim.".format(bin_dir))


def main():
    args = parse_args()
    prefix = normalized(args.prefix)
    bin_dir = normalized(args.bin_dir)
    try:
        if args.uninstall:
            uninstall(prefix, bin_dir)
        else:
            install(prefix, bin_dir)
    except (OSError, RuntimeError) as error:
        print("{}: {}".format(BUNDLE_NAME, error), file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
