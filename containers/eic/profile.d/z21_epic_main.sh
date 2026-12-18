#!/bin/bash
# This script auto-loads epic-main configuration iff:
# - no $DETECTOR_PATH or $DETECTOR_CONFIG is set
# - /etc/jug_info contains a line with jug_.*
# - /etc/jug_info contains version info: 25.08.0-stable-*
# - /opt/detector/epic-${version}/bin/thisepic.sh exists
_eic_jug_info=/etc/jug_info
# A wrapper that blocks propagation of $@, $1, etc.
_sourceWithoutArgs() {
    local fileToSource="$1"
    shift
    # shellcheck source=/dev/null
    . "$fileToSource"
}
if test -z "${DETECTOR_PATH:-}" -a -z "${DETECTOR_CONFIG:-}" ; then
  if test -f "$_eic_jug_info" ; then
    _eic_version="main"
    _eic_container_version=$(sed -n 's/.*jug_.*: \(.*\)/\1/p' "$_eic_jug_info")
    if test -n "$_eic_container_version" ; then
      # Extract version using sed with basic regex (POSIX)
      _eic_extracted_version=$(echo "$_eic_container_version" | sed -n 's/^\([0-9]\{2\}\.[0-9]\{2\}\.[0-9]\{1,\}\)-stable-.*/\1/p')
      if test -n "$_eic_extracted_version" ; then
        _eic_version="$_eic_extracted_version"
      fi
    fi
    _eic_thisepic=/opt/detector/epic-${_eic_version}/bin/thisepic.sh
    if test -f "$_eic_thisepic" ; then
      _sourceWithoutArgs "$_eic_thisepic"
    fi
  fi
fi
## Sourced into the user's shell: leave no variables or functions behind.
unset _eic_jug_info _eic_version _eic_container_version _eic_extracted_version _eic_thisepic
unset -f _sourceWithoutArgs
