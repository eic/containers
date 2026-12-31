#!/bin/bash
# Build an EIC container image (eic_ci, eic_xl, eic_cuda, etc.).
#
# This script is used in GitLab CI, GitHub Actions, and for local builds.
# CI mode is detected via CI_REGISTRY (GitLab) or GITHUB_ACTIONS=true (GitHub Actions).
#
# Run `bash scripts/build-eic.sh --help` for usage, options, and CI-specific details.

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
cd "${REPO_DIR}"

print_help() {
  cat <<EOF
Build an EIC container image (eic_ci, eic_xl, eic_cuda, etc.).

Usage (local):
  bash scripts/build-eic.sh [options]

Usage (CI, called from .gitlab-ci.yml or build-push.yml with matrix variables in env):
  bash scripts/build-eic.sh

Options:
  --env ENV           Environment: ci, xl, cuda, dbg, jl, prod, cvmfs, tf, ...
                      (default: \$ENV or xl)
  --build-type TYPE   Comma-separated list of build types: default, nightly, or both
                      (default: \$BUILD_TYPE or default,nightly)
  --builder-image IMG Builder base image name (default: \$BUILDER_IMAGE or debian_stable_base)
  --runtime-image IMG Runtime base image name (default: \$RUNTIME_IMAGE or debian_stable_base)
  --target STAGE      Docker build target stage (default: \$BUILD_TARGET or final)
  --platform PLATFORM Build platform, e.g. linux/amd64 (default: \$PLATFORM or linux/amd64)
  --jobs N            Number of parallel Spack build jobs, passed as the JOBS build
                      secret so it does not affect layer caching
                      (default: \$JOBS or \$(getconf _NPROCESSORS_ONLN))
  --base-tag TAG      Tag of the locally built base image to use (default: local); if the image
                      is not found in the local Docker daemon, ghcr.io/eic/ is used with tag
                      'latest' as fallback (ignored in CI)
  --tag TAG           Local tag for the output image (default: local; ignored in CI)
  -h, --help          Show this help and exit

When multiple build types are given (e.g. "default,nightly"), both are built sequentially
in the same Docker session so that the shared base stages (default environment
concretization and installation) are only built once and reused from the local BuildKit
layer cache.

GitHub Actions mode (GITHUB_ACTIONS=true):
  Set GH_REGISTRY, GH_REGISTRY_USER, JOBS. The script derives the registry cache
  key it writes from the ref: the branch slug for protected refs
  (GITHUB_REF_PROTECTED=true), pr-<number> for pull requests, branch-<slug>
  otherwise. It also reads the cache of GITHUB_BASE_REF (PR target branch,
  empty on push events) or DEFAULT_BRANCH (repo default branch fallback).
  Writes each image digest to
  \${METADATA_FILE%.json}-<build_type>.json (default base: /tmp/build-metadata.json).
EOF
}

## Defaults (may be overridden by env vars set from CI matrix or command-line flags)
BUILD_IMAGE="${BUILD_IMAGE:-eic_}"
ENV="${ENV:-xl}"
BUILD_TYPE="${BUILD_TYPE:-default,nightly}"
BUILDER_IMAGE="${BUILDER_IMAGE:-debian_stable_base}"
RUNTIME_IMAGE="${RUNTIME_IMAGE:-debian_stable_base}"
BUILD_TARGET="${BUILD_TARGET:-final}"
PLATFORM="${PLATFORM:-linux/amd64}"
JOBS="${JOBS:-$(getconf _NPROCESSORS_ONLN)}"
LOCAL_TAG="${LOCAL_TAG:-local}"
LOCAL_BASE_TAG="${LOCAL_BASE_TAG:-local}"
METADATA_FILE="${METADATA_FILE:-/tmp/build-metadata.json}"

