# shellcheck shell=bash
# shellcheck disable=SC2034  # Variables are used by scripts that source this file
## Spack organization and repository, e.g. spack/spack-packages
SPACKPACKAGES_ORGREPO="spack/spack-packages"

## Spack github version, e.g. v2025.07.0 or commit hash
## Note: nightly builds will use e.g. develop
## Note: when changing this, also make new buildcache public
## (default is only visible with internal authentication)
SPACKPACKAGES_VERSION="v2026.10.1"

## Space-separated list of spack-packages cherry-picks
read -r -d '' SPACKPACKAGES_CHERRYPICKS <<- \
--- || true
acac89d6bb7079412e711a50a3f06681132a2723
d4fb37cedfb7552a753bdc9c0c4792082f4b46e8
fa11df3be41f58bac19b73346422e06b103ee5b5
c322aa993ae106492bdb28333b56c5682a704027
9007ffd30a17fdb978b63fb55d7bca481031ca47
39191607781ae06888df8cc178f20cd762a0e806
cdde9c041f9c64ef893077a7637d3a297736d8dc
b3bdf0943883cbeba1f3c5babea834fd113007bc
8d5fa81819ae39f15ca044a0196431e2a26dce3f
98d17e1985a67eea97af58498bbad42642351d0c
a16a9da0b03b4050b9a938c6a5909ffc9add4081
ef2f12ccc380be69b8533ae69a8d5a625ca72675
540660f7c365ef3a568c7d6766da4992a211cfcb
f2cd288e571100d84cc162270b4a8655bfda512c
3559ba1cb267e9d8f184f668d107b2a4a0e56c06
e081be55c16fc1bfc6b058903c6e6a08ad8e33e0
7a947be73425bc15f0912725438900b833ffae08
71e1c15a2c0bbc0782543f7054db00c3683f8837
e1b25efbd1bd97ca796307e1e2c3aad3241f04f4
d6f26955c6bae50eb5788f6f0d6a607cde90ab1a
97a33be7f3b82d35fb6b29797a513d46a666a7f5
38779bd1610718ce8c47365921496c2e5ae9bc93
da07d94984c78b85bd16e3d40b6f1dccf2cba228
dddcae1cb27e10d63582831225e62dd8cac3e0fb
41f83fc382a5d1d462b3a41d1a5897ef38fa414e
8ac48a243e7bcfb5c419829f74e7147692ce7125
d72f591ebce1596ff20ae0cb89f3e3bf33a5a8e9
ef2f12ccc380be69b8533ae69a8d5a625ca72675
dd010209c68a17c6578b94bf23f306a9cf3055e0
7079243feddd7ae6dd9e8f7f68ee77588b6f250d
7b9e86c4b06845951ff2720787a83599f32667c2
b08d7ed9b678042098421bab7d7352c64291c9e4
---
## Optional hash table with comma-separated file list
## For these commits, the cherry-pick will be restricted to the listed files only.
## For all other commits, the cherry-pick will be applied without restriction (default).
read -r -d '' SPACKPACKAGES_CHERRYPICKS_FILES <<- \
--- || true
[8d5fa81819ae39f15ca044a0196431e2a26dce3f]=repos/spack_repo/builtin/packages/celeritas/package.py
[dd010209c68a17c6578b94bf23f306a9cf3055e0]=repos/spack_repo/builtin/packages/geant4_data/package.py
[b08d7ed9b678042098421bab7d7352c64291c9e4]=repos/spack_repo/builtin/packages/g4emlow/package.py,repos/spack_repo/builtin/packages/g4radioactivedecay/package.py,repos/spack_repo/builtin/packages/geant4/package.py,repos/spack_repo/builtin/packages/geant4_data/package.py
---
## Ref: https://github.com/spack/spack-packages/commit/[hash]
## [hash]: [description]
## acac89d6bb7079412e711a50a3f06681132a2723: cuda: append --allow-unsupported-compiler to CUDAFLAGS for dependent_spec
## d4fb37cedfb7552a753bdc9c0c4792082f4b46e8: py-tensorflow: add libclang variant
## fa11df3be41f58bac19b73346422e06b103ee5b5: vecgeom: new versions 2.1.1, 2.2; celeritas: vecgeom@1.2:1 for @:0.6
## c322aa993ae106492bdb28333b56c5682a704027: celeritas: depends_on covfie ~cuda, vecgeom ~cuda (context for celeritas 0.7)
## 9007ffd30a17fdb978b63fb55d7bca481031ca47: celeritas: new version 0.7
## 39191607781ae06888df8cc178f20cd762a0e806: g4adept: add v0.3.5, v0.4.1
## cdde9c041f9c64ef893077a7637d3a297736d8dc: acts: add v47.0.0 through v48.3.0
## b3bdf0943883cbeba1f3c5babea834fd113007bc: cli11: new version 2.72, restore precompiled to true, remove redundant install
## 8d5fa81819ae39f15ca044a0196431e2a26dce3f: celeritas: add new variants, refactor packages, patch rocm
## 98d17e1985a67eea97af58498bbad42642351d0c: celeritas: add C++23 support and CUDA version conflicts
## a16a9da0b03b4050b9a938c6a5909ffc9add4081: xrootd: allow cxxstd=23 for v6
## ef2f12ccc380be69b8533ae69a8d5a625ca72675: sherpa: add v3.0.4, v3.0.5; limit swig
## 540660f7c365ef3a568c7d6766da4992a211cfcb: sherpa: support cxxstd=23; require mpi +fortran; conflicts %flang
## f2cd288e571100d84cc162270b4a8655bfda512c: podio: Add v1.9
## 3559ba1cb267e9d8f184f668d107b2a4a0e56c06: osg-ca-certs: add v1.148.igtf.1.148
## e081be55c16fc1bfc6b058903c6e6a08ad8e33e0: kfparticle: new package
## 7a947be73425bc15f0912725438900b833ffae08: yasm: patch for CMake 4.0 support
## 71e1c15a2c0bbc0782543f7054db00c3683f8837: pcre: only build tests when requested
## e1b25efbd1bd97ca796307e1e2c3aad3241f04f4: pcre: pcre: patch to support CMake 4
## d6f26955c6bae50eb5788f6f0d6a607cde90ab1a: acts: use release archives with pre-generated code for 47.5+
## 97a33be7f3b82d35fb6b29797a513d46a666a7f5: acts: add v48.4.0
## 38779bd1610718ce8c47365921496c2e5ae9bc93: acts: add v48.5.0
## da07d94984c78b85bd16e3d40b6f1dccf2cba228: rivet: add 4.1.3, 4.1.5
## dddcae1cb27e10d63582831225e62dd8cac3e0fb: py-uproot: add 5.7.8
## 41f83fc382a5d1d462b3a41d1a5897ef38fa414e: podio: Add version 1.10 with new variant and updated dependencies
## 8ac48a243e7bcfb5c419829f74e7147692ce7125: dd4hep: add v1.39
## d72f591ebce1596ff20ae0cb89f3e3bf33a5a8e9: dd4hep: add v1.39.1
## ef2f12ccc380be69b8533ae69a8d5a625ca72675: sherpa: add v3.0.4, v3.0.5; limit swig
## dd010209c68a17c6578b94bf23f306a9cf3055e0: HEP: require qmake=qt-base; rm geant4 ^qt@5 build
## 7079243feddd7ae6dd9e8f7f68ee77588b6f250d: geant4: new version 11.4.3
## 7b9e86c4b06845951ff2720787a83599f32667c2: geant4: fix duplicate ion creation with libc++ 22
## b08d7ed9b678042098421bab7d7352c64291c9e4: geant4: add v11.5.0 and data (g4emlow 9.0, g4radioactivedecay 6.1.4)
