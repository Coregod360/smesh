# Smesh  a Source 2 / Hammer-style level editor for Godot

**Smesh is a brush-and-mesh level editor that lives inside the Godot editor.** You draw rooms on the grid, push and pull the geometry like clay, texture the faces, then press play and walk through what you just built without ever leaving Godot, and without the level depending on the plugin to run.

> The name is a play on Valve's level editor Hammer a hammer smashes smash + mesh = Smesh

**▶ Demo video:** https://youtu.be/hjuMXm803-A

---

## What it does  the problem it solves

Godot is a great engine, but it doesn't have a real level-blockout tool. Your options today are:

- **CSG nodes**  fine for *roughing out* boolean shapes, but unusable for anything real. They're slow, awkward to edit, and fall apart past a union/subtraction of boxes  but the deeper dealbreakers are that CSG has **no per-face texturing and no real UVs**, so you simply can't texture a level with it. And while you're iterating on a layout you want to see it under its real, **baked lighting**  but CSG can't be lightmapped. You have to convert it to static meshes first, and the instant you do that it stops being editable. So CSG traps you: either keep an editable level you can never properly light, or get a properly-lit level you can no longer edit.
- **Model the level in Blender**  Blender is genuinely powerful, but it's a general 3D modeler, not a level editor, and it's poorly suited to level geometry. The usual response is to build a kit of modular pieces and assemble them  which works, but it's a workaround, and for most people and most levels it's a poor fit for the bespoke, one-off geometry a level actually wants. And you're still context-switching between two apps, re-exporting constantly, with the level living outside the engine.
- **Third-party level editors** (TrenchBroom, or actual Source Hammer) these *are* built for level design and they're good at it, but they live entirely outside Godot. Using one means specialized importers, conversion steps, and a permanent context-switch between the editor, the converter, and the engine  your level never exists as native Godot content you can just open and tweak.

If you've ever used Valve's Hammer (especially the Source 2 version), you know there's a better way: **brush ergonomics with mesh flexibility.** Block a room out in seconds with grid-snapped primitives, then carve doorways, extrude ledges, bevel trim, and sculpt terrain  all on a real editable mesh, all in one place.

That's what Smesh is. It brings that Hammer-style workflow into Godot as a native editor plugin:

- **Draw** a footprint on the grid → instant 1-unit-tall block.
- **Edit** it with the full set of mesh ops: extrude (faces *and* edge loops), cut, bridge, bevel, inset, delete/dissolve, hollow-out, edge-loop select.
- **Texture** any face with full UV control (scale / shift / rotate / fit / justify).
- **Sculpt** flat faces into terrain and rock with one-click noise displacement.
- **Walk it**  because a Smesh level is just real mesh data in an ordinary scene, the normal flow is simply: drop your map into a play scene, and a small runtime helper bakes trimesh collision for the whole level on load. Add any character controller and you can walk the level the instant you've built it  no export, no conversion, no separate collision setup.

And critically: a Smesh level is just a normal Godot scene. The runtime that rebuilds the mesh has **zero editor dependencies**, so a shipped game loads and renders the level with the addon uninstalled.

## Why I made it  the gap I was filling

I wanted to build levels *in Godot*, fast, the way I can in Hammer  and that tool simply didn't exist. CSG is the closest thing the engine ships with, and it's genuinely painful past a few brushes.

The core insight (and the thing that justifies the whole project) is the data structure. CSG is fundamentally **booleans of hard-edged convex brushes**  it can carve a doorway, but it can *never* make a cave, a dune, a curved tunnel, or a domed ceiling. A real **half-edge mesh** can. So under the hood Smesh isn't a CSG wrapper; it's a proper manifold mesh editor. Once you have that, the whole catalogue of mesh operations  and organic, non-planar geometry  becomes possible.

## How it works under the hood

- **Half-edge mesh core.** Every Smesh object is backed by a half-edge data structure (vertices / half-edges / faces with twin+next links). Each topology op is a pure function that produces a new, validated mesh  there's a `SmeshMeshValidator` that checks twin symmetry, face cycles, and degenerate edges, and several ops use it as a safety net: if an operation would produce a non-manifold result, it backs out and leaves the mesh untouched rather than corrupting it.
- **Topology by rebuild.** Instead of fiddly in-place surgery with free-lists, most ops compute the new face set and rebuild from it. Simpler, and provably correct.
- **Runtime / editor split.** The `runtime/` half (mesh math, primitives, triangulator, the node + resource types) has no editor dependencies and ships with the game. The renderable mesh is *never* saved  it's regenerated from the topology data on load, which keeps `.tscn` files tiny and means there's a single source of truth.
- **Test-driven.** The mesh engine is covered by **178 GUT unit tests**  every topology op has cases for validity, closure, and the gnarly edge configurations. The editor interaction is layered on top of that tested core.
- **Native integration.** Undo/redo goes through `EditorUndoRedoManager`, selection/inspector flow is standard Godot, each mesh is its own `MeshInstance3D` (so frustum culling / lightmaps / colliders all work), and levels save inline in `.tscn`.

