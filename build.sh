#!/usr/bin/env bash
#
# build.sh -- Build the Ubuntu/Debian SMPlayer package with the local
#             patches applied.
#
# What it does:
#   1. Fetches the SMPlayer source package from the distribution repository
#      (apt-get source smplayer) if it is not present yet.
#   2. Installs the patches found in ./patches into the Debian packaging
#      (debian/patches + debian/patches/series).
#   3. Builds the binary packages with dpkg-buildpackage.
#   4. Copies the produced .deb packages into ./build.
#
# The produced packages keep the name and the version of the original
# ones (smplayer_21.10.0~ds0-1_amd64.deb and
# smplayer-l10n_21.10.0~ds0-1_all.deb).
#
# Usage:  ./build.sh [--clean] [--keep-going]
#

set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$HERE"

SRC_PKG="smplayer"
SRC_DIR="smplayer-21.10.0~ds0"
BUILD_DIR="$HERE/build"
PATCH_DIR="$HERE/patches"
DEPS_DIR="$BUILD_DIR/deps"
LOG_DIR="$BUILD_DIR/logs"

KEEP_GOING=0
CLEAN=0

for arg in "$@"; do
	case "$arg" in
		--keep-going) KEEP_GOING=1 ;;
		--clean)      CLEAN=1 ;;
		-h|--help)
			sed -n '2,20p' "$0"
			exit 0
			;;
		*)
			echo "Unknown option: $arg" >&2
			exit 1
			;;
	esac
done

say() { printf '\n\033[1;34m==> %s\033[0m\n' "$*"; }
info() { printf '    %s\n' "$*"; }
die() { printf '\n\033[1;31mERROR: %s\033[0m\n' "$*" >&2; exit 1; }

mkdir -p "$BUILD_DIR" "$LOG_DIR"

###############################################################################
# 1. Get the source code from the distribution repository
###############################################################################

if [ ! -d "$SRC_DIR" ]; then
	say "Downloading the source package ($SRC_PKG) from the distribution repository"
	( cd "$HERE" && apt-get source "$SRC_PKG" ) 2>&1 | tee "$LOG_DIR/get-source.log"
	[ -d "$SRC_DIR" ] || die "The source package could not be downloaded (see $LOG_DIR/get-source.log)"
else
	say "Using the source code already present in $SRC_DIR"
fi

[ -f "$SRC_DIR/debian/rules" ] || die "$SRC_DIR does not look like a Debian source package"

# The build adds the patches of this project to debian/patches/series.  The
# original series file is saved here and restored when the script ends, so
# that a source tree kept in a repository stays in its original state.
SERIES="$SRC_DIR/debian/patches/series"
SERIES_BACKUP="$(mktemp)"
cp -f "$SERIES" "$SERIES_BACKUP" 2>/dev/null || : > "$SERIES_BACKUP"

restore_series() {
	cp -f "$SERIES_BACKUP" "$SERIES"
	rm -f "$SERIES_BACKUP"
}

###############################################################################
# 2. Install our patches into the Debian packaging
###############################################################################

say "Installing the patches in debian/patches"

