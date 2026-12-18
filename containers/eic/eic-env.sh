#!/bin/sh

## Sourced into the user's shell: use _eic_-prefixed names and unset them, so that
## user variables such as $i, $container (set by Podman) or $version survive.
for _eic_profile in /etc/profile.d/*.sh; do
  if [ -r "$_eic_profile" ]; then
    # shellcheck source=/dev/null  # sourced at runtime, not resolvable statically
    . "$_eic_profile"
  fi
done
unset _eic_profile

## default PS1 preamble in case we can't find better info
## note: must match the name used below; PS1 is built from ${ps1_preamble}
ps1_preamble='eic-shell> '
## try to guess who we are
## note: we use sigils for the following cases, based on the version string that
## scripts/build-eic.sh writes (GitLab: <export tag>-<build type>-<sha>, GitHub
## Actions: github-<build type>-<sha>, local: local-<build type>-<sha>):
## - (?) for unstable (PR/MR), GitHub Actions and local builds (jug_xl?> )
## - no sigil for nightly builds   (jug_xl> )
## - (*) for master builds         (jug_xl*> )
## - (+) for stable (versioned, X.Y[.Z]-...) (jug_xl+> )
if [ -f /etc/jug_info ]; then
  _eic_container=$(grep -e 'jug_' /etc/jug_info | tail -n 1 | awk '{print($2);}')
  _eic_container=${_eic_container%:}    ## jug_xl
  _eic_version=$(grep -e 'jug_' /etc/jug_info | tail -n 1 | awk '{print($3);}')
  if [ -n "${_eic_container}" ]; then
    case "${_eic_version}" in
      *unstable*|github-*|local-*) sigil="?" ;;
      *nightly*)  sigil="" ;;
      master-*|*testing*) sigil="*" ;;
      [0-9]*) sigil="+" ;;
      *) sigil="?" ;;     ## e.g. external triggers (eicrecon-<sha>-default-...)
    esac
    ps1_preamble="${_eic_container}${sigil}> "
    export PS1_SIGIL=${sigil}
    unset sigil
  fi
  unset _eic_version _eic_container
fi
export PS1=${ps1_preamble}'\[\033[01;32m\]\u@\h\[\033[00m\]:\[\033[01;34m\]\w\[\033[00m\]\$ '
export LS_COLORS='rs=0:di=01;34:ln=01;36:mh=00:pi=40;33'
unset ps1_preamble

## unset CURL_CA_BUNDLE and SSL_CERT_FILE if not accessible
## inside container: this addresses certain HPC systems where
## CURL_CA_BUNDLE and SSL_CERT_FILE are customized to point
## to paths that do not exist inside this container
if [ ! -r "${CURL_CA_BUNDLE:-/}" ]; then
  unset CURL_CA_BUNDLE
fi
if [ ! -r "${SSL_CERT_FILE:-/}" ]; then
  unset SSL_CERT_FILE
fi

## set CLING_STANDARD_PCH and CPPYY_API_PATH to `none` for cppyy
export CLING_STANDARD_PCH='none'
export CPPYY_API_PATH='none'

## redefine ls and less as functions, as this is something we
## can import into our plain bash --norc --noprofile session
## (aliases cannot be transferred to a child shell)
ls () {
  /bin/ls --color=auto "$@"
}
less () {
  /usr/bin/less -R "$@"
}
grep () {
  /bin/grep --color=auto "$@"
}
## only export the functions for bash, as this does not work
## in all shells and we only care about bash here. Note that
## the singularity startup runs in plain sh which requires the
## if statement
if [ -n "${BASH_VERSION:-}" ]; then
  # `export -f` is a bashism and undefined in POSIX sh, which is exactly why
  # it is guarded by the test above.  shellcheck judges the whole file by its
  # #!/bin/sh shebang and cannot see that guard, so silence SC3045 here only.
  # shellcheck disable=SC3045
  export -f ls
  # shellcheck disable=SC3045
  export -f less
  # shellcheck disable=SC3045
  export -f grep
fi
