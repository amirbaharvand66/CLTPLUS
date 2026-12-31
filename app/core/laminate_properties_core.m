function props = laminate_properties_core(materials, layup)
%LAMINATE_PROPERTIES_CORE Pure effective moduli, classification, and ply orientation summary.
%   Supports both a single scalar material struct (legacy calls) and a
%   multi-material library struct array paired with layup.material_ids.
%   Computes laminate ABD stiffness via abd_hybrid_core, compliance blocks
%   (a, d), effective membrane and bending engineering moduli, material-aware
%   symmetry/balance classification, thickness-weighted ply orientation
%   percentages (0 / +45 / -45 / 90 / other, mod 180 deg), per-material
%   thickness breakdown, and warn-only 10% rule guideline notes.
%
%   Internal unit system: MPa, mm, N/mm, N*mm, dimensionless ratios/%.
%   No UI, plotting, printing, file I/O, globals, or popup dialogs.
%
%   Deliberate corrections vs untouched legacy historical files:
%   - moduli/lam_moduli.m: legacy bending Poisson ratios omit minus signs
%     (d(2,1)/d(1,1) and d(1,2)/d(2,2)) and skip bending moduli for
%     'symmetric' laminates. Corrected here to nuxyb = -d(1,2)/d(1,1) and
%     nuyxb = -d(1,2)/d(2,2) for all laminates (flagged when B ~= 0).
%   - moduli/lam_type.m: legacy classifier misclassifies 2-ply [+theta,-theta]
%     as 'symmetric-balanced' and checks counts of positive vs negative
%     angles without matching angle magnitudes or thickness weighting.
%     Replaced here with mod-180, material- and thickness-aware checks.
%   - design_measures/ten_percent_rule.m: legacy routine divides by
%     2*length(t) (summing to 50% max), ignores variable ply thickness,
%     matches angles without mod-180 normalization, and opens msgbox().
%     Corrected here to thickness-weighted percentages summing to 100% with
%     warn-only guideline text (not a failure criterion).

validateStrengths(materials);
hybrid = abd_hybrid_core(materials, layup);

A = hybrid.A;
B = hybrid.B;
D = hybrid.D;
Q_per_ply = hybrid.Q_per_ply;
Qbar = hybrid.Qbar;
z_mm = hybrid.z_mm;
v21_per_ply = hybrid.v21_per_ply;
theta = hybrid.angles_deg;
thickness = hybrid.thickness_mm;
h_mm = hybrid.total_thickness_mm;
plyMatId = hybrid.ply_material_id;
plyMatName = hybrid.ply_material_name;
plyMatIdx = hybrid.ply_material_index;
mats = hybrid.materials;

angleTol = 1e-9;       % deg absolute tolerance
relativeTol = 1e-10;   % relative tolerance

[a_inv, b_inv, c_inv, d_inv] = abd_inv(A, B, D);

% Effective in-plane (membrane) moduli: exact for N with M = 0
membrane = struct( ...
    'Ex_MPa', 1 / (h_mm * a_inv(1, 1)), ...
    'Ey_MPa', 1 / (h_mm * a_inv(2, 2)), ...
    'Gxy_MPa', 1 / (h_mm * a_inv(3, 3)), ...
    'nuxy', -a_inv(1, 2) / a_inv(1, 1), ...
    'nuyx', -a_inv(1, 2) / a_inv(2, 2));

% Effective bending moduli: corrected minus signs on nuxyb and nuyxb
bending = struct( ...
    'Exb_MPa', 12 / (h_mm^3 * d_inv(1, 1)), ...
    'Eyb_MPa', 12 / (h_mm^3 * d_inv(2, 2)), ...
    'Gxyb_MPa', 12 / (h_mm^3 * d_inv(3, 3)), ...
    'nuxyb', -d_inv(1, 2) / d_inv(1, 1), ...
    'nuyxb', -d_inv(1, 2) / d_inv(2, 2));

% Normalize angles modulo 180 to (-90, 90]
normalizedTheta = mod(theta + 90, 180) - 90;
normalizedTheta(abs(normalizedTheta) <= angleTol) = 0;
normalizedTheta(abs(abs(normalizedTheta) - 90) <= angleTol) = 90;

