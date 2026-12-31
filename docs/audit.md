# CLTPLUS Phase 0 audit

This audit describes the repository before Phase 0 changes. The inventory below covers the **51 pre-existing `.m` files**; the newly added test file is not part of that baseline inventory. No existing MATLAB source was changed.

## Existing entry-point call graphs

### `cltplus.m`

```text
cltplus.m (script)
├─ clc / clear / close all
├─ addpath(preamble); initials()
│  ├─ set(groot) LaTeX graphics defaults
│  └─ addpath for the source directories
├─ lamina_prop (script)
│  ├─ current default: hard-coded lamina properties and demo layup/load
│  └─ if micro_cal == 'on': fiber_resin_prop → micro_mech_cal
└─ clt(mat, load='nm', global='off', local='off', failure='HR',
       report='off', save_output='off')
   ├─ abd → reuter_matrix, transformation_matrix_plane_stress
   ├─ abd_inv
   ├─ lam_type → lam_moduli
   ├─ compute mid-plane response and per-ply global/local stress/strain
   ├─ selected criterion: hashin → hashin_envelope
   └─ plotting calls for the criterion/legend; optional stress plots,
      clt_report spreadsheet output, and MAT-file save
```

`global='off'` and `local='off'` suppress the stress/strain distribution plots, but do not make the `HR` path plot-free: the criterion creates a figure and the caller also creates plot-based legend entries. Report and save are disabled by this entry-point call.

### `modules/clt.m`

```text
clt(mat, options)
├─ parse options; read material, ply, strength, and load fields
├─ abd → reuter_matrix, transformation_matrix_plane_stress
├─ abd_inv → a, b, c, d
├─ lam_type → lam_moduli
├─ compute through-thickness coordinates, strains, and stresses
├─ optional plot_ge_gs / plot_le_ls
├─ selected failure routine
│  ├─ mstrs / mstrn → failure_type where applicable
│  ├─ tsai_hill
│  └─ hashin
│     (each criterion/envelope also has plotting behavior)
├─ optional clt_report → ten_percent_rule and spreadsheet writes
└─ optional save('clt_output.mat')
```

The criterion paths also print reports to the command window. The plotting and reporting work is currently mixed into the module call rather than isolated behind presentation adapters.

### `modules/lekhnitskii.m`

```text
lekhnitskii(lamina_name, mat, laminate)
├─ read laminate thickness/compliance data and hole loads
├─ compliance_cal → dir_ang_cal → char_eqn_root
├─ h_k_cal and c_k_cal
├─ stress_on_hole
│  ├─ sign_func → d_phi_cal → stress_car → stress_polar
│  └─ figures/plots for Cartesian and polar stresses
├─ stress_on_x / stress_on_y
│  └─ stress calculations and plot_hole
├─ stress_on_distance
└─ displ_on_hole → phi_cal / displ_cal / displ_normalizer
   └─ figures/plots for hole displacement
```

The module fixes the hole radius, angular resolution, plot ranges, and sampled distances in code. The analytical helpers generally calculate arrays, while the entry routine delegates to routines that immediately plot them.

## Proposed mapping to a pure core

