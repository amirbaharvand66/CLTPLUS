function results = ply_stress_core(materials, layup, loads)
%PLY_STRESS_CORE Return CLT ply stresses and strains without UI side effects.
%   Accepts either a single scalar material struct (legacy calls) or a
%   multi-material library struct array paired with layup.material_ids.
%   Uses abd_hybrid_core for hybrid A, B, D and per-ply Q_k / Qbar_k.
%
%   Angles are positive counter-clockwise in the legacy transformation
%   convention; plies are numbered from bottom to top. Each ply is sampled
%   lower-z first and higher-z second. The latter is the legacy even sample.

if ~isstruct(loads) || ~isscalar(loads) || ...
        ~isfield(loads, 'N') || ~isfield(loads, 'M')
    error('CLTPlus:InvalidLoads', 'Loads must contain N and M vectors.');
end
N = loads.N;
Mloads = loads.M;
if ~isnumeric(N) || ~isreal(N) || numel(N) ~= 3 || any(~isfinite(N(:)))
    error('CLTPlus:InvalidLoads', 'N must contain three finite real N/mm values.');
end
if ~isnumeric(Mloads) || ~isreal(Mloads) || numel(Mloads) ~= 3 || ...
        any(~isfinite(Mloads(:)))
    error('CLTPlus:InvalidLoads', ...
        'M must contain three finite real N*mm/mm values.');
end
N = N(:);
Mloads = Mloads(:);

hybrid = abd_hybrid_core(materials, layup);
A = hybrid.A;
B = hybrid.B;
D = hybrid.D;
Q_per_ply = hybrid.Q_per_ply;
Qbar = hybrid.Qbar;
z = hybrid.z_mm;
theta = hybrid.angles_deg;
thickness = hybrid.thickness_mm;
plyMatIdx = hybrid.ply_material_index;
plyMatId = hybrid.ply_material_id;
plyMatName = hybrid.ply_material_name;
mats = hybrid.materials;

[a, b, c, d] = abd_inv(A, B, D);
midplane = [a, b; c, d] * [N; Mloads];
epsilon0 = midplane(1:3);
kappa0 = midplane(4:6);

nPlies = numel(theta);
nSamples = 2 * nPlies;
zSamples = zeros(nSamples, 1);
plyIndex = zeros(nSamples, 1);
angleSamples = zeros(nSamples, 1);
sampleMatIdx = zeros(nSamples, 1);
sampleMatId = cell(nSamples, 1);
sampleMatName = cell(nSamples, 1);
surface = cell(nSamples, 1);
globalStrain = zeros(nSamples, 3);
globalStress = zeros(nSamples, 3);
localStrain = zeros(nSamples, 3);
localStress = zeros(nSamples, 3);
R = reuter_matrix();

for ply = 1:nPlies
    Mtransform = transformation_matrix_plane_stress(theta(ply));
    for surfaceIndex = 1:2
        sample = 2 * ply - 2 + surfaceIndex;
        if surfaceIndex == 1
            zSamples(sample) = z(ply);
            surface{sample} = 'Bottom';
        else
            zSamples(sample) = z(ply + 1);
            surface{sample} = 'Top';
        end
        plyIndex(sample) = ply;
        angleSamples(sample) = theta(ply);
        sampleMatIdx(sample) = plyMatIdx(ply);
        sampleMatId{sample} = plyMatId{ply};
        sampleMatName{sample} = plyMatName{ply};

        globalStrain(sample, :) = ...
            (epsilon0 + zSamples(sample) * kappa0).';
        globalStress(sample, :) = ...
            (Qbar(:, :, ply) * globalStrain(sample, :).').';

        % Reuter conversion makes the third strain component engineering
        % shear gamma12 (not tensor shear gamma12/2).
        localStrain(sample, :) = ...
            (R * Mtransform / R * globalStrain(sample, :).').';
        localStress(sample, :) = ...
            (Mtransform * globalStress(sample, :).').';
    end
end

results = struct( ...
    'A', A, 'B', B, 'D', D, ...
    'Q', Q_per_ply(:, :, 1), ...
    'Q_per_ply', Q_per_ply, ...
    'Qbar', Qbar, ...
    'z_boundaries_mm', z, ...
    'v21', hybrid.v21_per_ply(1), ...
    'v21_per_ply', hybrid.v21_per_ply, ...
    'angles_deg', theta, 'thickness_mm', thickness, ...
    'materials', mats, ...
    'is_hybrid', numel(unique(plyMatId)) > 1, ...
    'ply_material_index', sampleMatIdx, ...
    'ply_material_id', {sampleMatId}, ...
    'ply_material_name', {sampleMatName}, ...
    'N_N_per_mm', N, 'M_Nmm_per_mm', Mloads, ...
    'epsilon0', epsilon0, 'kappa0_per_mm', kappa0, ...
    'ply_index', plyIndex, 'angle_deg', angleSamples, ...
    'surface', {surface}, 'z_mm', zSamples, ...
    'global_strain', globalStrain, 'global_stress_MPa', globalStress, ...
    'local_strain_engineering', localStrain, 'local_stress_MPa', localStress, ...
    'legacy_sample_index', (1:nSamples).');
end
