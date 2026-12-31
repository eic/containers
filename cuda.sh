# shellcheck shell=bash
# shellcheck disable=SC2034  # Variables are used by scripts that source this file
## CUDA toolkit version and OS of the nvidia/cuda base images, i.e.
## nvidia/cuda:${CUDA_VERSION}-{devel,runtime}-${CUDA_OS}
##
## Single source of truth: scripts/build-base.sh sources this file to derive
## BASE_IMAGE for cuda_devel and cuda_runtime, in GitHub Actions, GitLab CI and
## local builds alike. Values already set in the environment take precedence.
CUDA_VERSION="${CUDA_VERSION:-13.3.1}"
CUDA_OS="${CUDA_OS:-ubuntu24.04}"

## Digests of the multi-platform indexes of
## nvidia/cuda:${CUDA_PINNED_VERSION}-{devel,runtime}-${CUDA_PINNED_OS}.
## scripts/build-base.sh appends them to the image references while CUDA_VERSION
## and CUDA_OS are the pinned ones; any other combination is built unpinned,
## with a warning. When changing the version or OS above, update these too:
##   docker buildx imagetools inspect nvidia/cuda:13.3.1-devel-ubuntu24.04 --format '{{json .Manifest.Digest}}'
CUDA_PINNED_VERSION="13.3.1"
CUDA_PINNED_OS="ubuntu24.04"
CUDA_DEVEL_DIGEST="${CUDA_DEVEL_DIGEST:-sha256:4ff859525f99de5782aa73607ce24219b07dddd48d12b97c1c301d7e1cfb0a87}"
CUDA_RUNTIME_DIGEST="${CUDA_RUNTIME_DIGEST:-sha256:63da350831208559df18c7b8f3e0d5d1c984eaa815cdde690aacd6606cd0cb11}"