- **Laminate stiffness/response:** `abd/abd.m`, `abd/abd_inv.m`, `abd/reuter_matrix.m`, and `abd/transformation_matrix_plane_stress.m` are the clearest initial pure-core candidates. Keep the numeric algorithm separate from `modules/clt.m` option parsing, state assembly, plots, reports, and save behavior.
- **Laminate classification/properties:** `moduli/lam_type.m` and `moduli/lam_moduli.m` are computation candidates. `lam_moduli.m` currently prints a warning for unsupported laminate types; make that outcome an explicit result/error at an approved boundary rather than a core console side effect.
- **Micromechanics:** `micro_mech_prop/micro_mech_cal.m` is a calculation candidate; `fiber_resin_prop.m` and the non-micromechanics branch of `lamina_prop.m` are hard-coded input fixtures/scripts, not a pure reusable material API.
- **Failure:** `failure_criteria/failure_type.m` is a calculation candidate. `mstrs.m`, `mstrn.m`, `tsai_hill.m`, and `hashin.m` mix criterion calculations with figures, plotting, and printed reports; separate the numerical result from those adapters only after their outputs and any discrepancies are reviewed.
- **Lekhnitskii:** calculation helpers such as `compliance_cal`, `dir_ang_cal`, `char_eqn_root`, `h_k_cal`, `c_k_cal`, `phi_cal`, `d_phi_cal`, `stress_car`, `stress_polar`, and `displ_cal` are candidates for a pure numerical API. The `stress_*`, `sigma_*`, `tau_*`, `displ_on_hole`, and `plot_hole` routines currently combine or trigger visualization and should not be treated as pure without inspection and separation.
- **Adapters:** `cltplus.m`, `lamina_prop.m`, `modules/*.m`, `plot_functions/*.m`, criterion envelopes, `export/clt_report.m`, and documentation scripts belong outside the pure core.

This is a proposed boundary, not a claim that the existing functions already satisfy the future struct-in/struct-out API or SI-unit requirement.

## Blockers and observed discrepancies

- **Unit convention decided:** retain the legacy MPa / mm / N-per-mm / N·mm-per-mm system for internal computation. Every struct field and UI input must state its unit, and conversion to other display units belongs only at the UI boundary. Existing density data is documented in tonne/mm³ and must also remain explicitly unit-labeled.
- **Mixed side effects:** core-adjacent module paths use figures, plots, console output, Excel writes, and `save`. There is no existing module registry, shared material/layup/load state contract, or programmatic teaching UI.
- **Potential local-strain assignment discrepancy:** near the end of `modules/clt.m`, `laminate.strsstrn.lclstrn` is assigned `ls`, the local stress array, rather than `le`, the local strain array computed earlier. This appears inconsistent with the field name and remains an open item for a later, separately approved fix; it was not changed.
- **Fixed name in Lekhnitskii input:** `modules/lekhnitskii.m` reads loads from `mat.mat2.lekh` rather than using its `lamina_name` argument to select the material. This remains an open item for a later, separately approved fix; it was not changed.
- **Report behavior:** `export/clt_report.m` deletes the prior `laminate{id}_rpt.xlsx` before writing a replacement and toggles the recycle setting. Review that destructive side effect and its error behavior before GUI wiring; report generation was disabled in the golden-test path.
- **No independent physics reference was supplied.** The current-output values recorded in `tests/test_cltplus_golden.m` are baselines only, not validated references. All captured A/B/D matrices and maximum-stress failure-index/safety-factor values still require textbook or hand verification. The analytical invariants in the tests check structural properties, not absolute correctness of those outputs.
- **Future low-velocity impact scope is not specified here.** No impact implementation or design assumptions are present in this audit.

## Open questions for later implementation

- Which display units should the UI offer for the decided legacy internal unit system, including density and load/moment fields?
- Which textbook/hand-calculation cases and acceptable tolerances will validate each core function beyond captured current output?
- What contract shape and ownership rules should the registry use for shared material, layup, loads, and results?
- Which physical assumptions, laminate damage model, boundary conditions, and validation sources will govern the future low-velocity impact module?

## Source inventory

Flags are `G` = uses a MATLAB global; `P` = plots/creates or annotates figures (including delegated plotting); `I/O` = reads/writes files; `Data` = hard-coded input data, configuration, or physical/numerical settings beyond ordinary formula constants; `Dup` = duplicate function name. `—` means none detected. None of the 51 sources declares a `global`; all function names are unique.

