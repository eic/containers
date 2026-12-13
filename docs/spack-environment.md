# Spack Environment

The EIC containers use [Spack](https://spack.io/) for package management. This document explains the Spack configuration and how packages are selected and built.

## Spack Repository Stack

The container uses three package repositories, added in `containers/debian/Dockerfile`.
Spack core (`spack.sh`) no longer ships packages itself. Priority, highest first:

```mermaid
flowchart TB
    subgraph "Repository Priority"
        direction TB
        E[eic/eic-spack<br/>EIC-specific packages]
        K[key4hep/key4hep-spack<br/>Key4hep packages]
        SP[spack/spack-packages<br/>Community packages]
    end

    E --> K --> SP

    subgraph "Locations in Container"
        E -.- EL["/opt/spack-packages/repos/eic-spack/spack_repo/eic"]
        K -.- KL["/opt/spack-packages/repos/key4hep-spack"]
        SP -.- SPL["/opt/spack-packages/repos/spack_repo/builtin"]
    end
```

The versions are set in `eic-spack.sh`, `key4hep-spack.sh` and `spack-packages.sh`.

## Environment Configurations

### Environment Files

```
spack-environment/
├── packages.yaml                       # Package versions and variants (all environments)
├── packages_root_with_opengl.yaml      # root +opengl +webgui (xl, cuda)
├── packages_root_without_opengl.yaml   # root ~opengl ~webgui (ci, cvmfs, dbg, ...)
├── packages_cvmfs_geant4data.yaml      # Geant4 data as externals (cvmfs)
├── concretizer.yaml                    # Concretizer settings
├── config.yaml                         # Spack config settings
├── view.yaml                           # Views: /opt/local and /opt/detector
└── <env>/                              # One directory per environment
    ├── spack.yaml                      # Default specs
    └── epic/
        └── spack.yaml                  # Overlay: algorithms, edm4eic, eicrecon, epic
```

Each `spack.yaml` lists the shared files it uses under `include:`.

### Environments

| Environment | Image | Contents |
|---|---|---|
| `ci` | `eic_ci` | Headless CI set (no OpenGL, no GUI) |
| `ci_without_acts` | `eic_ci_without_acts` | `ci` without ACTS (the lists have drifted further, see #616) |
| `xl` | `eic_xl` | Full development set: GUI (OpenGL, X11), development tools, ML, Jupyter, more generators |
| `cuda` | `eic_cuda` (CUDA runtime base), `eic_dev_cuda` (CUDA devel base) | About 60% of `xl` plus dpmjet, g4adept, optix-dev and simphony, `+cuda` where supported |
| `tf` | `eic_tf` | TensorFlow (`py-tensorflow +cuda`) set, on the CUDA runtime base |
| `cvmfs` | `eic_cvmfs` | Set for CVMFS, with Geant4 data externals |
| `dbg` | `eic_dbg` | Selected packages with `build_type=Debug`, plus gdb and valgrind |
| `prod` | `eic_prod` | Minimal production set |
| `jl` | `eic_jl` | Small simulation set plus `julia` |

For example, `xl` lists `claude-code`, `emacs`, `gdb`, `github-copilot`, `lcov`,
`py-jupyter`, `py-torch` and `valgrind`; `cuda` lists the same except the two AI
assistants; `ci` lists none of them. The specs lists in `<env>/spack.yaml` are the
reference.

### packages.yaml Structure

`packages.yaml` sets versions and variants with `require:`. Defaults for all packages go
under `all:`, as a weak `prefer:` plus a `require:` with `any_of: [<variant>, '@:']`
(set the variant where it exists, do nothing otherwise):

```yaml
packages:
  all:
    prefer:
    - build_system=cmake
    - build_type=Release
    require:
    - any_of: [build_system=cmake, '@:']
    - any_of: [build_type=Release, '@:']
  cxx:
    require:
    - gcc
```

Package entries pin a version and variants. Lines ending in a marker comment
(`# EDM4EIC_VERSION`, `# EICRECON_VERSION`) are rewritten by the Dockerfile for custom
builds (see below). For the current values, read the file itself.

### Environment Variants

Variants that differ between environments go in the environment's `spack.yaml`, or in
an included file such as `packages_root_with_opengl.yaml`. For example, `ci/spack.yaml`
lists `geant4 -opengl` and includes `packages_root_without_opengl.yaml`; `xl/spack.yaml`
lists `geant4 +opengl` and includes `packages_root_with_opengl.yaml`.

### EPIC Subenvironment

Each environment has an `epic/` overlay, concretized on top of the default environment's
lock file:

```yaml
spack:
  include:
  - ../spack.lock            # default environment, already concretized
  - ../../concretizer.yaml
  - ../../config.yaml
  - ../../packages.yaml
  - ../../view.yaml
  specs:
  - algorithms
  - edm4eic
  - eicrecon
  - epic@main # EPIC_VERSION
  - epic@26.12.0             # xl and cuda also install the latest tagged releases
```

The `# EPIC_VERSION` marker is required: the Dockerfile rewrites that line for custom
builds. `xl` and `cuda` set `concretizer.duplicates.max_dupes.epic: 10` to allow the
several `epic` versions.

## Version Control

### Version Configuration Files

| File | Contents |
|------|----------|
| `spack.sh` | Spack core version and cherry-picks |
| `spack-packages.sh` | Spack-packages version and cherry-picks |
| `key4hep-spack.sh` | Key4HEP-spack version |
| `eic-spack.sh` | EIC-spack version |

### Cherry-picks

`spack.sh` and `spack-packages.sh` can apply commits from newer upstream versions on top
of the pinned version. Each lists a version and a heredoc of commit hashes; in
`spack-packages.sh` each hash has a `## <hash>: <description>` comment:

```bash
SPACKPACKAGES_VERSION="<tag or commit>"
read -r -d '' SPACKPACKAGES_CHERRYPICKS <<- \
--- || true
## 1234567: Add xrootd@5.6.9 version
1234567abcdef1234567abcdef1234567abcdef
---
```

## Package Selection Flow

```mermaid
flowchart TB
    subgraph "Version Selection"
        P[packages.yaml<br/>Version preferences]
        E[Environment spack.yaml<br/>Package specs]
        C[Concretizer<br/>Dependency resolution]
    end

    P --> C
    E --> C
    C --> R[Resolved Package Set]

    subgraph "Installation"
        R --> BC{In Buildcache?}
        BC -->|Yes| BI[Install from binary]
        BC -->|No| BS[Build from source]
    end
```

## Concretizer Configuration

From `concretizer.yaml`:

```yaml
concretizer:
  concretization_cache:
    enable: true
    url: ~/.spack/cache/concretization
  reuse:
    roots: true
    from:
    - type: local
  unify: true
  duplicates:
    max_dupes:
      llvm: 1
```

- **`reuse`**: reuse only already installed specs from the local install tree, not
  from build caches. Build caches are still used at install time for specs that match.
- **`unify: true`**: one version of each package, so the environment fits in one view.
  The `epic/` overlays override this with `unify: when_possible`.
- **`max_dupes`**: `llvm: 1` here; each environment's `spack.yaml` adds its own, for example:

```yaml
spack:
  concretizer:
    duplicates:
      max_dupes:
        epic: 10   # xl/epic and cuda/epic: several epic versions
        llvm: 2    # jl: julia needs its own llvm
```

## Key Packages

### Core Physics Packages

| Package | Description |
|---------|-------------|
| `root` | Data analysis framework |
| `geant4` | Particle simulation |
| `dd4hep` | Detector description toolkit |
| `acts` | Track reconstruction |
| `hepmc3` | Event record format |
| `podio` | Event data model framework |
| `edm4hep` | Common HEP event data model |

### EIC-Specific Packages

| Package | Description |
|---------|-------------|
| `edm4eic` | EIC event data model |
| `eicrecon` | EIC reconstruction framework |
| `epic` | EPIC detector geometry |
| `npsim` | Nuclear physics simulation |
| `irt` | Imaging RICH Toolkit |

### Development Tools

| Package | Description |
|---------|-------------|
| `cmake` | Build system |
| `ninja` | Fast build tool |
| `gdb` | Debugger |
| `valgrind` | Memory analyzer |
| `lcov` | Code coverage |
| `iwyu` | Include-what-you-use |

## Modifying Packages

### Updating a Package Version

1. Edit `spack-environment/packages.yaml`:
   ```yaml
   packages:
     mypackage:
       require:
       - '@1.2.3'  # Update version
   ```

2. If package definition needs updating (from newer Spack):
   - Add cherry-pick to `spack-packages.sh`

### Adding a New Package

1. Check if package exists in Spack repositories
2. Add to appropriate `spack.yaml`:
   ```yaml
   specs:
   - new-package
   ```
3. Add version/variant requirements to `packages.yaml` if needed

### Creating Custom Package Versions

Custom builds (workflow dispatch, or `scripts/build-eic.sh` locally) take a branch, tag
or commit for edm4eic, eicrecon and epic. The build resolves it to a full commit SHA, and
`containers/eic/Dockerfile` rewrites the lines with the matching marker comment:

```bash
# Input: EDM4EIC_VERSION=v8.11.0 (branch, tag or SHA), resolved to EDM4EIC_SHA=<40-hex>
# packages.yaml line ending in "# EDM4EIC_VERSION":
#   - '@8.11.0' # EDM4EIC_VERSION     becomes      - '@git.<sha>=main' # EDM4EIC_VERSION
# <env>/epic/spack.yaml line ending in "# EPIC_VERSION":
#   - epic@main # EPIC_VERSION        becomes      - epic@git.<sha>=main # EPIC_VERSION
```


## Inspecting the Environment

Inside a container:

```bash
# List installed packages
spack find

# Show package info
spack info root

# Show package dependencies
spack spec root

# Show environment graph
spack graph --dot

# Show loaded environment
spack env status
```

## Related Documentation

- [Architecture Overview](architecture.md) - Build system structure
- [Building Locally](building-locally.md) - Local build instructions
- [Build Pipeline](build-pipeline.md) - CI workflow details
