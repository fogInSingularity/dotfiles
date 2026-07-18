# Offline Neovim bundle

`build.py` creates one executable Python zip application containing:

- an official Neovim Linux release;
- this repository's `nvim/.config/nvim` configuration;
- plugins resolved from `lazy-lock.json`;
- optionally, configured Mason language servers and tools.

The installed copy uses private XDG config, data, state, and cache directories. It
does not read or modify the server's existing Neovim configuration.
Plugin revisions are restored exactly from `lazy-lock.json`; building does not
update the lockfile.

## Build on an online machine

Install the builder dependency:

```sh
python3 -m pip install -r nvim-bundle/requirements.txt
```

Jinja is used only to render the runtime scripts while building. The generated
bundle does not include or depend on Jinja.

```sh
./nvim-bundle/build.py --nvim-version stable
```

The result is `dist/nvim-bundle.pyz`. For a reproducible Neovim binary, download
an official release archive once and pass it explicitly:

```sh
./nvim-bundle/build.py \
  --nvim-archive ~/Downloads/nvim-linux-x86_64.tar.gz \
  --output dist/nvim-bundle.pyz
```

Build on the same architecture as the server. Because plugins and Mason tools can
contain native binaries, build on the same Linux distribution as the target, or
on the oldest compatible distribution. A container matching the server is a good
build host. Python-based Mason tools are particularly sensitive to the Python and
glibc versions on the build host.

Mason tools are omitted by default because their Python, Node, and native runtime
requirements make them less portable than Neovim plugins. Include them when the
online build host matches the server:

```sh
./nvim-bundle/build.py --with-mason
```

Mason installation is started exactly once in synchronous mode. It has a
15-minute timeout by default so a missing installer callback cannot hang the
build indefinitely. Override it when needed:

```sh
./nvim-bundle/build.py --with-mason --mason-timeout 1800
```

Python Mason launchers are made relocatable, but the target still needs a
compatible system Python. The default bundle is much smaller and more portable.

## Install on the isolated server

Transfer the single file, then run:

```sh
chmod +x nvim-bundle.pyz
./nvim-bundle.pyz
```

The isolated server needs Python 3. The bundle uses only Python's standard
library; no Python packages need to be installed.

This installs to `~/.local/opt/nvim-bundle` and creates:

```text
~/.local/bin/nvim
~/.local/bin/nvim-bundle-uninstall
```

Make sure `~/.local/bin` is in `PATH`. A later bundle replaces only a previous
installation recognized as this bundle. It refuses to overwrite an unrelated
file or symlink.

Custom locations are supported at install and uninstall time:

```sh
./nvim-bundle.pyz --prefix "$HOME/apps/nvim" --bin-dir "$HOME/bin"
./nvim-bundle.pyz --uninstall --prefix "$HOME/apps/nvim" --bin-dir "$HOME/bin"
```

## Remove or update

Remove the default installation with:

```sh
nvim-bundle-uninstall
```

Alternatively, keep the transferred bundle and run:

```sh
./nvim-bundle.pyz --uninstall
```

To update, change the config or lockfile, rebuild online, transfer the new single
file, and run it. Installation replaces the previous bundle atomically.
