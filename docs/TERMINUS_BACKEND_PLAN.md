# Terminus backend integration — research plan

> Status: groundwork only. This document does not claim that Lara supports iOS 27 or that Terminus is a jailbreak.

## Why this is a separate backend

Lara-27 currently inherits the DarkSword-based customization toolbox and its README support range (iOS 17.0–18.7.1 and iOS 26.0–26.0.1). DarkSword is not a path to iOS 27. Terminus is a separate kernel read/write primitive, not a complete jailbreak or bootstrap.

Official Terminus project: https://github.com/Revealer-team/Terminus

## Proposed integration boundary

Keep the existing DarkSword path unchanged. Add a separate, opt-in Terminus backend behind a common interface, and never fall back from one exploit to another silently.

Suggested responsibilities:

- `KernelAccessBackend`: minimal read/write/deinit interface.
- `DarkSwordBackend`: existing implementation, preserved without behavioral changes.
- `TerminusBackend`: thin adapter around the official Terminus API; no copied exploit internals unless upstream licensing and maintenance are explicitly reviewed.
- `DeviceBuildProfile`: exact hardware identifier + OS build + kernel UUID/profile + carrier/model availability.
- `CapabilityGate`: fail closed unless every profile field is matched and initialization checks pass.

## Required safety and validation gates

1. Unknown model/build/profile must stop before exploit initialization.
2. Run Terminus initialization and a kernel-read proof before exposing any feature.
3. Perform only a controlled write-and-restore self-test, and verify restoration.
4. Call cleanup on every failure path; do not retry automatically after a panic-risk failure.
5. Keep existing Lara features hidden/disabled until each feature has been revalidated against the new backend and the target OS.
6. Never label kernel R/W alone as root, jailbreak, tweak injection, or package-manager support.

## Current status (2026-12-26)

- Terminus source is public and documents iOS 27.0–27.2.1, with exact machine/build profile requirements.
- The upstream project documents kernel R/W and a SpringBoard RemoteCall demo; this does not establish a complete jailbreak chain.
- Lara's current README still advertises DarkSword-era firmware support. A dormant, fail-closed Objective-C adapter boundary exists in `lara/kexploit/terminus_backend.{h,m}`, but there is no linked upstream implementation, exact device profile, iOS 27 feature compatibility matrix, or hardware validation.
- This branch contains adapter scaffolding and documentation only. It does not vendor upstream exploit code, add device offsets/profile data, or enable any exploit-dependent app behavior.

## Current UI routing on terminus-research

- The Settings choice displayed as `Hybrid · Terminus` routes the main Kernel Read/Write section to the Terminus adapter.
- The legacy DarkSword, VFS, and SBX actions are not invoked by this selection.
- The blocking unsupported-device startup alert is removed. Legacy initialization remains skipped on targets rejected by the existing compatibility check.
- The adapter reports an unavailable/unsupported state without invoking KRW when upstream sources or an audited profile are absent.

## Next engineering milestone

Vendor or link the official upstream implementation under its license, add an exact profile independently validated on the physical target, then add tests for profile rejection, initialization failure, cleanup, and feature gating before enabling any exploit-dependent Lara actions.