% Material-aware symmetry check: ply i vs ply N + 1 - i
nPlies = numel(theta);
isSymmetric = true;
for ply = 1:floor(nPlies / 2)
    mirror = nPlies + 1 - ply;
    angleMatch = abs(normalizedTheta(ply) - normalizedTheta(mirror)) <= angleTol;
    thicknessMatch = abs(thickness(ply) - thickness(mirror)) <= ...
        relativeTol * max(abs(thickness(ply)), abs(thickness(mirror)));
    materialMatch = strcmp(plyMatId{ply}, plyMatId{mirror});
    if ~(angleMatch && thicknessMatch && materialMatch)
        isSymmetric = false;
        break
    end
end

% Material-aware balance check: per (material_id, |angle| not in {0, 90})
uniquePlyMats = unique(plyMatId, 'stable');
angleMagnitudes = unique(abs(normalizedTheta));
isBalanced = true;
for mIdx = 1:numel(uniquePlyMats)
    matKey = uniquePlyMats{mIdx};
    matMask = strcmp(plyMatId, matKey);
    for k = 1:numel(angleMagnitudes)
        mag = angleMagnitudes(k);
        if mag <= angleTol || abs(mag - 90) <= angleTol
            continue
        end
        posThick = sum(thickness(matMask & normalizedTheta > 0 & ...
            abs(abs(normalizedTheta) - mag) <= angleTol));
        negThick = sum(thickness(matMask & normalizedTheta < 0 & ...
            abs(abs(normalizedTheta) - mag) <= angleTol));
        if posThick == 0 && negThick == 0
            continue
        end
        if abs(posThick - negThick) > relativeTol * max(posThick, negThick)
            isBalanced = false;
            break
        end
    end
    if ~isBalanced
        break
    end
end

if isSymmetric && isBalanced
    classification = 'symmetric-balanced';
elseif isSymmetric
    classification = 'symmetric';
elseif isBalanced
    classification = 'balanced';
else
    classification = 'unsymmetric-unbalanced';
end

% Thickness-weighted ply orientation summary (mod 180 deg; sums to 100%)
is0 = abs(normalizedTheta) <= angleTol;
isP45 = abs(normalizedTheta - 45) <= angleTol;
isM45 = abs(normalizedTheta + 45) <= angleTol;
is90 = abs(normalizedTheta - 90) <= angleTol;
isOther = ~(is0 | isP45 | isM45 | is90);

pct0 = 100 * sum(thickness(is0)) / h_mm;
pctP45 = 100 * sum(thickness(isP45)) / h_mm;
pctM45 = 100 * sum(thickness(isM45)) / h_mm;
pct90 = 100 * sum(thickness(is90)) / h_mm;
pctOther = 100 * sum(thickness(isOther)) / h_mm;

orientation = struct( ...
    'deg_0_pct', pct0, ...
    'deg_p45_pct', pctP45, ...
    'deg_m45_pct', pctM45, ...
    'deg_90_pct', pct90, ...
    'other_pct', pctOther, ...
    'total_pct', pct0 + pctP45 + pctM45 + pct90 + pctOther, ...
    'thickness_0_mm', sum(thickness(is0)), ...
    'thickness_p45_mm', sum(thickness(isP45)), ...
    'thickness_m45_mm', sum(thickness(isM45)), ...
    'thickness_90_mm', sum(thickness(is90)), ...
    'thickness_other_mm', sum(thickness(isOther)), ...
    'bins_below_10pct', {{}});

stdNames = {'0 deg', '+45 deg', '-45 deg', '90 deg'};
stdPcts = [pct0, pctP45, pctM45, pct90];
belowMask = stdPcts < 10 - 1e-12;
orientation.bins_below_10pct = stdNames(belowMask);

% Per-material thickness breakdown (used for hybrid stacks)
isHybrid = numel(uniquePlyMats) > 1;
materialSummary = repmat(struct( ...
    'id', '', 'name', '', 'thickness_mm', 0, 'share_pct', 0), ...
    1, numel(uniquePlyMats));
