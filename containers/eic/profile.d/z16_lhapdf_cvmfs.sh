#!/bin/sh

## The image has only a few LHAPDF sets (lhapdfsets in
## spack-environment/packages.yaml). Sets that are not installed are looked up
## in the collection on cvmfs, where it is mounted.
LHAPDF_CVMFS=/cvmfs/sft.cern.ch/lcg/external/lhapdfsets/current
case ":${LHAPDF_DATA_PATH}:" in
  *":${LHAPDF_CVMFS}:"*) ;;
  *) export LHAPDF_DATA_PATH="${LHAPDF_DATA_PATH:+${LHAPDF_DATA_PATH}:}${LHAPDF_CVMFS}" ;;
esac
unset LHAPDF_CVMFS