while [[ $# -gt 0 ]]; do
  case "$1" in
    -h|--help)      print_help; exit 0 ;;
    --env)           ENV="$2";           shift 2 ;;
    --build-type)    BUILD_TYPE="$2";    shift 2 ;;
    --builder-image) BUILDER_IMAGE="$2"; shift 2 ;;
    --runtime-image) RUNTIME_IMAGE="$2"; shift 2 ;;
    --target)        BUILD_TARGET="$2";  shift 2 ;;
    --platform)      PLATFORM="$2";     shift 2 ;;
    --jobs)          JOBS="$2";         shift 2 ;;
    --base-tag)      LOCAL_BASE_TAG="$2"; shift 2 ;;
    --tag)           LOCAL_TAG="$2";    shift 2 ;;
    *) echo "Unknown argument: $1" >&2; echo "Try 'bash scripts/build-eic.sh --help' for usage." >&2; exit 1 ;;
  esac
done

## JOBS ends up as `spack -c config:build_jobs:${JOBS}` in containers/eic/Dockerfile,
## so only accept a positive integer (no empty value, whitespace or extra arguments).
case "${JOBS}" in
  ''|*[!0-9]*|0*)
    echo "Invalid --jobs/JOBS value '${JOBS}': must be a positive integer." >&2
    exit 1 ;;
esac
## Exported for --secret type=env,id=JOBS below
export JOBS

## Source version files (only spack-packages version is needed for mirrors.yaml)
source "${REPO_DIR}/spack-packages.sh"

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

## Escape a string for safe use as a sed replacement (handles \, &, and | delimiter).
sed_escape() {
  printf '%s' "$1" | sed 's/[\\&|]/\\&/g'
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
  CI_COMMIT_SHA="${GITHUB_SHA:-}"
  INTERNAL_TAG="${INTERNAL_TAG:-pipeline-${GITHUB_RUN_ID}}"
else
  CI_MODE="local"
  CACHE_REF_SLUG="master"
fi

## Generate mirrors.yaml in a temp file; the trap ensures cleanup on exit.
## sed replacement values are escaped to handle special chars (\, &, |).
MIRRORS_YAML=$(mktemp "${TMPDIR:-/tmp}/mirrors-XXXXXX.yaml")
trap 'rm -f "${MIRRORS_YAML}"' EXIT INT TERM
if [ "${CI_MODE}" != "local" ]; then
  ## CI mode: expand CI_REGISTRY/CI_PROJECT_PATH variables in the template
  sed -e "s|\${CI_REGISTRY}|$(sed_escape "${CI_REGISTRY}")|g" \
      -e "s|\${CI_PROJECT_PATH}|$(sed_escape "${CI_PROJECT_PATH}")|g" \
      -e "s|\${SPACKPACKAGES_VERSION}|$(sed_escape "${SPACKPACKAGES_VERSION}")|g" \
      "${REPO_DIR}/mirrors.yaml.in" > "${MIRRORS_YAML}"
else
  ## Local mode: public-only mirrors (no credentials required)
  cat > "${MIRRORS_YAML}" <<EOF
mirrors:
  ghcr:
    url: oci://ghcr.io/eic/spack-${SPACKPACKAGES_VERSION}
    signed: false
  spack:
    url: https://binaries.spack.io/v1.0
    signed: false
EOF
fi

## Resolve SHAs (network calls — skipped if version is already a SHA)
echo "Resolving git SHAs..."
BENCHMARK_DET_SHA=$(sh "${REPO_DIR}/scripts/resolve_git_ref" eic/detector_benchmarks master)
BENCHMARK_PHY_SHA=$(sh "${REPO_DIR}/scripts/resolve_git_ref" eic/physics_benchmarks master)
BENCHMARK_GEN_SHA=$(sh "${REPO_DIR}/scripts/resolve_git_ref" eic/generator_benchmarks main)

## Compute per-ENV duplicate allowlist (independent of build type)
case "${ENV}" in
  xl|tf)
    SPACK_DUPLICATE_ALLOWLIST="epic|llvm|py-setuptools|py-urllib3|py-dask|py-dask-awkward|py-dask-histogram|py-distributed|py-requests" ;;
  *)
    SPACK_DUPLICATE_ALLOWLIST="epic|llvm|py-setuptools|py-urllib3" ;;
esac

## Normalize arch string for cache tag names while preserving platform variants
## Examples: linux/amd64 -> amd64, linux/amd64/v3 -> amd64_v3, linux/arm/v7 -> arm_v7
ARCH=$(echo "${PLATFORM}" | sed 's|linux/||; s|/|_|g')