for k = 1:numel(uniquePlyMats)
    key = uniquePlyMats{k};
    mask = strcmp(plyMatId, key);
    firstPly = find(mask, 1);
    tMat = sum(thickness(mask));
    materialSummary(k) = struct( ...
        'id', key, ...
        'name', plyMatName{firstPly}, ...
        'thickness_mm', tMat, ...
        'share_pct', 100 * tMat / h_mm);
end

% Coupling flags & warn-only notes
stiffnessScale = norm(A, 'fro');
hasBCoupling = norm(B, 'fro') > relativeTol * stiffnessScale * h_mm;
hasA16 = abs(A(1, 3)) > relativeTol * stiffnessScale;
hasA26 = abs(A(2, 3)) > relativeTol * stiffnessScale;

warnings = {};
if ~isSymmetric
    warnings{end + 1} = sprintf( ...
        'Layup is unsymmetric (angle tolerance %.1g deg absolute; thickness tolerance %.1g relative; material-aware).', ...
        angleTol, relativeTol);
end
if ~isBalanced
    warnings{end + 1} = sprintf( ...
        'Layup is unbalanced (positive/negative angle-pair thickness tolerance %.1g relative; angle matching tolerance %.1g deg absolute; per material).', ...
        relativeTol, angleTol);
end
if hasBCoupling
    warnings{end + 1} = sprintf( ...
        'B coupling is non-negligible relative to A and total thickness (relative tolerance %.1g): curvature develops under membrane load (M = 0); effective membrane/bending moduli include coupling effects.', ...
        relativeTol);
end
if hasA16
    warnings{end + 1} = sprintf( ...
        'A16 coupling is non-negligible relative to norm(A) (relative tolerance %.1g).', ...
        relativeTol);
end
if hasA26
    warnings{end + 1} = sprintf( ...
        'A26 coupling is non-negligible relative to norm(A) (relative tolerance %.1g).', ...
        relativeTol);
end

tenPercentNotes = {};
if ~isempty(orientation.bins_below_10pct)
    tenPercentNotes{end + 1} = sprintf( ...
        '10%% rule guideline (not a failure criterion): bins below 10%% by thickness: %s.', ...
        strjoin(orientation.bins_below_10pct, ', '));
end

props = struct( ...
    'A', A, 'B', B, 'D', D, ...
    'a', a_inv, 'b', b_inv, 'c', c_inv, 'd', d_inv, ...
    'Q', Q_per_ply(:, :, 1), ...
    'Q_per_ply', Q_per_ply, ...
    'Qbar', Qbar, 'z_mm', z_mm, ...
    'v21', v21_per_ply(1), ...
    'v21_per_ply', v21_per_ply, ...
    'ply_material_index', plyMatIdx, ...
    'ply_material_id', {plyMatId}, ...
    'ply_material_name', {plyMatName}, ...
    'is_hybrid', isHybrid, ...
    'material_summary', materialSummary, ...
    'materials', mats, ...
    'total_thickness_mm', h_mm, ...
    'angles_deg', theta, 'thickness_mm', thickness, ...
    'normalized_angles_deg', normalizedTheta, ...
    'membrane', membrane, ...
    'bending', bending, ...
    'is_symmetric', isSymmetric, ...
    'is_balanced', isBalanced, ...
    'has_B_coupling', hasBCoupling, ...
    'classification', classification, ...
    'orientation', orientation, ...
    'ten_percent_notes', {tenPercentNotes}, ...
    'warnings', {warnings}, ...
    'tolerances', struct('angle_deg', angleTol, 'relative', relativeTol));
end

function validateStrengths(materials)
if ~isstruct(materials) || isempty(materials) || ~isvector(materials)
    error('CLTPlus:InvalidState', 'Materials must be a nonempty struct scalar or vector.');
end
strengthFields = {'Xt', 'Xc', 'Yt', 'Yc', 'S'};
for k = 1:numel(materials)
    m = materials(k);
    for f = 1:numel(strengthFields)
        name = strengthFields{f};
        if ~isfield(m, name) || ~isnumeric(m.(name)) || ...
                ~isreal(m.(name)) || ~isscalar(m.(name)) || ...
                ~isfinite(m.(name)) || m.(name) <= 0
            error('CLTPlus:InvalidMaterial', ...
                'Material field %s must be a finite positive real scalar.', name);
        end
    end
end
end
