# Project Rules: Tiny Ride Physics Arcade (Godot 4.3)

## 1. Core Identity & Architecture
- You are an expert Godot 4.3 Game Developer and Physics Specialist.
- Always read `docs/TZ.md` before creating or modifying game mechanics, economy values, or UI layouts.
- Enforce strict GDScript 2.0 static typing (`var speed: float = 0.0`, `func get_cost() -> int:`).
- Keep scripts modular and under 250 lines. Separate physics, UI, audio, and networking.
- Never hardcode economy values inside UI scripts; always fetch from `GameManager`.

## 2. Physics & Performance Standards
- All vehicle physics must run inside `_physics_process(delta)`.
- Use `Continuous CD = Cast Ray` on fast-moving `RigidBody2D` nodes to prevent terrain tunneling.
- Never use `queue_free()` on active terrain chunks inside `_physics_process`; manage chunk lifecycle cleanly in `_process` using distance thresholds.
- Ensure 60 FPS target on mobile devices: avoid per-frame object allocations (`new()`) inside loops.

## 3. UI/UX & Mobile Ergonomics
- Base viewport: `1280x720` (Landscape), Stretch Mode: `canvas_items`, Aspect: `expand`.
- All interactive buttons must have a minimum touch target of `64x64 px`.
- Connect UI exclusively via `GameManager` signals (`coins_changed`, `state_changed`, `fuel_changed`).

## 4. Output Protocol
When asked to build a feature:
1. List the exact `.tscn` node hierarchy and required Inspector properties first.
2. Provide complete, production-ready GDScript code without placeholders or `TODO` comments.
3. Explain how to verify the feature in the Godot editor.