| Path | Signature | Purpose | Flags |
|---|---|---|---|
| `cltplus.m` | script | Main demo driver; initializes paths/data and calls CLT with Hashin-Rotem failure. | G—; P closes existing figures; I/O—; Data demo switches/criterion; Dup— |
| `abd/abd_inv.m` | `[a,b,c,d] = abd_inv(A,B,D)` | Inverts/block-partitions the laminate ABD stiffness matrix. | G—; P—; I/O—; Data—; Dup— |
| `abd/abd.m` | `[A,B,D,Q,z,v21] = abd(t,theta,E11,E22,G12,v12)` | Computes transformed reduced stiffness and laminate A/B/D matrices. | G—; P—; I/O—; Data—; Dup— |
| `abd/reuter_matrix.m` | `[R] = reuter_matrix()` | Returns the Reuter shear-convention matrix. | G—; P—; I/O—; Data—; Dup— |
| `abd/transformation_matrix_plane_stress.m` | `[M] = transformation_matrix_plane_stress(theta)` | Builds the plane-stress ply coordinate transformation. | G—; P—; I/O—; Data—; Dup— |
| `design_measures/ten_percent_rule.m` | `[tag,zero_of_tot,p45_of_tot,m45_of_tot,ninty_of_tot] = ten_percent_rule(t,theta)` | Counts the fractions of 0°, ±45°, and 90° plies. | G—; P may show warning dialog; I/O—; Data angle categories; Dup— |
| `export/clt_report.m` | `clt_report(id,mat,lam,ABD,abd,mbrn,bnd,loading,me0k0,zc,ge,gs,le,ls,fail_rpt,fail_crtrn)` | Writes an Excel CLT report. | G—; P—; I/O deletes/writes `.xlsx`; Data report layout; Dup— |
| `failure_criteria/failure_type.m` | `[ft] = failure_type(type,varargin)` | Labels fiber/matrix/transverse failure for max stress/strain inputs. | G—; P—; I/O—; Data—; Dup— |
| `failure_criteria/hashin_envelope.m` | `hashin_envelope(Xt,Xc,Yt,Yc,S)` | Draws the Hashin-Rotem failure envelope. | G—; P; I/O—; Data—; Dup— |
| `failure_criteria/hashin.m` | `[fail_rpt] = hashin(theta,ls,Xt,Xc,Yt,Yc,S,id)` | Evaluates Hashin-Rotem criterion and formats/plots per-surface results. | G—; P; I/O—; Data—; Dup— |
| `failure_criteria/mstrn_envelope.m` | `mstrn_envelope(v12,v21,Xt,Xc,Yt,Yc,S)` | Draws the maximum-strain failure envelope. | G—; P; I/O—; Data—; Dup— |
| `failure_criteria/mstrn.m` | `[fail_rpt] = mstrn(theta,v12,v21,le,eXt,eXc,eYt,eYc,eXY,ls,Xt,Xc,Yt,Yc,S,id)` | Evaluates maximum strain and formats/plots per-surface results. | G—; P; I/O—; Data—; Dup— |
| `failure_criteria/mstrs_envelope.m` | `mstrs_envelope(Xt,Xc,Yt,Yc,S)` | Draws the maximum-stress failure envelope. | G—; P; I/O—; Data—; Dup— |
| `failure_criteria/mstrs.m` | `[fail_rpt] = mstrs(theta,ls,Xt,Xc,Yt,Yc,S,id)` | Evaluates maximum stress and formats/plots per-surface results. | G—; P; I/O—; Data—; Dup— |
| `failure_criteria/tsai_hill_envelope.m` | `tsai_hill_envelope(Xt,Xc,Yt,Yc,S)` | Draws the Tsai-Hill failure envelope. | G—; P; I/O—; Data—; Dup— |
| `failure_criteria/tsai_hill.m` | `[fail_rpt] = tsai_hill(theta,ls,Xt,Xc,Yt,Yc,S,id)` | Evaluates Tsai-Hill and formats/plots per-surface results. | G—; P; I/O—; Data—; Dup— |
| `lam_prop/lamina_prop.m` | script | Creates default lamina properties, strengths, ply stack, loads, and hole inputs. | G—; P—; I/O—; Data material/strength/layup/load values; Dup— |
| `lekhnitskii/c_k_cal.m` | `[c_k] = c_k_cal(p,p_h,s_k)` | Computes mapped disturbance-field constants. | G—; P—; I/O—; Data—; Dup— |
| `lekhnitskii/char_eqn_root.m` | `[s_k,alpha,beta] = char_eqn_root(r,a)` | Solves the Lekhnitskii characteristic equation. | G—; P—; I/O—; Data—; Dup— |
| `lekhnitskii/compliance_cal.m` | `[S] = compliance_cal(h,a)` | Builds the in-plane compliance matrix from laminate data. | G—; P—; I/O—; Data—; Dup— |
| `lekhnitskii/d_phi_cal.m` | `[d_phi] = d_phi_cal(h_k,s_k,z_k,c_k,delta,sign_delta)` | Evaluates the derivative of the Lekhnitskii potential. | G—; P—; I/O—; Data—; Dup— |
| `lekhnitskii/dir_ang_cal.m` | `[r,a] = dir_ang_cal(S)` | Computes directional and angular parameters from compliance. | G—; P—; I/O—; Data—; Dup— |
| `lekhnitskii/displ_cal.m` | `[displ] = displ_cal(S,s_k,phi)` | Computes displacement components from the potential. | G—; P—; I/O—; Data—; Dup— |
| `lekhnitskii/displ_normalizer.m` | `[split_tmp_con,d] = displ_normalizer(displ)` | Separates and scales maximum displacement magnitude. | G—; P—; I/O—; Data—; Dup— |
| `lekhnitskii/displ_on_hole.m` | `displ_on_hole(S,theta,epsilon,R,alpha,beta,s_k,h_k,c_k)` | Computes and plots displacement around the hole edge. | G—; P; I/O—; Data fixed plot presentation; Dup— |
| `lekhnitskii/h_k_cal.m` | `[h_k] = h_k_cal(p,s_k)` | Computes homogeneous stress-field constants. | G—; P—; I/O—; Data—; Dup— |
| `lekhnitskii/phi_cal.m` | `[phi] = phi_cal(h_k,s_k,z_k,c_k,delta,sign_delta)` | Evaluates the Lekhnitskii potential. | G—; P—; I/O—; Data—; Dup— |
| `lekhnitskii/plot_hole.m` | `plot_hole(c_x,c_y,r)` | Draws a circular hole outline. | G—; P; I/O—; Data plotting resolution; Dup— |
| `lekhnitskii/sigma_r_on_hole.m` | `sigma_r_on_hole(epsilon,theta,R,alpha,beta,s_k,h_k,c_k,mkr)` | Computes/plots radial stress on the hole edge. | G—; P; I/O—; Data—; Dup— |
| `lekhnitskii/sigma_theta_on_hole.m` | `sigma_theta_on_hole(epsilon,theta,R,alpha,beta,s_k,h_k,c_k,mkr)` | Computes/plots hoop stress on the hole edge. | G—; P; I/O—; Data—; Dup— |
| `lekhnitskii/sign_func.m` | `[sign_delta] = sign_func(theta,alpha,beta,x,y,delta)` | Selects the square-root branch/sign for the mapped field. | G—; P—; I/O—; Data—; Dup— |
| `lekhnitskii/stress_car.m` | `[sigma_c] = stress_car(s_k,d_phi)` | Converts potential derivatives to Cartesian stress components. | G—; P—; I/O—; Data—; Dup— |
| `lekhnitskii/stress_on_distance.m` | `stress_on_distance(epsilon,theta,alpha,beta,s_k,h_k,c_k,R)` | Computes and plots stress at selected distances from the hole. | G—; P; I/O—; Data—; Dup— |
| `lekhnitskii/stress_on_hole.m` | `stress_on_hole(epsilon,theta,R,alpha,beta,s_k,h_k,c_k)` | Computes/plots Cartesian and polar hole-edge stresses. | G—; P; I/O—; Data—; Dup— |
| `lekhnitskii/stress_on_x.m` | `stress_on_x(x_min,x_max,y_min,y_max,n,theta,alpha,beta,s_k,h_k,c_k)` | Computes/plots stress along an x-oriented sampling line. | G—; P; I/O—; Data fixed hole-outline radius; Dup— |
| `lekhnitskii/stress_on_y.m` | `stress_on_y(x_min,x_max,y_min,y_max,n,theta,alpha,beta,s_k,h_k,c_k)` | Computes/plots stress along a y-oriented sampling line. | G—; P; I/O—; Data fixed hole-outline radius; Dup— |
| `lekhnitskii/stress_polar.m` | `[sigma_p] = stress_polar(sigma_c,theta)` | Transforms Cartesian stress components to polar components. | G—; P—; I/O—; Data—; Dup— |
| `lekhnitskii/tau_rt_on_hole.m` | `tau_rt_on_hole(epsilon,theta,R,alpha,beta,s_k,h_k,c_k,mkr)` | Computes/plots radial-hoop shear stress on the hole edge. | G—; P; I/O—; Data—; Dup— |
| `lekhnitskii/transformation_matrix.m` | `[M] = transformation_matrix(theta)` | Builds the Cartesian-to-polar stress transformation. | G—; P—; I/O—; Data—; Dup— |
| `micro_mech_prop/fiber_resin_prop.m` | script | Defines the AS4 fiber and 35016 epoxy micromechanical inputs. | G—; P—; I/O—; Data constituent property values; Dup— |
| `micro_mech_prop/micro_mech_cal.m` | `[rho,E11,E22,G12,v12] = micro_mech_cal(micro,method)` | Calculates lamina properties by ROM or Halpin-Tsai. | G—; P—; I/O—; Data—; Dup— |
| `modules/clt.m` | `[laminate] = clt(mat,varargin)` | Calculates laminate response and dispatches plotting, failure, report, and save options. | G—; P; I/O optional report/save; Data option defaults; Dup— |
| `modules/lekhnitskii.m` | `lekhnitskii(lamina_name,mat,laminate)` | Orchestrates the circular-hole Lekhnitskii calculation and visualizations. | G—; P delegated; I/O—; Data radius/resolution/ranges/distances; Dup— |
| `moduli/lam_moduli.m` | `[mbrn,bnd] = lam_moduli(B,D,a,d,h,lam_typ)` | Computes membrane and bending engineering moduli for supported laminate types. | G—; P—; I/O—; Data—; Dup— |
| `moduli/lam_type.m` | `[lam_typ] = lam_type(t,theta)` | Classifies laminate symmetry/balance from its ply stack. | G—; P—; I/O—; Data—; Dup— |
| `plot_functions/disp_ply_angle.m` | `disp_ply_angle(t,theta,zc)` | Annotates ply angles on an existing plot. | G—; P; I/O—; Data—; Dup— |
| `plot_functions/plot_ge_gs.m` | `plot_ge_gs(ge,gs,zc,t,theta,id)` | Plots through-thickness global strain and stress. | G—; P; I/O—; Data fixed plot styling; Dup— |
| `plot_functions/plot_le_ls.m` | `plot_le_ls(le,ls,zc,t,theta,id)` | Plots through-thickness local strain and stress. | G—; P; I/O—; Data fixed plot styling; Dup— |
| `preamble/cltplus_doc.m` | `cltplus_doc()` | Prints CLTPLUS input/options documentation. | G—; P—; I/O—; Data documentation text; Dup— |
| `preamble/initials.m` | `initials()` | Sets global graphics defaults and adds source directories to the MATLAB path. | G—; P graphics defaults; I/O—; Data directory/style config; Dup— |
| `preamble/lekhnitskii_doc.m` | `lekhnitskii_doc()` | Prints Lekhnitskii input and method documentation. | G—; P—; I/O—; Data documentation text; Dup— |

