function results = lekhnitskii_core(materials, layup, loads, inputs)
%LEKHNITSKII_CORE Pure circular/elliptical-hole Lekhnitskii solver.
%   Computes the 2D generalized plane-stress field, strains, displacements,
%   stress concentration factor Kt, optional isotropic circular finite-width
%   correction (FWC), optional point-stress criterion (PSC) notched strength
%   ratio, load-frame rotation phi, and ply-by-ply first-ply-failure (FPF)
%   maximum-strain margin of safety (MoS = RF - 1) around a circular or
%   elliptical hole in an infinite thin laminate plate.
%
%   Internal unit system: MPa, mm, N/mm, N*mm/mm (dimensionless strain).
%   No UI, plotting, printing, file I/O, globals, or Symbolic Math Toolbox.
%
%   References:
%   - Lekhnitskii, S. G. (1968), Anisotropic Plates, Ch. VI, Sec. 18 & 37
%     (general quartic, elliptical conformal map, tip Kt formula).
%   - Inglis, C. E. (1913) & Muskhelishvili, N. I. (1953), Some Basic
%     Problems of the Mathematical Theory of Elasticity, Sec. 82a
%     (exact isotropic circular & elliptical complex potentials).
%   - Kirsch, G. (1898) & Lame (1852) (isotropic circular hole & pressure).
%   - Whitney, J. M. & Nuismer, R. J. (1974), J. Compos. Mater. 8:253-265
%     (isotropic circular FWC & point-stress criterion PSC, d0).
%   - Note: Tan, S. C. (1988), J. Compos. Mater. 22(11):1080-1097 eqs.
%     (13)-(16) could not be directly verified against the original paper;
%     therefore anisotropic/elliptical FWC is NOT applied (flagged in notes).
%   - Existing repo report: reports/lekhnitskii/lekhnitskii.tex.
%
%   Sign & rotation conventions:
%   - Positive internal pressure p_i > 0 pushes outward on the hole wall,
%     producing compressive normal stress sigma_n = -p_i and tau_nt = 0
%     around both circular and elliptical boundaries. This matches legacy
%     c_k_cal for circles despite Sec. 4.4 prose in lekhnitskii.tex.
%   - Rotation phi (deg, CCW): remote stress is defined in a load frame
%     rotated +phi CCW from the laminate x-axis, transformed into the
%     laminate frame via M(-phi). All output angles theta are measured CCW
%     from the laminate x-axis. phi = 0 reproduces Phase 4a bit-compatibly.
%
%   Scope limits (Phase 4b):
%   - Self-equilibrating hole-edge tractions only (A_k = 0); pin-loaded
%     holes (nonzero resultant force Rx, Ry) are deferred.
%   - For unsymmetric laminates (B ~= 0), S = a/h is a membrane-only
%     approximation and is explicitly flagged in results.notes.

% Validate required inputs
validateInputs(materials, layup, loads, inputs);

% Laminate ABD stiffness and compliance from hybrid core (single-material compatible)
hybrid = abd_hybrid_core(materials, layup);
A = hybrid.A;
B = hybrid.B;
D = hybrid.D;
Q_per_ply = hybrid.Q_per_ply;
Q = Q_per_ply(:, :, 1);
z_mm = hybrid.z_mm;
v21 = hybrid.v21_per_ply(1);
theta_ply = hybrid.angles_deg;
h_mm = hybrid.total_thickness_mm;
plyMatIdx = hybrid.ply_material_index;
plyMatId = hybrid.ply_material_id;
plyMatName = hybrid.ply_material_name;
mats = hybrid.materials;
is_hybrid = numel(unique(plyMatId)) > 1;

[a_inv, ~, ~, ~] = abd_inv(A, B, D);
S_per_MPa = a_inv / h_mm; % 1/MPa (mm^2/N)

S11 = S_per_MPa(1, 1);
S12 = S_per_MPa(1, 2);
S16 = S_per_MPa(1, 3);
S22 = S_per_MPa(2, 2);
S26 = S_per_MPa(2, 3);
S66 = S_per_MPa(3, 3);

effective = struct( ...
    'Ex_MPa', 1 / S11, ...
    'Ey_MPa', 1 / S22, ...
    'Gxy_MPa', 1 / S66, ...
    'nuxy', -S12 / S11, ...
    'nuyx', -S12 / S22);

% Branch thresholds
branch_threshold = 1e-6;
aniso_threshold = 1e-10;
b_coupling_threshold = 1e-10;

stiffnessScale = norm(A, 'fro');
is_unsymmetric_B = norm(B, 'fro') > b_coupling_threshold * stiffnessScale * h_mm;
aniso_ratio = max(abs(S16), abs(S26)) / max([abs(S11), abs(S22), abs(S66)]);
has_S16_S26 = aniso_ratio > aniso_threshold;

% Hole geometry (backward-compatible with Phase 4a radius_mm)
[hole_type, a_mm, b_mm] = resolveGeometry(inputs);
is_circular = abs(a_mm - b_mm) <= 1e-12 * max(a_mm, b_mm);
R_mm = a_mm;
if ~is_circular
    R_mm = max(a_mm, b_mm);
end
L_mm = max(a_mm, b_mm);
a_norm = a_mm / L_mm;
b_norm = b_mm / L_mm;

% Load source & load-frame rotation phi (deg CCW from laminate x-axis)
load_source = 'shared';
if isfield(inputs, 'load_source')
    load_source = char(inputs.load_source);
end
if strcmp(load_source, 'shared')
    remote_load_frame_MPa = loads.N(:) / h_mm;
else
    remote_load_frame_MPa = inputs.remote_stress_MPa(:);
end

rotation_deg = 0;
if isfield(inputs, 'rotation_deg')
    rotation_deg = inputs.rotation_deg;
end
if rotation_deg == 0
    remote_stress_MPa = remote_load_frame_MPa;
