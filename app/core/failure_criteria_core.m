function criteria = failure_criteria_core(stress, material)
%FAILURE_CRITERIA_CORE Evaluate legacy failure criteria without side effects.
% Equations, sign branches, and reserve-factor definitions intentionally
% match failure_criteria/mstrs.m, mstrn.m, tsai_hill.m, and hashin.m.
% Maximum-strain limits are eXt=Xt/E11, eXc=Xc/E11, eYt=Yt/E22,
% eYc=Yc/E22, and eXY=S/G12, all stored as positive allowable magnitudes.

requiredMaterial = {'E11', 'E22', 'G12', 'Xt', 'Xc', 'Yt', 'Yc', 'S'};
if ~isstruct(material) || ~isscalar(material)
    error('CLTPlus:InvalidMaterial', 'Material must be a scalar struct.');
end
for k = 1:numel(requiredMaterial)
    name = requiredMaterial{k};
    if ~isfield(material, name) || ~isnumeric(material.(name)) || ...
            ~isreal(material.(name)) || ~isscalar(material.(name)) || ...
            ~isfinite(material.(name)) || material.(name) <= 0
        error('CLTPlus:InvalidMaterial', ...
            'Material field %s must be a finite positive scalar.', name);
    end
end
if ~isstruct(stress) || ~isscalar(stress) || ...
        ~isfield(stress, 'local_stress_MPa') || ...
        ~isfield(stress, 'local_strain_engineering')
    error('CLTPlus:InvalidStressState', ...
        'Stress state must contain local stress and engineering strain arrays.');
end
localStress = stress.local_stress_MPa;
localStrain = stress.local_strain_engineering;
if ~isnumeric(localStress) || ~isreal(localStress) || ...
        size(localStress, 2) ~= 3 || any(~isfinite(localStress(:))) || ...
        ~isnumeric(localStrain) || ~isreal(localStrain) || ...
        ~isequal(size(localStrain), size(localStress)) || ...
        any(~isfinite(localStrain(:)))
    error('CLTPlus:InvalidStressState', ...
        'Local stress and strain must be finite real N-by-3 arrays.');
end

sampleCount = size(localStress, 1);
maximumStress = emptyCriterion(sampleCount);
maximumStrain = emptyCriterion(sampleCount);
tsaiHill = emptyCriterion(sampleCount);
hashinRotem = emptyCriterion(sampleCount);
hashinRotem.fiber_failure_index = zeros(sampleCount, 1);
hashinRotem.matrix_failure_index = zeros(sampleCount, 1);

Xt = material.Xt;
Xc = material.Xc;
Yt = material.Yt;
Yc = material.Yc;
S = material.S;
eXt = Xt / material.E11;
eXc = Xc / material.E11;
eYt = Yt / material.E22;
eYc = Yc / material.E22;
eXY = S / material.G12;

