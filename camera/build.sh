#!/usr/bin/env bash
# Builds the T1550 camera drivers for one kernel and installs them.
#   sudo bash build.sh [KERNEL]     default: the running kernel
# Environment: SOURCE_TREE=/path/to/kernel/source  use this instead of downloading
#              STAGE_ONLY=1                         build only, install nothing
# The drivers go in /lib/modules/KERNEL/updates/t1550-camera. "--remove" deletes them.
set -euo pipefail
here=$(dirname "$(realpath "$0")")
die() { printf 'STOPPED: %s\n' "$*" >&2; exit 1; }

if [[ ${1:-} == --remove ]]; then
    [[ $EUID -eq 0 ]] || die "Run this with sudo."
    for d in /lib/modules/*/updates/t1550-camera; do
        [[ -d $d ]] || continue
        rm -r "$d"; depmod "$(basename "$(dirname "$(dirname "$d")")")"
    done
    exit
fi

kernel=${1:-$(uname -r)}
build=${KERNEL_BUILD:-/lib/modules/$kernel/build}
[[ -e $build/Makefile ]] || die "Kernel headers for $kernel are missing. Install the matching headers package, for example linux-cachyos-headers."
[[ -n ${STAGE_ONLY:-} || $EUID -eq 0 ]] || die "Run this with sudo."

mkdir -p /var/cache/t1550-camera 2>/dev/null || true
work=$(mktemp -d "${TMPDIR:-/var/tmp}/t1550-camera.XXXXXX")
trap 'rm -rf "$work"' EXIT

# "7.4.0-5-cachyos" and "7.4.0-5-cachyos-lts" -> 7.4.0
version=$(sed -E 's/^([0-9]+\.[0-9]+(\.[0-9]+)?).*/\1/' <<<"$kernel")
paths=(drivers/staging/media/atomisp drivers/media/i2c/ov5648.c drivers/media/pci/intel/ipu-bridge.c)

if [[ -n ${SOURCE_TREE:-} ]]; then
    for p in "${paths[@]}"; do mkdir -p "$work/src/$(dirname "$p")"; cp -r "$SOURCE_TREE/$p" "$work/src/$p"; done
else
    # The driver comes from the plain kernel release. CachyOS does not change these files
    # in the version this was written against (7.4.0).
    tag=v${version%.0}
    echo "Downloading the Linux $tag source (about 250 MB)..."
    curl -fsSL --retry 3 -o "$work/linux.tar.gz" "https://codeload.github.com/gregkh/linux/tar.gz/refs/tags/$tag" ||
        die "Could not download the Linux $tag source."
    mkdir "$work/src"
    tar -xzf "$work/linux.tar.gz" -C "$work/src" --strip-components=1 --wildcards \
        "${paths[@]/#/*/}"
    rm "$work/linux.tar.gz"
fi
patch -d "$work/src" -p1 --forward <"$here/patches/0001-t1550-ov5648-rear-camera.patch" ||
    die "The camera patch does not fit Linux $version. The cameras need an updated patch; everything else keeps working."

# One flat module directory per driver.
mv "$work/src/drivers/staging/media/atomisp" "$work/atomisp"
mkdir "$work/sensor" "$work/bridge"
mv "$work/src/drivers/media/i2c/ov5648.c" "$work/sensor/"
mv "$work/src/drivers/media/pci/intel/ipu-bridge.c" "$work/bridge/"
echo 'obj-m := ov5648.o' >"$work/sensor/Makefile"
echo 'obj-m := ipu-bridge.o' >"$work/bridge/Makefile"
# Its Makefile looks for headers inside the kernel tree, and it only needs the main module.
sed -i -e "s|^atomisp = .*|atomisp = $work/atomisp|" \
       -e '/CONFIG_INTEL_ATOMISP.*i2c/d' "$work/atomisp/Makefile"

flags=()
grep -q '^CONFIG_CC_IS_CLANG=y' "$build/.config" && flags+=(LLVM=1)
[[ -n ${LLVM_SUFFIX:-} ]] && flags=("LLVM=$LLVM_SUFFIX")
for d in bridge sensor atomisp; do
    echo "Building $d..."
    make -C "$build" M="$work/$d" "${flags[@]}" ${MAKE_EXTRA:-} \
        KBUILD_EXTRA_SYMBOLS="$([[ $d == atomisp ]] && echo "$work/bridge/Module.symvers")" \
        CONFIG_INTEL_ATOMISP=y CONFIG_VIDEO_ATOMISP=m -j"${JOBS:-2}" modules >"$work/$d.log" 2>&1 ||
        { tail -n 40 "$work/$d.log" >&2; die "Building $d failed."; }
done

mapfile -t built < <(find "$work" -name '*.ko')
printf '%s\n' "${built[@]##*/}"
if [[ -n ${STAGE_ONLY:-} ]]; then
    [[ -n ${OUT:-} ]] && mkdir -p "$OUT" && cp "${built[@]}" "$OUT"
    exit
fi
dest=/lib/modules/$kernel/updates/t1550-camera
rm -rf "$dest"; install -Dm644 -t "$dest" "${built[@]}"
depmod "$kernel"
echo "Camera drivers installed for $kernel."
