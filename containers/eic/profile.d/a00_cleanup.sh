#!/bin/bash

## Force environment to be clean
case "$(uname -m)" in
  aarch64) _eic_multiarch=aarch64-linux-gnu ;;
  *)       _eic_multiarch=x86_64-linux-gnu ;;
esac
export LD_LIBRARY_PATH="/lib/${_eic_multiarch}:/usr/local/lib64:/usr/local/lib"
unset _eic_multiarch
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin

## One unconditional unset: unlike `[ -n "$X" ] && unset X` it ends with status 0
## (callers may use `set -e`) and does not read unset variables (`set -u`).
unset CC CXX JUPYTER_CONFIG_DIR JUPYTER_PATH CLING_STANDARD_PCH USER_PATH \
  SHLIB_PATH LIBPATH CMAKE_PREFIX_PATH SOFTWARE_HOME ROOTSYS
# When starting in a (ana|mini)conda virtualenv, CMake prefers that python
unset CONDA_EXE CONDA_PREFIX CONDA_PYTHON_EXE
