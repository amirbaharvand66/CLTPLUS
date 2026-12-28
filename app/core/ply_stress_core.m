function results = ply_stress_core(material, layup, loads)
%PLY_STRESS_CORE Return CLT ply stresses and strains without UI side effects.
% Angles are positive counter-clockwise in the legacy transformation
% convention; plies are numbered from bottom to top. Each ply is sampled
% lower-z first and higher-z second. The latter is the legacy even sample.

requiredMaterial = {'E11', 'E22', 'G12', 'v12'};
if ~isstruct(material) || ~isscalar(material)
    error('CLTPlus:InvalidMaterial', 'Material must be a scalar struct.');
end
for k = 1:numel(requiredMaterial)
    name = requiredMaterial{k};
    if ~isfield(material, name) || ~isnumeric(material.(name)) || ...
            ~isreal(material.(name)) || ~isscalar(material.(name)) || ...
            ~isfinite(material.(name))
        error('CLTPlus:InvalidMaterial', ...
            'Material field %s must be a finite real scalar.', name);
    end
end
positiveFields = {'E11', 'E22', 'G12'};
for k = 1:numel(positiveFields)
    if material.(positiveFields{k}) <= 0
        error('CLTPlus:InvalidMaterial', ...
            'Material field %s must be greater than zero.', positiveFields{k});
    end
end
v21 = material.E22 / material.E11 * material.v12;
if ~isfinite(v21) || 1 - v21 * material.v12 <= 0
    error('CLTPlus:InvalidMaterial', ...
        'Material Poisson ratio must satisfy 1 - v12*v21 > 0.');
end

if ~isstruct(layup) || ~isscalar(layup) || ...
        ~isfield(layup, 'angles_deg') || ~isfield(layup, 'thickness_mm')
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
theta = reshape(theta, 1, []);
thickness = reshape(thickness, 1, []);
if numel(theta) ~= numel(thickness)
    error('CLTPlus:InvalidLayup', ...
        'Angle and thickness vectors must have the same number of plies.');
end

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

[A, B, D, Q, z, v21] = abd( ...
    thickness, theta, material.E11, material.E22, ...
    material.G12, material.v12);
[a, b, c, d] = abd_inv(A, B, D);
midplane = [a, b; c, d] * [N; Mloads];
epsilon0 = midplane(1:3);
kappa0 = midplane(4:6);

nPlies = numel(theta);
nSamples = 2 * nPlies;
zSamples = zeros(nSamples, 1);
plyIndex = zeros(nSamples, 1);
angleSamples = zeros(nSamples, 1);
surface = cell(nSamples, 1);
globalStrain = zeros(nSamples, 3);
globalStress = zeros(nSamples, 3);
localStrain = zeros(nSamples, 3);
localStress = zeros(nSamples, 3);
Qbar = zeros(3, 3, nPlies);
R = reuter_matrix();

for ply = 1:nPlies
    Mtransform = transformation_matrix_plane_stress(theta(ply));
    Qbar(:, :, ply) = Mtransform \ Q * R * Mtransform / R;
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
    'A', A, 'B', B, 'D', D, 'Q', Q, 'Qbar', Qbar, ...
    'z_boundaries_mm', z, 'v21', v21, ...
    'angles_deg', theta, 'thickness_mm', thickness, ...
    'N_N_per_mm', N, 'M_Nmm_per_mm', Mloads, ...
    'epsilon0', epsilon0, 'kappa0_per_mm', kappa0, ...
    'ply_index', plyIndex, 'angle_deg', angleSamples, ...
    'surface', {surface}, 'z_mm', zSamples, ...
    'global_strain', globalStrain, 'global_stress_MPa', globalStress, ...
    'local_strain_engineering', localStrain, 'local_stress_MPa', localStress, ...
    'legacy_sample_index', (1:nSamples).');
end
