#!/bin/sh

## The image has only a few LHAPDF sets (lhapdfsets in
## spack-environment/packages.yaml). The collection on cvmfs, where it is
## mounted, provides all others. It comes first because the lhapdf command reads
## pdfsets.index from the first entry only, and the installed sets have none.
LHAPDF_CVMFS=/cvmfs/sft.cern.ch/lcg/external/lhapdfsets/current
case ":${LHAPDF_DATA_PATH}:" in
  *":${LHAPDF_CVMFS}:"*) ;;
  *) export LHAPDF_DATA_PATH="${LHAPDF_CVMFS}${LHAPDF_DATA_PATH:+:${LHAPDF_DATA_PATH}}" ;;
esac
unset LHAPDF_CVMFS
