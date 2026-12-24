# Taste

- Prefers human-friendly, "organic" duration formatting in UI (e.g. `45s`, `2m 10s`, `1h 4m`) rather than raw seconds/minutes counts. Confidence: 0.6
- Optimizes for speed over thoroughness in assistant/tooling setup: wants fast, low-friction interactions — compact responses, no hints/extras, fewer tool confirmation prompts. Confidence: 0.55
- Mirrors the user's language register: when the user writes in Banglish (Bengali in Latin script), reply in Banglish too rather than English. Confidence: 0.85
- Keeps shell scripts in the project-root `scripts/` directory (not inside Flutter `assets/` or `android/app/src/main/assets/`), and expects build tooling (e.g. Gradle `sourceSets` assets) to package them from there. Confidence: 0.7
