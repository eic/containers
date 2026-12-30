#syntax=docker/dockerfile:1.8
#check=error=true
ARG BASE_IMAGE="amd64/debian:stable-slim"
ARG BUILD_IMAGE="debian_stable_base"

# Minimal container based on Debian base systems for up-to-date packages.
FROM ${BASE_IMAGE}
ARG TARGETPLATFORM

# Open Container Initiative labels (no heredoc support)
LABEL \
org.opencontainers.image.vendor="Electron-Ion Collider" \
org.opencontainers.image.authors="Electron-Ion Collider Software Working Groups <eic-software-l-owner@lists.bnl.gov>" \
org.opencontainers.image.url="https://github.com/eic/containers" \
org.opencontainers.image.source="https://github.com/eic/containers" \
org.opencontainers.image.documentation="https://eic.github.io" \
org.opencontainers.image.license="GPL-3.0-or-later"
LABEL org.opencontainers.image.title="Electron-Ion Collider base image ($TARGETPLATFORM)"

COPY bashrc /root/.bashrc

## With heredocs for multi-line scripts, we want to fail on error and the print failing line.
## Ref: https://docs.docker.com/engine/reference/builder/#example-running-a-multi-line-script
SHELL ["bash", "-ex", "-c"]

ENV CLICOLOR_FORCE=1                                                    \
    DEBIAN_FRONTEND=noninteractive                                      \
    LANGUAGE=en_US.UTF-8                                                \
    LANG=en_US.UTF-8                                                    \
    LC_ALL=en_US.UTF-8

## Install additional packages. Remove the auto-cleanup functionality
## for docker, as we're using the new buildkit cache instead.
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked \
    --mount=type=cache,target=/var/lib/apt/lists,sharing=locked <<EOF
rm -f /etc/apt/apt.conf.d/docker-clean
ln -fs /usr/share/zoneinfo/America/New_York /etc/localtime
echo "US/Eastern" > /etc/timezone
apt-get -yqq update
# Keep these in the base layer for OS setup, Spack prerequisites, or
# system externals that we do not want rebuilt inside Spack.
sed -e 's/[[:space:]]*#.*$//' -e '/^[[:space:]]*$/d' <<'EOF_APT_PACKAGES' \
  | xargs -r apt-get -yqq install --no-install-recommends
