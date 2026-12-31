function tests = test_cltplus_golden
tests = functiontests(localfunctions);
end

function setupOnce(testCase)
testCase.TestData.originalPath = path;
repoRoot = fileparts(fileparts(mfilename('fullpath')));
addpath( ...
    fullfile(repoRoot, 'abd'), ...
    fullfile(repoRoot, 'app'), ...
    fullfile(repoRoot, 'app', 'core'), ...
    fullfile(repoRoot, 'app', 'modules'), ...
    fullfile(repoRoot, 'micro_mech_prop'), ...
    fullfile(repoRoot, 'failure_criteria'), ...
    fullfile(repoRoot, 'moduli'), ...
    fullfile(repoRoot, 'modules'), ...
    fullfile(repoRoot, 'lekhnitskii'));
end

function teardownOnce(testCase)
path(testCase.TestData.originalPath);
end

function setup(testCase)
testCase.TestData.figureVisibility = get(groot, 'DefaultFigureVisible');
testCase.TestData.figuresBefore = findall(groot, 'Type', 'figure');
set(groot, 'DefaultFigureVisible', 'off');
end

function teardown(testCase)
figuresAfter = findall(groot, 'Type', 'figure');
newFigures = setdiff(figuresAfter, testCase.TestData.figuresBefore);
delete(newFigures(isgraphics(newFigures)));
set(groot, 'DefaultFigureVisible', testCase.TestData.figureVisibility);
end

function testMicromechanicsMatchesLegacyAndHandAnchors(testCase)
state = AppState();
inputs = state.moduleInputs.micromechanics;
inputs.method = 'ROM';
results = micromechanics_core(inputs);
verifyLegacyMicromechanics(testCase, inputs, 'ROM', results.ROM);
verifyLegacyMicromechanics(testCase, inputs, 'HT', results.HT);

verifyEqual(testCase, results.ROM.E11_MPa, 145603.75, 'AbsTol', 0.01);
verifyEqual(testCase, results.ROM.E22_MPa, 7636.53, 'AbsTol', 0.01);
verifyEqual(testCase, results.ROM.G12_MPa, 3759.41, 'AbsTol', 0.01);
verifyEqual(testCase, results.ROM.v12_dimensionless, ...
    0.258125, 'AbsTol', 1e-12);
verifyEqual(testCase, results.ROM.rho_tonne_per_mm3 * 1e9, ...
    1.5885, 'AbsTol', 1e-12);
verifyEqual(testCase, results.HT.E22_MPa, 8721.87, 'AbsTol', 0.01);
verifyEqual(testCase, results.HT.G12_MPa, 5396.57, 'AbsTol', 0.01);
end

function testMicromechanicsVolumeFractionEndpoints(testCase)
state = AppState();
inputs = state.moduleInputs.micromechanics;
resinG = inputs.resin.E_MPa / ...
    (2 * (1 + inputs.resin.nu_dimensionless));
for vf = [0, 1]
    inputs.Vf_fraction = vf;
    results = micromechanics_core(inputs);
    if vf == 0
        expected = [ ...
            inputs.resin.rho_tonne_per_mm3, ...
            inputs.resin.E_MPa, inputs.resin.E_MPa, ...
            resinG, inputs.resin.nu_dimensionless];
    else
        expected = [ ...
            inputs.fiber.rho_tonne_per_mm3, ...
            inputs.fiber.El_MPa, inputs.fiber.Et_MPa, ...
            inputs.fiber.G_MPa, inputs.fiber.nu_dimensionless];
    end
    verifyMicromechanicsEndpoint(testCase, results.ROM, expected);
    verifyMicromechanicsEndpoint(testCase, results.HT, expected);
end
end

function testMicromechanicsRejectsInvalidInputs(testCase)
state = AppState();
inputs = state.moduleInputs.micromechanics;
invalidInputs = cell(0, 1);
candidate = inputs;
candidate.Vf_fraction = -0.01;
invalidInputs{end + 1} = candidate;
candidate = inputs;
candidate.Vf_fraction = 1.01;
invalidInputs{end + 1} = candidate;
candidate = inputs;
candidate.fiber.El_MPa = 0;
invalidInputs{end + 1} = candidate;
candidate = inputs;
candidate.fiber.G_MPa = Inf;
invalidInputs{end + 1} = candidate;
candidate = inputs;
candidate.resin.E_MPa = 0;
invalidInputs{end + 1} = candidate;
candidate = inputs;
candidate.fiber.rho_tonne_per_mm3 = 0;
invalidInputs{end + 1} = candidate;
candidate = inputs;
candidate.resin.rho_tonne_per_mm3 = 0;
invalidInputs{end + 1} = candidate;
candidate = inputs;
candidate.xi_dimensionless = 0;
invalidInputs{end + 1} = candidate;
candidate = inputs;
candidate.fiber.nu_dimensionless = -1;
invalidInputs{end + 1} = candidate;
candidate = inputs;
candidate.resin.nu_dimensionless = 0.5001;
invalidInputs{end + 1} = candidate;
candidate = inputs;
candidate.method = 'invalid';
invalidInputs{end + 1} = candidate;
for k = 1:numel(invalidInputs)
    verifyMicromechanicsInputRejected(testCase, invalidInputs{k});
end
end

function testABDBaselinesAndAnalyticalInvariants(testCase)
% Captured from the current MATLAB implementation; not validated references.
% Units: E and strengths are MPa; ply thickness is mm; A is N/mm and D is N·mm.
expected(1).A = [38213.2563242592, 1196.67829015443, 0; ...
                 1196.67829015443, 38213.2563242592, 0; ...
                 0, 0, 1750];
expected(1).B = [0, 0, 0; ...
                 0, -5.6843418860808e-14, 0; ...
                 0, 0, 0];
expected(1).D = [1338.1972301053, 24.9307977115507, 0; ...
                 24.9307977115507, 254.021783405506, 0; ...
                 0, 0, 36.4583333333333];
expected(2).A = [59668.2236314661, 19151.6455973613, 0; ...
                 19151.6455973613, 59668.2236314661, 0; ...
                 0, 0, 20258.2890170524];
expected(2).B = [0, -1.4210854715202e-13, 0; ...
                 -1.4210854715202e-13, -5.6843418860808e-14, 0; ...
                 0, 0, 0];
expected(2).D = [8486.72657527965, 1334.12220055533, 542.087723349895; ...
                 1334.12220055533, 1981.67389508092, 542.087723349895; ...
                 542.087723349895, 542.087723349895, 1426.34248552959];

layups = {[0, 90, 90, 0], [0, 45, -45, 90, 90, -45, 45, 0]};
E11 = 145e3;
E22 = 7e3;
G12 = 3.5e3;
v12 = 0.34;
baselineRelTol = 1e-10;
invariantRelTol = 1e-10;
% Invariants use a 1e-10 relative tolerance scaled to the corresponding
% matrix norm (and total thickness for B). B baselines use 1e-12 absolute
% tolerance; A/D baselines use 1e-10 relative tolerance.

for k = 1:numel(layups)
    theta = layups{k};
    t = 0.125 * ones(size(theta));
    [A, B, D] = abd(t, theta, E11, E22, G12, v12);

    scaleA = max(1, norm(expected(k).A, 'fro'));
    scaleD = max(1, norm(expected(k).D, 'fro'));
    verifyEqual(testCase, A, expected(k).A, 'AbsTol', baselineRelTol * scaleA);
    verifyEqual(testCase, B, expected(k).B, 'AbsTol', 1e-12);
    verifyEqual(testCase, D, expected(k).D, 'AbsTol', baselineRelTol * scaleD);
    verifyAnalyticalInvariants(testCase, A, B, D, sum(t), invariantRelTol, k == 2);
end
end

function testCorrectedMaximumCriteriaBaselines(testCase)
% Corrected references use the sign-selected formulas below applied to the
% captured local stress/strain states; material and loads come from lam_prop.
% Units: E and strengths are MPa; ply thickness is mm; load resultants N are N/mm.
layups = {[0, 90, 90, 0], [0, 45, -45, 90, 90, -45, 45, 0]};
legacyStressPerPly = {
    [0.774898125509373, 1.29049221708035; ...
     0.774898125509373, 1.29049221708035; ...
     0.774898125509373, 1.29049221708035; ...
     0.774898125509373, 1.29049221708035], ...
    [0.707959021298749, 1.41251113399968; ...
     0.230358381339041, 4.34106193222551; ...
     0.230358381339041, 4.34106193222551; ...
     0.707959021298749, 1.41251113399968; ...
     0.707959021298749, 1.41251113399968; ...
     0.230358381339041, 4.34106193222551; ...
     0.230358381339041, 4.34106193222551; ...
     0.707959021298749, 1.41251113399968]};
correctedStressPerPly = {
    [0.774898125509373, 1.29049221708035; ...
     0.516598750339582, 1.93573832562053; ...
     0.516598750339582, 1.93573832562053; ...
     0.774898125509373, 1.29049221708035], ...
    [0.707959021298749, 1.41251113399968; ...
     0.230358381339041, 4.34106193222551; ...
     0.230358381339041, 4.34106193222551; ...
     0.471972680865833, 2.11876670099952; ...
     0.471972680865833, 2.11876670099952; ...
     0.230358381339041, 4.34106193222551; ...
     0.230358381339041, 4.34106193222551; ...
     0.707959021298749, 1.41251113399968]};
correctedStrainPerPly = {
    [0.783432762836186, 1.27643372531396; ...
     0.522288508557457, 1.91465058797094; ...
     0.522288508557457, 1.91465058797094; ...
     0.783432762836186, 1.27643372531396], ...
    [0.715756399160592, 1.39712338048637; ...
     0.230358381339041, 4.34106193222551; ...
     0.230358381339041, 4.34106193222551; ...
     0.477170932773728, 2.09568507072956; ...
     0.477170932773728, 2.09568507072956; ...
     0.230358381339041, 4.34106193222551; ...
     0.230358381339041, 4.34106193222551; ...
     0.715756399160592, 1.39712338048637]};

for k = 1:numel(layups)
    material = makeMaterial(layups{k}, k);
    laminate = clt(material, 'load', 'nm', 'global', 'off', 'local', 'off', ...
        'failure', 'mstrs', 'report', 'off', 'save_output', 'off');
    legacyActual = cell2mat(laminate.rpt.failure(2:end, 5:6));
    expectedLegacy = repelem(legacyStressPerPly{k}, 2, 1);
    verifyEqual(testCase, legacyActual, expectedLegacy, 'AbsTol', 1e-10);
    verifyEqual(testCase, cell2mat(laminate.rpt.failure(2:end, 4)), ...
        zeros(size(legacyActual, 1), 1));

    state = AppState();
    layup = struct( ...
        'angles_deg', layups{k}, ...
        'thickness_mm', 0.125 * ones(size(layups{k})));
    stress = ply_stress_core(state.material, layup, state.loads);
    criteria = failure_criteria_core(stress, state.material);
    stressActual = [criteria.maximum_stress.failure_index, ...
        criteria.maximum_stress.reserve_factor];
    expectedStress = repelem(correctedStressPerPly{k}, 2, 1);
    verifyEqual(testCase, stressActual, expectedStress, 'AbsTol', 1e-10);
    strainActual = [criteria.maximum_strain.failure_index, ...
        criteria.maximum_strain.reserve_factor];
    expectedStrain = repelem(correctedStrainPerPly{k}, 2, 1);
    verifyEqual(testCase, strainActual, expectedStrain, 'AbsTol', 1e-10);
    verifyEqual(testCase, stress.global_strain, ...
        laminate.strsstrn.gblstrn, 'AbsTol', 1e-12);
    verifyEqual(testCase, stress.global_stress_MPa, ...
        laminate.strsstrn.gblstrs, 'AbsTol', 1e-10);
    verifyEqual(testCase, stress.local_stress_MPa, ...
        laminate.strsstrn.lclstrs, 'AbsTol', 1e-10);