## What's actually in it

Modeling: block / wedge / cylinder / sphere primitives, drag-to-draw blocks, object + vertex/edge/face selection (with box-select and cross-mesh picking), constant-screen-size move/rotate/scale gizmos with hover highlighting, extrude (face + edge), plane-slice cut that merges aligned vertices, bridge, bevel (single edges *and* mitered loops), delete/dissolve, invert/hollow, vertex dissolve, edge-loop select, and **noise displacement**.

Materials & UV: per-face materials, planar UVs, and Hammer-style scale/shift/rotate/fit/justify.

Workflow: grid snapping with hold-Ctrl-to-invert (matching Godot's own feel), undo/redo, `.tscn` persistence, an opt-out "no collision" flag for special meshes, and a runtime collision baker that turns any Smesh map into walkable geometry on load  drop in a character controller and play-test instantly. (The demo project ships a simple FPS controller for exactly this.)

## What I'd add with more time

**Known issues / rough edges (honest list):**
- The custom **rotate gizmo** works but its drag feel is a stopgap  it needs a proper trackball-style interaction.
- The **demo's FPS controller** (a convenience in the play-test project, not part of Smesh itself) walks floors and ramps but can't step up stairs/ledges yet.
- **Bevel** mitres clean box-like corners; non-orthogonal corners safely no-op rather than guessing.
- **Displacement** is quad-only and noise-driven for now (no brush sculpting yet).
- The block draw tool assumes the level is at an identity transform.

**The bigger one  this really wants to be an engine-level integration, not an add-on.** Several of the rough edges above aren't really bugs; they're walls in the plugin API. As an add-on, Smesh can't suppress the **selection AABB box** Godot draws around the edited mesh, can't read or drive the editor's own **snapping** (state or configured values), and can't reuse the native **transform gizmo** for sub-object editing (it only moves node transforms). So I had to re-implement snapping and the move/rotate/scale gizmos from scratch and just live with the selection box  and none of those reimplementations will ever be as clean or as integrated as the editor's own. Done properly, Smesh belongs *in* the engine as a built-in editor tool that hooks the real snapping, hides the selection box, and extends the native gizmos  rather than an add-on rebuilding all of that next to the editor.

**Near-term v1 fills** (specced, not yet built): vertex-merge (weld by tolerance), texture-lock (keep textures world-anchored through transforms), the richer UV aligns (align-to-face / to-selection / "treat as one"), sub-object scale, per-face flip, and a full **keyboard-hotkey** layer to make live editing feel fluent.

**The fun stretch goals**  the things that lean into "you can't do this with CSG":
- **Brush displacement sculpting** + **material blending** (paint grass→rock across terrain)  turning the one-click noise displacement into a real terrain tool.
- **Lathe / revolve** and **sweep-along-a-path** for domes, columns, pipes, and curved corridors  smooth geometry CSG can't touch.
- **Boolean subtract** done *right* on meshes (carve a window out of a wall)  the Hammer signature move.
- **One-click in-editor play-test** and **placeable entities** (spawns, lights) to close the build-and-walk loop completely.
- **Lightmap UV2 generation** for baked static lighting (real-time SDFGI already works out of the box).

## The long-term vision

Long term, Smesh should reach parity with the Source 2 Hammer toolset and become the **in-engine replacement for Godot's CSG nodes**  not an add-on bolted on beside the editor, but the engine's default 3D level-blockout tool. The thing you reach for to grey-box and build a level, the same way you reach for the TileMap editor in 2D. That would make Godot a genuinely well-rounded engine for 3D level *design*, not just 3D rendering.

**What does CSG actually have over this approach?** Almost nothing  and the little it does have, a mesh tool can adopt. The one real edge CSG has today is **non-destructive, parametric booleans**: its operands stay live, so you can drag a subtraction brush around and re-edit it forever. Smesh is currently destructive  once you extrude or carve, it's baked into the mesh. But that's a feature a mesh editor can *add* (a modifier / edit-history stack), not a fundamental wall.

The reverse is not true. CSG can **never** gain:
- **Per-face materials and real UVs**  its data model has no concept of them.
- **Texturing and baked lighting** without first being converted to a static mesh  which destroys the editability that was its whole point.
- **Organic, non-planar geometry**  terrain, caves, curves, domes  because it is only ever booleans of flat-sided convex brushes.

So the trade is wildly lopsided. CSG's single advantage is something we can build; everything we already have  real UVs, per-face texturing, lightmappable native scene data, and entire categories of geometry CSG cannot even represent  is something CSG can never have. A half-edge mesh editor is simply the strictly better foundation. It's not a coincidence that every serious level editor, Hammer included, is built on one  and Godot's 3D blockout story should be too.
