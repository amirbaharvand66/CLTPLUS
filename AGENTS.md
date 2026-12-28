# CLTPLUS development rules

## Computation and units

- Keep core computations pure: accept and return structs, and do not use UI, globals, plotting, or file I/O in core functions.
- Use one declared, consistent unit system internally: the legacy MPa / mm / N-per-mm / N·mm-per-mm system. Every struct field and UI input must state its unit. Convert to other display units only at the UI boundary.
- Do not silently change physics, equations, defaults, or interpretation. If existing behavior appears inconsistent, document the discrepancy and ask for review before changing it.
- Before wiring any core function into a GUI, add a golden test for that function. Record the reference source and tolerance; distinguish captured current-output baselines from independently validated references.

## UI and modules

- MATLAB R2022a is the minimum supported release.
- Build the teaching UI programmatically with `uifigure` in plain-text `.m` files, using `uigridlayout`. Do not create or use binary `.mlapp` files.
- Every UI module implements the same contract: `id`, `title`, `buildInputs`, `run`, `buildResults`, and `theory`. Pass material, layup, loads, inputs, and results explicitly as structs; keep calculations in pure core functions.
- The app owns one shared material/layup/loads state across modules; modules consume and update that shared state rather than maintaining separate copies.
- Each module's `theory()` supplies its equations, assumptions, and intermediate values for a toggleable theory strip.
- Add modules through the module registry. Do not change the application shell to add an individual module.
- Keep display-unit conversion and presentation in the UI layer; do not let widgets or formatting leak into core calculations.

## Delivery process

- Work proceeds one phase per pull request.
- Pull requests are merged only after human review. Do not use agent merge.