end
end

function testCapturedLegacyCriteriaBaselines(testCase)
% Captured current outputs from modules/clt.m and the legacy criterion files.
% These are compatibility baselines, not independently validated references.
layups = {[0, 90, 90, 0], [0, 45, -45, 90, 90, -45, 45, 0]};
expected(1).mstrnFI = repelem([ ...
    0.78343276283618601; 0.78343276283618590; ...
    0.78343276283618590; 0.78343276283618601], 2);
expected(1).mstrnRF = repelem([ ...
    1.2764337253139586; 1.2764337253139588; ...
    1.2764337253139588; 1.2764337253139586], 2);
expected(1).mstrnMode = {'Fiber'; 'Fiber'; 'Matrix'; 'Matrix'; ...
    'Matrix'; 'Matrix'; 'Fiber'; 'Fiber'};
expected(1).tsaiFI = repelem([ ...
    0.71047726901685704; 0.35756975196831892; ...
    0.35756975196831892; 0.71047726901685704], 2);
expected(1).tsaiRF = repelem([ ...
    1.1863829760014406; 1.6723208843720736; ...
    1.6723208843720736; 1.1863829760014406], 2);
expected(1).hashinRF = repelem([ ...
    1.2904922170803530; 1.9357383256205298; ...
    1.9357383256205298; 1.2904922170803530], 2);
expected(1).hashinMode = { ...
    'Fiber Compression'; 'Fiber Compression'; ...
    'Fiber Tension'; 'Fiber Tension'; ...
    'Fiber Tension'; 'Fiber Tension'; ...
    'Fiber Compression'; 'Fiber Compression'};

perPlyMstrnFI = [0.71575639916059219, 0.23035838133904121, ...
    0.23035838133904121, 0.71575639916059219, ...
    0.71575639916059219, 0.23035838133904121, ...
    0.23035838133904121, 0.71575639916059219];
perPlyMstrnRF = [1.3971233804863725, 4.3410619322255135, ...
    4.3410619322255135, 1.3971233804863725, ...
    1.3971233804863725, 4.3410619322255135, ...
    4.3410619322255135, 1.3971233804863725];
perPlyTsaiFI = [0.53420541148083056, 0.058401731469566148, ...
    0.055456035443683924, 0.23963580889260833, ...
    0.23963580889260833, 0.055456035443683924, ...
    0.058401731469566148, 0.53420541148083056];
perPlyTsaiRF = [1.3681882565181169, 4.1379681012932794, ...
    4.2464458528875166, 2.0427919713193439, ...
    2.0427919713193439, 4.2464458528875166, ...
    4.1379681012932794, 1.3681882565181169];
perPlyHashinRF = [1.4125111339996805, 4.3344373687563191, ...
    4.3373318812883062, 2.1187667009995210, ...
    2.1187667009995210, 4.3373318812883062, ...
    4.3344373687563191, 1.4125111339996805];
expected(2).mstrnFI = repelem(perPlyMstrnFI(:), 2);
expected(2).mstrnRF = repelem(perPlyMstrnRF(:), 2);
expected(2).mstrnMode = { ...
    'Fiber'; 'Fiber'; 'Fiber'; 'Fiber'; 'Matrix'; 'Matrix'; ...
    'Matrix'; 'Matrix'; 'Matrix'; 'Matrix'; 'Matrix'; 'Matrix'; ...
    'Fiber'; 'Fiber'; 'Fiber'; 'Fiber'};
expected(2).tsaiFI = repelem(perPlyTsaiFI(:), 2);
expected(2).tsaiRF = repelem(perPlyTsaiRF(:), 2);
expected(2).hashinRF = repelem(perPlyHashinRF(:), 2);
expected(2).hashinMode = { ...
    'Fiber Compression'; 'Fiber Compression'; ...
    'Matrix Tension'; 'Matrix Tension'; ...
    'Matrix Compression'; 'Matrix Compression'; ...
    'Fiber Tension'; 'Fiber Tension'; ...
    'Fiber Tension'; 'Fiber Tension'; ...
    'Matrix Compression'; 'Matrix Compression'; ...
    'Matrix Tension'; 'Matrix Tension'; ...
    'Fiber Compression'; 'Fiber Compression'};

state = AppState();
for k = 1:numel(layups)
    layup = struct( ...
        'angles_deg', layups{k}, ...
        'thickness_mm', 0.125 * ones(size(layups{k})));
    stress = ply_stress_core(state.material, layup, state.loads);
    actual = failure_criteria_core(stress, state.material);
    legacyMaterial = makeMaterial(layups{k}, k);

    legacy = clt(legacyMaterial, 'load', 'nm', 'global', 'off', ...
        'local', 'off', 'failure', 'mstrn', 'report', 'off', ...
        'save_output', 'off');
    legacyRows = legacy.rpt.failure(2:end, :);
    verifyEqual(testCase, cell2mat(legacyRows(:, 5)), ...
        expected(k).mstrnFI, 'AbsTol', 1e-10);
    verifyEqual(testCase, cell2mat(legacyRows(:, 6)), ...
        expected(k).mstrnRF, 'AbsTol', 1e-10);
    verifyEqual(testCase, legacyRows(:, 7), expected(k).mstrnMode);
    % Keep these captured legacy outputs as historical references only.

    legacy = clt(legacyMaterial, 'load', 'nm', 'global', 'off', ...
        'local', 'off', 'failure', 'TH', 'report', 'off', ...
        'save_output', 'off');
    legacyRows = legacy.rpt.failure(2:end, :);
    verifyEqual(testCase, cell2mat(legacyRows(:, 5)), ...
        expected(k).tsaiFI, 'AbsTol', 1e-10);
    verifyEqual(testCase, cell2mat(legacyRows(:, 6)), ...
        expected(k).tsaiRF, 'AbsTol', 1e-10);
    verifyEqual(testCase, actual.tsai_hill.failure_index, ...
        expected(k).tsaiFI, 'AbsTol', 1e-10);
    verifyEqual(testCase, actual.tsai_hill.reserve_factor, ...
        expected(k).tsaiRF, 'AbsTol', 1e-10);
    verifyEqual(testCase, actual.tsai_hill.failed, ...
        logical(cell2mat(legacyRows(:, 4))));

    legacy = clt(legacyMaterial, 'load', 'nm', 'global', 'off', ...
        'local', 'off', 'failure', 'HR', 'report', 'off', ...
        'save_output', 'off');
    legacyRows = legacy.rpt.failure(2:end, :);
    verifyEqual(testCase, cell2mat(legacyRows(:, 6)), ...
        expected(k).hashinRF, 'AbsTol', 1e-10);
    verifyEqual(testCase, legacyRows(:, 7), expected(k).hashinMode);
    verifyEqual(testCase, legacyRows(:, 5), repmat({'NA'}, size(legacyRows, 1), 1));
    verifyEqual(testCase, actual.hashin_rotem.reserve_factor, ...
        expected(k).hashinRF, 'AbsTol', 1e-10);
    verifyEqual(testCase, actual.hashin_rotem.mode, expected(k).hashinMode);
    verifyEqual(testCase, actual.hashin_rotem.failed, ...
        logical(cell2mat(legacyRows(:, 4))));
    verifyEqual(testCase, actual.hashin_rotem.failure_index, ...
        1 ./ expected(k).hashinRF .^ 2, 'AbsTol', 1e-10);
end
end

function testTeachingMaximumCriteriaDeviateFromLegacy(testCase)
% The default layup's 90-deg ply has positive sigma1. The legacy FI uses
% Xc too, while the teaching core correctly selects Xt. The old strain
% status also treats a subcritical compression as failed by comparing its
% absolute strain with a negative compression allowable.
state = AppState();
stress = ply_stress_core(state.material, state.layup, state.loads);
criteria = failure_criteria_core(stress, state.material);
legacyMaterial = makeMaterial(state.layup.angles_deg, 2);

legacyStress = clt(legacyMaterial, 'load', 'nm', 'global', 'off', ...
    'local', 'off', 'failure', 'mstrs', 'report', 'off', ...
    'save_output', 'off');
legacyStrain = clt(legacyMaterial, 'load', 'nm', 'global', 'off', ...
    'local', 'off', 'failure', 'mstrn', 'report', 'off', ...
    'save_output', 'off');
legacyStressRows = legacyStress.rpt.failure(2:end, :);
legacyStrainRows = legacyStrain.rpt.failure(2:end, :);

tensionSample = 7;
sigma1 = stress.local_stress_MPa(tensionSample, 1);
epsilon1 = stress.local_strain_engineering(tensionSample, 1);
verifyGreaterThan(testCase, sigma1, 0);
verifyGreaterThan(testCase, epsilon1, 0);
verifyEqual(testCase, criteria.maximum_stress.failure_index(tensionSample), ...
    sigma1 / state.material.Xt, 'AbsTol', 1e-12);
verifyEqual(testCase, criteria.maximum_strain.failure_index(tensionSample), ...
    epsilon1 / (state.material.Xt / state.material.E11), ...
    'AbsTol', 1e-12);
verifyEqual(testCase, legacyStressRows{tensionSample, 5}, ...
    sigma1 / state.material.Xc, 'AbsTol', 1e-10);
verifyEqual(testCase, legacyStrainRows{tensionSample, 5}, ...
    epsilon1 / (state.material.Xc / state.material.E11), ...
    'AbsTol', 1e-10);
verifyNotEqual(testCase, criteria.maximum_stress.failure_index(tensionSample), ...
    legacyStressRows{tensionSample, 5});
verifyNotEqual(testCase, criteria.maximum_strain.failure_index(tensionSample), ...
    legacyStrainRows{tensionSample, 5});

compressionSample = 1;
verifyLessThan(testCase, criteria.maximum_strain.failure_index(compressionSample), 1);
verifyFalse(testCase, criteria.maximum_strain.failed(compressionSample));
verifyTrue(testCase, logical(legacyStrainRows{compressionSample, 4}));
end

function testPlyStressConstitutiveInvariants(testCase)
state = AppState();
layup = struct( ...
    'angles_deg', [0, 45, -45, 90], ...
    'thickness_mm', 0.125 * ones(1, 4));
stress = ply_stress_core(state.material, layup, state.loads);

for sample = 1:numel(stress.ply_index)
    ply = stress.ply_index(sample);
    localStress = stress.local_stress_MPa(sample, :).';
    expectedLocal = stress.Q * stress.local_strain_engineering(sample, :).';
    localTolerance = 1e-10 * max(1, norm(localStress));
    verifyEqual(testCase, localStress, expectedLocal, ...
        'AbsTol', localTolerance);

    globalStress = stress.global_stress_MPa(sample, :).';
    expectedGlobal = stress.Qbar(:, :, ply) * ...
        stress.global_strain(sample, :).';
    globalTolerance = 1e-10 * max(1, norm(globalStress));
    verifyEqual(testCase, globalStress, expectedGlobal, ...
        'AbsTol', globalTolerance);
