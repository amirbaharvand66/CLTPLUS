function colors = stack_ply_colors(materialKeys, anglesDeg)
%STACK_PLY_COLORS Deterministic RGB colours for material/orientation pairs.
% Angles are normalized modulo 180 degrees so equivalent fibre directions
% share colour. materialKeys is a text key for each ply (future hybrid stacks).

if isstring(materialKeys)
    materialKeys = cellstr(materialKeys(:));
elseif ischar(materialKeys)
    materialKeys = cellstr(materialKeys);
elseif iscell(materialKeys)
    materialKeys = materialKeys(:);
else
    error('CLTPlus:InvalidMaterialKeys', ...
        'Material keys must be text values, one per ply.');
end
if ~iscellstr(materialKeys) || any(cellfun(@isempty, materialKeys))
    error('CLTPlus:InvalidMaterialKeys', ...
        'Each ply must have a nonempty character-vector material key.');
end
if ~isnumeric(anglesDeg) || ~isreal(anglesDeg) || ...
        ~isvector(anglesDeg) || any(~isfinite(anglesDeg(:))) || ...
        numel(anglesDeg) ~= numel(materialKeys)
    error('CLTPlus:InvalidAngles', ...
        'Finite real angles must be provided for every material key.');
end

angles = mod(anglesDeg(:), 180);
angles(abs(angles - 180) <= 1e-10 | abs(angles) <= 1e-10) = 0;
angles = round(angles * 1e10) / 1e10;
colors = zeros(numel(angles), 3);
for ply = 1:numel(angles)
    key = double(materialKeys{ply});
    keyHash = 0;
    for character = 1:numel(key)
        keyHash = mod(keyHash * 33 + key(character), 65521);
    end
    hue = mod(angles(ply) / 180 + 0.37 * keyHash / 65521, 1);
    colors(ply, :) = hsv2rgb([hue, 0.72, 0.88]);
end
end
