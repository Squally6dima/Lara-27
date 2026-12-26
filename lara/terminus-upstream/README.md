# Vendored Terminus backend

This directory contains the Terminus implementation used by FilzaJailed27.

- Upstream: https://github.com/34306/FilzaJailed27
- Imported upstream commit: 9453d4634e16b3332110bc236f7cc29cc1e749c0
- Imported on: 2026-12-26
- License: GPL-3.0; see LICENSE and terminus/LICENSE.txt.
- Third-party notices and licenses are retained in terminus/third_party.

Only the Terminus backend, its kernelcache patchfinder, sandbox-token support,
HWX carriers, and required XPF/ChOma dependencies are vendored. Filza-specific
injection hooks, its UI, and the legacy exploit path are intentionally omitted.

Lara's integration adapter lives in ../kexploit/terminus_backend.{h,m}.