end
end

function testLegacyLocalStrainAssignmentIsReported(testCase)
state = AppState();
theta = [0, 45, -45, 90];
layup = struct( ...
    'angles_deg', theta, ...
    'thickness_mm', 0.125 * ones(size(theta)));
stress = ply_stress_core(state.material, layup, state.loads);
legacy = clt(makeMaterial(theta, 1), 'load', 'nm', ...
    'global', 'off', 'local', 'off', 'failure', 'off', ...
    'report', 'off', 'save_output', 'off');

verifyEqual(testCase, stress.local_stress_MPa, ...
    legacy.strsstrn.lclstrs, 'AbsTol', 1e-10);
verifyEqual(testCase, legacy.strsstrn.lclstrn, ...
    legacy.strsstrn.lclstrs, 'AbsTol', 0);
verifyGreaterThan(testCase, norm( ...
    stress.local_strain_engineering - legacy.strsstrn.lclstrn, 'fro'), 1);
end

function testSymmetricMembraneLoadHasEqualPlySurfaceStress(testCase)
state = AppState();
layup = struct( ...
    'angles_deg', [0, 90, 90, 0], ...
    'thickness_mm', 0.125 * ones(1, 4));
stress = ply_stress_core(state.material, layup, state.loads);

for ply = 1:numel(layup.angles_deg)
    samples = (2 * ply - 1):(2 * ply);
    verifyEqual(testCase, stress.local_stress_MPa(samples(1), :), ...
        stress.local_stress_MPa(samples(2), :), 'AbsTol', 1e-10);
    verifyEqual(testCase, stress.local_strain_engineering(samples(1), :), ...
        stress.local_strain_engineering(samples(2), :), 'AbsTol', 1e-12);
end
end

function testMaximumCriteriaUseSignSelectedAllowables(testCase)
state = AppState();
material = state.material;
eXt = material.Xt / material.E11;
eXc = material.Xc / material.E11;
eYc = material.Yc / material.E22;
eXY = material.S / material.G12;
stress.local_stress_MPa = [ ...
    750, 0, 0; ...
    -500, 0, 0; ...
    0, -120, 0; ...
    0, 0, 75; ...
    0, 0, 0; ...
    material.Xt, 0, 0];
stress.local_strain_engineering = [ ...
    0.5 * eXt, 0, 0; ...
    -0.5 * eXc, 0, 0; ...
    0, -0.5 * eYc, 0; ...
    0, 0, 0.5 * eXY; ...
    0, 0, 0; ...
    eXt, 0, 0];
criteria = failure_criteria_core(stress, material);

verifyEqual(testCase, criteria.maximum_stress.failure_index, ...
    [0.5; 0.5; 0.5; 0.5; 0; 1], 'AbsTol', 1e-14);
verifyEqual(testCase, criteria.maximum_strain.failure_index, ...
    [0.5; 0.5; 0.5; 0.5; 0; 1], 'AbsTol', 1e-14);
verifyEqual(testCase, criteria.maximum_stress.mode, { ...
    'Fiber tension'; 'Fiber compression'; 'Matrix compression'; ...
    'Shear'; 'None'; 'Fiber tension'});
verifyEqual(testCase, criteria.maximum_strain.mode, { ...
    'Fiber tension'; 'Fiber compression'; 'Matrix compression'; ...
    'Shear'; 'None'; 'Fiber tension'});
verifyEqual(testCase, criteria.maximum_stress.failed, ...
    [false; false; false; false; false; true]);
verifyEqual(testCase, criteria.maximum_strain.failed, ...
    [false; false; false; false; false; true]);

criterionNames = {'maximum_stress', 'maximum_strain', ...
    'tsai_hill', 'hashin_rotem'};
for k = 1:numel(criterionNames)
    criterion = criteria.(criterionNames{k});
    verifyEqual(testCase, criterion.failed, criterion.failure_index >= 1);
end
end

function testZeroLoadsGiveZeroStressesAndFailureIndices(testCase)
state = AppState();
layup = struct( ...
    'angles_deg', [0, 45, -45, 90], ...
    'thickness_mm', 0.125 * ones(1, 4));
loads = struct('N', zeros(3, 1), 'M', zeros(3, 1));
stress = ply_stress_core(state.material, layup, loads);
criteria = failure_criteria_core(stress, state.material);

verifyEqual(testCase, stress.global_stress_MPa, zeros(size(stress.global_stress_MPa)));
verifyEqual(testCase, stress.local_stress_MPa, zeros(size(stress.local_stress_MPa)));
verifyEqual(testCase, stress.local_strain_engineering, ...
    zeros(size(stress.local_strain_engineering)));
criterionNames = {'maximum_stress', 'maximum_strain', 'tsai_hill', 'hashin_rotem'};
for k = 1:numel(criterionNames)
    verifyEqual(testCase, criteria.(criterionNames{k}).failure_index, ...
        zeros(size(criteria.(criterionNames{k}).failure_index)));
    verifyTrue(testCase, all(isinf( ...
        criteria.(criterionNames{k}).reserve_factor)));
end
verifyEqual(testCase, criteria.maximum_stress.mode, ...
    repmat({'None'}, numel(stress.ply_index), 1));
verifyEqual(testCase, criteria.maximum_strain.mode, ...
    repmat({'None'}, numel(stress.ply_index), 1));
end

function testLekhnitskiiIsotropicKirschLimit(testCase)
% Independent analytical anchors: Kirsch (1898), infinite isotropic plate.
E = 70e3;
nu = 0.3;
G = E / (2 * (1 + nu));
isoMat = makeSimpleMaterial(E, E, G, nu);
layup = struct('angles_deg', 0, 'thickness_mm', 1.0);
loads = struct('N', zeros(3, 1), 'M', zeros(3, 1));

% Uniaxial tension sx = 1 MPa -> Kt = 3 at 90 deg, sigma_theta(0) = -1
inputs = makeLekhInputs(10, 'custom', [1; 0; 0], 0, 360);
res = lekhnitskii_core(isoMat, layup, loads, inputs);
verifyEqual(testCase, res.solver_branch, 'isotropic');
verifyFalse(testCase, isfield(res, 'warnings'));
verifyEqual(testCase, res.Kt, 3.0, 'AbsTol', 1e-10);
verifyEqual(testCase, res.stress_polar_MPa(res.theta_deg == 90, 2), 3.0, 'AbsTol', 1e-10);
verifyEqual(testCase, res.stress_polar_MPa(res.theta_deg == 0, 2), -1.0, 'AbsTol', 1e-10);
verifyLessThanOrEqual(testCase, max(abs(res.stress_polar_MPa(:, 1))), 1e-10);
verifyLessThanOrEqual(testCase, max(abs(res.stress_polar_MPa(:, 3))), 1e-10);

% Pure shear txy = 1 MPa -> Kt = 4 at 45/135/225/315 deg
inputs.remote_stress_MPa = [0; 0; 1];
resShear = lekhnitskii_core(isoMat, layup, loads, inputs);
verifyEqual(testCase, resShear.Kt, 4.0, 'AbsTol', 1e-10);
verifyEqual(testCase, resShear.stress_polar_MPa(resShear.theta_deg == 135, 2), 4.0, 'AbsTol', 1e-10);
verifyEqual(testCase, resShear.stress_polar_MPa(resShear.theta_deg == 45, 2), -4.0, 'AbsTol', 1e-10);

% Equibiaxial sx = sy = 1 MPa -> uniform hoop stress 2 MPa
inputs.remote_stress_MPa = [1; 1; 0];
resBiax = lekhnitskii_core(isoMat, layup, loads, inputs);
verifyEqual(testCase, resBiax.Kt, 2.0, 'AbsTol', 1e-10);
verifyEqual(testCase, resBiax.stress_polar_MPa(:, 2), 2.0 * ones(360, 1), 'AbsTol', 1e-10);

% Quasi-isotropic [0/45/-45/90]s laminate
state = AppState();
inputs.remote_stress_MPa = [1; 0; 0];
resQI = lekhnitskii_core(state.material, state.layup, loads, inputs);
if resQI.intermediates.root_separation < resQI.intermediates.branch_threshold
    verifyEqual(testCase, resQI.solver_branch, 'isotropic');
else
    verifyEqual(testCase, resQI.solver_branch, 'orthotropic');
end
verifyEqual(testCase, resQI.Kt, 3.0, 'AbsTol', 1e-8);
verifyEqual(testCase, resQI.stress_polar_MPa(resQI.theta_deg == 0, 2), -1.0, 'AbsTol', 1e-8);
verifyLessThanOrEqual(testCase, max(abs(resQI.stress_polar_MPa(:, 1))), 1e-8);
verifyLessThanOrEqual(testCase, max(abs(resQI.stress_polar_MPa(:, 3))), 1e-8);
end

function testLekhnitskiiOrthotropicHoleEdge(testCase)
% Independent analytical anchors: Lekhnitskii (1968), Sec. 37.
% Closed-form formulas computed directly in code (no hardcoded decimals).
layup = struct('angles_deg', 0, 'thickness_mm', 1.0);
loads = struct('N', zeros(3, 1), 'M', zeros(3, 1));

% Case 1: r < a (pure imaginary roots), standard carbon/epoxy UD [0]
E1 = 145e3; E2 = 7e3; G12 = 3.5e3; v12 = 0.34;
matImag = makeSimpleMaterial(E1, E2, G12, v12);
inputs = makeLekhInputs(10, 'custom', [1; 0; 0], 0, 360);
res = lekhnitskii_core(matImag, layup, loads, inputs);
ktExact = 1 + sqrt(2 * (sqrt(E1 / E2) - v12) + E1 / G12);
st0Exact = -sqrt(E2 / E1);
verifyLessThan(testCase, res.intermediates.r_dir, res.intermediates.a_ang);
verifyEqual(testCase, res.solver_branch, 'orthotropic');
verifyEqual(testCase, res.Kt, ktExact, 'AbsTol', 1e-10);
verifyEqual(testCase, res.stress_polar_MPa(res.theta_deg == 90, 2), ktExact, 'AbsTol', 1e-10);
verifyEqual(testCase, res.stress_polar_MPa(res.theta_deg == 0, 2), st0Exact, 'AbsTol', 1e-10);
verifyLessThanOrEqual(testCase, max(abs(res.stress_polar_MPa(:, 1))), 1e-10);
verifyLessThanOrEqual(testCase, max(abs(res.stress_polar_MPa(:, 3))), 1e-10);

% Case 2: r > a (complex roots), high shear modulus G12 = 20 GPa
G12Complex = 20e3;
matComplex = makeSimpleMaterial(E1, E2, G12Complex, v12);
resComplex = lekhnitskii_core(matComplex, layup, loads, inputs);
ktExactComplex = 1 + sqrt(2 * (sqrt(E1 / E2) - v12) + E1 / G12Complex);
verifyGreaterThan(testCase, resComplex.intermediates.r_dir, resComplex.intermediates.a_ang);
verifyEqual(testCase, resComplex.solver_branch, 'orthotropic');
verifyEqual(testCase, resComplex.Kt, ktExactComplex, 'AbsTol', 1e-10);
verifyEqual(testCase, resComplex.stress_polar_MPa(resComplex.theta_deg == 90, 2), ktExactComplex, 'AbsTol', 1e-10);
verifyEqual(testCase, resComplex.stress_polar_MPa(resComplex.theta_deg == 0, 2), st0Exact, 'AbsTol', 1e-10);
verifyLessThanOrEqual(testCase, max(abs(resComplex.stress_polar_MPa(:, 1))), 1e-10);
verifyLessThanOrEqual(testCase, max(abs(resComplex.stress_polar_MPa(:, 3))), 1e-10);