bc                # bootstrap script helper
bzip2             # Spack prerequisite
ca-certificates   # system CA trust for apt/git/curl
ccache            # shared compiler cache outside Spack prefixes
curl              # bootstrap downloader
file              # Spack prerequisite
gawk              # script helper
gdb               # system debugger
git               # Spack prerequisite
gnupg2            # buildcache signing/verification
iproute2          # network diagnostics
iputils-ping      # network diagnostics
iputils-tracepath # network diagnostics
less              # base pager
libc6-dbg         # debug symbols for the system glibc
libegl-dev        # system GL external; avoids bundling Mesa/LLVM swrast in Spack
libgl-dev         # system GL external; avoids bundling Mesa/LLVM swrast in Spack
libglew-dev       # system GL external; avoids bundling Mesa/LLVM swrast in Spack
libglx-dev        # system GL external; avoids bundling Mesa/LLVM swrast in Spack
libopengl-dev     # system GL external; avoids bundling Mesa/LLVM swrast in Spack
libzstd-dev       # undeclared dependency of llvm-dev
locales           # OS locale generation
make              # Spack prerequisite
moreutils         # script helper
nano              # base editor
openssh-client    # SSH transport outside Spack envs
parallel          # script helper
patch             # Spack prerequisite
time              # build timing/debugging
unzip             # Spack prerequisite
vim-nox           # base editor
wget              # bootstrap downloader
yq                # edits Spack config before install
EOF_APT_PACKAGES
apt-get -yqq autoremove
localedef -i en_US -f UTF-8 en_US.UTF-8
# Remove logs and caches that differ between otherwise identical builds (reproducibility)
rm -rf /var/log/apt/* /var/log/dpkg.log /var/log/alternatives.log /var/cache/ldconfig/aux-cache /var/cache/debconf/*-old
EOF

# Override SHA-1 second pre-image resistance deadline
## FIXME Remove when LLVM has fixed their signature
COPY <<EOF /etc/crypto-policies/back-ends/sequoia.config
[hash_algorithms]
sha1 = 2026-03-01
EOF

# Install updated compilers, with support for multiple base images
## Ubuntu: latest gcc from toolchain ppa, latest stable clang
## Debian: default gcc with distribution, latest stable clang
## BUILDWEEK rotates weekly (format: YYYYwWW) to bust apt layer cache and
## pick up compiler package updates that would otherwise be hidden by the
## persistent registry layer cache.
ARG BUILDWEEK=0
## SOURCE_DATE_EPOCH (https://reproducible-builds.org/docs/source-date-epoch/) is set by
## scripts/build-base.sh to the start of the BUILDWEEK week, so declaring it here only changes
## cache keys when BUILDWEEK does.  It sets the image timestamps (and, with rewrite-timestamp,
## the file timestamps), the git commit dates below, and is honoured by tools in RUN steps.
ARG SOURCE_DATE_EPOCH
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked \
    --mount=type=cache,target=/var/lib/apt/lists,sharing=locked <<EOF
. /etc/os-release
mkdir -p /etc/apt/sources.list.d
# GCC and CLANG version and repository
case ${ID} in
  debian)
    apt-get -yqq update
    apt-get -yqq install linux-perf
    case ${VERSION_CODENAME} in
      trixie) GCC="-14" ; CLANG="-20" ;;
      *) echo "Unsupported VERSION_CODENAME=${VERSION_CODENAME}" ; exit 1 ;;
    esac ;;
  ubuntu)
    apt-get -yqq update
    apt-get -yqq install software-properties-common
    add-apt-repository ppa:ubuntu-toolchain-r/ppa
    case ${VERSION_CODENAME} in
      noble) GCC="-14" ; CLANG="-20" ;;
      *) echo "Unsupported VERSION_CODENAME=${VERSION_CODENAME}" ; exit 1 ;;
    esac ;;
  *) echo "Unsupported ID=${ID}" ; exit 1 ;;
esac
# Clang repository
curl -s https://apt.llvm.org/llvm-snapshot.gpg.key | tee /etc/apt/trusted.gpg.d/apt.llvm.org.asc
if [ ${VERSION_CODENAME} = trixie ] ; then
  echo "deb [signed-by=/etc/apt/trusted.gpg.d/apt.llvm.org.asc] http://apt.llvm.org/unstable llvm-toolchain${CLANG} main" > /etc/apt/sources.list.d/llvm.list
else
  echo "deb [signed-by=/etc/apt/trusted.gpg.d/apt.llvm.org.asc] http://apt.llvm.org/${VERSION_CODENAME} llvm-toolchain-${VERSION_CODENAME}${CLANG} main" > /etc/apt/sources.list.d/llvm.list
fi
# Install packages
apt-get -yqq update
apt-get -yqq install cpp${GCC} gcc${GCC} g++${GCC} gfortran${GCC}
apt-get -yqq install clang${CLANG} clang-tidy${CLANG} clang-format${CLANG} libclang${CLANG}-dev libc++${CLANG}-dev python3-clang${CLANG}
if [ "${CLANG#-}" -ge 20 ]; then apt-get -yqq install flang${CLANG}; fi
apt-get -yqq autoremove
# Remove symlinks loop observed in nvidia/cuda devel images
rm -f /usr/bin/cpp /etc/alternatives/cpp
# Ensure alternatives without version tags
update-alternatives --install /usr/bin/cpp cpp /usr/bin/cpp${GCC} 100
update-alternatives --install /usr/bin/gcc gcc /usr/bin/gcc${GCC} 100
update-alternatives --install /usr/bin/g++ g++ /usr/bin/g++${GCC} 100
update-alternatives --install /usr/bin/gcc-ar gcc-ar /usr/bin/gcc-ar${GCC} 100
update-alternatives --install /usr/bin/gfortran gfortran /usr/bin/gfortran${GCC} 100
update-alternatives --install /usr/bin/clang clang /usr/bin/clang${CLANG} 100
update-alternatives --install /usr/bin/clang++ clang++ /usr/bin/clang++${CLANG} 100
update-alternatives --install /usr/bin/clang-format clang-format /usr/bin/clang-format${CLANG} 100
update-alternatives --install /usr/bin/clang-format-diff clang-format-diff /usr/bin/clang-format-diff${CLANG} 100
update-alternatives --install /usr/bin/clang-tidy-diff clang-tidy-diff /usr/bin/clang-tidy-diff${CLANG}.py 100
update-alternatives --install /usr/bin/run-clang-tidy run-clang-tidy /usr/bin/run-clang-tidy${CLANG}.py 100
update-alternatives --install /usr/bin/llvm-config llvm-config /usr/bin/llvm-config${CLANG} 100
if [ "${CLANG#-}" -ge 20 ]; then update-alternatives --install /usr/bin/flang flang /usr/bin/flang${CLANG} 100; fi
# Default to gcc
update-alternatives --install /usr/bin/cc  cc  /usr/bin/gcc 100
update-alternatives --install /usr/bin/c++ c++ /usr/bin/g++ 100
# Check versions
gcc --version
clang --version
# Remove logs and caches that differ between otherwise identical builds (reproducibility)
rm -rf /var/log/apt/* /var/log/dpkg.log /var/log/alternatives.log /var/cache/ldconfig/aux-cache /var/cache/debconf/*-old
EOF

## Install some extra spack dependencies
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked,id=apt-${TARGETPLATFORM} \
    --mount=type=cache,target=/var/lib/apt/lists,sharing=locked,id=apt-lists-${TARGETPLATFORM} <<EOF
rm -f /etc/apt/apt.conf.d/docker-clean
apt-get -yqq update
# Spack relies on basic utilities being present on the system where it runs.
sed -e 's/[[:space:]]*#.*$//' -e '/^[[:space:]]*$/d' <<'EOF_APT_PACKAGES' \
  | xargs -r apt-get -yqq install --no-install-recommends
jq                # repo script helper
python3           # Spack prerequisite
python3-dev       # Python extension builds during bootstrap
python-is-python3 # repo scripts expect `python`
EOF_APT_PACKAGES
# Remove logs and caches that differ between otherwise identical builds (reproducibility)
rm -rf /var/log/apt/* /var/log/dpkg.log /var/log/alternatives.log /var/cache/ldconfig/aux-cache /var/cache/debconf/*-old
EOF

## Setup git
RUN <<EOF
git config --global user.email "gitlab@eicweb.phy.anl.gov"
git config --global user.name "EIC Container Build Service"
git config --global advice.detachedHead false
git config --global gc.autoDetach false
git config --global merge.directoryRenames true
EOF

## Setup spack
ENV SPACK_ROOT=/opt/spack
ARG SPACK_ORGREPO="spack/spack"
ARG SPACK_VERSION="develop"
ARG SPACK_SHA=""
ENV SPACK_PYTHON=/usr/bin/python3
ARG SPACK_CHERRYPICKS=""
ARG SPACK_CHERRYPICKS_FILES=""
# Dockerfile ADD --keep-git-dir clones a shallow copy preventing cherry-picking
#ADD --keep-git-dir https://github.com/${SPACK_ORGREPO}.git#${SPACK_VERSION} ${SPACK_ROOT}
# so we git clone the default branch and checkout the specific commit
RUN <<EOF
set -e
# Fixed commit dates for the cherry-pick commits, so their hashes are reproducible
if [ -n "${SOURCE_DATE_EPOCH:-}" ] ; then
  export GIT_COMMITTER_DATE="@${SOURCE_DATE_EPOCH}" GIT_AUTHOR_DATE="@${SOURCE_DATE_EPOCH}"
fi
git clone --filter=tree:0 https://github.com/${SPACK_ORGREPO}.git ${SPACK_ROOT}
git -C ${SPACK_ROOT} checkout ${SPACK_SHA:-${SPACK_VERSION}}
if [ -n "${SPACK_CHERRYPICKS}" ] ; then
  SPACK_CHERRYPICKS="${SPACK_CHERRYPICKS// /$'\n'}"
  SPACK_CHERRYPICKS_FILES="${SPACK_CHERRYPICKS_FILES// /$'\n'}"
  SPACK_CHERRYPICKS=$(git -C ${SPACK_ROOT} rev-list --topo-order ${SPACK_CHERRYPICKS} | grep -m $(echo "${SPACK_CHERRYPICKS}" | wc -l)  "${SPACK_CHERRYPICKS}" | tac)
  eval "declare -A SPACK_CHERRYPICKS_FILES_ARRAY=(${SPACK_CHERRYPICKS_FILES})"
  for hash in ${SPACK_CHERRYPICKS} ; do
    if git -C ${SPACK_ROOT} merge-base --is-ancestor "${hash}" HEAD ; then
      echo "Skipping already applied ${hash}"
      continue
    fi
    if [ -n "${SPACK_CHERRYPICKS_FILES_ARRAY[${hash}]+found}" ] ; then
      git -C ${SPACK_ROOT} show ${hash} -- ${SPACK_CHERRYPICKS_FILES_ARRAY[${hash}]//,/ } | patch -p1 -d ${SPACK_ROOT}
      git -C ${SPACK_ROOT} commit --all --message "$(git -C ${SPACK_ROOT} show --no-patch --pretty=format:%s ${hash})"
    else
      git -C ${SPACK_ROOT} cherry-pick ${hash}
    fi
  done
fi
git -C ${SPACK_ROOT} gc --prune=all --aggressive
sed -i 's/timeout=60/timeout=None/' ${SPACK_ROOT}/lib/spack/spack/stage.py
ln -s ${SPACK_ROOT}/share/spack/docker/entrypoint.bash /usr/bin/docker-shell
ln -s ${SPACK_ROOT}/share/spack/docker/entrypoint.bash /usr/bin/interactive-shell
ln -s ${SPACK_ROOT}/share/spack/docker/entrypoint.bash /usr/bin/spack-env
EOF

## Use spack entrypoint. NOTE: Requires `set -ex` in all multi-line scripts!
SHELL ["docker-shell"]

## Setup spack-packages
ENV SPACKPACKAGES_ROOT=/opt/spack-packages
ARG SPACKPACKAGES_ORGREPO="spack/spack-packages"
ARG SPACKPACKAGES_VERSION="develop"
ARG SPACKPACKAGES_SHA=""
ARG SPACKPACKAGES_CHERRYPICKS=""
ARG SPACKPACKAGES_CHERRYPICKS_FILES=""
# Dockerfile ADD --keep-git-dir clones a shallow copy preventing cherry-picking
#ADD --keep-git-dir https://github.com/${SPACKPACKAGES_ORGREPO}.git#${SPACKPACKAGES_VERSION} ${SPACKPACKAGES_ROOT}
# so we git clone the default branch and checkout the specific commit
RUN <<EOF
set -e
# Fixed commit dates for the cherry-pick commits, so their hashes are reproducible
if [ -n "${SOURCE_DATE_EPOCH:-}" ] ; then
  export GIT_COMMITTER_DATE="@${SOURCE_DATE_EPOCH}" GIT_AUTHOR_DATE="@${SOURCE_DATE_EPOCH}"
fi
git clone --filter=tree:0 https://github.com/${SPACKPACKAGES_ORGREPO}.git ${SPACKPACKAGES_ROOT}
git -C ${SPACKPACKAGES_ROOT} checkout ${SPACKPACKAGES_SHA:-${SPACKPACKAGES_VERSION}}
if [ -n "${SPACKPACKAGES_CHERRYPICKS}" ] ; then
  SPACKPACKAGES_CHERRYPICKS="${SPACKPACKAGES_CHERRYPICKS// /$'\n'}"
  SPACKPACKAGES_CHERRYPICKS_FILES="${SPACKPACKAGES_CHERRYPICKS_FILES// /$'\n'}"
  SPACKPACKAGES_CHERRYPICKS=$(git -C ${SPACKPACKAGES_ROOT} rev-list --topo-order ${SPACKPACKAGES_CHERRYPICKS} | grep -m $(echo "${SPACKPACKAGES_CHERRYPICKS}" | wc -l)  "${SPACKPACKAGES_CHERRYPICKS}" | tac)
  eval "declare -A SPACKPACKAGES_CHERRYPICKS_FILES_ARRAY=(${SPACKPACKAGES_CHERRYPICKS_FILES})"
  for hash in ${SPACKPACKAGES_CHERRYPICKS} ; do
    if git -C ${SPACKPACKAGES_ROOT} merge-base --is-ancestor "${hash}" HEAD ; then
      echo "Skipping already applied ${hash}"
      continue
    fi
    if [ -n "${SPACKPACKAGES_CHERRYPICKS_FILES_ARRAY[${hash}]+found}" ] ; then
      git -C ${SPACKPACKAGES_ROOT} show ${hash} -- ${SPACKPACKAGES_CHERRYPICKS_FILES_ARRAY[${hash}]//,/ } | patch -p1 -d ${SPACKPACKAGES_ROOT}
      git -C ${SPACKPACKAGES_ROOT} commit --all --message "$(git -C ${SPACKPACKAGES_ROOT} show --no-patch --pretty=format:%s ${hash})"
    else
      git -C ${SPACKPACKAGES_ROOT} cherry-pick ${hash}
    fi
  done
fi
git -C ${SPACKPACKAGES_ROOT} gc --prune=all --aggressive
spack repo add --scope spack "${SPACKPACKAGES_ROOT}/repos/spack_repo/builtin"
EOF

## Setup build configuration
## The number of parallel build jobs is deliberately not set here: a build arg in
## scope would enter the cache key of every later step, and the value would be
## baked into the image.  The EIC image builds pass it per command instead
## (spack -c config:build_jobs:N, from the JOBS build secret).
RUN <<EOF
set -e
declare -A target=(
  ["linux/amd64"]="x86_64_v2"
  ["linux/amd64/v2"]="x86_64_v2"
  ["linux/amd64/v3"]="x86_64_v3"
  ["linux/amd64/v4"]="x86_64_v4"
  ["linux/arm64"]="aarch64"
)
target=${target[${TARGETPLATFORM}]}
spack config --scope spack add "packages:all:require:[target=${target}]"
spack config --scope spack add "packages:all:target:[${target}]"
spack config blame packages
mkdir -p $HOME/.spack/  # workaround for Spack not creating config directory automatically in some versions (see https://github.com/spack/spack/issues/51564)
spack config --scope user add "config:suppress_gpg_warnings:true"
spack config --scope user add "config:db_lock_timeout:3600"
spack config --scope user add "config:source_cache:/var/cache/spack"
spack config --scope user add "config:install_tree:root:/opt/software"
spack config --scope user add "config:ccache:true"
spack config blame config
# Register LLVM from its versioned directory first, so the llvm external gets
# prefix /usr/lib/llvm-NN instead of /usr.  Debian keeps each LLVM under
# /usr/lib/llvm-NN and only links clang-NN into /usr/bin, so with prefix /usr
# the external's llvm-config, headers (/usr/lib/llvm-NN/include) and CMake
# config are only found if they happen to be the distribution default, and
# Spack drops /usr from CMAKE_PREFIX_PATH as a system path.  The bare compiler
# find below then only adds what is not yet registered (e.g. gcc).
llvm_bin_dirs=()
for d in /usr/lib/llvm-*/bin; do
  if [ -x "${d}/clang" ]; then
    llvm_bin_dirs+=("${d}")
  fi
