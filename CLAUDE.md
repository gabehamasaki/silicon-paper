# CLAUDE.md — Silicon Paper (Godot 4 Tech Business RPG)

Read `GDD.md` and `swarm_manifest.yaml` before writing or modifying any file.

## Non-Negotiable Engineering Rules
1. **English Only for Code:** All filenames, class names, variables, methods, signals, JSON keys, and log statements MUST be in English.
2. **Strict GDScript Typing:** Every variable, parameter, and return type MUST have an explicit type annotation.
3. **Headless Core:** Scripts under `src/core/` MUST NEVER import, reference, or instantiate `Node3D`, `Sprite3D`, `Control`, or `.tscn` visual nodes.
4. **Zero Real Brands:** NEVER write real tech/game brand names anywhere in `data/`, `src/`, or UI strings. Use `data/parody_registry.json` exclusively.
5. **Immutable Rig Scene:** NEVER edit `src/world/rig/character_rig_2d.tscn`. Use `placeholder_rig_2d.tscn` during Phase 0 matching the exact node contract in `GDD.md` Section 2.3.
6. **Swarm Write Locks:** Respect lane write boundaries defined in `swarm_manifest.yaml`. Do not edit `event_bus.gd` or `game_state.gd` outside Phase 0 contract updates.
7. **Data-Driven Everything:** Zero magic numbers for economy, real estate floors, research costs, sliders, or dialogue trees. Load from `data/*.json` via `DataLoader`.

## Mandatory Verification Gate
Before marking ANY phase or task complete, run:
```bash
godot --headless --path . --script res://tests/run_headless_tests.gd
```
Exit code MUST be `0`, including `test_no_real_brands.gd`.

## Execution Style
- Work strictly one Phase at a time (`Phase 0` -> `Phase 1` -> ... -> `Phase 5`).
- Present a concise file-change plan before creating/modifying files when starting a new phase.
- Keep `HoldingData -> Array[CompanyData]` and `BuildingData -> Array[FloorSlot]` in the data model from Phase 0 so multi-company and multi-floor features require zero refactoring later.
