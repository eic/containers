# BeAGLE and FLUKA

[BeAGLE](https://eic.github.io/software/beagle.html) uses
[FLUKA](https://fluka.cern) for the evaporation and break-up of the nuclear
remnant. The FLUKA licence does not allow FLUKA to be redistributed, so it
is not in the container images. BeAGLE is built without FLUKA, and runs
with the FLUKA that you mount into the container. This is the same model
as for the Geant4 data sets in `/opt/software/externals`.

BeAGLE is in `eic_xl` for `linux/amd64` only: FLUKA is distributed for
x86_64 GNU/Linux and gfortran, and there is no build of it for `arm64`.

## What you need

- A FLUKA licence of your own: register at <https://fluka.cern>. Every
  person who runs BeAGLE needs their own registration.
- FLUKA **4-5.2**, the `.tgz` for GNU/Linux and gfortran 9 or later. BeAGLE
  shares common blocks with FLUKA, and their layout can change between
  FLUKA versions, so each build of BeAGLE is for one FLUKA version: the
  `BeAGLE` command refuses to start with another. The image is built for
  4-5.2. FLUKA 4-5.0 and 4-5.1 are supported by the Spack package as
  well, but need a build of their own: see
  [How this is built](#how-this-is-built).
- The PDF sets of LHAPDF 5 (`cteq6ll.LHpdf`, and the EPS09 grids for
  nuclear PDFs). They are on CVMFS, see below.

## Set up FLUKA, once

Unpack FLUKA outside of the container, in a directory that the container
can read, and make its shared library inside the container:

```bash
mkdir -p $HOME/fluka
tar -xzf fluka-4-5.2.x86-Linux-gfor9.tgz -C $HOME/fluka
./eic-shell
FC=gfortran beagle-link-fluka $HOME/fluka/fluka4-5.2
```

`beagle-link-fluka` links `lib/libfluka.so` in that directory from the
static libraries of FLUKA. It contains the part of FLUKA behind the
routines that BeAGLE calls. Keep it with your FLUKA: the licence that
covers FLUKA covers this file, and you may not pass it on.

`FC=gfortran` is needed because the container sets `FC` to flang, which
cannot link the libraries of FLUKA: they are built with gfortran, and the
link fails with undefined `_gfortran_*` symbols.

## Run BeAGLE

Mount the FLUKA directory at `/opt/software/externals/fluka`:

```bash
SINGULARITY_OPTIONS="--bind $HOME/fluka/fluka4-5.2:/opt/software/externals/fluka" ./eic-shell
BeAGLE < eAu.inp > eAu.log
```

Exporting `APPTAINER_BINDPATH` before `./eic-shell` does not work for
this: the `eic-shell` launcher sets that variable itself, to the bind
paths it found when it was installed.

With docker, the same mount is
`-v $HOME/fluka/fluka4-5.2:/opt/software/externals/fluka:ro`.

Instead of the mount, `BEAGLE_FLUKA` can point to the FLUKA directory,
in a place that the container sees, such as your home directory:

```bash
./eic-shell
export BEAGLE_FLUKA=$HOME/fluka/fluka4-5.2
BeAGLE < eAu.inp > eAu.log
```

The `BeAGLE` command

- stops with instructions when there is no FLUKA, or when it is not the
  version that BeAGLE was built for (4-5.2 in the image),
- links the data files of FLUKA (`nuclear.bin`, `dnr.dat`, ...) into the
  working directory, because FLUKA opens them there and nowhere else,
- sets `BEAGLESYS` to `share/beagle` of the installation, unless it is set,
- sets `LHAPATH` to
  `/cvmfs/sft.cern.ch/lcg/external/lhapdfsets/5.9.1/share/PDFsets`, unless
  it is set. Without CVMFS, set `LHAPATH` to a directory with the PDF sets.

Steering cards and control files are in `$BEAGLESYS/Examples`. The
directory that the steering card names for the output has to exist.

## How this is built

The `beagle` package of [eic-spack](https://github.com/eic/eic-spack) has
a variant `fluka`:

- `fluka=mount`, the default and what the containers use, builds BeAGLE
  against [`fluka-stub`](https://github.com/eic/fluka-stub): the layout of
  the nine FLUKA common blocks that BeAGLE uses, and a `libfluka.so` whose
  routines only stop with a message. Nothing of FLUKA is in the image.
- `fluka=spack` builds against the `fluka +shared` package, for people who
  install with Spack themselves and have the FLUKA tarball.

`fluka-stub` has a version for each supported FLUKA version: 4-5.0, 4-5.1
and 4-5.2. BeAGLE is built against the latest one unless another is asked
for, and then runs with that FLUKA version only. To use FLUKA 4-5.1 or
4-5.0, install BeAGLE with Spack for that version:

```bash
spack install beagle ^fluka-stub@4-5.1
```

On `linux/arm64` the `beagle` package refuses to concretize, which is why
it is in a definition of `spack-environment/xl/spack.yaml` that applies to
x86_64 targets only.