else
    remote_stress_MPa = transformStress(remote_load_frame_MPa.', -rotation_deg).';
end

p_i_MPa = 0;
if isfield(inputs, 'internal_pressure_MPa')
    p_i_MPa = inputs.internal_pressure_MPa;
end

fourier_MPa = zeros(4, 1);
if isfield(inputs, 'hole_traction_fourier_MPa')
    fourier_MPa = inputs.hole_traction_fourier_MPa(:);
end
hole_traction_MPa = fourier_MPa + [p_i_MPa; 0; 0; p_i_MPa];

plate_width_mm = Inf;
if isfield(inputs, 'plate_width_mm') && ~isempty(inputs.plate_width_mm)
    plate_width_mm = inputs.plate_width_mm;
end

d0_mm = 0;
if isfield(inputs, 'd0_mm')
    d0_mm = inputs.d0_mm;
end

n_theta = 360;
if isfield(inputs, 'n_theta')
    n_theta = round(inputs.n_theta);
end

% Notes (rendered inside Results panel; no top-level warnings field)
notes = {};
if is_unsymmetric_B
    notes{end + 1} = sprintf( ...
        ['Membrane-only approximation: laminate is unsymmetric (B ~= 0; ', ...
         'norm(B)/(norm(A)*h) = %.3e > %.1g). S = a/h ignores bending coupling.'], ...
        norm(B, 'fro') / (stiffnessScale * h_mm), b_coupling_threshold);
end
if strcmp(load_source, 'shared') && any(abs(loads.M(:)) > 0)
    notes{end + 1} = ...
        'Shared bending moments M are ignored by the 2D plane-stress hole solution (N/h only).';
end
if is_hybrid
    notes{end + 1} = sprintf( ...
        'Hybrid laminate (%d materials): S = a/h from hybrid ABD; edge FPF evaluated per ply with its own Q_k and strengths.', ...
        numel(unique(plyMatId)));
end
if rotation_deg ~= 0
    notes{end + 1} = sprintf( ...
        ['Remote stress transformed from load frame rotated phi = %.4g deg CCW ', ...
         'into laminate frame; all theta angles are in the laminate frame.'], ...
        rotation_deg);
end

% Directionality and angularity parameters (orthotropic reference)
r_dir = sqrt(S22 / S11);
a_ang = 0.5 * (2 * S12 + S66) / S11;

% General anisotropic quartic characteristic equation (Lekhnitskii 1968, Sec. 18):
% S11*s^4 - 2*S16*s^3 + (2*S12 + S66)*s^2 - 2*S26*s + S22 = 0
poly_coeffs = [1, -2 * S16 / S11, (2 * S12 + S66) / S11, -2 * S26 / S11, S22 / S11];
all_roots = roots(poly_coeffs);
pos_roots = all_roots(imag(all_roots) > 0);
if numel(pos_roots) ~= 2
    error('CLTPlus:InvalidLekhnitskiiRoots', ...
        'Characteristic equation did not yield two roots with positive imaginary part.');
end
sort_keys = [real(pos_roots(:)), imag(pos_roots(:))];
[~, idx] = sortrows(sort_keys, [1, 2]);
s_k = pos_roots(idx);
root_separation = abs(s_k(1) - s_k(2));

% Select solver branch
is_isotropic = ~has_S16_S26 && ...
    max(abs(s_k(1) - 1i), abs(s_k(2) - 1i)) < branch_threshold;

if is_isotropic
    solver_branch = 'isotropic';
    if is_circular
        model = buildIsotropicCircularModel( ...
            remote_stress_MPa, hole_traction_MPa, effective);
        model.kind = 'isotropic-circular';
    else
        model = buildIsotropicEllipticalModel( ...
            a_norm, b_norm, remote_stress_MPa, p_i_MPa, effective);
        model.kind = 'isotropic-elliptical';
        if any(abs(fourier_MPa) > 0)
            notes{end + 1} = ...
                'Core-only Fourier hole traction [Xc,Xs,Yc,Ys] is applied only to circular or anisotropic branches; ignored on isotropic ellipse.';
        end
    end
elseif root_separation < branch_threshold
    error('CLTPlus:DegenerateLekhnitskiiRoots', ...
        ['Repeated non-isotropic characteristic roots detected (|s1 - s2| = %.3e < %.1g). ', ...
         'This degenerate case is not supported by the current solver.'], ...
        root_separation, branch_threshold);
else
    if has_S16_S26
        solver_branch = 'anisotropic';
        notes{end + 1} = sprintf( ...
            ['General anisotropic solver active (S16/S26 ratio = %.3e > %.1g): ', ...
             'solved full quartic characteristic equation.'], ...
            aniso_ratio, aniso_threshold);
    else
        solver_branch = 'orthotropic';
    end
    model = buildAnisotropicModel( ...
        S_per_MPa, s_k, a_norm, b_norm, remote_stress_MPa, p_i_MPa, fourier_MPa);
    model.kind = 'anisotropic';
end

% Sample parametric angles around hole edge (exact hits at 0, 90, 180, 270)
theta_deg = (0:(n_theta - 1)).' * (360 / n_theta);
x_edge_mm = a_mm * cosd(theta_deg);
y_edge_mm = b_mm * sind(theta_deg);
% Outward normal angle psi = atan2(a*sin(theta), b*cos(theta))
% Reduces identically to theta when a == b.
normal_angle_deg = atan2d(a_mm * sind(theta_deg), b_mm * cosd(theta_deg));

[stress_global_MPa, stress_polar_MPa, displacement_mm] = evaluateField( ...
    model, L_mm, a_norm, b_norm, x_edge_mm, y_edge_mm, ...
    theta_deg, normal_angle_deg, true);

% Global engineering strains and boundary-aligned strains around hole edge
strain_global = (S_per_MPa * stress_global_MPa.').'; % [ex, ey, gxy]
strain_polar = zeros(n_theta, 3); % [en, et, gnt]
for k = 1:n_theta
    c = cosd(normal_angle_deg(k));
    s = sind(normal_angle_deg(k));
    ex = strain_global(k, 1);
    ey = strain_global(k, 2);
    gxy = strain_global(k, 3);
    strain_polar(k, 1) = ex * c^2 + ey * s^2 + gxy * s * c;
    strain_polar(k, 2) = ex * s^2 + ey * c^2 - gxy * s * c;
    strain_polar(k, 3) = 2 * (ey - ex) * s * c + gxy * (c^2 - s^2);
end

% Infinite-plate stress concentration factor Kt (max remote principal stress ref)
px = remote_stress_MPa(1);
py = remote_stress_MPa(2);
pxy = remote_stress_MPa(3);
avg_p = 0.5 * (px + py);
rad_p = hypot(0.5 * (px - py), pxy);
Kt_ref_MPa = max(abs([avg_p + rad_p, avg_p - rad_p]));

sigma_theta = stress_polar_MPa(:, 2);
[sigma_theta_max_MPa, idx_smax] = max(sigma_theta);
[sigma_theta_min_MPa, idx_smin] = min(sigma_theta);
if Kt_ref_MPa > 0
    Kt = max(abs(sigma_theta)) / Kt_ref_MPa;
else
    Kt = NaN;
end

eps_theta = strain_polar(:, 2);
[eps_theta_max, idx_emax] = max(eps_theta);
[eps_theta_min, idx_emin] = min(eps_theta);

% Finite-width correction (FWC)
width_ratio = 0;
fwc = 1;
fwc_applied = false;
fwc_status = 'infinite';
if isfinite(plate_width_mm)
    width_ratio = 2 * b_mm / plate_width_mm;
    if is_isotropic && is_circular
        % Whitney & Nuismer (1974) / Peterson gross-section isotropic circular FWC
        fwc = (2 + (1 - width_ratio)^3) / (3 * (1 - width_ratio));
        fwc_applied = true;
        fwc_status = 'isotropic-circular';
        if width_ratio > 0.5
            notes{end + 1} = sprintf( ...
                ['FWC validity exceeded: 2R/W = %.3g > 0.5 (isotropic circular ', ...
                 'FWC formula is valid for 2R/W <= 0.5).'], width_ratio);
        end
    else
        fwc = 1;
        fwc_applied = false;
        fwc_status = 'not-applied-anisotropic-or-elliptical';
        notes{end + 1} = ...
            ['Anisotropic / elliptical FWC not applied (Tan 1988 eqs. 13-16 require ', ...
             'verification against the original paper; isotropic circular FWC applies ', ...
             'only to isotropic/quasi-isotropic circular holes).'];
        if width_ratio > 0.5
            notes{end + 1} = sprintf( ...
                'Note: opening-to-width ratio 2b/W = %.3g > 0.5 (finite-width effects significant).', ...
                width_ratio);
        end
    end
end
Kt_finite = fwc * Kt;

% Point-stress criterion (PSC) at net-section point (0, b + d0)
psc = struct( ...
    'active', d0_mm > 0, ...
    'd0_mm', d0_mm, ...
    'eval_point_mm', [0, b_mm + d0_mm], ...
    'sigma_x_at_d0_MPa', NaN, ...
    'sigma_ref_MPa', abs(px), ...
    'strength_ratio', NaN, ...
    'definition', 'sigma_N/sigma_0 = |sigma_x_inf| / (FWC * |sigma_x(0, b + d0)|)');
if d0_mm > 0
    [sg_d0, ~, ~] = evaluateField( ...
        model, L_mm, a_norm, b_norm, 0, b_mm + d0_mm, 90, 90, false);
    psc.sigma_x_at_d0_MPa = sg_d0(1);
    if abs(px) == 0
        notes{end + 1} = ...
            'PSC ratio is N/A when laminate-frame sigma_x_inf = 0 (defined for x-axis tension/compression at (0, b + d0)).';
    elseif abs(sg_d0(1)) > 0
        psc.strength_ratio = abs(px) / (fwc * abs(sg_d0(1)));
        if abs(py) > 0.01 * abs(px) || abs(pxy) > 0.01 * abs(px)
            notes{end + 1} = ...
                ['PSC ratio uses |sigma_x_inf| / (FWC * |sigma_x(0, b + d0)|) ', ...
                 '(strictly defined for uniaxial x-loading; interpret with caution under biaxial/shear loads).'];
        end
    end
end

% Ply-by-ply FPF maximum-strain evaluation at hole edge (caller-side per-material grouping)
n_plies = numel(theta_ply);
n_total = n_theta * n_plies;
local_strain_all = zeros(n_total, 3);
local_stress_all = zeros(n_total, 3);
sample_theta_deg = zeros(n_total, 1);
sample_ply_index = zeros(n_total, 1);
sample_ply_angle_deg = zeros(n_total, 1);
sample_mat_idx = zeros(n_total, 1);
sample_mat_id = cell(n_total, 1);
sample_mat_name = cell(n_total, 1);

R_mat = reuter_matrix();
ply_transforms = cell(n_plies, 1);
for ply = 1:n_plies
    M_ply = transformation_matrix_plane_stress(theta_ply(ply));
    ply_transforms{ply} = R_mat * M_ply / R_mat;
end

row = 0;
for it = 1:n_theta
    eg = strain_global(it, :).';
    for ply = 1:n_plies
        row = row + 1;
        el = ply_transforms{ply} * eg;
        sl = Q_per_ply(:, :, ply) * el;
        local_strain_all(row, :) = el.';
        local_stress_all(row, :) = sl.';
        sample_theta_deg(row) = theta_deg(it);
        sample_ply_index(row) = ply;
        sample_ply_angle_deg(row) = theta_ply(ply);
        sample_mat_idx(row) = plyMatIdx(ply);
        sample_mat_id{row} = plyMatId{ply};
        sample_mat_name{row} = plyMatName{ply};
    end
end

ms_fi = zeros(n_total, 1);
ms_rf = inf(n_total, 1);
ms_failed = false(n_total, 1);
ms_mode = repmat({''}, n_total, 1);
firstAllowable = struct();
uniqueMatIndices = unique(sample_mat_idx);
for k = 1:numel(uniqueMatIndices)
    mIdx = uniqueMatIndices(k);
    mask = sample_mat_idx == mIdx;
    subCriteria = failure_criteria_core( ...
        struct('local_stress_MPa', local_stress_all(mask, :), ...
               'local_strain_engineering', local_strain_all(mask, :)), ...
        mats(mIdx));
    ms_fi(mask) = subCriteria.maximum_strain.failure_index;
    ms_rf(mask) = subCriteria.maximum_strain.reserve_factor;
    ms_failed(mask) = subCriteria.maximum_strain.failed;
    ms_mode(mask) = subCriteria.maximum_strain.mode;
    if k == 1
        firstAllowable = subCriteria.allowable_strain;
    end
end
ms_mos = ms_rf - 1;

[crit_rf, crit_row] = min(ms_rf);
max_strain = struct( ...
    'failure_index', ms_fi(crit_row), ...
    'reserve_factor', crit_rf, ...
    'margin_of_safety', crit_rf - 1, ...
    'failed', ms_failed(crit_row), ...
    'mode', ms_mode{crit_row}, ...
    'critical_ply', sample_ply_index(crit_row), ...
    'critical_ply_angle_deg', sample_ply_angle_deg(crit_row), ...
    'critical_material_id', sample_mat_id{crit_row}, ...
    'critical_material_name', sample_mat_name{crit_row}, ...
    'critical_theta_deg', sample_theta_deg(crit_row), ...
    'allowable_strain', firstAllowable, ...
    'fi_by_theta', max(reshape(ms_fi, n_plies, n_theta), [], 1).', ...
    'rf_by_theta', min(reshape(ms_rf, n_plies, n_theta), [], 1).', ...
    'mos_by_theta', min(reshape(ms_mos, n_plies, n_theta), [], 1).');

% Decay sampling along +x (r/a) and +y (r/b) axes
axis_max_ratio = 5;
if d0_mm > 0
    axis_max_ratio = max(axis_max_ratio, 1.2 * (1 + d0_mm / b_mm));
end
axis_r_over_R = linspace(1, axis_max_ratio, 200).';
[x_axis_stress_MPa, ~, ~] = evaluateField( ...
    model, L_mm, a_norm, b_norm, axis_r_over_R * a_mm, zeros(size(axis_r_over_R)), ...
    zeros(size(axis_r_over_R)), zeros(size(axis_r_over_R)), false);
[y_axis_stress_MPa, ~, ~] = evaluateField( ...
    model, L_mm, a_norm, b_norm, zeros(size(axis_r_over_R)), axis_r_over_R * b_mm, ...
    90 * ones(size(axis_r_over_R)), 90 * ones(size(axis_r_over_R)), false);

% Optional arbitrary exterior query points (x_mm, y_mm)
eval_results = struct( ...
    'points_mm', zeros(0, 2), ...
    'stress_global_MPa', zeros(0, 3), ...
    'stress_polar_MPa', zeros(0, 3), ...
    'displacement_mm', zeros(0, 2));
if isfield(inputs, 'eval_points_mm') && ~isempty(inputs.eval_points_mm)
    pts = inputs.eval_points_mm;
    theta_pts = atan2d(pts(:, 2) / b_mm, pts(:, 1) / a_mm);
    normal_pts = atan2d(pts(:, 2), pts(:, 1));
    [s_g, s_p, d_p] = evaluateField( ...
        model, L_mm, a_norm, b_norm, pts(:, 1), pts(:, 2), ...
        theta_pts, normal_pts, false);
    eval_results = struct( ...
        'points_mm', pts, ...
        'stress_global_MPa', s_g, ...
        'stress_polar_MPa', s_p, ...
        'displacement_mm', d_p);
end

% Assemble results struct (no top-level warnings field per Phase 4 decision)
results = struct( ...
    'hole_type', hole_type, ...
    'a_mm', a_mm, ...
    'b_mm', b_mm, ...
    'radius_mm', R_mm, ...
    'plate_width_mm', plate_width_mm, ...
    'width_ratio', width_ratio, ...
    'fwc', fwc, ...
    'fwc_applied', fwc_applied, ...
    'fwc_status', fwc_status, ...
    'd0_mm', d0_mm, ...
    'psc', psc, ...
    'rotation_deg', rotation_deg, ...
    'remote_load_frame_MPa', remote_load_frame_MPa, ...
    'total_thickness_mm', h_mm, ...
    'load_source', load_source, ...
    'remote_stress_MPa', remote_stress_MPa, ...
    'internal_pressure_MPa', p_i_MPa, ...
    'hole_traction_fourier_MPa', fourier_MPa, ...
    'hole_traction_combined_MPa', hole_traction_MPa, ...
    'theta_deg', theta_deg, ...
    'normal_angle_deg', normal_angle_deg, ...
    'x_edge_mm', x_edge_mm, ...
    'y_edge_mm', y_edge_mm, ...
    'stress_global_MPa', stress_global_MPa, ...
    'stress_polar_MPa', stress_polar_MPa, ...
    'strain_global', strain_global, ...
    'strain_polar', strain_polar, ...
    'displacement_mm', displacement_mm, ...
    'Kt', Kt, ...
    'Kt_finite', Kt_finite, ...
    'Kt_ref_MPa', Kt_ref_MPa, ...
    'sigma_theta_max_MPa', sigma_theta_max_MPa, ...
    'theta_at_sigma_max_deg', theta_deg(idx_smax), ...
    'sigma_theta_min_MPa', sigma_theta_min_MPa, ...
    'theta_at_sigma_min_deg', theta_deg(idx_smin), ...
    'eps_theta_max', eps_theta_max, ...
    'theta_at_eps_max_deg', theta_deg(idx_emax), ...
    'eps_theta_min', eps_theta_min, ...
    'theta_at_eps_min_deg', theta_deg(idx_emin), ...
    'max_strain', max_strain, ...
    'axis_r_over_R', axis_r_over_R, ...
    'x_axis_stress_MPa', x_axis_stress_MPa, ...
    'y_axis_stress_MPa', y_axis_stress_MPa, ...
    'eval', eval_results, ...
    'effective', effective, ...
    'is_hybrid', is_hybrid, ...
    'is_unsymmetric_B', is_unsymmetric_B, ...
    'has_S16_S26', has_S16_S26, ...
    'solver_branch', solver_branch, ...
    'notes', {notes}, ...
    'intermediates', struct( ...
        'A_N_per_mm', A, ...
        'B_N', B, ...
        'D_Nmm', D, ...
        'Q_MPa', Q, ...
        'z_mm', z_mm, ...
        'v21', v21, ...
        'S_per_MPa', S_per_MPa, ...
        'r_dir', r_dir, ...
        'a_ang', a_ang, ...
        'roots_s', s_k, ...
        'root_separation', root_separation, ...
        'branch_threshold', branch_threshold, ...
        'aniso_ratio', aniso_ratio, ...
        'aniso_threshold', aniso_threshold, ...
        'solver_branch', solver_branch, ...
        'fwc', fwc, ...
        'fwc_status', fwc_status, ...
        'width_ratio', width_ratio, ...
        'd0_mm', d0_mm, ...
        'rotation_deg', rotation_deg, ...
        'h_k', model.h_k, ...
        'c_k', model.c_k));
end

function [hole_type, a_mm, b_mm] = resolveGeometry(inputs)
if isfield(inputs, 'hole_type')
    hole_type = char(inputs.hole_type);
elseif isfield(inputs, 'a_mm') && isfield(inputs, 'b_mm') && ...
        abs(inputs.a_mm - inputs.b_mm) > 1e-12 * max(inputs.a_mm, inputs.b_mm)
    hole_type = 'elliptical';
else
    hole_type = 'circular';
end

if isfield(inputs, 'a_mm')
    a_mm = inputs.a_mm;
    if strcmp(hole_type, 'circular')
        b_mm = a_mm;
    elseif isfield(inputs, 'b_mm')
        b_mm = inputs.b_mm;
    else
        b_mm = a_mm;
    end
else
    a_mm = inputs.radius_mm;
    b_mm = inputs.radius_mm;
end
end

function model = buildIsotropicCircularModel(remote_stress_MPa, hole_traction_MPa, effective)
% Exact Muskhelishvili / Kirsch / Lame circular-hole potentials (unit radius).
px = remote_stress_MPa(1);
py = remote_stress_MPa(2);
pxy = remote_stress_MPa(3);
Xc = hole_traction_MPa(1);
Xs = hole_traction_MPa(2);
Yc = hole_traction_MPa(3);
Ys = hole_traction_MPa(4);

gamma = 0.25 * (px + py);
gamma_p = 0.5 * (py - px + 2i * pxy);
alpha_1 = 0.5 * ((Xc + Ys) + 1i * (Yc - Xs));
alpha_m1 = 0.5 * ((Xc - Ys) + 1i * (Yc + Xs));

B_coef = alpha_m1 - conj(gamma_p);
C_coef = -2 * gamma - conj(alpha_1);
D_coef = B_coef;

mu = effective.Gxy_MPa;
kappa = (3 - effective.nuxy) / (1 + effective.nuxy);

model = struct( ...
    'gamma', gamma, ...
    'gamma_p', gamma_p, ...
    'B', B_coef, ...
    'C', C_coef, ...
    'D', D_coef, ...
    'mu', mu, ...
    'kappa', kappa, ...
    'h_k', [gamma; gamma_p], ...
    'c_k', [B_coef; C_coef]);
end

function model = buildIsotropicEllipticalModel( ...
    a_norm, b_norm, remote_stress_MPa, p_i_MPa, effective)
% Exact Muskhelishvili (1953) Sec. 82a conformal-map potentials for ellipse:
%   z = omega(zeta) = R_iso * (zeta + m / zeta), |zeta| >= 1.
px = remote_stress_MPa(1);
py = remote_stress_MPa(2);
pxy = remote_stress_MPa(3);

R_iso = 0.5 * (a_norm + b_norm);
m = (a_norm - b_norm) / (a_norm + b_norm);
gamma = 0.25 * (px + py);
gamma_p = 0.5 * (py - px + 2i * pxy);
alpha = -(gamma + p_i_MPa) * m - conj(gamma_p);

mu = effective.Gxy_MPa;
kappa = (3 - effective.nuxy) / (1 + effective.nuxy);

model = struct( ...
    'R_iso', R_iso, ...
    'm', m, ...
    'gamma', gamma, ...
    'gamma_p', gamma_p, ...
    'alpha', alpha, ...
    'p_i', p_i_MPa, ...
    'mu', mu, ...
    'kappa', kappa, ...
    'h_k', [gamma; gamma_p], ...
    'c_k', [alpha; m]);
end

function model = buildAnisotropicModel( ...
    S_per_MPa, s_k, a_norm, b_norm, remote_stress_MPa, p_i_MPa, fourier_MPa)
S11 = S_per_MPa(1, 1);
S12 = S_per_MPa(1, 2);
S16 = S_per_MPa(1, 3);
S22 = S_per_MPa(2, 2);
S26 = S_per_MPa(2, 3);

% Displacement influence coefficients (Lekhnitskii 1968, Sec. 18)
u_k = S11 * s_k.^2 + S12 - S16 * s_k;
v_k = S12 * s_k + S22 ./ s_k - S26;
w_k = v_k - s_k .* u_k;

px = remote_stress_MPa(1);
py = remote_stress_MPa(2);
pxy = remote_stress_MPa(3);
Xc = fourier_MPa(1);
Xs = fourier_MPa(2);
Yc = fourier_MPa(3);
Ys = fourier_MPa(4);

% Exact 4x4 real linear system for homogeneous constants h_k (zero rotation)
M_h = [ ...
    2 * real(s_k(1)^2), -2 * imag(s_k(1)^2), 2 * real(s_k(2)^2), -2 * imag(s_k(2)^2); ...
    2,                  0,                  2,                  0; ...
    -2 * real(s_k(1)),  2 * imag(s_k(1)),   -2 * real(s_k(2)),  2 * imag(s_k(2)); ...
    real(w_k(1)),       -imag(w_k(1)),      real(w_k(2)),       -imag(w_k(2))];
rhs_h = [px; py; pxy; 0];
sol_h = M_h \ rhs_h;
h_k = [sol_h(1) + 1i * sol_h(2); sol_h(3) + 1i * sol_h(4)];

% Closed-form 2x2 double solve for mapped elliptical disturbance constants c_k
% Exact uniform internal pressure p_i > 0 gives sigma_n = -p_i, tau_nt = 0
% on any ellipse (X,Y)*ds = p_i*(dy, -dx) -> -(p_i + p_y)*a_norm, -i*(p_i + p_x)*b_norm.
b1 = 0.5 * ((1i * Yc - Ys) - (py + p_i_MPa) * a_norm + 1i * pxy * b_norm);
b2 = 0.5 * ((-1i * Xc + Xs) + pxy * a_norm - 1i * (px + p_i_MPa) * b_norm);
denom = s_k(2) - s_k(1);
c_k = [ ...
    (s_k(2) * b1 - b2) / denom; ...
    (b2 - s_k(1) * b1) / denom];

model = struct( ...
    's_k', s_k, ...
    'u_k', u_k, ...
    'v_k', v_k, ...
    'h_k', h_k, ...
    'c_k', c_k);
end

function [stress_global, stress_polar, displ_mm] = evaluateField( ...
    model, L_mm, a_norm, b_norm, x_mm, y_mm, theta_deg, normal_angle_deg, is_on_edge)
n_pts = numel(x_mm);
stress_global = zeros(n_pts, 3);
stress_polar = zeros(n_pts, 3);
displ_mm = zeros(n_pts, 2);

x_norm = x_mm / L_mm;
y_norm = y_mm / L_mm;

if strcmp(model.kind, 'isotropic-circular')
    for i = 1:n_pts
        z = x_norm(i) + 1i * y_norm(i);
        phi = model.gamma * z + model.B / z;
        dphi = model.gamma - model.B / z^2;
        ddphi = 2 * model.B / z^3;
        psi = model.gamma_p * z + model.C / z + model.D / z^3;
        dpsi = model.gamma_p - model.C / z^2 - 3 * model.D / z^4;

        sum_s = 4 * real(dphi);
        diff_s = 2 * (conj(z) * ddphi + dpsi);
        stress_global(i, :) = [ ...
            0.5 * (sum_s - real(diff_s)), ...
            0.5 * (sum_s + real(diff_s)), ...
            0.5 * imag(diff_s)];

        uv = (model.kappa * phi - z * conj(dphi) - conj(psi)) / (2 * model.mu);
        displ_mm(i, :) = L_mm * [real(uv), imag(uv)];
        stress_polar(i, :) = transformStress(stress_global(i, :), normal_angle_deg(i));
    end
    return
end

if strcmp(model.kind, 'isotropic-elliptical')
    R_iso = model.R_iso;
    m = model.m;
    for i = 1:n_pts
        z = x_norm(i) + 1i * y_norm(i);
        if is_on_edge
            zeta = exp(1i * deg2rad(theta_deg(i)));
        else
            disc = sqrt(z^2 - 4 * R_iso^2 * m);
            r1 = (z + disc) / (2 * R_iso);
            r2 = (z - disc) / (2 * R_iso);
            if abs(r2) > abs(r1)
                zeta = r2;
            else
                zeta = r1;
            end
        end

        omega = R_iso * (zeta + m / zeta);
        domega = R_iso * (1 - m / zeta^2);
        ddomega = 2 * R_iso * m / zeta^3;

        phi = R_iso * (model.gamma * zeta + model.alpha / zeta);
        dphi = R_iso * (model.gamma - model.alpha / zeta^2);
        ddphi = 2 * R_iso * model.alpha / zeta^3;

        N_fn = 1 / zeta + m * zeta;
        dN_fn = m - 1 / zeta^2;
        D_fn = 1 - m / zeta^2;
        dD_fn = 2 * m / zeta^3;

        psi = R_iso * (-(model.p_i * m + conj(model.alpha)) * zeta - ...
            (model.p_i + model.gamma) / zeta) - (N_fn * dphi) / D_fn;
        dpsi = R_iso * (-(model.p_i * m + conj(model.alpha)) + ...
            (model.p_i + model.gamma) / zeta^2) - ...
            ((dN_fn * dphi + N_fn * ddphi) * D_fn - N_fn * dphi * dD_fn) / D_fn^2;

        Phi = dphi / domega;
        dPhi = (ddphi * domega - dphi * ddomega) / domega^2;
        Psi = dpsi / domega;

        sum_s = 4 * real(Phi);
        diff_s = 2 * (conj(omega) * (dPhi / domega) + Psi);
        stress_global(i, :) = [ ...
            0.5 * (sum_s - real(diff_s)), ...
            0.5 * (sum_s + real(diff_s)), ...
            0.5 * imag(diff_s)];

        uv = (model.kappa * phi - (omega / conj(domega)) * conj(dphi) - conj(psi)) / ...
            (2 * model.mu);
        displ_mm(i, :) = L_mm * [real(uv), imag(uv)];
        stress_polar(i, :) = transformStress(stress_global(i, :), normal_angle_deg(i));
    end
    return
end

% General anisotropic / orthotropic elliptical conformal mapping
s_k = model.s_k;
h_k = model.h_k;
c_k = model.c_k;
u_k = model.u_k;
v_k = model.v_k;
coef_p = a_norm - 1i * s_k * b_norm;
coef_m = a_norm + 1i * s_k * b_norm;

for i = 1:n_pts
    z_k = x_norm(i) + s_k * y_norm(i);
    if is_on_edge
        zeta_val = exp(1i * deg2rad(theta_deg(i)));
        zeta_k = [zeta_val; zeta_val];
    else
        % Exterior root selection: |zeta_k| >= 1 (unique since Im(s_k) > 0)
        disc = sqrt(z_k.^2 - a_norm^2 - s_k.^2 * b_norm^2);
        r1 = (z_k + disc) ./ coef_p;
        r2 = (z_k - disc) ./ coef_p;
        zeta_k = r1;
        pick_r2 = abs(r2) > abs(r1);
        zeta_k(pick_r2) = r2(pick_r2);
    end

    % d(zeta_k^-1) / dz_k = -2 / ((a - i*s_k*b)*zeta_k^2 - (a + i*s_k*b))
    d_inv_zeta = -2 ./ (coef_p .* zeta_k.^2 - coef_m);
    d_phi = h_k + c_k .* d_inv_zeta;
    phi = h_k .* z_k + c_k ./ zeta_k;

    stress_global(i, :) = stress_car_from_dphi(s_k, d_phi);
    stress_polar(i, :) = transformStress(stress_global(i, :), normal_angle_deg(i));
    displ_mm(i, :) = L_mm * [ ...
        2 * real(sum(u_k .* phi)), ...
        2 * real(sum(v_k .* phi))];
end
end

function sigma_c = stress_car_from_dphi(s_k, d_phi)
% Extracted verbatim from legacy lekhnitskii/stress_car.m (no path dependency).
sigma_x = 2 * real(sum(s_k.^2 .* d_phi));
sigma_y = 2 * real(sum(d_phi));
tau_xy = -2 * real(sum(s_k .* d_phi));
sigma_c = [sigma_x, sigma_y, tau_xy];
end

function sigma_p = transformStress(sigma_c, angle_deg)
c = cosd(angle_deg);
s = sind(angle_deg);
M = [ ...
    c^2,    s^2,     2 * s * c; ...
    s^2,    c^2,    -2 * s * c; ...
    -s * c, s * c,   c^2 - s^2];
sigma_p = (M * sigma_c.').';
end

function validateInputs(materials, layup, loads, inputs)
if ~isstruct(materials) || isempty(materials) || ~isvector(materials) || ...
        ~isstruct(layup) || ~isscalar(layup) || ...
        ~isstruct(loads) || ~isscalar(loads) || ...
        ~isstruct(inputs) || ~isscalar(inputs)
    error('CLTPlus:InvalidLekhnitskiiInput', ...
        'Materials must be a nonempty struct array; layup, loads, and inputs must be scalar structs.');
end

requiredMaterial = {'E11', 'E22', 'G12', 'v12', 'Xt', 'Xc', 'Yt', 'Yc', 'S'};
positiveMaterial = {'E11', 'E22', 'G12', 'Xt', 'Xc', 'Yt', 'Yc', 'S'};
for mIdx = 1:numel(materials)
    material = materials(mIdx);
    for k = 1:numel(requiredMaterial)
        name = requiredMaterial{k};
        if ~isfield(material, name) || ~isFiniteRealScalar(material.(name))
            error('CLTPlus:InvalidLekhnitskiiInput', ...
                'Material field %s must be a finite real scalar.', name);
        end
    end
    for k = 1:numel(positiveMaterial)
        name = positiveMaterial{k};
        if material.(name) <= 0
            error('CLTPlus:InvalidLekhnitskiiInput', ...
                'Material field %s must be greater than zero.', name);
        end
    end
    v21 = material.E22 / material.E11 * material.v12;
    if ~isfinite(v21) || 1 - material.v12 * v21 <= 0
        error('CLTPlus:InvalidLekhnitskiiInput', ...
            'Material Poisson ratio must satisfy 1 - v12*v21 > 0.');
    end
end

if ~isfield(layup, 'angles_deg') || ~isfield(layup, 'thickness_mm')
    error('CLTPlus:InvalidLekhnitskiiInput', ...
        'Layup must contain angles_deg and thickness_mm.');
end
theta = layup.angles_deg;
thickness = layup.thickness_mm;
if ~isnumeric(theta) || ~isreal(theta) || ~isvector(theta) || ...
        isempty(theta) || any(~isfinite(theta))
    error('CLTPlus:InvalidLekhnitskiiInput', ...
        'Layup angles_deg must be a nonempty vector of finite real degrees.');
end
if ~isnumeric(thickness) || ~isreal(thickness) || ~isvector(thickness) || ...
        isempty(thickness) || any(~isfinite(thickness)) || any(thickness <= 0)
    error('CLTPlus:InvalidLekhnitskiiInput', ...
        'Layup thickness_mm must be a nonempty vector of finite positive mm.');
end
if numel(theta) ~= numel(thickness)
    error('CLTPlus:InvalidLekhnitskiiInput', ...
        'Layup angles_deg and thickness_mm must have the same number of plies.');
end

if ~isfield(loads, 'N') || ~isfield(loads, 'M')
    error('CLTPlus:InvalidLekhnitskiiInput', ...
        'Loads must contain N and M vectors.');
end
if ~isnumeric(loads.N) || ~isreal(loads.N) || numel(loads.N) ~= 3 || ...
        any(~isfinite(loads.N(:)))
    error('CLTPlus:InvalidLekhnitskiiInput', ...
        'Loads N must contain three finite real N/mm values.');
end
if ~isnumeric(loads.M) || ~isreal(loads.M) || numel(loads.M) ~= 3 || ...
        any(~isfinite(loads.M(:)))
    error('CLTPlus:InvalidLekhnitskiiInput', ...
        'Loads M must contain three finite real N*mm/mm values.');
end

% Geometry validation
if isfield(inputs, 'hole_type')
    if ~(ischar(inputs.hole_type) || ...
            (isstring(inputs.hole_type) && isscalar(inputs.hole_type)))
        error('CLTPlus:InvalidLekhnitskiiInput', ...
            'Hole type must be ''circular'' or ''elliptical''.');
    end
    ht = char(inputs.hole_type);
    if ~any(strcmp(ht, {'circular', 'elliptical'}))
        error('CLTPlus:InvalidLekhnitskiiInput', ...
            'Hole type must be ''circular'' or ''elliptical''.');
    end
end

if isfield(inputs, 'a_mm')
    if ~isFiniteRealScalar(inputs.a_mm) || inputs.a_mm <= 0
        error('CLTPlus:InvalidLekhnitskiiInput', ...
            'Semi-axis a (mm) must be a finite positive scalar.');
    end
    a_val = inputs.a_mm;
    if isfield(inputs, 'hole_type') && strcmp(char(inputs.hole_type), 'circular')
        b_val = a_val;
    elseif isfield(inputs, 'b_mm')
        if ~isFiniteRealScalar(inputs.b_mm) || inputs.b_mm <= 0
            error('CLTPlus:InvalidLekhnitskiiInput', ...
                'Semi-axis b (mm) must be a finite positive scalar.');
        end
        b_val = inputs.b_mm;
    else
        b_val = a_val;
    end
else
    if ~isfield(inputs, 'radius_mm') || ~isFiniteRealScalar(inputs.radius_mm) || ...
            inputs.radius_mm <= 0
        error('CLTPlus:InvalidLekhnitskiiInput', ...
            'Hole radius (mm) must be a finite positive scalar.');
    end
    a_val = inputs.radius_mm;
    b_val = inputs.radius_mm;
end

% Finite-width validation (blank / Inf allowed)
if isfield(inputs, 'plate_width_mm') && ~isempty(inputs.plate_width_mm)
    W = inputs.plate_width_mm;
    if ~isnumeric(W) || ~isreal(W) || ~isscalar(W) || isnan(W) || ...
            (isfinite(W) && W <= 2 * b_val) || W <= 0
        error('CLTPlus:InvalidLekhnitskiiInput', ...
            'Plate width W (mm) must be Inf or strictly greater than 2*b.');
    end
end

% Characteristic distance d0 validation
if isfield(inputs, 'd0_mm')
    if ~isFiniteRealScalar(inputs.d0_mm) || inputs.d0_mm < 0
        error('CLTPlus:InvalidLekhnitskiiInput', ...
            'Characteristic distance d0 (mm) must be a finite scalar >= 0.');
    end
end

% Rotation angle validation
if isfield(inputs, 'rotation_deg')
    if ~isFiniteRealScalar(inputs.rotation_deg)
        error('CLTPlus:InvalidLekhnitskiiInput', ...
            'Rotation angle phi (deg) must be a finite real scalar.');
    end
end

load_source = 'shared';
if isfield(inputs, 'load_source')
    if ~(ischar(inputs.load_source) || ...
            (isstring(inputs.load_source) && isscalar(inputs.load_source)))
        error('CLTPlus:InvalidLekhnitskiiInput', ...
            'Load source must be ''shared'' or ''custom''.');
    end
    load_source = char(inputs.load_source);
    if ~any(strcmp(load_source, {'shared', 'custom'}))
        error('CLTPlus:InvalidLekhnitskiiInput', ...
            'Load source must be ''shared'' or ''custom''.');
    end
end
if strcmp(load_source, 'custom')
    if ~isfield(inputs, 'remote_stress_MPa') || ...
            ~isnumeric(inputs.remote_stress_MPa) || ...
            ~isreal(inputs.remote_stress_MPa) || ...
            numel(inputs.remote_stress_MPa) ~= 3 || ...
            any(~isfinite(inputs.remote_stress_MPa(:)))
        error('CLTPlus:InvalidLekhnitskiiInput', ...
            'Custom remote stress must contain three finite real MPa values.');
    end
end

if isfield(inputs, 'internal_pressure_MPa') && ...
        ~isFiniteRealScalar(inputs.internal_pressure_MPa)
    error('CLTPlus:InvalidLekhnitskiiInput', ...
        'Internal pressure (MPa) must be a finite real scalar.');
end

if isfield(inputs, 'hole_traction_fourier_MPa')
    f = inputs.hole_traction_fourier_MPa;
    if ~isnumeric(f) || ~isreal(f) || numel(f) ~= 4 || any(~isfinite(f(:)))
        error('CLTPlus:InvalidLekhnitskiiInput', ...
            'Fourier hole traction must contain four finite real MPa values [Xc, Xs, Yc, Ys].');
    end
end

if isfield(inputs, 'n_theta')
    n_theta = inputs.n_theta;
    if ~isFiniteRealScalar(n_theta) || n_theta < 12 || n_theta ~= floor(n_theta)
        error('CLTPlus:InvalidLekhnitskiiInput', ...
            'Angular sample count n_theta must be an integer >= 12.');
    end
end

if isfield(inputs, 'eval_points_mm') && ~isempty(inputs.eval_points_mm)
    pts = inputs.eval_points_mm;
    if ~isnumeric(pts) || ~isreal(pts) || size(pts, 2) ~= 2 || any(~isfinite(pts(:)))
        error('CLTPlus:InvalidLekhnitskiiInput', ...
            'Evaluation points must be a finite real M-by-2 array in mm.');
    end
    ellipse_r = (pts(:, 1) / a_val).^2 + (pts(:, 2) / b_val).^2;
    if any(ellipse_r < 1 - 1e-12)
        error('CLTPlus:InvalidLekhnitskiiInput', ...
            'Evaluation points must lie on or outside the hole boundary.');
    end
end
end

function tf = isFiniteRealScalar(value)
tf = isnumeric(value) && isreal(value) && isscalar(value) && isfinite(value);
end
