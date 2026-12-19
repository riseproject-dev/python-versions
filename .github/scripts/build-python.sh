#!/usr/bin/env bash
# Build one CPython variant for linux/riscv64 and package it in the
# actions/python-versions toolcache layout.
#
# Runs as root inside an ubuntu:<PLATFORM_VERSION> riscv64 environment (either
# a native job container or a QEMU-emulated `docker run`), from the repo root.
#
# Inputs (env):
#   CPYTHON_TAG       CPython git tag, e.g. v3.12.13 or 3.15.0a7
#   PLATFORM_VERSION  Ubuntu version: 24.04 or 26.04
#   VARIANT           default or freethreaded
#
# Output: output/python-<normalised>-linux-<PLATFORM_VERSION>-riscv64[-freethreaded].tar.gz

set -euxo pipefail

: "${CPYTHON_TAG:?}" "${PLATFORM_VERSION:?}" "${VARIANT:?}"

case "${PLATFORM_VERSION}" in
  24.04) gcc_version=14 ;;
  26.04) gcc_version=15 ;;
  *) echo "Unsupported PLATFORM_VERSION: ${PLATFORM_VERSION}" >&2; exit 1 ;;
esac

case "${VARIANT}" in
  default) arch=riscv64; configure_extra=() ;;
  freethreaded) arch=riscv64-freethreaded; configure_extra=(--disable-gil) ;;
  *) echo "Unsupported VARIANT: ${VARIANT}" >&2; exit 1 ;;
esac

# Install build dependencies
export DEBIAN_FRONTEND=noninteractive
apt-get update -qq
apt-get install -qq -y --no-install-recommends \
  build-essential \
  ca-certificates \
  "g++-${gcc_version}" \
  "gcc-${gcc_version}" \
  git \
  libbz2-dev \
  libexpat1-dev \
  libffi-dev \
  libgdbm-dev \
  liblzma-dev \
  libncurses-dev \
  libreadline-dev \
  libsqlite3-dev \
  libssl-dev \
  libzstd-dev \
  make \
  pkg-config \
  tk-dev \
  uuid-dev \
  xz-utils \
  zlib1g-dev

export CC="gcc-${gcc_version}"
export CXX="g++-${gcc_version}"

# Compute normalised version
tag="${CPYTHON_TAG#v}"
tag="v${tag}"
normalised="${tag#v}"
normalised="$(echo "$normalised" | sed -E 's/a([0-9]+)$/-alpha.\1/; s/b([0-9]+)$/-beta.\1/; s/rc([0-9]+)$/-rc.\1/')"
minor_num="$(echo "$normalised" | cut -d. -f2)"
minor="3.${minor_num}"
if [ "${VARIANT}" = freethreaded ] && [ "${minor_num}" -lt 13 ]; then
  echo "Free-threaded builds require Python 3.13+" >&2
  exit 1
fi

archive_base="python-${normalised}-linux-${PLATFORM_VERSION}-riscv64"
if [ "${VARIANT}" = freethreaded ]; then
  archive_base="${archive_base}-freethreaded"
fi
echo "Normalised version: ${normalised}"
echo "Python X.Y: ${minor}"
echo "Archive: ${archive_base}"

# Checkout CPython
rm -rf src
git clone --depth 1 --branch "${tag}" https://github.com/python/cpython.git src

# Build. Prefix must match the final toolcache path: ensurepip shebangs,
# python-config, pkgconfig and _sysconfigdata all embed it. Install straight
# into it: pip's distlib only emits the versioned python3.X shebang if that
# file exists.
prefix="/opt/hostedtoolcache/Python/${normalised}/${arch}"

mkdir -p output
pushd src
LDFLAGS="-Wl,-rpath=${prefix}/lib" ./configure --prefix="${prefix}" --with-ensurepip=install --enable-shared "${configure_extra[@]}"
make -j"$(nproc)" 2>&1 | tee ../build_output.txt
make install
popd

mkdir -p "${archive_base}"
cp -a "${prefix}/." "${archive_base}/"
grep -qx "#!${prefix}/bin/python${minor}" "${archive_base}/bin/pip${minor}"
ln -srf "${archive_base}/bin/python${minor}" "${archive_base}/bin/python"
ln -srf "${archive_base}/bin/pip${minor}" "${archive_base}/bin/pip"

if [ -d src/Lib/compression/zstd ]; then
  "${archive_base}/bin/python${minor}" -c 'import compression.zstd'
fi

sed -e "s|{{__VERSION_FULL__}}|${normalised}|g" \
    -e "s|{{__ARCH__}}|${arch}|g" \
    installers/nix-setup-template.sh > "${archive_base}/setup.sh"
chmod +x "${archive_base}/setup.sh"

mv build_output.txt "${archive_base}/build_output.txt"

(cd "${archive_base}" && find . \( -type f -o -type l \) | sed 's|^\./|/|') > "${archive_base}/tools_structure.txt"

tar -czf "output/${archive_base}.tar.gz" -C "${archive_base}" .
rm -rf "${archive_base}" "${prefix}"

sha256sum "output/${archive_base}.tar.gz"