% Pure shear and biaxial traction-free checks for orthotropic plate
for remote = {[0; 0; 1], [1; 1; 0]}
    inputs.remote_stress_MPa = remote{1};
    rCheck = lekhnitskii_core(matImag, layup, loads, inputs);
    verifyLessThanOrEqual(testCase, max(abs(rCheck.stress_polar_MPa(:, 1))), 1e-10);
    verifyLessThanOrEqual(testCase, max(abs(rCheck.stress_polar_MPa(:, 3))), 1e-10);
end
end

function testLekhnitskiiGeneralAnisotropicAndFarField(testCase)
% Off-axis symmetric laminate [30, 30] has B = 0 and nonzero S16, S26.
state = AppState();
layupAniso = struct('angles_deg', [30, 30], 'thickness_mm', [0.5, 0.5]);
loads = struct('N', zeros(3, 1), 'M', zeros(3, 1));
R = 10;
farR = 100 * R;
farAngles = [0; 30; 90; 135; 210];
farPts = [farR * cosd(farAngles), farR * sind(farAngles)];
remote = [100; -40; 25];

inputs = makeLekhInputs(R, 'custom', remote, 0, 360);
inputs.eval_points_mm = farPts;
res = lekhnitskii_core(state.material, layupAniso, loads, inputs);

verifyTrue(testCase, res.has_S16_S26);
verifyFalse(testCase, res.is_unsymmetric_B);
verifyEqual(testCase, res.solver_branch, 'anisotropic');
scale = max(abs(remote));
verifyLessThanOrEqual(testCase, max(abs(res.stress_polar_MPa(:, 1))), 1e-10 * scale);
verifyLessThanOrEqual(testCase, max(abs(res.stress_polar_MPa(:, 3))), 1e-10 * scale);

