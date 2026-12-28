---
name: cltplus-ui
description: Build a CLTPLUS teaching-UI module that follows the repository module contract and layout conventions.
---

# Building a CLTPLUS UI module

Read the repository's `AGENTS.md` first; it is the source of truth for the module contract, UI technology, units, core/UI boundary, registry, and test gate.

For a module request:

1. Inspect the registry, neighboring modules, and relevant pure core APIs before editing. Keep the change scoped to the module and its registry entry.
2. Implement the shared `id`, `title`, `buildInputs`, `run`, `buildResults`, and `theory` contract. Keep the computation callable without constructing UI; pass state and results as structs.
3. Build the interface with programmatic `uifigure` and `uigridlayout` in plain-text `.m` files. Organize controls and results in grid layouts, use labels that identify units, and keep display conversion at the UI boundary. Do not use `.mlapp`.
4. Add the module descriptor to the registry; if this is the first UI work and the registry does not exist yet, create it as shared infrastructure rather than adding a shell conditional.
5. Add or update golden tests for each core function before connecting it to the UI. Use approved references or clearly labeled current-output baselines, and report any discrepancy rather than changing the physics silently.

When the requested behavior or an existing result suggests a physics change, stop before altering equations and present the discrepancy for review.