## Phase 2.1: teaching-core maximum criteria correction

The teaching core in `app/core/failure_criteria_core.m` now selects a single positive allowable for each normal component from its sign. Maximum-stress FI is the maximum of `abs(sigma1)/Xt` in fiber tension or `abs(sigma1)/Xc` in compression, `abs(sigma2)/Yt` in matrix tension or `abs(sigma2)/Yc` in compression, and `abs(tau12)/S`. Maximum-strain uses the corresponding positive `eXt/eXc` and `eYt/eYc` allowables plus `eXY`. This deliberately differs from the historical `failure_criteria/mstrs.m` and `failure_criteria/mstrn.m`, whose FI includes both signs' denominators regardless of the component sign.

The maximum-criterion failure status now comes from its FI (`FI >= 1`). This also corrects the historical maximum-strain compression status behavior, which compared absolute compression strain against negative compression allowables and could report failure when FI was below one. Tsai-Hill's boundary is also `FI >= 1`; its interaction equation and the sign-selected Tsai-Hill and Hashin-Rotem formulas remain unchanged. Hashin-Rotem mode reporting remains unchanged.

Maximum-stress and maximum-strain `mode` values now identify the governing component and sign even below failure (`Fiber tension`, `Fiber compression`, `Matrix tension`, `Matrix compression`, or `Shear`); a zero state reports `None`. The UI consumes these core modes rather than recomputing a separate governing ratio. The legacy `modules/clt.m` and all `failure_criteria/*.m` files remain untouched historical implementations. Their differing outputs are intentional and covered by explicit deviation tests; the corrected references are derived from the core's local stress/strain states and the stated sign-selected formulas, not represented as independently validated physical references.

