#!/bin/bash
## Delete image tags from the eicweb container registry that are no longer needed:
## - unstable-mr-<N>[-nightly]: pull request N of GITHUB_PR_REPOSITORY is not open
## - pipeline-<id>[-...]:       pipeline <id> finished more than MIN_AGE_HOURS ago
## Spack buildcache (spack-*) and layer cache (buildcache) repositories are skipped.
##
## Deletes only with DRY_RUN=0; otherwise prints what it would delete.
##
## Environment:
##   CI_API_V4_URL, CI_PROJECT_ID   GitLab API and project (default: eicweb, 290)
##   CI_PIPELINE_ID                 current pipeline, never cleaned
##   REG_CLEANUP_TOKEN              GitLab token allowed to delete registry tags
##   GITHUB_PR_REPOSITORY           GitHub repository of the PRs (default: eic/containers)
##   GITHUB_REPO_STATUS_TOKEN       optional GitHub token, to avoid anonymous rate limits
##   MIN_AGE_HOURS                  default 24
##   DRY_RUN                        default 1
set -euo pipefail

api="${CI_API_V4_URL:-https://eicweb.phy.anl.gov/api/v4}/projects/${CI_PROJECT_ID:-290}"
gh_repo="${GITHUB_PR_REPOSITORY:-eic/containers}"
min_age=$(( ${MIN_AGE_HOURS:-24} * 3600 ))
dry_run="${DRY_RUN:-1}"
now=$(date +%s)

gitlab_get() {
  curl --silent --show-error --fail --location \
    ${REG_CLEANUP_TOKEN:+--header "PRIVATE-TOKEN: ${REG_CLEANUP_TOKEN}"} "$1"
}
github_get() {
  curl --silent --show-error --fail --location \
    --header "Accept: application/vnd.github+json" \
    ${GITHUB_REPO_STATUS_TOKEN:+--header "Authorization: token ${GITHUB_REPO_STATUS_TOKEN}"} "$1"
}

## Open pull requests; abort rather than treat every PR as closed if this fails.
declare -A open_pr=()
page=1
while :; do
  batch=$(github_get "https://api.github.com/repos/${gh_repo}/pulls?state=open&per_page=100&page=${page}" | jq -r '.[].number')
  [ -z "${batch}" ] && break
  for n in ${batch}; do open_pr[${n}]=1; done
  page=$((page + 1))
done
echo "Open pull requests of ${gh_repo}: ${!open_pr[*]}"

## Pipeline status, looked up once per pipeline: sets verdict to "delete" or "keep".
## (Not called in a subshell, so that the cache persists.)
declare -A pipeline_verdict=()
pipeline_state() {
  local id=$1 json status finished
  if [ -z "${pipeline_verdict[${id}]:-}" ]; then
    pipeline_verdict[${id}]=keep
    if [ "${id}" != "${CI_PIPELINE_ID:-}" ] && json=$(gitlab_get "${api}/pipelines/${id}"); then
      status=$(jq -r '.status' <<< "${json}")
      finished=$(jq -r '.finished_at // .updated_at // empty' <<< "${json}")
      case "${status}" in
        success|failed|canceled|skipped)
          if [ -n "${finished}" ] && [ $(( now - $(date -d "${finished}" +%s) )) -gt "${min_age}" ]; then
            pipeline_verdict[${id}]=delete
          fi ;;
      esac
    fi
  fi
  verdict="${pipeline_verdict[${id}]}"
}

deleted=0
while read -r repo_id repo_name; do
  case "${repo_name}" in spack-*|buildcache) continue ;; esac
  ## List all tags before deleting any, so that deletions do not shift the pages.
  tags=""
  page=1
  while :; do
    batch=$(gitlab_get "${api}/registry/repositories/${repo_id}/tags?per_page=100&page=${page}" | jq -r '.[].name')
    [ -z "${batch}" ] && break
    tags+="${batch}"$'\n'
    page=$((page + 1))
  done
  for tag in ${tags}; do
    reason=""
    if [[ "${tag}" =~ ^unstable-mr-([0-9]+)(-nightly)?$ ]]; then
      [ -z "${open_pr[${BASH_REMATCH[1]}]:-}" ] && reason="pull request ${BASH_REMATCH[1]} is not open"
    elif [[ "${tag}" =~ ^pipeline-([0-9]+)(-.*)?$ ]]; then
      pipeline="${BASH_REMATCH[1]}"
      pipeline_state "${pipeline}"
      [ "${verdict}" = delete ] && reason="pipeline ${pipeline} finished"
    fi
    [ -z "${reason}" ] && continue
    if [ "${dry_run}" = "0" ]; then
      echo "Deleting ${repo_name}:${tag} (${reason})"
      curl --silent --show-error --fail --request DELETE \
        --header "PRIVATE-TOKEN: ${REG_CLEANUP_TOKEN}" \
        "${api}/registry/repositories/${repo_id}/tags/${tag}" \
        || echo "  failed to delete ${repo_name}:${tag}" >&2
    else
      echo "Would delete ${repo_name}:${tag} (${reason})"
    fi
    deleted=$((deleted + 1))
  done
done < <(gitlab_get "${api}/registry/repositories?per_page=100" | jq -r '.[] | "\(.id) \(.name)"')

echo "${deleted} tag(s) $([ "${dry_run}" = "0" ] && echo deleted || echo "would be deleted (dry run)")"