## Derive shared registry prefix (used for image push, caching, and DOCKER_REGISTRY build-arg)
CI_REGISTRY_PREFIX="${CI_REGISTRY}/${CI_PROJECT_PATH}"
IMAGE_REPO="${CI_REGISTRY_PREFIX}/${BUILD_IMAGE}${ENV}"

## Validate and split the build-type list
IFS=',' read -ra BUILD_TYPES <<< "${BUILD_TYPE}"
for _bt in "${BUILD_TYPES[@]}"; do
  _bt="${_bt#"${_bt%%[![:space:]]*}"}"; _bt="${_bt%"${_bt##*[![:space:]]}"}"  # trim whitespace
  case "${_bt}" in
    default|nightly) ;;
    *) echo "Unknown build type '${_bt}'; must be 'default' or 'nightly'." >&2; exit 1 ;;
  esac
done

## Enable xtrace and pipefail for the build loop
set -o xtrace -o pipefail

## Build each type sequentially; the shared base Docker stages (default env concretization
## and installation) are reused from BuildKit's layer cache after the first build.
for build_type in "${BUILD_TYPES[@]}"; do
  ## Trim whitespace from the build type
  build_type="${build_type#"${build_type%%[![:space:]]*}"}"; build_type="${build_type%"${build_type##*[![:space:]]}"}"

  ## Resolve optional version overrides (nightly always resolves; default only if version set)
  unset EDM4EIC_SHA EICRECON_SHA EPIC_SHA
  if [ "${build_type}" = "nightly" ]; then
    EDM4EIC_SHA=$(sh "${REPO_DIR}/scripts/resolve_git_ref" eic/EDM4eic "${EDM4EIC_VERSION:-main}")
    EICRECON_SHA=$(sh "${REPO_DIR}/scripts/resolve_git_ref" eic/EICrecon "${EICRECON_VERSION:-main}")
    EPIC_SHA=$(sh "${REPO_DIR}/scripts/resolve_git_ref" eic/epic "${EPIC_VERSION:-main}")
  else
    ## default build: only resolve if version is explicitly provided
    [ -n "${EDM4EIC_VERSION}" ]  && EDM4EIC_SHA=$(sh "${REPO_DIR}/scripts/resolve_git_ref" eic/EDM4eic  "${EDM4EIC_VERSION}")
    [ -n "${EICRECON_VERSION}" ] && EICRECON_SHA=$(sh "${REPO_DIR}/scripts/resolve_git_ref" eic/EICrecon "${EICRECON_VERSION}")
    [ -n "${EPIC_VERSION}" ]     && EPIC_SHA=$(sh "${REPO_DIR}/scripts/resolve_git_ref"     eic/epic     "${EPIC_VERSION}")
  fi

  ## Build the docker buildx command as an array for safe quoting
  build_cmd=(docker buildx build)
  # shellcheck disable=SC2206  # word splitting is intentional: BUILD_OPTIONS is a space-separated list
  build_cmd+=(${BUILD_OPTIONS})

  ## Output mode: push-by-digest in all CI modes; load locally
  if [ "${CI_MODE}" != "local" ]; then
    ## Push by digest; CI wrapper creates final tags via imagetools create.
    ## Always write a per-build-type metadata file so manifest jobs can identify it.
    build_cmd+=(--output "type=image,name=${IMAGE_REPO},push-by-digest=true,name-canonical=true,push=true")
    build_cmd+=(--metadata-file "${METADATA_FILE%.json}-${build_type}.json")
  else
    build_cmd+=(--load)
  fi

  ## Cache sources: only the CI system's own registry in CI (GitLab: eicweb; GitHub: ghcr.io),
  ## the public ghcr.io/eic caches for local builds.  GitLab does not import the ghcr.io caches
  ## written by GitHub Actions, so all cache records it can match come from eicweb builds.
  CACHE_KEY="${BUILD_IMAGE}${ENV}-${build_type}"
  BUILDCACHE_REPOS=()
  if [ "${CI_MODE}" = "local" ]; then
    BUILDCACHE_REPOS+=("ghcr.io/eic")
  else
    BUILDCACHE_REPOS+=("${CI_REGISTRY_PREFIX}")
  fi
  for REPO in "${BUILDCACHE_REPOS[@]}"; do
    build_cmd+=(--cache-from "type=registry,ref=${REPO}/buildcache:${CACHE_KEY}-${CACHE_REF_SLUG}-${ARCH}")
    build_cmd+=(--cache-from "type=registry,ref=${REPO}/buildcache:${CACHE_KEY}-${CI_DEFAULT_BRANCH_SLUG:-master}-${ARCH}")
  done

  ## Cache destination (CI only)
  if [ "${CI_MODE}" != "local" ]; then
    build_cmd+=(--cache-to "type=registry,ref=${CI_REGISTRY_PREFIX}/buildcache:${CACHE_KEY}-${CACHE_REF_SLUG}-${ARCH},mode=max")
  fi

  ## Image tag (local only; CI creates tags via imagetools create after build)
  if [ "${CI_MODE}" = "local" ]; then
    build_cmd+=(--tag "${BUILD_IMAGE}${ENV}:${LOCAL_TAG}-${build_type}")
  fi

  ## Dockerfile, target stage, and platform
  build_cmd+=(--file containers/eic/Dockerfile)
  [ -n "${BUILD_TARGET}" ] && build_cmd+=(--target "${BUILD_TARGET}")
  build_cmd+=(--platform "${PLATFORM}")

  ## Build arguments
  build_cmd+=(--build-arg "BENCHMARK_DET_SHA=${BENCHMARK_DET_SHA}")
  build_cmd+=(--build-arg "BENCHMARK_PHY_SHA=${BENCHMARK_PHY_SHA}")
  build_cmd+=(--build-arg "BENCHMARK_GEN_SHA=${BENCHMARK_GEN_SHA}")

  if [ "${CI_MODE}" != "local" ]; then
    build_cmd+=(--build-arg "DOCKER_REGISTRY=${CI_REGISTRY_PREFIX}/")
    build_cmd+=(--build-arg "INTERNAL_TAG=${INTERNAL_TAG}")
    build_cmd+=(--build-arg "CI_COMMIT_SHA=${CI_COMMIT_SHA}")
  else
    ## Auto-detect: use locally built base images if available, otherwise pull from ghcr.io/eic/.
    ## Both BUILDER_IMAGE and RUNTIME_IMAGE must exist locally to avoid a mixed local/remote build.
    if docker image inspect "${BUILDER_IMAGE}:${LOCAL_BASE_TAG}" >/dev/null 2>&1 \
       && docker image inspect "${RUNTIME_IMAGE}:${LOCAL_BASE_TAG}" >/dev/null 2>&1; then
      echo "Using local base images: ${BUILDER_IMAGE}:${LOCAL_BASE_TAG}, ${RUNTIME_IMAGE}:${LOCAL_BASE_TAG}"
      build_cmd+=(--build-arg "DOCKER_REGISTRY=")
      build_cmd+=(--build-arg "INTERNAL_TAG=${LOCAL_BASE_TAG}")
    else
      echo "Local base images not found (${BUILDER_IMAGE}:${LOCAL_BASE_TAG} and/or ${RUNTIME_IMAGE}:${LOCAL_BASE_TAG}); pulling from ghcr.io/eic/:latest"
      build_cmd+=(--build-arg "DOCKER_REGISTRY=ghcr.io/eic/")
      build_cmd+=(--build-arg "INTERNAL_TAG=latest")
    fi
  fi
  ## EIC_CONTAINER_VERSION format is intentionally different per CI system
  if [ "${CI_MODE}" = "gitlab" ]; then
    build_cmd+=(--build-arg "EIC_CONTAINER_VERSION=${EXPORT_TAG}-${build_type}-$(git rev-parse HEAD)")
  elif [ "${CI_MODE}" = "github" ]; then
    build_cmd+=(--build-arg "EIC_CONTAINER_VERSION=github-${build_type}-${CI_COMMIT_SHA:-$(git rev-parse HEAD 2>/dev/null || echo unknown)}")
  else
    build_cmd+=(--build-arg "EIC_CONTAINER_VERSION=local-${build_type}-$(git rev-parse HEAD 2>/dev/null || echo unknown)")
  fi

  build_cmd+=(--build-arg "BUILDER_IMAGE=${BUILDER_IMAGE}")
  build_cmd+=(--build-arg "RUNTIME_IMAGE=${RUNTIME_IMAGE}")
  build_cmd+=(--build-arg "ENV=${ENV}")
  build_cmd+=(--build-arg "SPACK_DUPLICATE_ALLOWLIST=${SPACK_DUPLICATE_ALLOWLIST}")

  ## Optional version overrides
  [ -n "${EDM4EIC_SHA}" ]  && build_cmd+=(--build-arg "EDM4EIC_SHA=${EDM4EIC_SHA}")
  [ -n "${EICRECON_SHA}" ] && build_cmd+=(--build-arg "EICRECON_SHA=${EICRECON_SHA}")
  [ -n "${EPIC_SHA}" ]     && build_cmd+=(--build-arg "EPIC_SHA=${EPIC_SHA}")

  ## Additional build contexts
  build_cmd+=(--build-context "spack-environment=spack-environment")

  ## Secrets (JOBS is a secret, not a build arg, so it does not enter cache keys)
  build_cmd+=(--secret "id=mirrors,src=${MIRRORS_YAML}")
  build_cmd+=(--secret "type=env,id=JOBS,env=JOBS")
  if [ "${CI_MODE}" != "local" ]; then
    if [ -n "${CI_REGISTRY_USER}" ] && [ -n "${CI_REGISTRY_PASSWORD}" ]; then
      build_cmd+=(--secret "type=env,id=CI_REGISTRY_USER,env=CI_REGISTRY_USER")
      build_cmd+=(--secret "type=env,id=CI_REGISTRY_PASSWORD,env=CI_REGISTRY_PASSWORD")
    fi
    if [ -n "${GITHUB_REGISTRY_USER}" ] && [ -n "${GITHUB_REGISTRY_TOKEN}" ]; then
      build_cmd+=(--secret "type=env,id=GITHUB_REGISTRY_USER,env=GITHUB_REGISTRY_USER")
      build_cmd+=(--secret "type=env,id=GITHUB_REGISTRY_TOKEN,env=GITHUB_REGISTRY_TOKEN")
    fi
  fi

  ## Suppress provenance attestation (matches CI behaviour)
  build_cmd+=(--provenance false)

  ## Build context
  build_cmd+=(containers/eic)

  ## Execute
  "${build_cmd[@]}" 2>&1 | tee "build-${build_type}.log"
  build_rc=${PIPESTATUS[0]}
  if [ "${build_rc}" -ne 0 ]; then
    exit "${build_rc}"
  fi

  ## Tag with architecture-specific tag for parallel benchmark execution
  ## (GitHub Actions only, where capybara-cross-arch.yml pulls it, and only for final
  ## stage builds that produce runnable images). Not on GitLab CI: nothing there uses
  ## it, and imagetools create wraps it in a one-entry OCI index (no --prefer-index=false),
  ## for which the GitLab registry reports no created_at or size, so cleanup policies
  ## never expire it.
  if [ "${CI_MODE}" = "github" ] && [ "${BUILD_TARGET}" = "final" ]; then
    metadata_file="${METADATA_FILE%.json}-${build_type}.json"
    if [ -f "${metadata_file}" ]; then
      DIGEST=$(jq -r '."containerimage.digest" // empty' "${metadata_file}")
      if [ -n "${DIGEST}" ] && [ "${DIGEST}" != "null" ]; then
        ARCH_TAG="${IMAGE_REPO}:${INTERNAL_TAG}-${build_type}-${ARCH}"
        echo "Creating architecture-specific tag: ${ARCH_TAG}"
        docker buildx imagetools create --tag "${ARCH_TAG}" "${IMAGE_REPO}@${DIGEST}"
      fi
    else
      echo "Warning: metadata file not found: ${metadata_file}; skipping arch-specific tag" >&2
    fi
  fi
done
