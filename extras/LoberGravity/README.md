# LoberGravity

A standalone rootless SpringBoard tweak experiment for the falling-icons effect.

## User interaction

- Shake the iPhone while the Home Screen is in the foreground to enable gravity.
- Tilt the device to move the icons.
- Icons collide with one another and the page edges with damped bounce.
- Shake again to restore the saved transforms with a spring animation.
- Leaving SpringBoard's active state stops the effect and restores the icons.
- The tweak does not start physics automatically at boot or respring.
- It changes only icon-view transforms; it does not edit icon layout files or the on-disk icon arrangement.

## Physics model

The experiment uses Core Motion gravity, frame-time integration, air damping, a speed cap, page-edge restitution, and pairwise circular collision resolution. Collision bounds approximate each icon view with a circle; this is a lightweight first physics model, not a full rigid-body engine.

## Build

Requires Theos, an iOS SDK, THEOS, and ldid.

    cd extras/LoberGravity
    make package

The rootless package is written to packages/. Do not use make do or install automatically from CI.

## Compatibility status

**Experimental — not validated on iOS 27.0.1 / iPhone15,3.**

The runtime checks ensure that the expected SpringBoard classes and methods exist before Logos hooks are installed. This is only a defensive check; it does not prove that the private view hierarchy or event delivery behaves the same on a given iOS build.

The source is isolated from the Lara IPA target and does not enable, bypass, or replace the Terminus backend. It is not safe to install on the primary iPhone until it has been built and tested on a recoverable test environment for the exact iOS build.

## Credits and inspiration

The falling-icons behavior is inspired by the classic Graviboard / Gravitation concept. This implementation is an independent experimental module authored for the Lober project.

Author: @LoberiOS