## Phase 5: effective moduli, classification, orientation summary, and MoS

The pure core `app/core/laminate_properties_core.m` now supplies effective membrane and bending engineering moduli, symmetry/balance classification, thickness-weighted ply orientation percentages, and warn-only 10% rule notes for `app/modules/CltAbdModule.m`. The legacy files `moduli/lam_moduli.m`, `moduli/lam_type.m`, and `design_measures/ten_percent_rule.m` remain untouched as historical implementations, with the following deliberate corrections:

- **Effective bending Poisson ratios (`moduli/lam_moduli.m`):** legacy lines 48–49 omit minus signs (`d(2,1)/d(1,1)` and `d(1,2)/d(2,2)`), and lines 29–35 skip bending moduli for `'symmetric'` laminates. The new core computes `nuxyb = -d(1,2)/d(1,1)` and `nuyxb = -d(1,2)/d(2,2)` (plus `Exb`, `Eyb`, `Gxyb`) for all laminates and explicitly flags extension–bending coupling when `B ~= 0`.
- **Symmetry and balance classification (`moduli/lam_type.m`):** legacy code misclassifies 2-ply `[+theta, -theta]` laminates as `'symmetric-balanced'`, ignores angle normalization modulo 180°, and compares counts of positive vs negative angles without matching angle magnitudes or thicknesses. The new core normalizes angles modulo 180° (`1e-9` deg abs tolerance), checks ply `i` vs `N+1-i` angle and thickness (`1e-10` rel tolerance) for symmetry, and checks thickness-weighted `+mag` vs `-mag` pairs (excluding `0°`/`90°`) for balance.
- **Ply orientation summary and 10% rule (`design_measures/ten_percent_rule.m`):** legacy code divides by `2 * length(t)` (capping total share at 50%), counts plies instead of thickness, matches angles without modulo-180 normalization, and invokes `msgbox()`. The new core computes thickness-weighted shares in `0 / +45 / -45 / 90 / other` bins (modulo 180°, summing to 100%) and emits a warn-only guideline note (not a failure criterion) with no popup dialog.
- **Margins of safety (`app/modules/PlyStressFailureModule.m`):** exposes `MoS = RF - 1` for the governing result and every criterion in the summary text (and `results.criterion_summary`) without adding a 15th column to the already tight 14-column table at `1280×800`. Critical selection remains minimum `RF`.
