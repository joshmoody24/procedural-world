# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Build Environment

Rust toolchain is managed by Nix. All cargo commands must be prefixed with `nix develop --command`:

```bash
nix develop --command cargo build
nix develop --command cargo clippy
```

Convenience scripts: `./fmt`, `./lint`, `./watch`

There is no test harness — verification is visual by running the Godot project.

## Gotchas

- **Vertex format**: `Vector3(x, height, y)` — the 2D polygon y-coordinate maps to the 3D z-axis, NOT `Vector3(x, y, z)`
- **UVs**: World XZ coordinates (`set_uv(Vector2(x, z))`), not normalized 0-1
- **rand 0.10**: `random()` is on the `RngExt` trait, not `Rng`
- **Polygon inset**: Use `Geometry2D.offset_polygon()` (Clipper). Simpler approaches break on real polygons. Always inset *before* Chaikin smoothing, never after
- **Winding order**: CCW from above = upward normals for ground. When normals are wrong, swap 2nd and 3rd vertex per triangle
- **Code ordering**: Helper functions go below exported functions/structs/impls, not above
