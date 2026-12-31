#!/bin/bash
# Build the EIC base container image (debian_stable_base, cuda_devel, or cuda_runtime).
#
# This script is used in GitLab CI, GitHub Actions, and for local builds.
# CI mode is detected via CI_REGISTRY (GitLab) or GITHUB_ACTIONS=true (GitHub Actions).
#
# Run `bash scripts/build-base.sh --help` for usage, options, and CI-specific details.

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
cd "${REPO_DIR}"

print_help() {
  cat <<EOF
Build the EIC base container image (debian_stable_base, cuda_devel, or cuda_runtime).

Usage (local):
  bash scripts/build-base.sh [options]

Usage (CI, called from .gitlab-ci.yml or build-push.yml with matrix variables in env):
  bash scripts/build-base.sh

Options:
  --image IMAGE       Image to build: debian_stable_base, cuda_devel, cuda_runtime
                      (default: \$BUILD_IMAGE or debian_stable_base)
  --base-image IMAGE  Upstream base image (default: derived from --image)
  --platform PLATFORM Build platform, e.g. linux/amd64, linux/arm64
                      (default: \$PLATFORM or linux/amd64)
  --jobs N            Accepted for compatibility; no effect, since the base image
                      does not build Spack packages (see build-eic.sh --jobs)
  --tag TAG           Local tag for the image (default: local; ignored in CI)
  -h, --help          Show this help and exit

GitHub Actions mode (GITHUB_ACTIONS=true):
  Set GH_REGISTRY, GH_REGISTRY_USER. The script derives the registry cache
  key it writes from the ref: the branch slug for protected refs
  (GITHUB_REF_PROTECTED=true), pr-<number> for pull requests, branch-<slug>
  otherwise. It also reads the cache of GITHUB_BASE_REF (PR target branch,
  empty on push events) or DEFAULT_BRANCH (repo default branch fallback).
  Writes the image digest to METADATA_FILE (default: /tmp/build-metadata.json).
EOF
}

## Defaults (may be overridden by env vars set from CI matrix or command-line flags)
BUILD_IMAGE="${BUILD_IMAGE:-debian_stable_base}"
BASE_IMAGE="${BASE_IMAGE:-}"
PLATFORM="${PLATFORM:-linux/amd64}"
LOCAL_TAG="${LOCAL_TAG:-local}"
METADATA_FILE="${METADATA_FILE:-/tmp/build-metadata.json}"

while [[ $# -gt 0 ]]; do
  case "$1" in
    -h|--help)    print_help; exit 0 ;;
    --image)     BUILD_IMAGE="$2";   shift 2 ;;
    --base-image) BASE_IMAGE="$2";   shift 2 ;;
    --platform)  PLATFORM="$2";     shift 2 ;;
    --jobs)      shift 2 ;;  # accepted for compatibility; no effect
    --tag)       LOCAL_TAG="$2";    shift 2 ;;
    *) echo "Unknown argument: $1" >&2; echo "Try 'bash scripts/build-base.sh --help' for usage." >&2; exit 1 ;;
  esac
done

## Source version files
source "${REPO_DIR}/spack.sh"
source "${REPO_DIR}/spack-packages.sh"
source "${REPO_DIR}/key4hep-spack.sh"
source "${REPO_DIR}/eic-spack.sh"
## DEBIAN_VERSION (used when building debian_stable_base)
source "${REPO_DIR}/debian.sh"
## CUDA_VERSION and CUDA_OS (used when building cuda_devel or cuda_runtime)
source "${REPO_DIR}/cuda.sh"

## Convert an arbitrary git ref/branch name to a valid OCI tag component.
## Mirrors GitLab's CI_COMMIT_REF_SLUG: lowercase, non-alnum runs → '-',
## strip leading/trailing '-', truncate to 63 chars.
slugify() {
  echo "$1" | tr '[:upper:]' '[:lower:]' | sed -E 's/[^a-z0-9]+/-/g; s/^-+//; s/-+$//' | cut -c1-63
}

## Registry cache namespace for this build (the {ref} part of the cache tag).
## Protected refs keep the plain slug of their name (master, vX.Y-stable, ...).
## Everything else gets a prefix that no such slug has, so that a pull request
## or branch whose name slugifies to the same string (MASTER, master_, ...)
## cannot write to the cache of a protected ref.  The cache of the default or
## PR target branch is still read (CI_DEFAULT_BRANCH_SLUG), never written.
##   $1: "true" if the ref is protected
##   $2: slug of the ref name
##   $3: pull request number (may be empty)
##   $4: prefix for pull requests ("pr" or "mr")
cache_ref_slug() {
  if [ "$1" = "true" ]; then
    echo "$2"
  else
    case "$3" in
      ''|*[!0-9]*) echo "branch-$2" ;;
      *)           echo "$4-$3" ;;
    esac
  fi
}

