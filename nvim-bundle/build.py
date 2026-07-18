#!/usr/bin/env python3
"""Build a self-contained offline Neovim zip application."""

import argparse
from datetime import datetime, timezone
import os
from pathlib import Path
import platform
import shutil
import subprocess
import sys
import tarfile
import tempfile
import time
import urllib.error
import urllib.request
import zipapp

from jinja2 import Environment, FileSystemLoader, StrictUndefined


SCRIPT_DIR = Path(__file__).resolve().parent
REPO_DIR = SCRIPT_DIR.parent
CONFIG_DIR = REPO_DIR / "nvim/.config/nvim"
TEMPLATE_DIR = SCRIPT_DIR / "templates"
BUNDLE_NAME = "nvim-bundle"
MARKER_FILE = ".nvim-bundle"
OFFLINE_VARIABLE = "NVIM_OFFLINE"


def create_template_environment():
    return Environment(
        loader=FileSystemLoader(str(TEMPLATE_DIR)),
        undefined=StrictUndefined,
        autoescape=False,
        keep_trailing_newline=True,
    )


def parse_args():
    parser = argparse.ArgumentParser(
        description="Build one executable, offline Neovim bundle."
    )
    parser.add_argument(
        "--output",
        type=Path,
        default=REPO_DIR / "dist/nvim-bundle.pyz",
        help="output file (default: dist/nvim-bundle.pyz)",
    )
    parser.add_argument(
        "--nvim-version",
        default="stable",
        help="Neovim release tag or 'stable' (default: stable)",
    )
    parser.add_argument(
        "--nvim-archive",
        type=Path,
        help="use an existing official Neovim .tar.gz",
    )
    parser.add_argument(
        "--with-mason",
        action="store_true",
        help="include configured Mason language tools",
    )
    parser.add_argument(
        "--mason-timeout",
        type=int,
        default=900,
        metavar="SECONDS",
        help="maximum Mason installation time (default: 900)",
    )
    parser.add_argument(
        "--keep-work",
        action="store_true",
        help="keep the staging directory for debugging",
    )
    return parser.parse_args()


def release_architecture():
    machine = platform.machine().lower()
    if machine in ("x86_64", "amd64"):
        return "x86_64"
    if machine in ("aarch64", "arm64"):
        return "arm64"
    raise RuntimeError("unsupported architecture: {}".format(machine))


def download(url, destination):
    print("Downloading {}".format(url))
    for attempt in range(1, 4):
        try:
            with urllib.request.urlopen(url) as response, destination.open("wb") as output:
                shutil.copyfileobj(response, output)
            return
        except (OSError, urllib.error.URLError):
            if attempt == 3:
                raise
            time.sleep(attempt)


def validate_archive(archive):
    for member in archive.getmembers():
        path = Path(member.name)
        if path.is_absolute() or ".." in path.parts:
            raise RuntimeError("unsafe path in Neovim archive: {}".format(member.name))


def extract_neovim(archive_path, destination):
    unpack = destination / "unpack"
    unpack.mkdir()
    with tarfile.open(str(archive_path), "r:gz") as archive:
        validate_archive(archive)
        archive.extractall(str(unpack))

    roots = [path for path in unpack.iterdir() if path.is_dir()]
    if len(roots) != 1 or not (roots[0] / "bin/nvim").is_file():
        raise RuntimeError("archive does not contain one Neovim release directory")
    roots[0].replace(destination / "payload/nvim")


def run_nvim(payload, *arguments, offline=True, timeout=None):
    xdg = payload / "xdg"
    environment = os.environ.copy()
    environment.update(
        {
            "XDG_CONFIG_HOME": str(xdg / "config"),
            "XDG_DATA_HOME": str(xdg / "data"),
            "XDG_STATE_HOME": str(xdg / "state"),
            "XDG_CACHE_HOME": str(xdg / "cache"),
            "NVIM_OFFLINE": "1" if offline else "0",
            "NVIM_BUNDLE_BUILD": "1",
            "PATH": str(payload / "nvim/bin") + os.pathsep + environment.get("PATH", ""),
        }
    )
    subprocess.run(
        [str(payload / "nvim/bin/nvim"), "--headless", *arguments],
        check=True,
        env=environment,
        timeout=timeout,
    )


def install_mason_tools(payload, timeout):
    try:
        run_nvim(
            payload,
            "+MasonToolsInstallSync",
            "+qa",
            offline=False,
            timeout=timeout,
        )
    except subprocess.TimeoutExpired as error:
        staging = payload / "xdg/data/nvim/mason/staging"
        pending = sorted(path.stem for path in staging.glob("*.lock"))
        message = "Mason installation timed out after {} seconds".format(timeout)
        if pending:
            message += "; pending packages: {}".format(", ".join(pending))
        log = payload / "xdg/state/nvim/mason.log"
        if log.is_file():
            lines = log.read_text(encoding="utf-8", errors="replace").splitlines()
            message += "\nLast Mason log lines:\n" + "\n".join(lines[-20:])
        raise RuntimeError(message) from error


