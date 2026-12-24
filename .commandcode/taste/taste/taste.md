# Taste
- Prefers human-friendly, "organic" duration formatting in UI (e.g. `45s`, `2m 10s`, `1h 4m`) rather than raw seconds/minutes counts. Confidence: 0.6
- Optimizes for speed over thoroughness in assistant/tooling setup: wants fast, low-friction interactions — compact responses, no hints/extras, fewer tool confirmation prompts. Confidence: 0.55
- Mirrors the user's language register: when the user writes in Banglish (Bengali in Latin script), reply in Banglish too rather than English. Confidence: 0.85
- Wants UI status/progress lines (downloading, extracting, etc.) to always stay on a single line — scale the text down to fit rather than letting it wrap to a second line, and keep the underlying status strings compact. Confidence: 0.65
- Keeps shell scripts in the project-root `scripts/` directory (not inside Flutter `assets/` or `android/app/src/main/assets/`), and expects build tooling (e.g. Gradle `sourceSets` assets) to package them from there. Confidence: 0.7
- Expects log/console views to stream output live at all times and to land instantly at the newest line (bottom) whenever the console tab is opened, rather than animating or pausing updates. Confidence: 0.6
- Expects live process activity (e.g. pacman `installing …`/`downloading…` lines during setup) to surface realtime in the primary UI status card (Workspace card), not only in the console — concrete activity lines preferred over generic placeholder text like "Setting up apps…". Confidence: 0.6
- Wants progress/log messages to avoid alarming, unproven diagnoses from heuristics (e.g. "mirror may be slow or blocked" on silence); prefers neutral, factual wording (e.g. `quiet 15s`, "still running") and higher thresholds before warning. Confidence: 0.55