mkdir -p "$SRC_DIR/debian/patches"
cp -f "$PATCH_DIR"/*.patch "$SRC_DIR/debian/patches/"

touch "$SERIES"

# The names of our patches, in order (the shell sorts the glob).
OUR_PATCHES=()
for p in "$PATCH_DIR"/*.patch; do
	OUR_PATCHES+=("$(basename "$p")")
done

if [ ${#OUR_PATCHES[@]} -eq 0 ]; then
	die "No patch found in $PATCH_DIR"
fi

# Clean the series file: drop the entries of our patches (they are added
# again below, in order) and the entries of patches that are not there
# anymore (for instance when a patch has been renamed).
STALE="$(mktemp)"
OURS="$(mktemp)"
trap 'rm -f "$STALE" "$OURS"; restore_series' EXIT

while IFS= read -r line || [ -n "$line" ]; do
	trimmed="${line#"${line%%[![:space:]]*}"}"     # remove leading spaces
	case "$trimmed" in
		""|\#*) continue ;;
	esac
	name="${trimmed%%[[:space:]]*}"
	for op in "${OUR_PATCHES[@]}"; do
		if [ "$name" = "$op" ]; then
			echo "$trimmed" >> "$OURS"
			continue 2
		fi
	done
	if [ ! -f "$SRC_DIR/debian/patches/$name" ]; then
		echo "$trimmed" >> "$STALE"
	fi
done < "$SERIES"

if [ -s "$OURS" ]; then
	info "Removing the old entries of the series file: $(tr '\n' ' ' < "$OURS")"
	grep -v -x -F -f "$OURS" "$SERIES" > "$SERIES.new" || true
	mv "$SERIES.new" "$SERIES"
fi

if [ -s "$STALE" ]; then
	info "Removing the entries of the patches that do not exist anymore: $(tr '\n' ' ' < "$STALE")"
	grep -v -x -F -f "$STALE" "$SERIES" > "$SERIES.new" || true
	mv "$SERIES.new" "$SERIES"
fi

# Add our patches at the end of the series, in order.
for op in "${OUR_PATCHES[@]}"; do
	echo "$op" >> "$SERIES"
done

info "Patch series:"
sed 's/^/      /' "$SERIES"

###############################################################################
# 3. Build dependencies
#
# Some of the build dependencies are not always installed on a workstation
# (qtbase5-private-dev and qttools5-dev-tools).  When they are missing they
# are downloaded and unpacked locally, into build/deps, so that no root
# privileges are needed.
###############################################################################

say "Checking the build dependencies"

DEPS_MISSING=""

QT_PRIVATE_HEADER="/usr/include/x86_64-linux-gnu/qt5/QtGui/5.15.3/QtGui/qpa/qplatformnativeinterface.h"
if [ ! -f "$QT_PRIVATE_HEADER" ]; then
	DEPS_MISSING="$DEPS_MISSING qtbase5-private-dev"
fi

if ! lrelease -version >/dev/null 2>&1; then
	DEPS_MISSING="$DEPS_MISSING qttools5-dev-tools"
fi

if [ -n "$DEPS_MISSING" ]; then
	info "Not available system wide:$DEPS_MISSING"

	# Maybe they are already unpacked in build/deps (previous run)?
	TO_DOWNLOAD=""
	for p in $DEPS_MISSING; do
		case "$p" in
			qtbase5-private-dev)
				[ -f "$DEPS_DIR/usr/include/x86_64-linux-gnu/qt5/QtGui/5.15.3/QtGui/qpa/qplatformnativeinterface.h" ] \
					|| TO_DOWNLOAD="$TO_DOWNLOAD $p"
				;;
			qttools5-dev-tools)
				[ -x "$DEPS_DIR/usr/lib/qt5/bin/lrelease" ] \
					|| TO_DOWNLOAD="$TO_DOWNLOAD $p"
				;;
			*)
				TO_DOWNLOAD="$TO_DOWNLOAD $p"
				;;
		esac
	done

	if [ -n "$TO_DOWNLOAD" ]; then
		info "Downloading and unpacking them into build/deps:$TO_DOWNLOAD"
		mkdir -p "$DEPS_DIR"
		(
			cd "$DEPS_DIR"
			for p in $TO_DOWNLOAD; do
				apt-get download "$p" || exit 1
			done
			for d in ./*.deb; do
				dpkg-deb -x "$d" .
				rm -f "$d"
			done
		)
	else
		info "They are already available in build/deps."
	fi

	export PATH="$DEPS_DIR/usr/lib/qt5/bin:$PATH"
	export CPATH="$DEPS_DIR/usr/include/x86_64-linux-gnu/qt5/QtGui/5.15.3/QtGui${CPATH:+:$CPATH}"
else
	info "All the build dependencies are available."
fi

###############################################################################
# 4. Build
###############################################################################

say "Building the packages"

if [ "$CLEAN" = "1" ]; then
	info "Cleaning the source tree first"
	( cd "$SRC_DIR" && fakeroot debian/rules clean ) >"$LOG_DIR/clean.log" 2>&1 || true
fi

BUILD_LOG="$LOG_DIR/build.log"

set +e
(
	cd "$SRC_DIR"
	# -d  : do not check the build dependencies (some of them are unpacked
	#       locally, in build/deps, so dpkg cannot see them)
	# -us -uc / --no-sign : do not sign the packages
	dpkg-buildpackage -b -d -us -uc --no-sign
) 2>&1 | tee "$BUILD_LOG"
BUILD_STATUS="${PIPESTATUS[0]}"
set -e

if [ "$BUILD_STATUS" != "0" ]; then
	die "The build failed (see $BUILD_LOG)"
fi

###############################################################################
# 5. Collect the packages
###############################################################################

say "Collecting the packages in $BUILD_DIR"

shopt -s nullglob
packages=()
for f in "$HERE"/smplayer*.deb "$HERE"/smplayer*.ddeb \
         "$HERE"/smplayer*.changes "$HERE"/smplayer*.buildinfo; do
	packages+=("$f")
done

if [ ${#packages[@]} -eq 0 ]; then
	die "No package was produced"
fi

for f in "${packages[@]}"; do
	mv -f "$f" "$BUILD_DIR/"
	info "$(basename "$f")"
done

# Keep a copy of the build log inside the build folder.
cp -f "$BUILD_LOG" "$BUILD_DIR/build.log"

say "Done. The packages are in $BUILD_DIR:"
ls -l "$BUILD_DIR"/*.deb