## Detect CI mode and normalise environment variables
if [ -n "${CI_REGISTRY}" ]; then
  ## GitLab CI — all CI_* variables are already set by the runner
  CI_MODE="gitlab"
  ## Pull requests of this repository arrive as trigger pipelines on the mirrored
  ## branch, with GITHUB_PR set by mirror.yaml; merge requests made on GitLab
  ## itself have CI_MERGE_REQUEST_IID.
  if [ "${GITHUB_REPOSITORY:-}" = "eic/containers" ] && [ -n "${GITHUB_PR:-}" ]; then
    CACHE_REF_SLUG="$(cache_ref_slug "${CI_COMMIT_REF_PROTECTED:-false}" "${CI_COMMIT_REF_SLUG}" "${GITHUB_PR}" pr)"
  else
    CACHE_REF_SLUG="$(cache_ref_slug "${CI_COMMIT_REF_PROTECTED:-false}" "${CI_COMMIT_REF_SLUG}" "${CI_MERGE_REQUEST_IID:-}" mr)"
  fi
elif [ "${GITHUB_ACTIONS}" = "true" ]; then
  ## GitHub Actions — map GitHub variables to the names used below.
  ## GITHUB_HEAD_REF is the PR source branch, GITHUB_REF_NAME the branch of
  ## push/schedule events. GITHUB_BASE_REF is the PR target branch (empty on push
  ## events). DEFAULT_BRANCH should be supplied by the workflow so cache keys
  ## remain stable when GITHUB_BASE_REF is empty.
  CI_MODE="github"
  CI_REGISTRY="${GH_REGISTRY}"
  CI_PROJECT_PATH="${GH_REGISTRY_USER}"
  CI_COMMIT_REF_SLUG="$(slugify "${GITHUB_HEAD_REF:-${GITHUB_REF_NAME:-master}}")"
  CI_DEFAULT_BRANCH_SLUG="$(slugify "${GITHUB_BASE_REF:-${DEFAULT_BRANCH:-master}}")"
  ## Pull request runs have GITHUB_REF=refs/pull/<number>/merge, which is never
  ## protected; the number keeps the cache stable across updates of the PR.
  GITHUB_PR_NUMBER=""
  case "${GITHUB_REF:-}" in
    refs/pull/*/merge) GITHUB_PR_NUMBER="${GITHUB_REF#refs/pull/}"; GITHUB_PR_NUMBER="${GITHUB_PR_NUMBER%/merge}" ;;
  esac
  CACHE_REF_SLUG="$(cache_ref_slug "${GITHUB_REF_PROTECTED:-false}" "${CI_COMMIT_REF_SLUG}" "${GITHUB_PR_NUMBER}" pr)"
  INTERNAL_TAG="${INTERNAL_TAG:-pipeline-${GITHUB_RUN_ID}}"
else
  CI_MODE="local"
  CACHE_REF_SLUG="master"
fi

## Derive BASE_IMAGE from BUILD_IMAGE if not provided
if [ -z "${BASE_IMAGE}" ]; then
  case "${BUILD_IMAGE}" in
    debian_stable_base) BASE_IMAGE="debian:${DEBIAN_VERSION}-slim" ;;
    cuda_devel)         BASE_IMAGE="nvidia/cuda:${CUDA_VERSION}-devel-${CUDA_OS}" ;;
    cuda_runtime)       BASE_IMAGE="nvidia/cuda:${CUDA_VERSION}-runtime-${CUDA_OS}" ;;
    *) echo "Unknown BUILD_IMAGE '${BUILD_IMAGE}'; please specify --base-image" >&2; exit 1 ;;
  esac
fi

## Resolve SHAs (network calls — skipped if version is already a SHA)
echo "Resolving git SHAs..."
SPACK_SHA=$(sh "${REPO_DIR}/scripts/resolve_git_ref" "${SPACK_ORGREPO}" "${SPACK_VERSION}")
SPACKPACKAGES_SHA=$(sh "${REPO_DIR}/scripts/resolve_git_ref" "${SPACKPACKAGES_ORGREPO}" "${SPACKPACKAGES_VERSION}")
KEY4HEPSPACK_SHA=$(sh "${REPO_DIR}/scripts/resolve_git_ref" "${KEY4HEPSPACK_ORGREPO}" "${KEY4HEPSPACK_VERSION}")
EICSPACK_SHA=$(sh "${REPO_DIR}/scripts/resolve_git_ref" "${EICSPACK_ORGREPO}" "${EICSPACK_VERSION}")

## Normalize arch string for cache tag names while preserving platform variants
## Examples: linux/amd64 -> amd64, linux/amd64/v3 -> amd64_v3, linux/arm/v7 -> arm_v7
ARCH=$(echo "${PLATFORM}" | sed 's|^linux/||; s|/|_|g')

## Build the docker buildx command as an array for safe quoting
build_cmd=(docker buildx build)
# shellcheck disable=SC2206  # word splitting is intentional: BUILD_OPTIONS is a space-separated list
build_cmd+=(${BUILD_OPTIONS})

## Derive shared registry prefix (used for image push, caching, and DOCKER_REGISTRY build-arg)
CI_REGISTRY_PREFIX="${CI_REGISTRY}/${CI_PROJECT_PATH}"
IMAGE_REPO="${CI_REGISTRY_PREFIX}/${BUILD_IMAGE}"

## Output mode: push-by-digest in all CI modes; load locally
if [ "${CI_MODE}" != "local" ]; then
  ## Push by digest; CI wrapper creates final tags via imagetools create
  build_cmd+=(--output "type=image,name=${IMAGE_REPO},push-by-digest=true,name-canonical=true,push=true")
  build_cmd+=(--metadata-file "${METADATA_FILE}")
else
  build_cmd+=(--load)
fi

## Cache sources: only the CI system's own registry in CI (GitLab: eicweb; GitHub: ghcr.io),
## the public ghcr.io/eic caches for local builds.  GitLab does not import the ghcr.io caches
## written by GitHub Actions, so all cache records it can match come from eicweb builds.
BUILDCACHE_REPOS=()
if [ "${CI_MODE}" = "local" ]; then
  BUILDCACHE_REPOS+=("ghcr.io/eic")
else
  BUILDCACHE_REPOS+=("${CI_REGISTRY_PREFIX}")
fi
for REPO in "${BUILDCACHE_REPOS[@]}"; do
  build_cmd+=(--cache-from "type=registry,ref=${REPO}/buildcache:${BUILD_IMAGE}-${CACHE_REF_SLUG}-${ARCH}")
  build_cmd+=(--cache-from "type=registry,ref=${REPO}/buildcache:${BUILD_IMAGE}-${CI_DEFAULT_BRANCH_SLUG:-master}-${ARCH}")
done

## Cache destination (CI only)
if [ "${CI_MODE}" != "local" ]; then
  build_cmd+=(--cache-to "type=registry,ref=${CI_REGISTRY_PREFIX}/buildcache:${BUILD_IMAGE}-${CACHE_REF_SLUG}-${ARCH},mode=max")
fi

## Image tag (local only; CI creates tags via imagetools create after build)
if [ "${CI_MODE}" = "local" ]; then
  build_cmd+=(--tag "${BUILD_IMAGE}:${LOCAL_TAG}")
fi

## Dockerfile and platform
build_cmd+=(--file containers/debian/Dockerfile)
build_cmd+=(--platform "${PLATFORM}")

## Build arguments
build_cmd+=(--build-arg "BASE_IMAGE=${BASE_IMAGE}")
build_cmd+=(--build-arg "BUILD_IMAGE=${BUILD_IMAGE}")
case "${BUILD_IMAGE}" in
  cuda*)
    build_cmd+=(--build-arg "NVIDIA_VISIBLE_DEVICES=all")
    build_cmd+=(--build-arg "NVIDIA_DRIVER_CAPABILITIES=all")
    ;;
esac
build_cmd+=(--build-arg "SPACK_ORGREPO=${SPACK_ORGREPO}")
build_cmd+=(--build-arg "SPACK_VERSION=${SPACK_VERSION}")
build_cmd+=(--build-arg "SPACK_SHA=${SPACK_SHA}")
build_cmd+=(--build-arg "SPACK_CHERRYPICKS=${SPACK_CHERRYPICKS}")
build_cmd+=(--build-arg "SPACK_CHERRYPICKS_FILES=${SPACK_CHERRYPICKS_FILES}")
build_cmd+=(--build-arg "SPACKPACKAGES_ORGREPO=${SPACKPACKAGES_ORGREPO}")
build_cmd+=(--build-arg "SPACKPACKAGES_VERSION=${SPACKPACKAGES_VERSION}")
build_cmd+=(--build-arg "SPACKPACKAGES_SHA=${SPACKPACKAGES_SHA}")
build_cmd+=(--build-arg "SPACKPACKAGES_CHERRYPICKS=${SPACKPACKAGES_CHERRYPICKS}")
build_cmd+=(--build-arg "SPACKPACKAGES_CHERRYPICKS_FILES=${SPACKPACKAGES_CHERRYPICKS_FILES}")
build_cmd+=(--build-arg "KEY4HEPSPACK_ORGREPO=${KEY4HEPSPACK_ORGREPO}")
build_cmd+=(--build-arg "KEY4HEPSPACK_VERSION=${KEY4HEPSPACK_VERSION}")
build_cmd+=(--build-arg "KEY4HEPSPACK_SHA=${KEY4HEPSPACK_SHA}")
build_cmd+=(--build-arg "EICSPACK_ORGREPO=${EICSPACK_ORGREPO}")
build_cmd+=(--build-arg "EICSPACK_VERSION=${EICSPACK_VERSION}")
build_cmd+=(--build-arg "EICSPACK_SHA=${EICSPACK_SHA}")
build_cmd+=(--build-arg "BUILDWEEK=${BUILDWEEK:-0}")

## Suppress provenance attestation (matches CI behaviour)
build_cmd+=(--provenance false)

## Build context
build_cmd+=(containers/debian)

## Execute
set -o xtrace -o pipefail
"${build_cmd[@]}" 2>&1 | tee build.log
