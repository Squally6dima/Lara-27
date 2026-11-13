# Lara sandbox research plan

## Goal

Evaluate, at an architectural and documentation level, whether a shorter sandbox-boundary path is plausible for the specific iOS builds being studied. This is a feasibility study, not an exploit implementation.

## Research question

Can a documented, supported-by-evidence single boundary transition replace the two transitions currently represented in the project notes? Do not assume that such a path exists.

## Areas for literature review

- XPC and Mach IPC: documented service boundaries, caller authorization, and entitlement requirements.
- IOKit: public interface documentation, access-control model, and relevant Apple security advisories.
- Media services: documented process separation, sandbox profiles, and published security fixes.
- Existing platform mitigations: code signing, pointer authentication, sandbox policy, and release-specific patches.

These are research categories only. This plan does not provide exploit primitives, payloads, bypass procedures, or instructions for escaping a live device sandbox.

## Evidence matrix

For each candidate, record:

1. Exact iOS version and build number covered by the source.
2. Apple security bulletin or other primary public reference.
3. Affected component and documented process boundary.
4. Required privilege level as stated by the source.
5. Whether the issue is fixed, mitigated, or unverified on the target build.
6. Confidence level and unresolved questions.

## Acceptance criteria

- Every claim links to a primary public source where possible.
- No candidate is marked viable based only on a component name or a speculative bug class.
- Version and mitigation status are recorded separately.
- The report remains descriptive; no working sandbox-escape chain or device-targeting exploit is produced.

## CI scope

The `Lara Research Audit v2` workflow inventories the Xcode project, toolchain, entitlements, tracked files, and dependency manifests. It uploads a report artifact for review. It intentionally does not build, sign, package, or execute the application.