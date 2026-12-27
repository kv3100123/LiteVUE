---
title: "LiteVUE Publication Kit"
abstract: "Everything about releasing and sharing LiteVUE: current readiness, how to share it today, how to publish it properly, licensing and branding, and the release checklist."
date: 2026-12-27
status: "active"
---

# LiteVUE Publication Kit

## Where things stand (2026-12-27)

| Area | State |
| :--- | :--- |
| Build | Universal app (Apple Silicon + Intel), macOS 14 or later, ≈5 MB download |
| Quality | 1,270 automated checks and the UI harness pass |
| Signing | Ad-hoc only: other Macs show a Gatekeeper warning on first open |
| Branding / license | Own icon, Apache-2.0 (`LICENSE`), heritage and non-affiliation in `NOTICE` |
| Repository | Public: [kv3100123/LiteVUE](https://github.com/kv3100123/LiteVUE), latest pre-release `v2.0.0-beta.1`. It has its own short history; the working folder's `origin` is still upstream `VUE/VUE` and is never pushed to |

**Share with a few people today:** follow [SHARING_GUIDE.md §1](SHARING_GUIDE.md#1-share-with-friends-and-testers-today-free).
**Publish to the public:** follow [RELEASE_CHECKLIST.md](RELEASE_CHECKLIST.md).

## Files

| File | Read it when |
| :--- | :--- |
| [SHARING_GUIDE.md](SHARING_GUIDE.md) | You want to give the app to someone: three levels, from a free zip to a notarized download |
| [RELEASE_CHECKLIST.md](RELEASE_CHECKLIST.md) | Before every release: decisions, build, verify, upload |
| [READINESS_AUDIT.md](READINESS_AUDIT.md) | You want the evidence: what was checked, what was fixed, what is still open |
| [LICENSING_AND_BRANDING.md](LICENSING_AND_BRANDING.md) | Choosing a license, name and icon; what Tufts VUE's license means for LiteVUE |
| [scripts/notarize.sh](scripts/notarize.sh) | You have an Apple Developer ID and want a download that opens without warnings |

## Commands

```bash
./LiteVUE/compile_tests.sh                     # must end "0 Failed"
./LiteVUE/build_app.sh                         # → dist/LiteVUE.app, dist/LiteVUE-<version>-macOS.zip (+ .sha256)
LITEVUE_VERSION=1.0.1 LITEVUE_BUILD=2 ./LiteVUE/build_app.sh   # bump the version for a new release
```