done
if [ ${#llvm_bin_dirs[@]} -gt 0 ]; then
  spack compiler find --scope spack "${llvm_bin_dirs[@]}"
fi
spack compiler find --scope spack
# Ensure GCC externals have LTO‑safe binutils configured.
#
# 1. LTO issue being worked around:
#    When GCC is built/used with LTO support, archive creation for objects
#    that may contain LTO bytecode must use the plugin‑aware wrappers
#    (gcc-ar/gcc-ranlib) instead of the system "ar"/"ranlib".  If plain "ar"
#    is used, link steps can fail with LTO plugin errors or produce archives
#    that cannot be linked correctly.
#
# 2. Why GCC_AR must be set in Spack's external configuration:
#    Spack discovers the system GCC as an "external" compiler and records it
#    in packages.yaml/compilers.yaml.  However, Spack does not automatically
#    export GCC_AR to all build environments for that external GCC.  By
#    adding extra_attributes.environment.set.GCC_AR here, we force Spack to
#    set GCC_AR=gcc-ar whenever it uses this external GCC, so that LTO builds
#    consistently invoke the correct archive tool.
# Note: this uses the python-based yq. Future base image upgrades may cause syntax change.
yq -iy '.packages.gcc.externals[].extra_attributes += {"environment": {"set": {"GCC_AR": "gcc-ar"}}}' ${SPACK_ROOT}/etc/spack/packages.yaml
# Ensure LLVM externals satisfy iwyu variant requirements (targets=all)
yq -iy '.packages.llvm.externals[].spec += " +python targets=all"' ${SPACK_ROOT}/etc/spack/packages.yaml
spack config blame compilers
spack config blame packages
EOF

## Bootstrap
RUN --mount=type=cache,target=/var/cache/spack <<EOF
set -e
spack bootstrap root /opt/spack/bootstrap
spack bootstrap now
EOF

## Find external packages (if not already found as compilers)
## Note: llvm is not searched here: it is registered by spack compiler find
## above, and spack external find would add a duplicate llvm external with
## prefix /usr (and without the +python targets=all added above).
RUN <<EOF
set -e
spack external find --scope spack --not-buildable gcc
spack external find --scope spack --not-buildable --path /usr/local/cuda/bin cuda
# Clang 20+ is not in CUDA's supported compiler list; amend the external spec so that
# the +allow-unsupported-compilers variant disables the build-system conflict check.
# Note: this uses the python-based yq. Future base image upgrades may cause syntax change.
yq -iy 'if .packages.cuda.externals then .packages.cuda.externals[].spec += " +allow-unsupported-compilers" else . end' ${SPACK_ROOT}/etc/spack/packages.yaml
spack config blame packages
EOF

## Setup source and buildcache mirrors
## - this always adds the source mirror of eic-spack packages
## - this always adds the read-only buildcache mirror to the container
## - the write-enabled buildcache mirror is provided later as a secret mount
RUN --mount=type=cache,target=/var/cache/spack <<EOF
set -e
spack mirror add --scope spack --type source eic-spack-mirror https://eic.github.io/eic-spack-mirror
spack mirror add --scope spack --signed spack-${SPACK_VERSION} https://binaries.spack.io/${SPACK_VERSION}
spack mirror add --scope spack --unsigned ghcr-${SPACKPACKAGES_VERSION} oci://ghcr.io/eic/spack-${SPACKPACKAGES_VERSION}
spack mirror list
EOF

## Setup key4hep-spack (no need for cherry-picks)
ENV KEY4HEPSPACK_ROOT=${SPACKPACKAGES_ROOT}/repos/key4hep-spack
ARG KEY4HEPSPACK_ORGREPO="key4hep/key4hep-spack"
ARG KEY4HEPSPACK_VERSION="main"
ARG KEY4HEPSPACK_SHA=""
RUN <<EOF
set -e
git clone --filter=tree:0 https://github.com/${KEY4HEPSPACK_ORGREPO}.git ${KEY4HEPSPACK_ROOT}
git -C ${KEY4HEPSPACK_ROOT} checkout ${KEY4HEPSPACK_SHA:-${KEY4HEPSPACK_VERSION}}
spack repo add --scope spack "${KEY4HEPSPACK_ROOT}"
EOF

## Setup eic-spack (no need for cherry-picks)
ENV EICSPACK_ROOT=${SPACKPACKAGES_ROOT}/repos/eic-spack
ARG EICSPACK_ORGREPO="eic/eic-spack"
ARG EICSPACK_VERSION="develop"
ARG EICSPACK_SHA=""
RUN <<EOF
set -e
git clone --filter=tree:0 https://github.com/${EICSPACK_ORGREPO}.git ${EICSPACK_ROOT}
git -C ${EICSPACK_ROOT} checkout ${EICSPACK_SHA:-${EICSPACK_VERSION}}
spack repo add --scope spack "${EICSPACK_ROOT}/spack_repo/eic"
EOF

## Workaround for Spack creating config files with limited permissions (see https://github.com/spack/spack/issues/52651)
RUN chmod 644 ${SPACK_ROOT}/etc/spack/*.yaml ${HOME}/.spack/*.yaml

## Place cvmfs catalogs for system directories
## /etc and /usr are core system-directory subtrees created in the base image,
## and are large enough to warrant their own catalog boundaries so that CVMFS
## clients do not have to load the entire root catalog to traverse them, even
## if later stages or downstream images add files under those paths.
RUN <<EOF
set -e
touch /etc/.cvmfscatalog
touch /usr/.cvmfscatalog
find /usr -mindepth 1 -maxdepth 1 -type d -exec touch {}/.cvmfscatalog \;
find /usr -mindepth 2 -maxdepth 2 -type d -exec touch {}/.cvmfscatalog \;
EOF

## Ensure NVIDIA driver exposes all capabilities
## https://docs.nvidia.com/datacenter/cloud-native/container-toolkit/latest/docker-specialized.html
ARG NVIDIA_VISIBLE_DEVICES
ARG NVIDIA_DRIVER_CAPABILITIES
ENV NVIDIA_VISIBLE_DEVICES=${NVIDIA_VISIBLE_DEVICES} NVIDIA_DRIVER_CAPABILITIES=${NVIDIA_DRIVER_CAPABILITIES}
