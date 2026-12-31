# shellcheck shell=bash
# shellcheck disable=SC2034  # Variables are used by scripts that source this file
## Debian release (codename) of the debian base image, i.e.
## debian:${DEBIAN_VERSION}-slim
##
## Single source of truth: scripts/build-base.sh sources this file to derive
## BASE_IMAGE for debian_stable_base, in GitHub Actions, GitLab CI and local
## builds alike. Values already set in the environment take precedence.
DEBIAN_VERSION="${DEBIAN_VERSION:-trixie}"

## Digest of the multi-platform index of debian:${DEBIAN_PINNED_VERSION}-slim.
## scripts/build-base.sh appends it to the image reference (debian:trixie-slim@sha256:...)
## while DEBIAN_VERSION is DEBIAN_PINNED_VERSION, so that the base image only
## changes with a commit here; any other DEBIAN_VERSION is built unpinned, with a
## warning. Upstream rebuilds the image for security updates about monthly and
## the Dockerfile does not run apt-get upgrade, so refresh this regularly:
##   docker buildx imagetools inspect debian:trixie-slim --format '{{json .Manifest.Digest}}'
DEBIAN_PINNED_VERSION="trixie"
DEBIAN_DIGEST="${DEBIAN_DIGEST:-sha256:faa19aad47c2bab02ff384beff2e98af8a452d6a089015a639b502e123d48979}"
