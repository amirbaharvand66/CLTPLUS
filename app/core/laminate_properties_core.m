function props = laminate_properties_core(material, layup)
%LAMINATE_PROPERTIES_CORE Pure effective moduli, classification, and ply orientation summary.
%   Computes laminate ABD stiffness, compliance blocks (a, d), effective
%   in-plane (membrane) and flexural (bending) engineering moduli, accurate
%   symmetry/balance classification, thickness-weighted ply orientation
%   percentages (0 / +45 / -45 / 90 / other, mod 180 deg), and warn-only
%   10% rule guideline notes.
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
%     Replaced here with mod-180, thickness-weighted symmetry/balance checks.
%   - design_measures/ten_percent_rule.m: legacy routine divides by
%     2*length(t) (summing to 50% max), ignores variable ply thickness,
%     matches angles without mod-180 normalization, and opens msgbox().
%     Corrected here to thickness-weighted percentages summing to 100% with
%     warn-only guideline text (not a failure criterion).

validateInputs(material, layup);

theta = reshape(layup.angles_deg, 1, []);
thickness = reshape(layup.thickness_mm, 1, []);
h_mm = sum(thickness);
angleTol = 1e-9;       % deg absolute tolerance
relativeTol = 1e-10;   % relative tolerance

[A, B, D, Q, z_mm, v21] = abd( ...
    thickness, theta, material.E11, material.E22, ...
    material.G12, material.v12);
[a_inv, b_inv, c_inv, d_inv] = abd_inv(A, B, D);

nPlies = numel(theta);
Qbar = zeros(3, 3, nPlies);
for ply = 1:nPlies
    [plyA, ~, ~] = abd(thickness(ply), theta(ply), ...
        material.E11, material.E22, material.G12, material.v12);
    Qbar(:, :, ply) = plyA / thickness(ply);
end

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

% Symmetry check: ply i vs ply N + 1 - i (angle mod 180 and thickness)
isSymmetric = true;
for ply = 1:floor(nPlies / 2)
    mirror = nPlies + 1 - ply;
    angleMatch = abs(normalizedTheta(ply) - normalizedTheta(mirror)) <= angleTol;
    thicknessMatch = abs(thickness(ply) - thickness(mirror)) <= ...
        relativeTol * max(abs(thickness(ply)), abs(thickness(mirror)));
    if ~(angleMatch && thicknessMatch)
        isSymmetric = false;
        break
    end
end

% Balance check: thickness-weighted +mag vs -mag for mag not in {0, 90}
angleMagnitudes = unique(abs(normalizedTheta));
isBalanced = true;
for k = 1:numel(angleMagnitudes)
    mag = angleMagnitudes(k);
    if mag <= angleTol || abs(mag - 90) <= angleTol
        continue
    end
    posThick = sum(thickness(normalizedTheta > 0 & ...
        abs(abs(normalizedTheta) - mag) <= angleTol));
    negThick = sum(thickness(normalizedTheta < 0 & ...
        abs(abs(normalizedTheta) - mag) <= angleTol));
    if abs(posThick - negThick) > relativeTol * max(posThick, negThick)
        isBalanced = false;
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

% Coupling flags & warn-only notes
stiffnessScale = norm(A, 'fro');
hasBCoupling = norm(B, 'fro') > relativeTol * stiffnessScale * h_mm;
hasA16 = abs(A(1, 3)) > relativeTol * stiffnessScale;
hasA26 = abs(A(2, 3)) > relativeTol * stiffnessScale;

warnings = {};
if ~isSymmetric
    warnings{end + 1} = sprintf( ...
        'Layup is unsymmetric (angle tolerance %.1g deg absolute; thickness tolerance %.1g relative).', ...
        angleTol, relativeTol);
end
if ~isBalanced
    warnings{end + 1} = sprintf( ...
        'Layup is unbalanced (positive/negative angle-pair thickness tolerance %.1g relative; angle matching tolerance %.1g deg absolute).', ...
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
    'Q', Q, 'Qbar', Qbar, 'z_mm', z_mm, 'v21', v21, ...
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

function validateInputs(material, layup)
if ~isstruct(material) || ~isscalar(material) || ...
        ~isstruct(layup) || ~isscalar(layup)
    error('CLTPlus:InvalidState', 'Material and layup must be scalar structs.');
end

materialFields = {'E11', 'E22', 'G12', 'v12', 'Xt', 'Xc', 'Yt', 'Yc', 'S'};
for k = 1:numel(materialFields)
    name = materialFields{k};
    if ~isfield(material, name) || ~isnumeric(material.(name)) || ...
            ~isreal(material.(name)) || ~isscalar(material.(name)) || ...
            ~isfinite(material.(name))
        error('CLTPlus:InvalidMaterial', ...
            'Material field %s must be a finite real scalar.', name);
    end
end
positiveFields = {'E11', 'E22', 'G12', 'Xt', 'Xc', 'Yt', 'Yc', 'S'};
for k = 1:numel(positiveFields)
    name = positiveFields{k};
    if material.(name) <= 0
        error('CLTPlus:InvalidMaterial', ...
            'Material field %s must be greater than zero.', name);
    end
end
v21 = material.E22 / material.E11 * material.v12;
if ~isfinite(v21) || 1 - v21 * material.v12 <= 0
    error('CLTPlus:InvalidMaterial', ...
        'Material Poisson ratio v12 must satisfy 1 - v12*v21 > 0.');
end

if ~isfield(layup, 'angles_deg') || ~isfield(layup, 'thickness_mm')
    error('CLTPlus:InvalidLayup', ...
        'Layup must contain angles_deg and thickness_mm.');
end
theta = layup.angles_deg;
thickness = layup.thickness_mm;
if ~isnumeric(theta) || ~isreal(theta) || ~isvector(theta) || ...
        isempty(theta) || any(~isfinite(theta))
    error('CLTPlus:InvalidLayup', ...
        'Ply angles must be a nonempty vector of finite real degrees.');
end
if ~isnumeric(thickness) || ~isreal(thickness) || ~isvector(thickness) || ...
        isempty(thickness) || any(~isfinite(thickness)) || any(thickness <= 0)
    error('CLTPlus:InvalidLayup', ...
        'Ply thicknesses must be a nonempty vector of finite positive millimetres.');
end
if numel(theta) ~= numel(thickness)
    error('CLTPlus:InvalidLayup', ...
        'The angle and thickness vectors must have the same number of plies.');
end
end