def make_mason_python_launchers_relocatable(payload, templates):
    mason = payload / "xdg/data/nvim/mason"
    build_prefix = (str(payload) + os.sep).encode()
    if not mason.exists():
        return

    for path in mason.rglob("*"):
        if not path.is_file() or path.is_symlink():
            continue
        try:
            content = path.read_bytes()
        except OSError:
            continue
        first_line, separator, remainder = content.partition(b"\n")
        if not separator or not first_line.startswith(b"#!" + build_prefix):
            continue

        relative_python = first_line[2 + len(build_prefix) :].decode("utf-8")
        header = templates.get_template("mason-python-header.sh.j2").render(
            relative_python=relative_python
        )
        path.write_bytes(header.encode() + remainder)
        path.chmod(path.stat().st_mode | 0o111)


def remove_build_metadata(payload):
    lazy = payload / "xdg/data/nvim/lazy"
    if lazy.exists():
        git_directories = sorted(
            (path for path in lazy.rglob(".git") if path.is_dir()),
            key=lambda path: len(path.parts),
            reverse=True,
        )
        for path in git_directories:
            shutil.rmtree(str(path))

    data = payload / "xdg/data/nvim"
    removable = {".github", "test", "tests"}
    directories = sorted(
        (path for path in data.rglob("*") if path.is_dir() and path.name in removable),
        key=lambda path: len(path.parts),
        reverse=True,
    )
    for path in directories:
        shutil.rmtree(str(path), ignore_errors=True)


def write_runtime_scripts(payload, templates):
    scripts = {
        "nvim": (
            "nvim.py.j2",
            {"offline_variable": OFFLINE_VARIABLE},
        ),
        "uninstall": (
            "uninstall.py.j2",
            {"bundle_name": BUNDLE_NAME, "marker_file": MARKER_FILE},
        ),
    }
    for output_name, (template_name, context) in scripts.items():
        output = payload / "bin" / output_name
        output.write_text(
            templates.get_template(template_name).render(**context),
            encoding="utf-8",
        )
        output.chmod(0o755)


def write_manifest(payload, include_mason):
    result = subprocess.run(
        [str(payload / "nvim/bin/nvim"), "--version"],
        check=True,
        capture_output=True,
        text=True,
    )
    version = result.stdout.splitlines()[0]
    if version.startswith("NVIM "):
        version = version[5:]
    built_at = datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
    (payload / ".nvim-bundle").write_text(
        "format=2\nnvim={}\narchitecture={}\nmason={}\nbuilt_at={}\n".format(
            version, platform.machine(), int(include_mason), built_at
        ),
        encoding="utf-8",
    )


def create_application(work, payload, output):
    payload_archive = work / "application/payload.tar.gz"
    payload_archive.parent.mkdir()
    with tarfile.open(str(payload_archive), "w:gz") as archive:
        archive.add(str(payload), arcname="payload")
    shutil.copy2(SCRIPT_DIR / "installer.py", work / "application/__main__.py")

    output = output.expanduser().absolute()
    output.parent.mkdir(parents=True, exist_ok=True)
    temporary_output = output.with_name(output.name + ".tmp")
    if temporary_output.exists():
        temporary_output.unlink()
    zipapp.create_archive(
        str(work / "application"),
        str(temporary_output),
        interpreter="/usr/bin/env python3",
        compressed=True,
    )
    temporary_output.chmod(0o755)
    temporary_output.replace(output)
    return output


def build(args, work):
    if not CONFIG_DIR.joinpath("init.lua").is_file():
        raise RuntimeError("Neovim config not found: {}".format(CONFIG_DIR))

    payload = work / "payload"
    templates = create_template_environment()
    for directory in ("xdg/config", "xdg/data", "xdg/state", "xdg/cache", "bin"):
        (payload / directory).mkdir(parents=True, exist_ok=True)

    archive = work / "nvim.tar.gz"
    if args.nvim_archive:
        shutil.copy2(str(args.nvim_archive.expanduser()), str(archive))
    else:
        release = args.nvim_version
        if release != "stable" and not release.startswith("v"):
            release = "v" + release
        url = "https://github.com/neovim/neovim/releases/download/{}/nvim-linux-{}.tar.gz".format(
            release, release_architecture()
        )
        download(url, archive)

    extract_neovim(archive, work)
    shutil.copytree(str(CONFIG_DIR), str(payload / "xdg/config/nvim"))

    print("Installing plugins from lazy-lock.json")
    run_nvim(payload, "+Lazy! restore", "+qa")
    if args.with_mason:
        print("Installing configured Mason tools")
        install_mason_tools(payload, args.mason_timeout)
        make_mason_python_launchers_relocatable(payload, templates)

    remove_build_metadata(payload)
    write_runtime_scripts(payload, templates)
    write_manifest(payload, args.with_mason)
    output = create_application(work, payload, args.output)
    size_mib = output.stat().st_size / (1024 * 1024)
    print("Built {} ({:.1f} MiB)".format(output, size_mib))
    print("Install offline: ./{}".format(output.name))
    print("Remove later: nvim-bundle-uninstall")


def main():
    args = parse_args()
    work = Path(tempfile.mkdtemp(prefix="nvim-bundle."))
    try:
        build(args, work)
    except (OSError, RuntimeError, subprocess.CalledProcessError, tarfile.TarError) as error:
        print("nvim-bundle: {}".format(error), file=sys.stderr)
        return 1
    finally:
        if args.keep_work:
            print("Kept staging directory: {}".format(work))
        else:
            shutil.rmtree(str(work), ignore_errors=True)
    return 0


if __name__ == "__main__":
    sys.exit(main())
