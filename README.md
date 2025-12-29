# Native arm64 Chromium Linux build

This repository performs a native arm64 build of Chromium on Linux. 

This is required because the [official Linux build instructions](https://chromium.googlesource.com/chromium/src/+/main/docs/linux/build_instructions.md) are optimized for x86_64 hosts and assume a cross-compilation model, which breaks when the host itself is arm64. The scripts and patches here remove x86-only dependencies so the build can run entirely on an arm64 machine.

## What doesn't work on arm64?

- **Host architecture assumption**: The toolchain pipeline assumes a `linux-x64` host. Many scripts and paths hardcode x86_64 as the host, even when `target_cpu="arm64"` is set. For example, `third_party/node/linux/node-linux-x64/...` must exist and the script `fix-node-arm64.sh` installs an arm64 `node` into that x64-named location to satisfy path checks.

- **Prebuilt x86 binaries via hooks**: `gclient runhooks` pulls CIPD/prebuilt tools that are only published for `linux-amd64` (Clang, Rust, Node, various build tools). On arm64 these binaries won’t execute. All x86 executables are logged and purged using the `delete_x86_executables.sh` script to make sure they are not invoked. 

- **Cross-compile model**: Chromium docs focus on `target_cpu=arm64` while the host remains x86_64. That model expects a host toolchain (Clang/Rust/Node/gn/ninja) that runs on x86_64 and produces arm64 artifacts. When the host is arm64, those host tools must themselves be arm64, otherwise build phases that run binaries at build time fail.

- **Sysroot misuse on arm64 hosts**: The Clang build script injects Debian sysroots intended for cross builds. On arm64 hosts this introduces mismatched libraries and configuration checks that fail (e.g., libxml2 tests). The script `arm64-clang-build.patch` disables the sysroot for aarch64 because native builds should use the host’s own root rather than an amd64 sysroot.

- **LLVM bootstrap targets are X86-centric**: The upstream bootstrap builds `X86` by default, and only adds Arm targets on macOS for iOS runtimes. On Linux aarch64 hosts, bootstrapping without `AArch64` yields an LLVM/Clang that’s misaligned with host needs. `arm64-bootstrap-targets.patch` adds `AArch64` in the bootstrap path when `platform.machine() == 'aarch64'`.

- **Rust is packaged as x86_64 only**: Chromium’s Rust builder assumes the host package is `x86_64-unknown-linux-gnu` and fetches an amd64 sysroot. On arm64 this fails both at execution time and in tests. The script `arm64-rust-build.patch` sets the host triple to `aarch64-unknown-linux-gnu`, avoids the amd64 sysroot, uses system OpenSSL, and skips problematic std tests - enabling a native Rust toolchain and bindgen.

- **Bindgen needs an accessible libclang**: Rust's bindgen links to `libclang`. Chromium's layout doesn't place a host-usable `libclang.so` where bindgen expects on arm64. `update-libclang-symlink.sh` provides a stable symlink to the right libclang and, if needed, links `libLLVM*.so` alongside it to satisfy runtime resolution.

## Source tree changes

To enable native arm64 builds, we only patch three files in the Chromium source tree. All other changes involve configuration files or build-script modifications that are not part of the source tree.

- **`tools/clang/scripts/build.py`** (two small patches):
  - **`arm64-bootstrap-targets.patch`**: Add `AArch64` to the LLVM bootstrap targets on Linux aarch64 hosts (upstream only includes it for macOS/iOS).
  - **`arm64-clang-build.patch`**: Skip the cross-compile sysroot injection when `platform.machine() == 'aarch64'`, because native builds should use the host's own system root.
- **`build/config/compiler/BUILD.gn`** (edited inline by `07-configure-build.sh`):
  - Comments out the Rust revision assert so GN will accept the source-built toolchain (or system Rust) on arm64 hosts that do not use Chromium's prebuilt Rust package.
- **`tools/rust/build_rust.py`** (one patch):
  - **`arm64-rust-build.patch`**: Set the Rust host triple to `aarch64-unknown-linux-gnu`, skip the amd64 sysroot, use system OpenSSL, and disable problematic std tests that assume glibc features not universally available on all arm64 systems.

All other changes (Node replacement, x86 purging, libclang symlinking, GN args) are handled by the build scripts in this repo and don't require extra manual edits to Chromium's source tree.

## Guiding Principles

- **Run host tools natively**: Ensure all host-phase executables (Clang, Rust, Node, gn, ninja) are arm64 so build steps can run on an arm64 machine without emulation or cross shims.

- **Avoid cross sysroots on native hosts**: Let the arm64 host’s own libraries and headers drive configuration checks; cross sysroots are for cross builds, not native ones.

- **Match Chromium’s path expectations, not its host assumption**: Where scripts key off `linux-x64` paths, keep the path but replace the binary with arm64 — until upstream generalizes the host naming.

- **Remove x86 executables**: Purge x86/x86_64 ELFs to stop subtle breakage in configure and test phases.

- **Minimize divergence**: Use small, targeted patches that align upstream scripts with the realities of an arm64 host without rewriting the broader build system.

## Hardware requirements

Recommended machine configuration:

- **CPU architecture**: arm64 (`aarch64`) required.
- **OS**: Ubuntu preferred; Ubuntu 22.04+ recommended.
- **Disk**: 100GB+ free required
- **RAM**: 16GB+ recommended; 32GB+ recommended for faster builds.
- **CPU cores**: 16+ cores required
- **Network**: must be able to reach `chromium.googlesource.com`.

Tested primarily on a System76 Thelio Astra with 64 Neoverse N1 cores and 64GB RAM. Additional testing performed on similar sized AWS EC2 instances with Graviton processors (Neoverse N1 and Neoverse V2). 

## Using `build-chromium-arm64.sh`

`build-chromium-arm64.sh` is the orchestrator. It runs the 10 step scripts in order (00 through 09) and either prompts between steps (interactive mode) or runs end-to-end with defaults (`--auto`).

Interactive (prompts at key decision points):

```bash
./build-chromium-arm64.sh
```

Automated (no prompts; uses safe defaults):

```bash
./build-chromium-arm64.sh --auto
```

In `--auto` mode, the script defaults are intentionally conservative and predictable:

- Fresh install of `depot_tools` (deletes an existing `$HOME/depot_tools`).
- Keep an existing checkout if `$HOME/chromium-src/src` already exists.
- Fetch with `--no-history` when cloning.
- Reuse an existing arm64 Clang toolchain if one is already present.
- Configure a component build with release-style optimization.
- Build the `chrome` target.
- Skip launching Chrome in GUI during verification.

## Individual scripts (`00`–`09`)

The master script calls these scripts in order. Each one exists to steadily progress the build and stop and fix any errors along the way.

- `00-check-prerequisites.sh`: Validates you’re really on an arm64 machine and checks the resources that become hard failures later (disk, RAM, cores, basic connectivity).
- `01-install-dependencies.sh`: Installs only the minimum packages needed to bootstrap `depot_tools` and fetch the source; this keeps early setup light and defers the full dependency set to Chromium’s own installer.
- `02-setup-depot-tools.sh`: Clones/updates `depot_tools` and ensures `gclient`/`fetch` are available, because Chromium’s workflow is tightly coupled to them.
- `03-fetch-chromium-source.sh`: Uses `fetch chromium` (with `--nohooks`) and then edits `.gclient` to skip downloading x86_64 prebuilt Clang/Rust that cannot execute on an arm64 host.
- `04-install-build-deps.sh`: Runs Chromium’s official `build/install-build-deps.sh` so the OS-level packages match what Chromium expects, rather than trying to hand-maintain a list.
- `05-run-hooks.sh`: Runs `gclient runhooks` (required for a functional tree), and then replaces the x86_64 Node binary with an arm64 Node in-place and purges x86/x86_64 executables to prevent them from being run.
- `06-build-toolchains.sh`: Builds host toolchains natively (Clang and Rust) because the arm64 host must execute these tools during the build; applies small patches to remove cross-sysroot assumptions and to make LLVM/Rust produce arm64-host binaries.
- `07-configure-build.sh`: Generates `out/Default/args.gn` with `host_cpu` and `target_cpu` set to `arm64`, and applies small compatibility workarounds so GN doesn’t assume an x86_64 prebuilt Rust toolchain.
- `08-build-chromium.sh`: Runs `autoninja` to build (the supported Chromium front-end), while exporting `LD_LIBRARY_PATH`/`LIBCLANG_PATH` and ensuring `libclang` is discoverable for bindgen.
- `09-verify-and-test.sh`: Confirms the built `chrome` is arm64, checks basic execution, exercises headless mode, and optionally launches GUI mode; it also checks a common modern-Linux sandbox restriction that can look like a runtime failure.

## Build output

After a successful build (typically 4–12 hours depending on hardware), the Chrome executable and related files are located in:

```
~/chromium-src/src/out/Default/chrome
```

You can run it directly:

```bash
~/chromium-src/src/out/Default/chrome
```

Or use it headless for automation:

```bash
~/chromium-src/src/out/Default/chrome --headless --disable-gpu --screenshot=output.png https://example.com
```

The `out/Default/` directory contains all build artifacts including:
- `chrome` — the main browser executable
- `chrome_crashpad_handler` — crash reporting handler
- `*.so` — shared libraries
- Other tools and resources required at runtime

## Sandbox errors

On Ubuntu 23.10+ and similar modern Linux distributions, AppArmor restricts unprivileged user namespaces by default. This causes Chrome to fail with sandbox-related errors like:

```
[FATAL:zygote_host_impl_linux.cc] Check failed: sandbox::Credentials::HasCapability...
```

### Fix for development

Configure the system to allow unprivileged user namespaces:

```bash
echo "kernel.apparmor_restrict_unprivileged_userns = 0" | sudo tee /etc/sysctl.d/20-apparmor-donotrestrict.conf
sudo sysctl -p /etc/sysctl.d/20-apparmor-donotrestrict.conf
```

This setting persists across reboots.

### Alternative workaround

Run Chrome with the `--no-sandbox` flag. This is less secure, and not recommended for browsing:

```bash
~/chromium-src/src/out/Default/chrome --no-sandbox
```

The `09-verify-and-test.sh` script automatically detects and offers to fix this sandbox restriction during verification.



