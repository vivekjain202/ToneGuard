# ToneGuard MVP task list

## Goal

Ship a native macOS app that detects potentially toxic wording locally and in
real time, then highlights it in supported apps through the macOS Accessibility
API. The architecture should leave room for a Windows implementation later.

## Current MVP tasks

- [x] **1. App foundation** — Create the native SwiftUI macOS app, menu-bar
  controls, local-only privacy messaging, and a stable `.app` bundle.
- [x] **2. Accessibility onboarding** — Prompt at launch, guide the user to
  grant permission, and automatically begin monitoring after approval.
- [x] **3. Focused-text monitor** — Read the focused editable Accessibility
  element on a short polling interval without using a network service.
- [x] **4. Local toxicity detector** — Add a deterministic, local rules engine
  behind a replaceable detector interface.
- [x] **5. Cross-app highlight overlay** — Draw a click-through overlay for
  detected text ranges when the target app exposes range bounds to Accessibility.
- [x] **6. Detection settings** — Users can enable categories, tune sensitivity,
  and manage their own local blocked-word list.
- [x] **7. Explain detections** — The app shows each matched phrase, category,
  confidence, and a concise reason.
- [x] **8. Reliability pass** — The monitor ignores secure/static elements,
  clears stale overlays on focus changes, and recovers after permission changes.
- [x] **9. Test coverage** — Detector unit tests and a documented manual
  acceptance checklist cover rules, settings, and supported editors.
- [x] **10. Distribution readiness** — Added a generated app icon, stable bundle
  identifier, versioned metadata, and repeatable `.app` build workflow.
- [x] **11. On-device tone model** — Added macOS NaturalLanguage sentiment
  scoring with full-sentence highlights for strongly negative tone.

## Future (not MVP)

- [ ] Replace rules with a bundled Core ML tone classifier.
- [ ] Suggest kinder rewrites locally.
- [ ] Replace selected text only after explicit user approval.
- [ ] Build a Windows frontend over the same detector contract.

## Working agreement

All current MVP tasks are complete. Future work begins only after the MVP is
manually accepted in the target editors.
