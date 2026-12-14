# SMPlayer 21.10.0 with fixes

This repository contains the source code of SMPlayer 21.10.0 (the source
package of Ubuntu 22.04, jammy), a set of patches that add a few fixes and
features on top of it, and the scripts that build the Debian packages and a
portable AppImage from those sources.

The source code is in the `smplayer-21.10.0~ds0/` folder, in the same state
as the original Debian source package (the patches of the distribution and
the patches of this repository are applied during the build).  The patches
of this project are kept separately in `patches/`, and `build.sh` installs
them into the Debian packaging before building, so they stay independent
from the source code and can be applied on top of the original
Debian/Ubuntu package.  If the source folder is missing, `build.sh`
downloads it from the distribution repository with `apt-get source smplayer`.

## Downloads

The packages built from these patches are published in the
[Releases](../../releases) page:

* `smplayer_21.10.0~ds0-1_amd64.deb` – the patched SMPlayer package.
* `smplayer-l10n_21.10.0~ds0-1_all.deb` – the translations (unchanged).
* `SMPlayer-21.10.0-fixes-x86_64.AppImage` – a portable AppImage.

The `.deb` packages keep the same name and version as the original Ubuntu
ones.  The AppImage needs `mpv` or `mplayer` installed on the system.

Note: GitHub replaces the `~` character when naming the assets of a release,
so the downloaded `.deb` files are named `smplayer_21.10.0.ds0-1_amd64.deb`
and `smplayer-l10n_21.10.0.ds0-1_all.deb`.  The contents and the package
names are not affected.

## Patches

| # | Patch | Description |
|---|-------|-------------|
| 1 | `001-zoom-at-mouse-cursor-and-pan-with-middle-button.patch` | Zoom at the mouse cursor; pan the video with the middle button |
| 2 | `002-add-with-fixes-to-version-number.patch` | "with fixes" in the version of the About dialog |
| 3 | `003-icons-for-next-wheel-function-and-reset-zoom.patch` | Icons for "Next wheel function" and "Reset zoom" |
| 4 | `004-mouse-zoom-mode.patch` | "Mouse zoom" toggle action |
| 5 | `005-search-filter-in-the-toolbar-editor.patch` | Search filter in the toolbar editor |
| 6 | `006-muted-folders.patch` | "Muted folders" option |
| 7 | `007-muted-folders-dont-mute-the-other-files.patch` | Mute of the muted folders does not affect other files |
| 8 | `008-fix-left-button-panning.patch` | Fix the left-button panning and the window moving |
| 9 | `009-crop-to-fill-screen.patch` | "Crop to fill screen" toggle (former "Auto zoom") |
| 10 | `010-local-ui-settings.patch` | Use the author's local UI settings as the defaults |

`Info.txt` documents every patch in detail.

## Building

Requirements: an Ubuntu 22.04 system (or a compatible Debian system) with
`dpkg-buildpackage`.  The build dependencies that are not always installed
(`qtbase5-private-dev` and `qttools5-dev-tools`) are downloaded and unpacked
locally into `build/deps`, so no root privileges are needed for them.

### Debian packages

```sh
./build.sh
```

The script uses the source code of `smplayer-21.10.0~ds0/` (downloading it
when it is missing), installs the patches into `debian/patches`, builds the
packages with `dpkg-buildpackage` and copies them into `build/`.

Options:

```sh
./build.sh --clean       # clean the source tree before building
```

### AppImage

```sh
./build-appimage.sh
```

The script reuses the patched source tree and the dependencies prepared by
`build.sh` (it runs `build.sh` first when they are missing), builds a
portable binary and packages it with `appimagetool` into
`build/SMPlayer-21.10.0-fixes-x86_64.AppImage`.

## License

SMPlayer is free software, distributed under the GNU General Public License
version 2 or later.  The patches in this repository follow the same license.