% Far-field recovery: high-orthotropy decay is O(E1/G12 * (R/r)^2)
% Check RelTol = 5e-3 at r = 100*R and RelTol = 1e-3 at r = 500*R.
farErr100 = max(abs(res.eval.stress_global_MPa - remote.'), [], 'all');
verifyLessThanOrEqual(testCase, farErr100, 5e-3 * max(abs(remote)));

farR500 = 500 * R;
inputs.eval_points_mm = [farR500 * cosd(farAngles), farR500 * sind(farAngles)];
res500 = lekhnitskii_core(state.material, layupAniso, loads, inputs);
verifyLessThanOrEqual(testCase, ...
    max(abs(res500.eval.stress_global_MPa - remote.'), [], 'all'), ...
    1e-3 * max(abs(remote)));

% Isotropic (r = 100*R, RelTol = 1e-3) and orthotropic (r = 500*R, RelTol = 1e-3)
E = 70e3; nu = 0.3;
isoMat = makeSimpleMaterial(E, E, E / (2 * (1 + nu)), nu);
layup0 = struct('angles_deg', 0, 'thickness_mm', 1.0);
inputs.eval_points_mm = farPts;
resIso = lekhnitskii_core(isoMat, layup0, loads, inputs);
verifyLessThanOrEqual(testCase, ...
    max(abs(resIso.eval.stress_global_MPa - remote.'), [], 'all'), ...
    1e-3 * max(abs(remote)));

resOrtho100 = lekhnitskii_core(state.material, layup0, loads, inputs);
verifyLessThanOrEqual(testCase, ...
    max(abs(resOrtho100.eval.stress_global_MPa - remote.'), [], 'all'), ...
    5e-3 * max(abs(remote)));
inputs.eval_points_mm = [farR500 * cosd(farAngles), farR500 * sind(farAngles)];
resOrtho500 = lekhnitskii_core(state.material, layup0, loads, inputs);
verifyLessThanOrEqual(testCase, ...
    max(abs(resOrtho500.eval.stress_global_MPa - remote.'), [], 'all'), ...
    1e-3 * max(abs(remote)));

% Unsymmetric laminate [0, 90] must prominently flag membrane-only approximation
layupUnsym = struct('angles_deg', [0, 90], 'thickness_mm', [0.5, 0.5]);
resUnsym = lekhnitskii_core(state.material, layupUnsym, loads, inputs);
verifyTrue(testCase, resUnsym.is_unsymmetric_B);
verifyTrue(testCase, any(contains(resUnsym.notes, 'Membrane-only approximation')));
end

function testLekhnitskiiInternalPressureAndScaleInvariance(testCase)
% Lame (1852) superposition: p_i > 0 is outward pressure (sigma_r = -p_i).
E = 70e3; nu = 0.3;
isoMat = makeSimpleMaterial(E, E, E / (2 * (1 + nu)), nu);
layup = struct('angles_deg', 0, 'thickness_mm', 1.0);
loads = struct('N', zeros(3, 1), 'M', zeros(3, 1));
p = 100;

% Biaxial p with outward pressure p_i = p -> sigma_r = -p, sigma_theta = 3*p
inputs = makeLekhInputs(10, 'custom', [p; p; 0], p, 360);
res = lekhnitskii_core(isoMat, layup, loads, inputs);
verifyEqual(testCase, res.stress_polar_MPa(:, 1), -p * ones(360, 1), 'AbsTol', 1e-10);
verifyEqual(testCase, res.stress_polar_MPa(:, 2), 3 * p * ones(360, 1), 'AbsTol', 1e-10);
verifyLessThanOrEqual(testCase, max(abs(res.stress_polar_MPa(:, 3))), 1e-10);

% Biaxial p with tensile radial traction p_i = -p -> uniform stress p everywhere
inputs.internal_pressure_MPa = -p;
inputs.eval_points_mm = [30, 0; 0, 30; 21, 21];
resUnif = lekhnitskii_core(isoMat, layup, loads, inputs);
verifyEqual(testCase, resUnif.stress_polar_MPa(:, 1), p * ones(360, 1), 'AbsTol', 1e-10);
verifyEqual(testCase, resUnif.stress_polar_MPa(:, 2), p * ones(360, 1), 'AbsTol', 1e-10);
verifyEqual(testCase, resUnif.eval.stress_polar_MPa(:, 1), p * ones(3, 1), 'AbsTol', 1e-10);
verifyEqual(testCase, resUnif.eval.stress_polar_MPa(:, 2), p * ones(3, 1), 'AbsTol', 1e-10);

% Orthotropic pure internal pressure p_i = 50 -> sigma_r = -50 on edge
state = AppState();
inputsOrtho = makeLekhInputs(12, 'custom', [0; 0; 0], 50, 360);
resP = lekhnitskii_core(state.material, layup, loads, inputsOrtho);
verifyEqual(testCase, resP.stress_polar_MPa(:, 1), -50 * ones(360, 1), 'AbsTol', 1e-10);
verifyLessThanOrEqual(testCase, max(abs(resP.stress_polar_MPa(:, 3))), 1e-10);

% Full Fourier traction [Xc; Xs; Yc; Ys] matches uniform p_i
inputsF = makeLekhInputs(12, 'custom', [0; 0; 0], 0, 360);
inputsF.hole_traction_fourier_MPa = [50; 0; 0; 50];
resF = lekhnitskii_core(state.material, layup, loads, inputsF);
verifyEqual(testCase, resF.stress_polar_MPa, resP.stress_polar_MPa, 'AbsTol', 1e-10);

% Scale invariance: doubling R keeps stresses/Kt/MoS identical, doubles displacement
in1 = makeLekhInputs(10, 'custom', [120; -30; 15], 10, 180);
in1.eval_points_mm = [20, 0; 15, 15];
in2 = makeLekhInputs(20, 'custom', [120; -30; 15], 10, 180);
in2.eval_points_mm = [40, 0; 30, 30];
r1 = lekhnitskii_core(state.material, state.layup, loads, in1);
r2 = lekhnitskii_core(state.material, state.layup, loads, in2);
verifyEqual(testCase, r2.stress_global_MPa, r1.stress_global_MPa, 'AbsTol', 1e-12);
verifyEqual(testCase, r2.Kt, r1.Kt, 'AbsTol', 1e-12);
verifyEqual(testCase, r2.max_strain.margin_of_safety, ...
    r1.max_strain.margin_of_safety, 'AbsTol', 1e-12);
verifyEqual(testCase, r2.eval.stress_global_MPa, r1.eval.stress_global_MPa, 'AbsTol', 1e-12);
verifyEqual(testCase, r2.displacement_mm, 2 * r1.displacement_mm, ...
    'RelTol', 1e-12, 'AbsTol', 1e-12);
end

function testLekhnitskiiMatchesLegacyBaseline(testCase)
% Captured compatibility baseline against legacy lekhnitskii/*.m helpers
% (NOT an independently validated physical reference).
assumeTrue(testCase, license('test', 'Symbolic_Toolbox') == 1, ...
    'Legacy c_k_cal requires Symbolic Math Toolbox.');

state = AppState();
layup = struct( ...
    'angles_deg', [45, -45, 90, 0, 0, 0, 0, 90, -45, 45], ...
    'thickness_mm', 0.125 * ones(1, 10));
loads = struct('N', zeros(3, 1), 'M', zeros(3, 1));
p = [1; 1; 0];
p_h = [0.5; 0; 0; 0.5];
inputs = makeLekhInputs(1, 'custom', p, 0.5, 360);
actual = lekhnitskii_core(state.material, layup, loads, inputs);

[A, B, D] = abd(layup.thickness_mm, layup.angles_deg, ...
    state.material.E11, state.material.E22, state.material.G12, state.material.v12);
[a_inv, ~, ~, ~] = abd_inv(A, B, D);
S = compliance_cal(sum(layup.thickness_mm), a_inv);
[r, a_ang] = dir_ang_cal(S);
[s_k, alpha, beta] = char_eqn_root(r, a_ang);
h_k = h_k_cal(p, s_k);
c_k = double(c_k_cal(p, p_h, s_k));

% Sample non-axis points where legacy sign_func is well-behaved (r > a)
sampleDeg = [15, 30, 45, 60, 120, 135, 150, 210, 225, 300, 315];
for k = 1:numel(sampleDeg)
    deg = sampleDeg(k);
    x = cosd(deg);
    y = sind(deg);
    z_k = x + s_k * y;
    delta = sqrt(z_k.^2 - s_k.^2 - 1);
    sd = sign_func(deg, alpha, beta, x, y, delta);
    d_phi = d_phi_cal(h_k, s_k, z_k, c_k, delta, sd);
    sc = stress_car(s_k, d_phi);
    sp = stress_polar(sc, deg).';
    idx = find(actual.theta_deg == deg, 1);
    verifyEqual(testCase, actual.stress_polar_MPa(idx, :), sp, ...
        'AbsTol', 1e-8 * max(1, norm(sp)));
end
end

function testLekhnitskiiMaxStrainMarginOfSafety(testCase)
state = AppState();
loads = struct('N', [-200; 200; -20], 'M', zeros(3, 1));
inputs = makeLekhInputs(10, 'shared', [0; 0; 0], 0, 360);
res = lekhnitskii_core(state.material, state.layup, loads, inputs);

ms = res.max_strain;
it = find(res.theta_deg == ms.critical_theta_deg, 1);
ply = ms.critical_ply;
R_mat = reuter_matrix();
M_ply = transformation_matrix_plane_stress(state.layup.angles_deg(ply));
el = (R_mat * M_ply / R_mat) * res.strain_global(it, :).';
sl = res.intermediates.Q_MPa * el;
crit = failure_criteria_core( ...
    struct('local_stress_MPa', sl.', 'local_strain_engineering', el.'), ...
    state.material);

verifyEqual(testCase, ms.failure_index, crit.maximum_strain.failure_index, 'AbsTol', 1e-12);
verifyEqual(testCase, ms.reserve_factor, crit.maximum_strain.reserve_factor, 'AbsTol', 1e-12);
verifyEqual(testCase, ms.margin_of_safety, crit.maximum_strain.reserve_factor - 1, 'AbsTol', 1e-12);
verifyEqual(testCase, ms.mode, crit.maximum_strain.mode{1});
end

function testLekhnitskiiRejectsInvalidInputs(testCase)
state = AppState();
loads = struct('N', [100; 0; 0], 'M', zeros(3, 1));
base = makeLekhInputs(10, 'custom', [100; 0; 0], 0, 36);

bad = cell(0, 1);
c = base; c.radius_mm = 0; bad{end + 1} = c;
c = base; c.radius_mm = -5; bad{end + 1} = c;
c = base; c.n_theta = 8; bad{end + 1} = c;
c = base; c.n_theta = 12.5; bad{end + 1} = c;
c = base; c.internal_pressure_MPa = NaN; bad{end + 1} = c;
c = base; c.remote_stress_MPa = [Inf; 0; 0]; bad{end + 1} = c;
c = base; c.eval_points_mm = [5, 0]; bad{end + 1} = c;
c = base; c.load_source = 'invalid'; bad{end + 1} = c;
c = base; c.hole_traction_fourier_MPa = [1; 2; 3]; bad{end + 1} = c;

for k = 1:numel(bad)
    verifyError(testCase, ...
        @() lekhnitskii_core(state.material, state.layup, loads, bad{k}), ...
        'CLTPlus:InvalidLekhnitskiiInput');
end
end

function testLekhnitskiiEllipticalReducesToCircular(testCase)
% Elliptical (a = b = R) must reproduce circular point-for-point.
state = AppState();
loads = struct('N', zeros(3, 1), 'M', zeros(3, 1));
E = 70e3; nu = 0.3;
isoMat = makeSimpleMaterial(E, E, E / (2 * (1 + nu)), nu);
layup0 = struct('angles_deg', 0, 'thickness_mm', 1.0);
layupAniso = struct('angles_deg', [30, 30], 'thickness_mm', [0.5, 0.5]);

cases = {isoMat, layup0; state.material, layup0; state.material, layupAniso};
for k = 1:size(cases, 1)
    inCirc = struct( ...
        'hole_type', 'circular', 'radius_mm', 12, ...
        'load_source', 'custom', 'remote_stress_MPa', [100; -25; 15], ...
        'internal_pressure_MPa', 10, 'n_theta', 180, ...
        'eval_points_mm', [24, 0; 18, 18; 0, 30]);
    inEllip = inCirc;
    inEllip.hole_type = 'elliptical';
    inEllip.a_mm = 12;
    inEllip.b_mm = 12;
    rc = lekhnitskii_core(cases{k, 1}, cases{k, 2}, loads, inCirc);
    re = lekhnitskii_core(cases{k, 1}, cases{k, 2}, loads, inEllip);

    verifyEqual(testCase, re.stress_global_MPa, rc.stress_global_MPa, 'AbsTol', 1e-10);
    verifyEqual(testCase, re.stress_polar_MPa, rc.stress_polar_MPa, 'AbsTol', 1e-10);
    verifyEqual(testCase, re.displacement_mm, rc.displacement_mm, 'AbsTol', 1e-10);
    verifyEqual(testCase, re.Kt, rc.Kt, 'AbsTol', 1e-10);
    verifyEqual(testCase, re.eval.stress_global_MPa, rc.eval.stress_global_MPa, 'AbsTol', 1e-10);
end
end

function testLekhnitskiiEllipticalOrthotropicAndInglis(testCase)
% Inglis (1913) & Lekhnitskii (1968) Sec. 37 elliptical tip Kt formulas
% computed directly in code (no hardcoded decimals).
loads = struct('N', zeros(3, 1), 'M', zeros(3, 1));
layup0 = struct('angles_deg', 0, 'thickness_mm', 1.0);

% Isotropic Inglis: Kt = 1 + 2*(b/a), sigma_t(0) = -1
E = 70e3; nu = 0.3;
isoMat = makeSimpleMaterial(E, E, E / (2 * (1 + nu)), nu);
for pair = {[10, 25], [25, 10]}
    ab = pair{1};
    inIso = struct('hole_type', 'elliptical', 'a_mm', ab(1), 'b_mm', ab(2), ...
        'load_source', 'custom', 'remote_stress_MPa', [1; 0; 0], ...
        'internal_pressure_MPa', 0, 'n_theta', 360);
    res = lekhnitskii_core(isoMat, layup0, loads, inIso);
    ktInglis = 1 + 2 * (ab(2) / ab(1));
    verifyEqual(testCase, res.Kt, ktInglis, 'AbsTol', 1e-10);
    verifyEqual(testCase, res.stress_polar_MPa(res.theta_deg == 90, 2), ktInglis, 'AbsTol', 1e-10);
    verifyEqual(testCase, res.stress_polar_MPa(res.theta_deg == 0, 2), -1.0, 'AbsTol', 1e-10);
    verifyLessThanOrEqual(testCase, max(abs(res.stress_polar_MPa(:, 1))), 1e-10);
    verifyLessThanOrEqual(testCase, max(abs(res.stress_polar_MPa(:, 3))), 1e-10);
end

% Orthotropic UD [0] ellipse (both r < a and r > a)
E1 = 145e3; E2 = 7e3; v12 = 0.34;
a = 10; b = 20;
for G12 = [3.5e3, 20e3]
    matO = makeSimpleMaterial(E1, E2, G12, v12);
    inO = struct('hole_type', 'elliptical', 'a_mm', a, 'b_mm', b, ...
        'load_source', 'custom', 'remote_stress_MPa', [1; 0; 0], ...
        'internal_pressure_MPa', 0, 'n_theta', 360);
    resO = lekhnitskii_core(matO, layup0, loads, inO);
    ktExact = 1 + (b / a) * sqrt(2 * (sqrt(E1 / E2) - v12) + E1 / G12);
    st0Exact = -sqrt(E2 / E1);
    verifyEqual(testCase, resO.Kt, ktExact, 'AbsTol', 1e-10);
    verifyEqual(testCase, resO.stress_polar_MPa(resO.theta_deg == 90, 2), ktExact, 'AbsTol', 1e-10);
    verifyEqual(testCase, resO.stress_polar_MPa(resO.theta_deg == 0, 2), st0Exact, 'AbsTol', 1e-10);
    verifyLessThanOrEqual(testCase, max(abs(resO.stress_polar_MPa(:, 1))), 1e-10);
    verifyLessThanOrEqual(testCase, max(abs(resO.stress_polar_MPa(:, 3))), 1e-10);
end

% General anisotropic [30, 30] ellipse: traction-free BC & far-field recovery
state = AppState();
layupAniso = struct('angles_deg', [30, 30], 'thickness_mm', [0.5, 0.5]);
remote = [100; -40; 25];
farR = 500 * 15;
ang = [0; 45; 90; 135; 210];
inA = struct('hole_type', 'elliptical', 'a_mm', 15, 'b_mm', 8, ...
    'load_source', 'custom', 'remote_stress_MPa', remote, ...
    'internal_pressure_MPa', 0, 'n_theta', 360, ...
    'eval_points_mm', [farR * cosd(ang), farR * sind(ang)]);
resA = lekhnitskii_core(state.material, layupAniso, loads, inA);
verifyTrue(testCase, resA.has_S16_S26);
verifyLessThanOrEqual(testCase, max(abs(resA.stress_polar_MPa(:, 1))), 1e-10 * max(abs(remote)));
verifyLessThanOrEqual(testCase, max(abs(resA.stress_polar_MPa(:, 3))), 1e-10 * max(abs(remote)));
verifyLessThanOrEqual(testCase, ...
    max(abs(resA.eval.stress_global_MPa - remote.'), [], 'all'), ...
    1e-3 * max(abs(remote)));

% Exact uniform internal pressure p_i on ellipse (sigma_n = -p_i, tau_nt = 0)
pressCases = {isoMat, layup0; state.material, layup0; state.material, layupAniso};
for k = 1:size(pressCases, 1)
    inP = struct('hole_type', 'elliptical', 'a_mm', 15, 'b_mm', 8, ...
        'load_source', 'custom', 'remote_stress_MPa', [0; 0; 0], ...
        'internal_pressure_MPa', 40, 'n_theta', 360);
    resP = lekhnitskii_core(pressCases{k, 1}, pressCases{k, 2}, loads, inP);
    verifyEqual(testCase, resP.stress_polar_MPa(:, 1), -40 * ones(360, 1), 'AbsTol', 1e-10);
    verifyLessThanOrEqual(testCase, max(abs(resP.stress_polar_MPa(:, 3))), 1e-10);

    % Hydrostatic p with p_i = -p yields uniform sigma_n = sigma_t = p
    inH = inP;
    inH.remote_stress_MPa = [40; 40; 0];
    inH.internal_pressure_MPa = -40;
    resH = lekhnitskii_core(pressCases{k, 1}, pressCases{k, 2}, loads, inH);
    verifyEqual(testCase, resH.stress_polar_MPa(:, 1), 40 * ones(360, 1), 'AbsTol', 1e-10);
    verifyEqual(testCase, resH.stress_polar_MPa(:, 2), 40 * ones(360, 1), 'AbsTol', 1e-10);
    verifyLessThanOrEqual(testCase, max(abs(resH.stress_polar_MPa(:, 3))), 1e-10);
end

% Scale invariance: doubling (a, b) doubles displacement, leaves stress unchanged
inS1 = struct('hole_type', 'elliptical', 'a_mm', 10, 'b_mm', 6, ...
    'load_source', 'custom', 'remote_stress_MPa', [80; -20; 10], ...
    'internal_pressure_MPa', 5, 'n_theta', 180, 'eval_points_mm', [20, 0; 0, 15]);
inS2 = inS1;
inS2.a_mm = 20; inS2.b_mm = 12; inS2.eval_points_mm = [40, 0; 0, 30];
rs1 = lekhnitskii_core(state.material, layup0, loads, inS1);
rs2 = lekhnitskii_core(state.material, layup0, loads, inS2);
verifyEqual(testCase, rs2.stress_global_MPa, rs1.stress_global_MPa, 'AbsTol', 1e-12);
verifyEqual(testCase, rs2.Kt, rs1.Kt, 'AbsTol', 1e-12);
verifyEqual(testCase, rs2.displacement_mm, 2 * rs1.displacement_mm, ...
    'RelTol', 1e-12, 'AbsTol', 1e-12);
end

function testLekhnitskiiFwcAndPointStress(testCase)
% Whitney & Nuismer (1974) isotropic circular FWC and PSC anchors.
E = 70e3; nu = 0.3;
isoMat = makeSimpleMaterial(E, E, E / (2 * (1 + nu)), nu);
layup0 = struct('angles_deg', 0, 'thickness_mm', 1.0);
loads = struct('N', zeros(3, 1), 'M', zeros(3, 1));
R = 10;

% FWC -> 1 as W -> Inf
inFarW = struct('hole_type', 'circular', 'a_mm', R, 'b_mm', R, ...
    'plate_width_mm', 1e6 * R, 'load_source', 'custom', ...
    'remote_stress_MPa', [1; 0; 0], 'n_theta', 360);
rFarW = lekhnitskii_core(isoMat, layup0, loads, inFarW);
verifyTrue(testCase, rFarW.fwc_applied);
verifyEqual(testCase, rFarW.fwc, 1.0, 'AbsTol', 1e-5);

% FWC at 2R/W = 0.5 -> (2 + 0.5^3)/(3*0.5)
inHalf = inFarW;
inHalf.plate_width_mm = 4 * R;
rHalf = lekhnitskii_core(isoMat, layup0, loads, inHalf);
fwcExact = (2 + (1 - 0.5)^3) / (3 * (1 - 0.5));
verifyEqual(testCase, rHalf.fwc, fwcExact, 'AbsTol', 1e-10);
verifyEqual(testCase, rHalf.Kt_finite, fwcExact * 3.0, 'AbsTol', 1e-10);

% 2R/W > 0.5 emits validity warning note
inWide = inFarW;
inWide.plate_width_mm = 3 * R;
rWide = lekhnitskii_core(isoMat, layup0, loads, inWide);
verifyTrue(testCase, any(contains(rWide.notes, 'FWC validity exceeded')));

% Anisotropic & elliptical finite W must NOT apply FWC and must note why
state = AppState();
inAnisoW = inHalf;
rAnisoW = lekhnitskii_core(state.material, layup0, loads, inAnisoW);
verifyFalse(testCase, rAnisoW.fwc_applied);
verifyEqual(testCase, rAnisoW.fwc, 1.0);
verifyTrue(testCase, any(contains(rAnisoW.notes, 'Anisotropic / elliptical FWC not applied')));

inEllipW = inHalf;
inEllipW.hole_type = 'elliptical';
inEllipW.b_mm = 1.5 * R;
rEllipW = lekhnitskii_core(isoMat, layup0, loads, inEllipW);
verifyFalse(testCase, rEllipW.fwc_applied);
verifyEqual(testCase, rEllipW.fwc, 1.0);
verifyTrue(testCase, any(contains(rEllipW.notes, 'Anisotropic / elliptical FWC not applied')));

% PSC isotropic closed form: 2 / (2 + xi^2 + 3*xi^4), xi = R / (R + d0)
d0 = 2.5;
xi = R / (R + d0);
pscExact = 2 / (2 + xi^2 + 3 * xi^4);
inPsc = struct('hole_type', 'circular', 'a_mm', R, 'b_mm', R, ...
    'plate_width_mm', Inf, 'd0_mm', d0, 'load_source', 'custom', ...
    'remote_stress_MPa', [100; 0; 0], 'n_theta', 360);
rPsc = lekhnitskii_core(isoMat, layup0, loads, inPsc);
verifyTrue(testCase, rPsc.psc.active);
verifyEqual(testCase, rPsc.psc.strength_ratio, pscExact, 'AbsTol', 1e-10);

% PSC with FWC divides by FWC
inPsc.plate_width_mm = 4 * R;
rPscW = lekhnitskii_core(isoMat, layup0, loads, inPsc);
verifyEqual(testCase, rPscW.psc.strength_ratio, pscExact / fwcExact, 'AbsTol', 1e-10);

% PSC with sx = 0 returns NaN and note; biaxial returns caution note
inPsc.remote_stress_MPa = [0; 100; 0];
rPscZero = lekhnitskii_core(isoMat, layup0, loads, inPsc);
verifyTrue(testCase, isnan(rPscZero.psc.strength_ratio));
verifyTrue(testCase, any(contains(rPscZero.notes, 'sigma_x_inf = 0')));

inPsc.remote_stress_MPa = [100; 50; 0];
rPscBiax = lekhnitskii_core(isoMat, layup0, loads, inPsc);
verifyTrue(testCase, any(contains(rPscBiax.notes, 'strictly defined for uniaxial x-loading')));
end

function testLekhnitskiiRotationEquivalence(testCase)
% Rotating load frame by +phi equals rotating laminate plies by -phi.
state = AppState();
loads = struct('N', zeros(3, 1), 'M', zeros(3, 1));
phi = 30;
% Use orthotropic [0, 0] to make peak shift strongly directional
layupA = struct('angles_deg', [0, 0], 'thickness_mm', [0.5, 0.5]);
layupB = struct('angles_deg', [-phi, -phi], 'thickness_mm', [0.5, 0.5]);

inA = struct('hole_type', 'circular', 'a_mm', 10, 'b_mm', 10, ...
    'rotation_deg', phi, 'load_source', 'custom', ...
    'remote_stress_MPa', [100; 0; 0], 'n_theta', 360);
inB = inA;
inB.rotation_deg = 0;

rA = lekhnitskii_core(state.material, layupA, loads, inA);
rB = lekhnitskii_core(state.material, layupB, loads, inB);

verifyEqual(testCase, rA.Kt, rB.Kt, 'AbsTol', 1e-10);
shiftedIdx = mod((0:359).' + phi, 360) + 1;
verifyEqual(testCase, rA.stress_polar_MPa(shiftedIdx, 2), ...
    rB.stress_polar_MPa(:, 2), 'AbsTol', 1e-10);
verifyTrue(testCase, any(contains(rA.notes, 'rotated phi')));

% phi = 0 reproduces unrotated result identically
in0 = inA;
in0.rotation_deg = 0;
r0 = lekhnitskii_core(state.material, layupA, loads, in0);
rNoPhi = rmfield(in0, 'rotation_deg');
rRef = lekhnitskii_core(state.material, layupA, loads, rNoPhi);
verifyEqual(testCase, r0.stress_polar_MPa, rRef.stress_polar_MPa, 'AbsTol', 0);
end

function testLekhnitskiiPhase4bInvalidInputs(testCase)
state = AppState();
loads = struct('N', [100; 0; 0], 'M', zeros(3, 1));
base = struct('hole_type', 'elliptical', 'a_mm', 10, 'b_mm', 15, ...
    'plate_width_mm', 60, 'd0_mm', 0, 'rotation_deg', 0, ...
    'load_source', 'custom', 'remote_stress_MPa', [100; 0; 0], 'n_theta', 36);

bad = cell(0, 1);
c = base; c.a_mm = 0; bad{end + 1} = c;
c = base; c.b_mm = -2; bad{end + 1} = c;
c = base; c.plate_width_mm = 2 * base.b_mm; bad{end + 1} = c;
c = base; c.plate_width_mm = base.b_mm; bad{end + 1} = c;
c = base; c.plate_width_mm = NaN; bad{end + 1} = c;
c = base; c.d0_mm = -0.1; bad{end + 1} = c;
c = base; c.d0_mm = Inf; bad{end + 1} = c;
c = base; c.rotation_deg = NaN; bad{end + 1} = c;
c = base; c.hole_type = 'square'; bad{end + 1} = c;
c = base; c.eval_points_mm = [5, 10]; bad{end + 1} = c; % (5/10)^2+(10/15)^2 = 0.69 < 1

for k = 1:numel(bad)
    verifyError(testCase, ...
        @() lekhnitskii_core(state.material, state.layup, loads, bad{k}), ...
        'CLTPlus:InvalidLekhnitskiiInput');
end
end

function mat = makeSimpleMaterial(E11, E22, G12, v12)
mat = struct( ...
    'E11', E11, 'E22', E22, 'G12', G12, 'v12', v12, ...
    'Xt', 1500, 'Xc', 1000, 'Yt', 180, 'Yc', 240, 'S', 150);
end

function inputs = makeLekhInputs(R, loadSource, remoteStress, p_i, nTheta)
inputs = struct( ...
    'radius_mm', R, ...
    'load_source', loadSource, ...
    'remote_stress_MPa', remoteStress, ...
    'internal_pressure_MPa', p_i, ...
    'n_theta', nTheta);
end

function testLaminatePropertiesEffectiveModuliAndReciprocity(testCase)
state = AppState();
mat = state.material;

% 1. Quasi-isotropic [0/45/-45/90]s: isotropic membrane relations
qi = laminate_properties_core(mat, state.layup);
scaleE = qi.membrane.Ex_MPa;
verifyEqual(testCase, qi.membrane.Ex_MPa, qi.membrane.Ey_MPa, ...
    'AbsTol', 1e-10 * scaleE);
verifyEqual(testCase, qi.membrane.nuxy, qi.membrane.nuyx, 'AbsTol', 1e-10);
verifyEqual(testCase, qi.membrane.Gxy_MPa, ...
    qi.membrane.Ex_MPa / (2 * (1 + qi.membrane.nuxy)), ...
    'AbsTol', 1e-10 * scaleE);
verifyFalse(testCase, qi.has_B_coupling);
verifyEqual(testCase, qi.classification, 'symmetric-balanced');

% Bending Poisson sign regression (legacy lam_moduli.m omits minus signs)
verifyGreaterThan(testCase, qi.bending.nuxyb, 0);
verifyGreaterThan(testCase, qi.bending.nuyxb, 0);
verifyEqual(testCase, qi.bending.nuxyb * qi.bending.Eyb_MPa, ...
    qi.bending.nuyxb * qi.bending.Exb_MPa, ...
    'AbsTol', 1e-10 * max(qi.bending.Exb_MPa, qi.bending.Eyb_MPa));

% 2. UD [0]: recovers lamina properties identically in membrane and bending
udLayup = struct('angles_deg', 0, 'thickness_mm', 1.0);
ud = laminate_properties_core(mat, udLayup);
verifyEqual(testCase, ud.membrane.Ex_MPa, mat.E11, 'AbsTol', 1e-10 * mat.E11);
verifyEqual(testCase, ud.membrane.Ey_MPa, mat.E22, 'AbsTol', 1e-10 * mat.E22);
verifyEqual(testCase, ud.membrane.Gxy_MPa, mat.G12, 'AbsTol', 1e-10 * mat.G12);
verifyEqual(testCase, ud.membrane.nuxy, mat.v12, 'AbsTol', 1e-12);
verifyEqual(testCase, ud.bending.Exb_MPa, mat.E11, 'AbsTol', 1e-10 * mat.E11);
verifyEqual(testCase, ud.bending.Eyb_MPa, mat.E22, 'AbsTol', 1e-10 * mat.E22);
verifyEqual(testCase, ud.bending.nuxyb, mat.v12, 'AbsTol', 1e-12);

% 3. Cross-ply [0/90/90/0]: match hand formulas from A/D inverse blocks
xpLayup = struct('angles_deg', [0, 90, 90, 0], 'thickness_mm', 0.125 * ones(1, 4));
xp = laminate_properties_core(mat, xpLayup);
h = sum(xpLayup.thickness_mm);
verifyEqual(testCase, xp.membrane.Ex_MPa, 1 / (h * xp.a(1, 1)), 'AbsTol', 1e-10 * xp.membrane.Ex_MPa);
verifyEqual(testCase, xp.membrane.Ey_MPa, 1 / (h * xp.a(2, 2)), 'AbsTol', 1e-10 * xp.membrane.Ey_MPa);
verifyEqual(testCase, xp.membrane.Gxy_MPa, 1 / (h * xp.a(3, 3)), 'AbsTol', 1e-10 * xp.membrane.Gxy_MPa);
verifyEqual(testCase, xp.membrane.Ex_MPa, xp.membrane.Ey_MPa, 'AbsTol', 1e-10 * xp.membrane.Ex_MPa);
verifyGreaterThan(testCase, xp.bending.Exb_MPa, xp.bending.Eyb_MPa);
verifyEqual(testCase, xp.bending.nuxyb * xp.bending.Eyb_MPa, ...
    xp.bending.nuyxb * xp.bending.Exb_MPa, ...
    'AbsTol', 1e-10 * max(xp.bending.Exb_MPa, xp.bending.Eyb_MPa));

% 4. Symmetric-only [45, 45] still computes bending moduli (unlike legacy lam_moduli)
symOnly = laminate_properties_core(mat, struct('angles_deg', [45, 45], 'thickness_mm', [0.5, 0.5]));
verifyEqual(testCase, symOnly.classification, 'symmetric');
verifyGreaterThan(testCase, symOnly.bending.Exb_MPa, 0);
verifyTrue(testCase, isfinite(symOnly.bending.nuxyb));
end

function testLaminatePropertiesOrientationAndClassification(testCase)
state = AppState();
mat = state.material;

% Default QI layup: 25/25/25/25/0, total = 100%, no 10% rule warning
qi = laminate_properties_core(mat, state.layup);
verifyEqual(testCase, qi.orientation.deg_0_pct, 25, 'AbsTol', 1e-12);
verifyEqual(testCase, qi.orientation.deg_p45_pct, 25, 'AbsTol', 1e-12);
verifyEqual(testCase, qi.orientation.deg_m45_pct, 25, 'AbsTol', 1e-12);
verifyEqual(testCase, qi.orientation.deg_90_pct, 25, 'AbsTol', 1e-12);
verifyEqual(testCase, qi.orientation.other_pct, 0, 'AbsTol', 1e-12);
verifyEqual(testCase, qi.orientation.total_pct, 100, 'AbsTol', 1e-12);
verifyEmpty(testCase, qi.orientation.bins_below_10pct);
verifyEmpty(testCase, qi.ten_percent_notes);

% Modulo-180 mapping: 135 -> -45, 180 -> 0, -90 -> 90, 30 -> other
modLayup = struct('angles_deg', [135, 180, -90, 30], 'thickness_mm', ones(1, 4));
mp = laminate_properties_core(mat, modLayup);
verifyEqual(testCase, mp.orientation.deg_m45_pct, 25, 'AbsTol', 1e-12);
verifyEqual(testCase, mp.orientation.deg_0_pct, 25, 'AbsTol', 1e-12);
verifyEqual(testCase, mp.orientation.deg_90_pct, 25, 'AbsTol', 1e-12);
verifyEqual(testCase, mp.orientation.other_pct, 25, 'AbsTol', 1e-12);
verifyEqual(testCase, mp.orientation.deg_p45_pct, 0, 'AbsTol', 1e-12);
verifyEqual(testCase, mp.orientation.total_pct, 100, 'AbsTol', 1e-12);
verifyEqual(testCase, mp.orientation.bins_below_10pct, {'+45 deg'});
verifyTrue(testCase, any(contains(mp.ten_percent_notes, 'guideline (not a failure criterion)')));

% Unequal thickness weighting: [0, 45] with [0.75, 0.25]
wLayup = struct('angles_deg', [0, 45], 'thickness_mm', [0.75, 0.25]);
wp = laminate_properties_core(mat, wLayup);
verifyEqual(testCase, wp.orientation.deg_0_pct, 75, 'AbsTol', 1e-12);
verifyEqual(testCase, wp.orientation.deg_p45_pct, 25, 'AbsTol', 1e-12);
verifyEqual(testCase, wp.orientation.deg_m45_pct, 0, 'AbsTol', 1e-12);
verifyEqual(testCase, wp.orientation.deg_90_pct, 0, 'AbsTol', 1e-12);
verifyEqual(testCase, wp.orientation.total_pct, 100, 'AbsTol', 1e-12);
verifyEqual(testCase, wp.orientation.bins_below_10pct, {'-45 deg', '90 deg'});
verifyTrue(testCase, wp.has_B_coupling);

% Classification corrections vs legacy lam_type.m
pAngle = laminate_properties_core(mat, struct('angles_deg', [45, -45], 'thickness_mm', [0.5, 0.5]));
verifyEqual(testCase, pAngle.classification, 'balanced');
verifyFalse(testCase, pAngle.is_symmetric);
verifyTrue(testCase, pAngle.is_balanced);

pMismatch = laminate_properties_core(mat, struct('angles_deg', [45, -30], 'thickness_mm', [0.5, 0.5]));
verifyEqual(testCase, pMismatch.classification, 'unsymmetric-unbalanced');
verifyFalse(testCase, pMismatch.is_balanced);

pModBal = laminate_properties_core(mat, struct('angles_deg', [0, 45, 135, 180], 'thickness_mm', 0.125 * ones(1, 4)));
verifyTrue(testCase, pModBal.is_balanced);

% Regression vs legacy lam_moduli.m sign error on QI bending Poisson ratio
[A, B, D] = abd(state.layup.thickness_mm, state.layup.angles_deg, ...
    mat.E11, mat.E22, mat.G12, mat.v12);
[a_inv, ~, ~, d_inv] = abd_inv(A, B, D);
[~, legacyBnd] = lam_moduli(B, D, a_inv, d_inv, sum(state.layup.thickness_mm), 'symmetric-balanced');
verifyLessThan(testCase, legacyBnd{2, 4}, 0);
verifyEqual(testCase, qi.bending.nuxyb, -legacyBnd{2, 4}, 'AbsTol', 1e-12);
end

function testAbdHybridTwoMaterialCrossPlyHandCheck(testCase)
% Two-material symmetric cross-ply [C/0, G/90, G/90, C/0], t = 0.25 mm each
mats(1) = struct('id', 'carbon', 'name', 'Carbon/Epoxy', ...
    'E11', 145e3, 'E22', 7e3, 'G12', 3.5e3, 'v12', 0.34, ...
    'Xt', 1500, 'Xc', 1000, 'Yt', 180, 'Yc', 240, 'S', 150, ...
    'rho_tonne_per_mm3', NaN);
mats(2) = struct('id', 'glass', 'name', 'Glass/Epoxy', ...
    'E11', 45e3, 'E22', 12e3, 'G12', 5e3, 'v12', 0.28, ...
    'Xt', 1000, 'Xc', 600, 'Yt', 40, 'Yc', 120, 'S', 60, ...
    'rho_tonne_per_mm3', NaN);
t = 0.25;
layup = struct( ...
    'angles_deg', [0, 90, 90, 0], ...
    'thickness_mm', t * ones(1, 4), ...
    'material_ids', {{'carbon', 'glass', 'glass', 'carbon'}});

res = abd_hybrid_core(mats, layup);

% Hand formulas from single-ply ABD calls
[A_c, ~, ~] = abd(t, 0, mats(1).E11, mats(1).E22, mats(1).G12, mats(1).v12);
[A_g, ~, ~] = abd(t, 90, mats(2).E11, mats(2).E22, mats(2).G12, mats(2).v12);
Qbar_c = A_c / t;
Qbar_g = A_g / t;
z1 = t;
z2 = 2 * t;
A_exact = 2 * t * (Qbar_c + Qbar_g);
D_exact = (2 / 3) * ((z2^3 - z1^3) * Qbar_c + (z1^3) * Qbar_g);

verifyEqual(testCase, res.A, A_exact, 'AbsTol', 1e-10 * norm(A_exact, 'fro'));
verifyEqual(testCase, res.B, zeros(3, 3), 'AbsTol', 1e-12 * norm(A_exact, 'fro'));
verifyEqual(testCase, res.D, D_exact, 'AbsTol', 1e-10 * norm(D_exact, 'fro'));

% Single-material abd_hybrid_core matches legacy abd/abd.m bit-compatibly
state = AppState();
[A0, B0, D0, Q0, z0, v21_0] = abd( ...
    state.layup.thickness_mm, state.layup.angles_deg, ...
    state.material.E11, state.material.E22, state.material.G12, state.material.v12);
h0 = abd_hybrid_core(state.material, state.layup);
verifyEqual(testCase, h0.A, A0, 'AbsTol', 1e-12 * norm(A0, 'fro'));
verifyEqual(testCase, h0.B, B0, 'AbsTol', 1e-12);
verifyEqual(testCase, h0.D, D0, 'AbsTol', 1e-12 * norm(D0, 'fro'));
verifyEqual(testCase, h0.Q_per_ply(:, :, 1), Q0, 'AbsTol', 1e-12 * norm(Q0, 'fro'));
verifyEqual(testCase, h0.z_mm, z0, 'AbsTol', 1e-15);
verifyEqual(testCase, h0.v21_per_ply(1), v21_0, 'AbsTol', 1e-15);
end

function testHybridMaterialAwareSymmetryBalanceAndColors(testCase)
mats(1) = struct('id', 'carbon', 'name', 'Carbon', ...
    'E11', 145e3, 'E22', 7e3, 'G12', 3.5e3, 'v12', 0.34, ...
    'Xt', 1500, 'Xc', 1000, 'Yt', 180, 'Yc', 240, 'S', 150, ...
    'rho_tonne_per_mm3', NaN);
mats(2) = struct('id', 'glass', 'name', 'Glass', ...
    'E11', 45e3, 'E22', 12e3, 'G12', 5e3, 'v12', 0.28, ...
    'Xt', 1000, 'Xc', 600, 'Yt', 40, 'Yc', 120, 'S', 60, ...
    'rho_tonne_per_mm3', NaN);

% [C/0, G/0]: same angle & thickness, different materials -> unsymmetric
pUnsym = laminate_properties_core(mats, struct( ...
    'angles_deg', [0, 0], 'thickness_mm', [0.5, 0.5], ...
    'material_ids', {{'carbon', 'glass'}}));
verifyFalse(testCase, pUnsym.is_symmetric);
verifyTrue(testCase, pUnsym.has_B_coupling);
verifyTrue(testCase, pUnsym.is_hybrid);

% [C/+45, G/-45]: different materials -> unbalanced
pUnbal = laminate_properties_core(mats, struct( ...
    'angles_deg', [45, -45], 'thickness_mm', [0.5, 0.5], ...
    'material_ids', {{'carbon', 'glass'}}));
verifyFalse(testCase, pUnbal.is_balanced);
verifyGreaterThan(testCase, abs(pUnbal.A(1, 3)), 0);

% [C/0, G/90, G/90, C/0]: symmetric-balanced, 50/50 material summary
pSym = laminate_properties_core(mats, struct( ...
    'angles_deg', [0, 90, 90, 0], 'thickness_mm', 0.25 * ones(1, 4), ...
    'material_ids', {{'carbon', 'glass', 'glass', 'carbon'}}));
verifyEqual(testCase, pSym.classification, 'symmetric-balanced');
verifyEqual(testCase, [pSym.material_summary.share_pct], [50, 50], 'AbsTol', 1e-12);

% Deterministic colours: same mat+angle match, different mat at 0 deg differ
c = stack_ply_colors({'carbon', 'carbon', 'glass', 'carbon'}, [135, -45, 0, 0]);
verifyEqual(testCase, c(1, :), c(2, :));
verifyNotEqual(testCase, c(3, :), c(4, :));

% Reject unknown material id and duplicate library ids
verifyError(testCase, @() abd_hybrid_core(mats, struct( ...
    'angles_deg', 0, 'thickness_mm', 0.5, 'material_ids', {{'unknown'}})), ...
    'CLTPlus:InvalidLayup');
dupMats = [mats(1), mats(1)];
verifyError(testCase, @() abd_hybrid_core(dupMats, struct( ...
    'angles_deg', 0, 'thickness_mm', 0.5)), ...
    'CLTPlus:InvalidMaterial');
end

function testHybridPlyStressAndWeakGlassGoverns(testCase)
% Two-material cross-ply [C/0, G/90, G/90, C/0], membrane load Nx = 100 N/mm
mats(1) = struct('id', 'carbon', 'name', 'Carbon/Epoxy', ...
    'E11', 145e3, 'E22', 7e3, 'G12', 3.5e3, 'v12', 0.34, ...
    'Xt', 1500, 'Xc', 1000, 'Yt', 180, 'Yc', 240, 'S', 150, ...
    'rho_tonne_per_mm3', NaN);
mats(2) = struct('id', 'glass', 'name', 'Glass/Epoxy', ...
    'E11', 45e3, 'E22', 12e3, 'G12', 5e3, 'v12', 0.28, ...
    'Xt', 120, 'Xc', 600, 'Yt', 20, 'Yc', 120, 'S', 60, ...
    'rho_tonne_per_mm3', NaN);
layup = struct( ...
    'angles_deg', [0, 90, 90, 0], ...
    'thickness_mm', 0.25 * ones(1, 4), ...
    'material_ids', {{'carbon', 'glass', 'glass', 'carbon'}});
loads = struct('N', [100; 0; 0], 'M', zeros(3, 1));

stress = ply_stress_core(mats, layup, loads);
verifyTrue(testCase, stress.is_hybrid);
verifyEqual(testCase, stress.kappa0_per_mm, zeros(3, 1), 'AbsTol', 1e-12);
[a_inv, ~, ~, ~] = abd_inv(stress.A, stress.B, stress.D);
eps0Exact = a_inv * loads.N;
verifyEqual(testCase, stress.epsilon0, eps0Exact, 'AbsTol', 1e-12 * max(1, norm(eps0Exact)));

% Verify per-ply constitutive identity Q_k * eps_local = sigma_local
for s = 1:numel(stress.ply_index)
    ply = stress.ply_index(s);
    expLocal = stress.Q_per_ply(:, :, ply) * stress.local_strain_engineering(s, :).';
    verifyEqual(testCase, stress.local_stress_MPa(s, :).', expLocal, ...
        'AbsTol', 1e-10 * max(1, norm(expLocal)));
end

% Strength-driven failure: symmetric [C/0, G/0, G/0, C/0] where Glass carries lower stress yet fails first
layupPar = struct( ...
    'angles_deg', [0, 0, 0, 0], ...
    'thickness_mm', 0.25 * ones(1, 4), ...
    'material_ids', {{'carbon', 'glass', 'glass', 'carbon'}});
resFail = PlyStressFailureModule().run( ...
    mats(1), layupPar, struct('N', [200; 0; 0], 'M', zeros(3, 1)), ...
    struct('criterion', 'maximum_stress', 'materials', mats));
sC = resFail.stress.local_stress_MPa(1, 1);
sG = resFail.stress.local_stress_MPa(3, 1);
verifyGreaterThan(testCase, sC, 2 * sG);
verifyEqual(testCase, resFail.critical.material_id, 'glass');
verifyEqual(testCase, resFail.critical.material_name, 'Glass/Epoxy');
verifyEqual(testCase, resFail.critical.failure_index, sG / mats(2).Xt, 'AbsTol', 1e-10);
verifySubstring(testCase, resFail.summary_text, 'Glass/Epoxy');

% Unknown material_id rejected by ply_stress_core and lekhnitskii_core
badLayup = layup;
badLayup.material_ids{2} = 'missing';
verifyError(testCase, @() ply_stress_core(mats, badLayup, loads), ...
    'CLTPlus:InvalidLayup');
verifyError(testCase, @() lekhnitskii_core(mats, badLayup, loads, ...
    struct('radius_mm', 10, 'load_source', 'custom', 'remote_stress_MPa', [100; 0; 0])), ...
    'CLTPlus:InvalidLayup');
end

function testHybridLekhnitskiiMatchesEffectiveModuliAndEdgeFpf(testCase)
mats(1) = struct('id', 'carbon', 'name', 'Carbon/Epoxy', ...
    'E11', 145e3, 'E22', 7e3, 'G12', 3.5e3, 'v12', 0.34, ...
    'Xt', 1500, 'Xc', 1000, 'Yt', 180, 'Yc', 240, 'S', 150, ...
    'rho_tonne_per_mm3', NaN);
mats(2) = struct('id', 'glass', 'name', 'Glass/Epoxy', ...
    'E11', 45e3, 'E22', 12e3, 'G12', 5e3, 'v12', 0.28, ...
    'Xt', 100, 'Xc', 600, 'Yt', 20, 'Yc', 120, 'S', 60, ...
    'rho_tonne_per_mm3', NaN);
layup = struct( ...
    'angles_deg', [0, 90, 90, 0], ...
    'thickness_mm', 0.25 * ones(1, 4), ...
    'material_ids', {{'carbon', 'glass', 'glass', 'carbon'}});
loads = struct('N', [100; 0; 0], 'M', zeros(3, 1));
inputs = struct('radius_mm', 10, 'load_source', 'shared', 'n_theta', 360);

props = laminate_properties_core(mats, layup);
lekh = lekhnitskii_core(mats, layup, loads, inputs);

verifyTrue(testCase, lekh.is_hybrid);
verifyEqual(testCase, lekh.effective.Ex_MPa, props.membrane.Ex_MPa, 'RelTol', 1e-12);
verifyEqual(testCase, lekh.effective.Ey_MPa, props.membrane.Ey_MPa, 'RelTol', 1e-12);
verifyEqual(testCase, lekh.effective.Gxy_MPa, props.membrane.Gxy_MPa, 'RelTol', 1e-12);
verifyEqual(testCase, lekh.effective.nuxy, props.membrane.nuxy, 'AbsTol', 1e-12);
verifyTrue(testCase, any(contains(lekh.notes, 'Hybrid laminate')));

% Weak glass ply governs hole-edge FPF max-strain MoS
ms = lekh.max_strain;
verifyEqual(testCase, ms.critical_material_id, 'glass');
verifyEqual(testCase, ms.critical_material_name, 'Glass/Epoxy');
verifyEqual(testCase, ms.margin_of_safety, ms.reserve_factor - 1, 'AbsTol', 1e-12);

% Independent cross-check with untouched failure_criteria_core using Glass strengths
it = find(lekh.theta_deg == ms.critical_theta_deg, 1);
ply = ms.critical_ply;
R_mat = reuter_matrix();
M_ply = transformation_matrix_plane_stress(layup.angles_deg(ply));
el = (R_mat * M_ply / R_mat) * lekh.strain_global(it, :).';
hybrid = abd_hybrid_core(mats, layup);
sl = hybrid.Q_per_ply(:, :, ply) * el;
crit = failure_criteria_core( ...
    struct('local_stress_MPa', sl.', 'local_strain_engineering', el.'), mats(2));
verifyEqual(testCase, ms.failure_index, crit.maximum_strain.failure_index, 'AbsTol', 1e-12);
verifyEqual(testCase, ms.reserve_factor, crit.maximum_strain.reserve_factor, 'AbsTol', 1e-12);
end

function verifyAnalyticalInvariants(testCase, A, B, D, totalThickness, relTol, isQuasiIsotropic)
% Independent laminate symmetry/balance checks, not derived from golden values.
scaleA = max(1, norm(A, 'fro'));
scaleB = max(1, scaleA * totalThickness);
scaleD = max(1, norm(D, 'fro'));
verifyLessThanOrEqual(testCase, norm(B, 'fro'), relTol * scaleB);
verifyLessThanOrEqual(testCase, norm(A - A.', 'fro'), relTol * scaleA);
verifyLessThanOrEqual(testCase, norm(D - D.', 'fro'), relTol * scaleD);
verifyLessThanOrEqual(testCase, abs(A(1, 3)), relTol * scaleA);
verifyLessThanOrEqual(testCase, abs(A(2, 3)), relTol * scaleA);

if isQuasiIsotropic
    verifyLessThanOrEqual(testCase, abs(A(1, 1) - A(2, 2)), relTol * scaleA);
    verifyLessThanOrEqual(testCase, ...
        abs(A(3, 3) - (A(1, 1) - A(1, 2)) / 2), relTol * scaleA);
end
end

function verifyLegacyMicromechanics(testCase, inputs, method, actual)
% Captured current-output baseline from the untouched legacy calculator.
micro.fiber = struct( ...
    'rho', inputs.fiber.rho_tonne_per_mm3, ...
    'El', inputs.fiber.El_MPa, ...
    'Et', inputs.fiber.Et_MPa, ...
    'G', inputs.fiber.G_MPa, ...
    'nu', inputs.fiber.nu_dimensionless, ...
    'Vf', inputs.Vf_fraction);
micro.resin = struct( ...
    'rho', inputs.resin.rho_tonne_per_mm3, ...
    'E', inputs.resin.E_MPa, ...
    'G', inputs.resin.E_MPa / ...
        (2 * (1 + inputs.resin.nu_dimensionless)), ...
    'nu', inputs.resin.nu_dimensionless);
micro.ht = struct('xi', inputs.xi_dimensionless);
[rho, E11, E22, G12, v12] = micro_mech_cal(micro, method);
expected = [rho, E11, E22, G12, v12];
actualValues = [ ...
    actual.rho_tonne_per_mm3, actual.E11_MPa, actual.E22_MPa, ...
    actual.G12_MPa, actual.v12_dimensionless];
tolerance = 1e-12 .* max(abs(expected), 1e-12);
verifyLessThanOrEqual(testCase, abs(actualValues - expected), tolerance);
end

function verifyMicromechanicsEndpoint(testCase, actual, expected)
actualValues = [ ...
    actual.rho_tonne_per_mm3, actual.E11_MPa, actual.E22_MPa, ...
    actual.G12_MPa, actual.v12_dimensionless];
tolerance = 1e-12 .* max(abs(expected), 1e-12);
verifyLessThanOrEqual(testCase, abs(actualValues - expected), tolerance);
end

function verifyMicromechanicsInputRejected(testCase, inputs)
verifyError(testCase, @() micromechanics_core(inputs), ...
    'CLTPlus:InvalidMicromechanicsInput');
end

function material = makeMaterial(theta, id)
material.lam2.mprop.E11 = 145e3;
material.lam2.mprop.E22 = 7e3;
material.lam2.mprop.G12 = 3.5e3;
material.lam2.mprop.v12 = 0.34;
material.lam2.mprop.Xt = 1500;
material.lam2.mprop.Xc = 1000;
material.lam2.mprop.Yt = 180;
material.lam2.mprop.Yc = 240;
material.lam2.mprop.S = 150;
material.lam2.ply.t = 0.125 * ones(size(theta));
material.lam2.ply.theta = theta;
material.lam2.id = id;
material.lam2.load.N = [-200; 200; -20];
material.lam2.load.m = [0; 0; 0];
material.lam2.load.e0 = [0; 0; 0];
material.lam2.load.k0 = [0; 0; 0];
end
