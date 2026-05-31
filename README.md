# Smesh — a Source 2 / Hammer-style level editor for Godot

A brush-and-mesh level editor that lives **inside** the Godot editor. Draw rooms
on the grid, push and pull the geometry like clay, texture the faces, sculpt
terrain, then press Play and walk through what you just built — all in Godot, on
real editable mesh data, with no export or conversion step.

> Built for the **Godot Tools Jam** game jam.
>
> *The name: Valve's level editor is **Hammer** — a hammer **smashes** things, and
> we're smashing **meshes** into shape. smash + mesh = **Smesh**.*

## 📄 Submission files

- **Devlog / writeup:** [`docs/DEVLOG.md`](docs/DEVLOG.md) — what it does, the problem
  it solves, how it works under the hood, and what's next.
- **Demo video:** linked at the top of the [devlog](docs/DEVLOG.md).

## 📂 What's in this repo

| Path | What it is |
|------|------------|
| **`smesh/`** | **The add-on we built** — the Smesh plugin itself, standalone. This is the deliverable: drop this folder into any Godot 4.x project's `addons/` directory to use Smesh. Its `runtime/` half has no editor dependencies, so levels run in a shipped game with the plugin uninstalled. |
| **`smesh-project/`** | A ready-to-run Godot project to **load up and review the entry**. It bundles a copy of the add-on (in `addons/smesh/`) plus everything needed to try it: a demo map, a simple FPS controller + runtime collision baker for walking the level, and [Kenney prototype textures](https://kenney.nl/) for texturing. The plugin is pre-enabled. *(This project is just jam-review convenience — it'll be dropped once development continues outside the jam.)* |
| `docs/` | The devlog writeup and demo video. |

The add-on lives in two places on purpose: `smesh/` is the clean, copyable plugin,
and `smesh-project/addons/smesh/` is a working copy so the demo project runs as-is.
(`smesh-project/addons/` also bundles **GUT** for the test suite and the Kenney
texture pack for the demo.)

## ▶️ Try it

**To explore the demo map: open `smesh-project/` in Godot 4.6 and just press Play
(F5).** You'll spawn straight into the level built with Smesh and can walk around
to explore it — **WASD** to move, **mouse** to look, **Space** to jump, **Esc** to
free the cursor. That's the whole review flow; no setup needed.

**To try building something yourself:**

1. The Smesh plugin is already enabled, so the **Smesh** dock sits at the bottom of
   the editor (open the `map/test.tscn` scene to edit on a blank `SmeshLevel`).
2. Hit **Box** in the dock and **drag on the grid** to draw a block.
3. Use the dock to extrude, cut, bevel, texture, displace, etc. — then press Play
   again to walk what you made.

To run the test suite (the mesh engine has **178 GUT unit tests**):

```
Godot_v4.6 --headless --path smesh-project -s res://addons/gut/gut_cmdln.gd -gconfig=res://.gutconfig.json
```

## 🛠️ Tech

GDScript, backed by a real **half-edge mesh** (so it can do per-face UVs, organic
geometry, and everything CSG can't). Topology operations are pure, validated
functions covered by unit tests; the editor tooling is layered on top. See the
[devlog](docs/DEVLOG.md) for the full picture.

## License

See [`LICENSE`](LICENSE).