for sample = 1:sampleCount
    s11 = localStress(sample, 1);
    s22 = localStress(sample, 2);
    s12 = localStress(sample, 3);
    e11 = localStrain(sample, 1);
    e22 = localStrain(sample, 2);
    e12 = localStrain(sample, 3);

    % Verbatim maximum-stress FI uses both Xt/Xc and Yt/Yc regardless of sign.
    % Status limits select Xt/Yt in tension and positive Xc/Yc in compression.
    maximumStress.failure_index(sample) = max(abs( ...
        [s11 / Xt, s11 / Xc, s22 / Yt, s22 / Yc, s12 / S]));
    maximumStress.reserve_factor(sample) = ...
        reciprocalOrInfinity(maximumStress.failure_index(sample));
    sAllowX = ((sign(s11) + 1) / 2) * Xt + ...
        ((sign(s11) - 1) / 2) * -Xc;
    sAllowY = ((sign(s22) + 1) / 2) * Yt + ...
        ((sign(s22) - 1) / 2) * -Yc;
    maximumStress.failed(sample) = abs(s11) >= sAllowX || ...
        abs(s22) >= sAllowY || abs(s12) >= S;
    if maximumStress.failed(sample)
        maximumStress.mode{sample} = normalFailureMode( ...
            s11, s22, sAllowX, sAllowY);
    end

    % eXt/eYt apply in tension and eXc/eYc in compression. The legacy sign
    % expression makes compression limits negative, then compares abs(strain)
    % to them; preserve this inconsistent status calculation unchanged.
    maximumStrain.failure_index(sample) = max(abs( ...
        [e11 / eXt, e11 / eXc, e22 / eYt, e22 / eYc, e12 / eXY]));
    maximumStrain.reserve_factor(sample) = ...
        reciprocalOrInfinity(maximumStrain.failure_index(sample));
    eAllowX = ((sign(e11) + 1) / 2) * eXt + ...
        ((sign(e11) - 1) / 2) * eXc;
    eAllowY = ((sign(e22) + 1) / 2) * eYt + ...
        ((sign(e22) - 1) / 2) * eYc;
    maximumStrain.failed(sample) = abs(e11) >= eAllowX || ...
        abs(e22) >= eAllowY || abs(e12) >= eXY;
    if maximumStrain.failed(sample)
        maximumStrain.mode{sample} = normalFailureMode( ...
            e11, e22, eAllowX, eAllowY);
    end

    % Tsai-Hill selects Xt/Xc from sign(sigma1), Yt/Yc from sign(sigma2);
    % compression limits are negative before squaring. Preserve its interaction.
    thAllowX = ((sign(s11) + 1) / 2) * Xt + ...
        ((sign(s11) - 1) / 2) * Xc;
    thAllowY = ((sign(s22) + 1) / 2) * Yt + ...
        ((sign(s22) - 1) / 2) * Yc;
    tsaiHill.failure_index(sample) = ...
        s11^2 / thAllowX^2 + s22^2 / thAllowY^2 - ...
        (s11 * s22) / thAllowX^2 + s12^2 / S^2;
    tsaiHill.reserve_factor(sample) = ...
        sqrt(reciprocalOrInfinity(tsaiHill.failure_index(sample)));
    tsaiHill.failed(sample) = tsaiHill.failure_index(sample) > 1;
    tsaiHill.mode{sample} = 'NA';

    % Hashin-Rotem selects Xt/Xc and Yt/Yc from the respective stress signs.
    % Its report leaves FI as NA; expose max(Ff,Fm) while retaining legacy RF.
    hashinAllowX = ((sign(s11) + 1) / 2) * Xt + ...
        ((sign(s11) - 1) / 2) * Xc;
    hashinAllowY = ((sign(s22) + 1) / 2) * Yt + ...
        ((sign(s22) - 1) / 2) * Yc;
    fiberIndex = (s11 / hashinAllowX)^2;
    matrixIndex = (s22 / hashinAllowY)^2 + (s12 / S)^2;
    hashinRotem.fiber_failure_index(sample) = fiberIndex;
    hashinRotem.matrix_failure_index(sample) = matrixIndex;
    hashinRotem.failure_index(sample) = max(fiberIndex, matrixIndex);
    hashinRotem.reserve_factor(sample) = min( ...
        reciprocalSqrtOrInfinity(fiberIndex), ...
        reciprocalSqrtOrInfinity(matrixIndex));
    if fiberIndex > matrixIndex
        hashinRotem.failed(sample) = fiberIndex >= 1;
        hashinRotem.mode{sample} = [ ...
            'Fiber ', tensionCompression(s11)];
    else
        hashinRotem.failed(sample) = matrixIndex >= 1;
        hashinRotem.mode{sample} = [ ...
            'Matrix ', tensionCompression(s22)];
    end
end

criteria = struct( ...
    'names', {{'Maximum stress', 'Maximum strain', 'Tsai-Hill', 'Hashin-Rotem'}}, ...
    'maximum_stress', maximumStress, ...
    'maximum_strain', maximumStrain, ...
    'tsai_hill', tsaiHill, ...
    'hashin_rotem', hashinRotem, ...
    'allowable_strain', struct( ...
        'eXt', eXt, 'eXc', eXc, 'eYt', eYt, 'eYc', eYc, 'eXY', eXY));
end

function value = emptyCriterion(sampleCount)
value = struct( ...
    'failure_index', zeros(sampleCount, 1), ...
    'reserve_factor', zeros(sampleCount, 1), ...
    'failed', false(sampleCount, 1), ...
    'mode', {repmat({''}, sampleCount, 1)});
end

function factor = reciprocalOrInfinity(index)
if index == 0
    factor = Inf;
else
    factor = 1 / index;
end
end

function factor = reciprocalSqrtOrInfinity(index)
if index == 0
    factor = Inf;
else
    factor = 1 / sqrt(index);
end
end

function mode = normalFailureMode(component1, component2, limit1, limit2)
if abs(component1) >= limit1
    mode = 'Fiber';
elseif abs(component2) >= limit2
    mode = 'Matrix';
else
    mode = 'Transverse';
end
end

function mode = tensionCompression(stress)
if stress > 0
    mode = 'Tension';
else
    mode = 'Compression';
end
end
