function results = abd_hybrid_core(materials, layup)
%ABD_HYBRID_CORE Pure per-ply multi-material laminate ABD calculator.
%   Accepts either a scalar material struct (single-material compatibility)
%   or a nonempty struct array of named materials with unique nonempty .id
%   fields. Uses layup.material_ids when present; otherwise assigns every
%   ply to materials(1). Legacy abd/abd.m remains untouched.
%
%   Internal unit system: MPa, mm, N/mm, N*mm.
%   No UI, plotting, printing, file I/O, or globals.

[mats, matIds, matNames] = normalizeMaterials(materials);
[theta, thickness, plyMatIdx] = validateAndMapLayup(layup, matIds);

nPlies = numel(theta);
h_mm = sum(thickness);
z_mm = zeros(1, nPlies + 1);
z_mm(1) = -h_mm / 2;
for ply = 1:nPlies
    z_mm(ply + 1) = z_mm(ply) + thickness(ply);
end

R = reuter_matrix();
Q_per_ply = zeros(3, 3, nPlies);
Qbar = zeros(3, 3, nPlies);
v21_per_ply = zeros(1, nPlies);
plyMatId = cell(1, nPlies);
plyMatName = cell(1, nPlies);

A = zeros(3, 3);
B = zeros(3, 3);
D = zeros(3, 3);

for ply = 1:nPlies
    mIdx = plyMatIdx(ply);
    m = mats(mIdx);
    v21 = m.E22 / m.E11 * m.v12;
    denom = 1 - m.v12 * v21;
    Q_k = [ ...
        m.E11 / denom,         v21 * m.E11 / denom, 0; ...
        v21 * m.E11 / denom,   m.E22 / denom,       0; ...
        0,                     0,                   m.G12];
    M = transformation_matrix_plane_stress(theta(ply));
    Qbar_k = M \ Q_k * R * M / R;

    z0 = z_mm(ply);
    z1 = z_mm(ply + 1);
    A = A + Qbar_k * (z1 - z0);
    B = B + 0.5 * Qbar_k * (z1^2 - z0^2);
    D = D + (1 / 3) * Qbar_k * (z1^3 - z0^3);

    Q_per_ply(:, :, ply) = Q_k;
    Qbar(:, :, ply) = Qbar_k;
    v21_per_ply(ply) = v21;
    plyMatId{ply} = matIds{mIdx};
    plyMatName{ply} = matNames{mIdx};
end

results = struct( ...
    'A', A, ...
    'B', B, ...
    'D', D, ...
    'Q_per_ply', Q_per_ply, ...
    'Qbar', Qbar, ...
    'z_mm', z_mm, ...
    'v21_per_ply', v21_per_ply, ...
    'ply_material_index', plyMatIdx, ...
    'ply_material_id', {plyMatId}, ...
    'ply_material_name', {plyMatName}, ...
    'total_thickness_mm', h_mm, ...
    'angles_deg', theta, ...
    'thickness_mm', thickness, ...
    'materials', mats);
end

function [mats, ids, names] = normalizeMaterials(materials)
if ~isstruct(materials) || isempty(materials) || ~isvector(materials)
    error('CLTPlus:InvalidMaterial', ...
        'Materials must be a nonempty struct scalar or vector.');
end
nMats = numel(materials);
ids = cell(1, nMats);
names = cell(1, nMats);
for k = 1:nMats
    m = materials(k);
    if isfield(m, 'id')
        if ~(ischar(m.id) || (isstring(m.id) && isscalar(m.id))) || ...
                isempty(strtrim(char(m.id)))
            error('CLTPlus:InvalidMaterial', ...
                'Material %d id must be a nonempty text value.', k);
        end
        ids{k} = strtrim(char(m.id));
    elseif nMats == 1
        ids{k} = 'mat1';
    else
        error('CLTPlus:InvalidMaterial', ...
            'Each material in a multi-material library must define a unique id.');
    end

    if isfield(m, 'name') && ...
            (ischar(m.name) || (isstring(m.name) && isscalar(m.name))) && ...
            ~isempty(strtrim(char(m.name)))
        names{k} = strtrim(char(m.name));
    else
        names{k} = ids{k};
    end

    req = {'E11', 'E22', 'G12', 'v12'};
    for f = 1:numel(req)
        name = req{f};
        if ~isfield(m, name) || ~isnumeric(m.(name)) || ~isreal(m.(name)) || ...
                ~isscalar(m.(name)) || ~isfinite(m.(name))
            error('CLTPlus:InvalidMaterial', ...
                'Material %s field %s must be a finite real scalar.', ids{k}, name);
        end
    end
    pos = {'E11', 'E22', 'G12'};
    for f = 1:numel(pos)
        if m.(pos{f}) <= 0
            error('CLTPlus:InvalidMaterial', ...
                'Material %s field %s must be greater than zero.', ids{k}, pos{f});
        end
    end
    v21 = m.E22 / m.E11 * m.v12;
    if ~isfinite(v21) || 1 - m.v12 * v21 <= 0
        error('CLTPlus:InvalidMaterial', ...
            'Material %s Poisson ratio v12 must satisfy 1 - v12*v21 > 0.', ids{k});
    end
end
if numel(unique(ids)) ~= nMats
    error('CLTPlus:InvalidMaterial', 'Material library ids must be unique.');
end
mats = reshape(materials, 1, []);
end

function [theta, thickness, plyMatIdx] = validateAndMapLayup(layup, matIds)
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
nPlies = numel(theta);
if nPlies ~= numel(thickness)
    error('CLTPlus:InvalidLayup', ...
        'The angle and thickness vectors must have the same number of plies.');
end

if isfield(layup, 'material_ids') && ~isempty(layup.material_ids)
    rawIds = layup.material_ids;
    if isstring(rawIds)
        rawIds = cellstr(rawIds(:)).';
    elseif iscell(rawIds)
        rawIds = reshape(rawIds, 1, []);
    else
        error('CLTPlus:InvalidLayup', ...
            'Layup material_ids must be a cell or string array of material ids.');
    end
    if numel(rawIds) ~= nPlies
        error('CLTPlus:InvalidLayup', ...
            'Layup material_ids must have one entry per ply.');
    end
    plyMatIdx = zeros(1, nPlies);
    for ply = 1:nPlies
        if ~(ischar(rawIds{ply}) || (isstring(rawIds{ply}) && isscalar(rawIds{ply})))
            error('CLTPlus:InvalidLayup', ...
                'Ply %d material id must be text.', ply);
        end
        key = strtrim(char(rawIds{ply}));
        match = find(strcmp(matIds, key), 1);
        if isempty(match)
            error('CLTPlus:InvalidLayup', ...
                'Ply %d references unknown material id ''%s''.', ply, key);
        end
        plyMatIdx(ply) = match;
    end
else
    plyMatIdx = ones(1, nPlies);
end
end
