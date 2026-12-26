# Upstream notices

The vendored Terminus backend and its integration glue are based on
[34306/FilzaJailed27](https://github.com/34306/FilzaJailed27), imported from
upstream commit `9453d4634e16b3332110bc236f7cc29cc1e749c0` on 2026-12-26.

The upstream project credits:
- Duy Tran — sandbox hook token work.
- wh1te4ever — darksword-kfun offset/XPF research.
- opa334 — XPF/KRW work.
- CrazyMind90 — sandbox-token approach.
- rooootdev — sandbox-elevation work in Lara.
- 0xjohnny, ecc521 and the Terminus team — iOS 27 ANE kernel read/write work.

The main upstream project and Terminus are GPL-3.0; copies of the license are
retained in `LICENSE` and `terminus/LICENSE.txt`. The upstream
`libgrabkernel2` and `partial` components retain their MIT license files
under `terminus/third_party/`.

Lara-specific changes by @LoberiOS:
- Added an Objective-C adapter from Lara to the upstream bridge.
- Routed Hybrid's file manager through boot-bound Terminus sandbox tokens.
- Disabled Chmod/Chown in Hybrid because this integration does not grant root
  privileges or APFS ownership modification.
- Added the upstream dependencies, linker flags and HWX carrier sections to
  the Lara Xcode target.

Filza-only injection hooks, Filza UI code and the legacy exploit path were not
imported.
