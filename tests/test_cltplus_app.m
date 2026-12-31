function tests = test_cltplus_app
tests = functiontests(localfunctions);
end

function setupOnce(testCase)
testCase.TestData.originalPath = path;
repoRoot = fileparts(fileparts(mfilename('fullpath')));
addpath( ...
    fullfile(repoRoot, 'app'), ...
    fullfile(repoRoot, 'app', 'core'), ...
    fullfile(repoRoot, 'app', 'modules'), ...
    fullfile(repoRoot, 'micro_mech_prop'), ...
    fullfile(repoRoot, 'abd'));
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

function testRegistryOrdersMicromechanicsBeforeAbdAndFailure(testCase)
registry = ModuleRegistry();
micromechanicsIndex = find(strcmp({registry.id}, 'micromechanics'), 1);
verifyEqual(testCase, registry(micromechanicsIndex).courseOrder, 1);
verifyTrue(testCase, isa( ...
    registry(micromechanicsIndex).constructor(), 'MicromechanicsModule'));

abdIndex = find(strcmp({registry.id}, 'clt-abd'), 1);
verifyTrue(testCase, ~isempty(abdIndex));
verifyEqual(testCase, registry(abdIndex).title, 'CLT / ABD');
verifyEqual(testCase, registry(abdIndex).courseOrder, 2);
verifyTrue(testCase, isa(registry(abdIndex).constructor(), 'CltAbdModule'));

failureIndex = find(strcmp({registry.id}, 'ply-stress-failure'), 1);
verifyFalse(testCase, isempty(failureIndex));
verifyEqual(testCase, registry(failureIndex).courseOrder, 3);
verifyTrue(testCase, isa( ...
    registry(failureIndex).constructor(), 'PlyStressFailureModule'));

lekhIndex = find(strcmp({registry.id}, 'lekhnitskii'), 1);
verifyFalse(testCase, isempty(lekhIndex));
verifyEqual(testCase, registry(lekhIndex).title, 'Hole stress (Lekhnitskii)');
verifyEqual(testCase, registry(lekhIndex).courseOrder, 4);
verifyTrue(testCase, isa( ...
    registry(lekhIndex).constructor(), 'LekhnitskiiModule'));

orderedRegistry = registry(sort([registry.courseOrder]));
verifyEqual(testCase, {orderedRegistry.id}, ...
    {'micromechanics', 'clt-abd', 'ply-stress-failure', 'lekhnitskii'});
end

function testDefaultStateIsValid(testCase)
state = AppState();
verifyEqual(testCase, state.material.E11, 145e3);
verifyEqual(testCase, state.material.E22, 7e3);
verifyEqual(testCase, state.material.G12, 3.5e3);
verifyEqual(testCase, state.material.v12, 0.34);
verifyEqual(testCase, state.material.Xt, 1500);
verifyEqual(testCase, state.material.Xc, 1000);
verifyEqual(testCase, state.material.Yt, 180);
verifyEqual(testCase, state.material.Yc, 240);
verifyEqual(testCase, state.material.S, 150);
verifyEqual(testCase, state.layup.angles_deg, [0, 45, -45, 90, 90, -45, 45, 0]);
verifyEqual(testCase, state.layup.thickness_mm, 0.125 * ones(1, 8));
verifyEqual(testCase, state.loads.N, [-200; 200; -20]);
verifyEqual(testCase, state.loads.M, zeros(3, 1));
verifyEqual(testCase, ...
    state.moduleInputs.micromechanics.fiber.rho_tonne_per_mm3, 1.79e-9);
verifyEqual(testCase, state.moduleInputs.micromechanics.resin.E_MPa, 4300);

module = CltAbdModule();
results = module.run(state.material, state.layup, state.loads, struct());
verifySize(testCase, results.A, [3, 3]);
verifyEmpty(testCase, results.warnings);
end

function testMicromechanicsRendersComparisonCurvesAndTheory(testCase)
app = CLTPlusApp('Visible', 'off');
cleanup = onCleanup(@() app.close());
verifyTrue(testCase, isa(app.ActiveModule, 'MicromechanicsModule'));
windowY = app.Figure.Position(2);
app.Figure.Position = [-10000, windowY, 1280, 800];
app.Figure.Visible = 'on';
drawnow;

verifyTrue(testCase, isfield(app.Results, 'ROM'));
verifyFalse(testCase, contains(lower(app.StatusLine.Text), 'error'));
tables = findall(app.ResultsPanel, 'Type', 'uitable');
verifyEqual(testCase, numel(tables), 1);
verifyEqual(testCase, size(tables(1).Data), [5, 3]);
verifyEqual(testCase, tables(1).Data{1, 1}, 'rho (g/cm3)');
verifyEqual(testCase, tables(1).Data{2, 1}, 'E11 (MPa)');
verifyEqual(testCase, tables(1).ColumnName, ...
    {'Property (unit)'; 'ROM'; 'Halpin-Tsai'});
verifyEqual(testCase, tables(1).ColumnWidth, {'2x', '1x', '2x'});
tablePosition = getpixelposition(tables(1), true);
resultsPosition = getpixelposition(app.ResultsPanel, true);
verifyGreaterThanOrEqual(testCase, tablePosition(3), resultsPosition(3) - 20);
styleConfigurations = tables(1).StyleConfigurations;
selectedStyle = find(strcmp(cellstr(styleConfigurations.Target), 'column'), 1);
verifyNotEmpty(testCase, selectedStyle);
verifyEqual(testCase, styleConfigurations.TargetIndex{selectedStyle}, 2);

axesHandles = findall(app.ResultsPanel, 'Type', 'axes');
verifyEqual(testCase, numel(axesHandles), 2);
for k = 1:numel(axesHandles)
    verifyEqual(testCase, axesHandles(k).XLabel.String, 'Vf (%)');
    lines = findall(axesHandles(k), 'Type', 'line');
    verifyGreaterThanOrEqual(testCase, numel(lines), 4);
    markers = {lines.Marker};
    verifyTrue(testCase, any(strcmp(markers, 'o')));
end

verifyEqual(testCase, app.InputControls.resinDerivedG.Editable, ...
    matlab.lang.OnOffSwitchState.off);
verifyEqual(testCase, app.InputControls.resinDerivedG.Value, ...
    4300 / (2 * (1 + 0.35)), 'AbsTol', 1e-10);
app.InputControls.resinFields.E_MPa.Value = 5000;
callback = app.InputControls.resinFields.E_MPa.ValueChangedFcn;
callback(app.InputControls.resinFields.E_MPa, []);
verifyEqual(testCase, app.InputControls.resinDerivedG.Value, ...
    5000 / (2 * (1 + 0.35)), 'AbsTol', 1e-10);

app.InputControls.method.Value = 'HT';
app.run();
tables = findall(app.ResultsPanel, 'Type', 'uitable');
styleConfigurations = tables(1).StyleConfigurations;
selectedStyle = find(strcmp(cellstr(styleConfigurations.Target), 'column'), 1);
verifyEqual(testCase, styleConfigurations.TargetIndex{selectedStyle}, 3);
verifyFalse(testCase, contains(lower(app.StatusLine.Text), 'error'));

app.TheoryToggle.Value = true;
callback = app.TheoryToggle.ValueChangedFcn;
callback(app.TheoryToggle, []);
theoryText = strjoin(string(app.TheoryText.Value(:)), newline);
verifyTrue(testCase, contains(theoryText, 'same legacy xi'));
verifyTrue(testCase, contains(theoryText, 'At Vf=0'));
verifyTrue(testCase, contains(theoryText, 'zero'));
verifyTrue(testCase, contains(theoryText, 'Xt/Xc/Yt/Yc/S are not predicted'));

inputPosition = getpixelposition(app.InputsPanel, true);
verifyEqual(testCase, inputPosition(3), 220, 'AbsTol', 2);
end

function testMicromechanicsApplyUsesCurrentInputsOnce(testCase)
app = CLTPlusApp('Visible', 'off');
cleanup = onCleanup(@() app.close());
selectModule(app, 'micromechanics');
originalState = app.State;

app.InputControls.VfPercent.Value = 50;
app.InputControls.method.Value = 'HT';
applyButton = app.InputControls.applyButton;
callback = applyButton.ButtonPushedFcn;
callback(applyButton, []);

appliedMaterial = app.State.material;
verifyEqual(testCase, app.Results.Vf_fraction, 0.5);
verifyEqual(testCase, appliedMaterial.E11, app.Results.selected.E11_MPa, ...
    'AbsTol', 1e-10);
verifyEqual(testCase, appliedMaterial.E22, app.Results.selected.E22_MPa, ...
    'AbsTol', 1e-10);
verifyEqual(testCase, appliedMaterial.G12, app.Results.selected.G12_MPa, ...
    'AbsTol', 1e-10);
verifyEqual(testCase, appliedMaterial.v12, ...
    app.Results.selected.v12_dimensionless, ...
    'AbsTol', 1e-12);
verifyEqual(testCase, appliedMaterial.Xt, originalState.material.Xt);
verifyEqual(testCase, appliedMaterial.Xc, originalState.material.Xc);
verifyEqual(testCase, appliedMaterial.Yt, originalState.material.Yt);
verifyEqual(testCase, appliedMaterial.Yc, originalState.material.Yc);
verifyEqual(testCase, appliedMaterial.S, originalState.material.S);
verifyEqual(testCase, app.State.layup, originalState.layup);
verifyEqual(testCase, app.State.loads, originalState.loads);
verifyEqual(testCase, ...
    app.State.moduleInputs.micromechanics.Vf_fraction, 0.5);
verifySubstring(testCase, app.SharedSummary.Text, ...
    sprintf('E11 %.15g MPa', appliedMaterial.E11));

app.InputControls.VfPercent.Value = 40;
app.run();
verifyEqual(testCase, app.Results.Vf_fraction, 0.4);
verifyEqual(testCase, app.State.material, appliedMaterial);
verifyEqual(testCase, ...
    app.State.moduleInputs.micromechanics.Vf_fraction, 0.4);
selectModule(app, 'clt-abd');
selectModule(app, 'micromechanics');
verifyEqual(testCase, app.State.material, appliedMaterial);
verifyEqual(testCase, app.InputControls.VfPercent.Value, 40);
end

function testMicromechanicsInvalidApplyDoesNotCommitOrRemainArmed(testCase)
app = CLTPlusApp('Visible', 'off');
cleanup = onCleanup(@() app.close());
previousState = app.State;
app.InputControls.VfPercent.Value = 101;
applyButton = app.InputControls.applyButton;
callback = applyButton.ButtonPushedFcn;
callback(applyButton, []);
verifyEqual(testCase, app.State, previousState);
verifySubstring(testCase, app.StatusLine.Text, 'between 0 and 1');

app.InputControls.VfPercent.Value = 55;
app.run();
verifyEqual(testCase, app.State.material, previousState.material);
verifyEqual(testCase, app.State.layup, previousState.layup);
verifyEqual(testCase, app.State.loads, previousState.loads);
verifyEqual(testCase, ...
    app.State.moduleInputs.micromechanics.Vf_fraction, 0.55);
verifyFalse(testCase, contains(lower(app.StatusLine.Text), 'error'));
end

function testRunMatchesPhase0GoldenLayups(testCase)
% Captured current-output baselines from tests/test_cltplus_golden.m.
% These are not independently validated physical references.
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
state = AppState();
module = CltAbdModule();
baselineRelTol = 1e-10;
for k = 1:numel(layups)
    layup = struct( ...
        'angles_deg', layups{k}, ...
        'thickness_mm', 0.125 * ones(size(layups{k})));
    results = module.run(state.material, layup, state.loads, struct());
    verifyEqual(testCase, results.A, expected(k).A, ...
        'AbsTol', baselineRelTol * max(1, norm(expected(k).A, 'fro')));
    verifyEqual(testCase, results.B, expected(k).B, 'AbsTol', 1e-12);
    verifyEqual(testCase, results.D, expected(k).D, ...
        'AbsTol', baselineRelTol * max(1, norm(expected(k).D, 'fro')));
end
end

function testLayupAndCouplingWarnings(testCase)
state = AppState();
layup = struct( ...
    'angles_deg', [0, 45, -45], ...
    'thickness_mm', [0.125, 0.125, 0.0625]);
module = CltAbdModule();
results = module.run(state.material, layup, state.loads, struct());
verifyTrue(testCase, any(contains(results.warnings, 'unsymmetric')));
verifyTrue(testCase, any(contains(results.warnings, 'unbalanced')));
verifyTrue(testCase, any(contains(results.warnings, 'B coupling')));
end

function testModulo180AnglesForLayupWarnings(testCase)
state = AppState();
module = CltAbdModule();
equivalentLayup = struct( ...
    'angles_deg', [0, 45, 135, 180], ...
    'thickness_mm', 0.125 * ones(1, 4));
normalizedLayup = struct( ...
    'angles_deg', [0, 45, -45, 0], ...
    'thickness_mm', 0.125 * ones(1, 4));
equivalent = module.run(state.material, equivalentLayup, state.loads, struct());
normalized = module.run(state.material, normalizedLayup, state.loads, struct());

verifyFalse(testCase, any(contains(equivalent.warnings, 'unbalanced')));
verifyEqual(testCase, equivalent.angles_deg, equivalentLayup.angles_deg);
verifyEqual(testCase, equivalent.A, normalized.A, ...
    'AbsTol', 1e-10 * max(1, norm(normalized.A, 'fro')));
verifyEqual(testCase, equivalent.B, normalized.B, ...
    'AbsTol', 1e-10 * max(1, norm(normalized.B, 'fro')));
verifyEqual(testCase, equivalent.D, normalized.D, ...
    'AbsTol', 1e-10 * max(1, norm(normalized.D, 'fro')));
end

function testAppRunsInvisibleAndCloses(testCase)
app = CLTPlusApp('Visible', 'off');
cleanup = onCleanup(@() app.close());
selectModule(app, 'clt-abd');
verifyEqual(testCase, app.Figure.Visible, matlab.lang.OnOffSwitchState.off);
verifyEqual(testCase, app.RootGrid.RowHeight{3}, 0);
verifyTrue(testCase, isfield(app.Results, 'A'));
verifySubstring(testCase, app.SharedSummary.Text, 'E11 145000 MPa');
verifyEqual(testCase, app.InputControls.plyTable.ColumnName, { ...
    'Ply'; sprintf('Ang\n(deg)'); sprintf('t\n(mm)'); 'Mat'});
verifyEqual(testCase, app.InputControls.plyTable.ColumnWidth, ...
    {'1x', '2x', '2x', '2x'});
verifyEmpty(testCase, app.InputControls.plyTable.RowName);
verifyEqual(testCase, app.InputControls.plyTable.ColumnEditable, ...
    [false, true, true, true]);
verifyEqual(testCase, app.InputControls.plyTable.ColumnFormat, ...
    {'numeric', 'numeric', 'numeric', {'mat1'}});
plyButtons = findall(app.InputsPanel, 'Type', 'uibutton');
verifyTrue(testCase, any(strcmp({plyButtons.Text}, 'Add ply')));
verifyTrue(testCase, any(strcmp({plyButtons.Text}, 'Remove ply')));
verifyEqual(testCase, app.InputControls.materialFields.E11.ValueDisplayFormat, ...
    '%.15g');
legends = findall(app.ResultsPanel, 'Type', 'legend');
verifyGreaterThan(testCase, numel(legends), 0);
legendLabels = string(legends(1).String);
verifyFalse(testCase, any(contains(legendLabels, 'single-material')));
verifyTrue(testCase, any(legendLabels == '0 deg'));
app.TheoryToggle.Value = true;
callback = app.TheoryToggle.ValueChangedFcn;
callback(app.TheoryToggle, []);
results = app.run();
verifyTrue(testCase, isfield(results, 'A'));
verifySize(testCase, results.A, [3, 3]);
verifyFalse(testCase, contains(lower(app.StatusLine.Text), 'error'));
verifyGreaterThan(testCase, numel(app.ResultsPanel.Children), 0);
theoryText = strjoin(string(app.TheoryText.Value(:)), newline);
verifyTrue(testCase, contains(theoryText, 'A = sum_k Qbar_k'));
verifyTrue(testCase, contains(theoryText, 'Q (MPa):'));
verifyTrue(testCase, isvalid(app.Figure));
app.close();
verifyFalse(testCase, isvalid(app.Figure));
end

function testPlyFailureModuleRunsAndSelectorUsesCachedResults(testCase)
app = CLTPlusApp('Visible', 'off');
cleanup = onCleanup(@() app.close());
selectModule(app, 'clt-abd');
windowY = app.Figure.Position(2);
% R2022a computes uigridlayout child bounds after a render; keep it offscreen.
app.Figure.Position = [-10000, windowY, 1280, 800];
app.Figure.Visible = 'on';
app.Figure.Position = [-10000, windowY, 1279, 799];
drawnow;
app.Figure.Position = [-10000, windowY, 1280, 800];
drawnow;
committed = app.State;

app.InputControls.materialFields.E11.Value = 50000;
app.Navigation.Value = 'ply-stress-failure';
callback = app.Navigation.ValueChangedFcn;
callback(app.Navigation, []);

verifyTrue(testCase, isa(app.ActiveModule, 'PlyStressFailureModule'));
verifyEqual(testCase, app.State, committed);
verifyEqual(testCase, app.Results.stress.N_N_per_mm, committed.loads.N);
verifyEqual(testCase, app.InputControls.criterion.Value, 'compare-all');
verifyFalse(testCase, contains(lower(app.StatusLine.Text), 'error'));
verifyEqual(testCase, app.Results.critical.criterion, 'tsai_hill');
verifyTrue(testCase, any(app.Results.critical.ply == [1, 8]));
verifyEqual(testCase, app.Results.critical.reserve_factor, ...
    1.3681882565181169, 'AbsTol', 1e-10);
verifyEqual(testCase, app.Results.critical.margin_of_safety, ...
    app.Results.critical.reserve_factor - 1, 'AbsTol', 1e-12);
verifyTrue(testCase, isfield(app.Results, 'criterion_summary'));
verifySubstring(testCase, app.Results.summary_text, 'MoS = RF - 1 =');
verifySubstring(testCase, app.Results.summary_text, 'Critical MoS per criterion');
verifyLessThan(testCase, app.Results.critical.failure_index, 1);
verifySubstring(testCase, app.Results.summary_text, ...
    'selected by minimum reserve factor');
verifySubstring(testCase, app.Results.summary_text, ...
    'governing mode: interactive criterion (no single mode)');

app.Figure.Position = [-10000, windowY, 1279, 799];
drawnow;
app.Figure.Position = [-10000, windowY, 1280, 800];
drawnow;
tables = findall(app.ResultsPanel, 'Type', 'uitable');
verifyEqual(testCase, numel(tables), 1);
verifyEqual(testCase, tables(1).ColumnName(1:10), { ...
    'Ply'; sprintf('Angle\n(deg)'); 'Surface'; sprintf('z\n(mm)'); ...
    sprintf('σ1\n(MPa)'); sprintf('σ2\n(MPa)'); ...
    sprintf('τ12\n(MPa)'); sprintf('ε1\n(-)'); ...
    sprintf('ε2\n(-)'); sprintf('γ12\n(-)')});
verifyEqual(testCase, tables(1).ColumnName(11:14), { ...
    sprintf('FI max\nstress (-)'); sprintf('FI max\nstrain (-)'); ...
    sprintf('FI Tsai-\nHill (-)'); sprintf('FI Hashin\n(-)')});
expectedColumnWidths = {'2x', '2x', '3x', '2x', '2x', '2x', '2x', ...
    '2x', '2x', '2x', '3x', '3x', '3x', '3x'};
verifyEqual(testCase, tables(1).ColumnWidth, expectedColumnWidths);
verifyEmpty(testCase, tables(1).RowName);
verifyEqual(testCase, tables(1).ColumnFormat, repmat({'char'}, 1, 14));
tablePosition = getpixelposition(tables(1), true);
resultsPanelPosition = getpixelposition(app.ResultsPanel, true);
verifyGreaterThanOrEqual(testCase, tablePosition(3), ...
    resultsPanelPosition(3) - 20);
styleConfigurations = tables(1).StyleConfigurations;
cellStyle = find(strcmp(cellstr(styleConfigurations.Target), 'cell'), 1);
verifyNotEmpty(testCase, cellStyle);
verifyEqual(testCase, styleConfigurations.TargetIndex{cellStyle}, ...
    [app.Results.critical.sample_index, 13]);
criticalStyle = styleConfigurations.Style(cellStyle);
verifyEqual(testCase, criticalStyle.BackgroundColor, [1, 0.88, 0.58]);
verifyEqual(testCase, criticalStyle.FontWeight, 'bold');
verifyEqual(testCase, size(tables(1).Data), [ ...
    2 * numel(committed.layup.angles_deg), 14]);
data = tables(1).Data;
verifyEqual(testCase, data{1, 1}, '1');
verifyEqual(testCase, data{1, 2}, '0.0');
verifyEqual(testCase, data{1, 4}, '-0.500');
verifyEqual(testCase, data{1, 5}, '-707.96');
verifyTrue(testCase, ~isempty(regexp(data{1, 8}, '^-?\d+\.\d{5}$', 'once')));
verifyTrue(testCase, ~isempty(regexp(data{1, 11}, '^-?\d+\.\d{4}$', 'once')));
verifyEqual(testCase, data{2, 1}, '1');
verifyEqual(testCase, data{1, 3}, 'Bottom');
verifyEqual(testCase, data{2, 3}, 'Top');
verifyLessThan(testCase, str2double(data{1, 4}), str2double(data{2, 4}));
verifyTrue(testCase, any(strcmp(app.Results.critical.surface, {'Bottom', 'Top'})));
verifySubstring(testCase, app.Results.summary_text, ...
    ['physical ', lower(app.Results.critical.surface), ' surface']);
verifySubstring(testCase, app.Results.summary_text, 'governing mode:');
verifySubstring(testCase, app.Results.summary_text, ...
    'Compare all (selected by minimum reserve factor):');

stressBeforeSelection = app.Results.stress;
app.InputControls.criterion.Value = 'maximum_stress';
selectionCallback = app.InputControls.criterion.ValueChangedFcn;
selectionCallback(app.InputControls.criterion, []);
verifyEqual(testCase, app.Results.stress, stressBeforeSelection);
verifyEqual(testCase, app.Results.selected_criterion, 'maximum_stress');
[~, expectedCriticalSample] = min( ...
    app.Results.criteria.maximum_stress.reserve_factor);
verifyEqual(testCase, app.Results.critical.sample_index, expectedCriticalSample);
verifyNotEmpty(testCase, app.Results.critical.mode);
tables = findall(app.ResultsPanel, 'Type', 'uitable');
styleConfigurations = tables(1).StyleConfigurations;
cellStyle = find(strcmp(cellstr(styleConfigurations.Target), 'cell'), 1);
verifyNotEmpty(testCase, cellStyle);
verifyEqual(testCase, styleConfigurations.TargetIndex{cellStyle}, ...
    [expectedCriticalSample, 11]);
verifyLessThan(testCase, app.Results.critical.failure_index, 1);
verifySubstring(testCase, app.Results.summary_text, 'Maximum stress');
verifySubstring(testCase, app.Results.summary_text, ...
    'selected by minimum reserve factor');
verifyFalse(testCase, contains(app.Results.summary_text, 'governing mode: none'));
verifyFalse(testCase, contains(lower(app.StatusLine.Text), 'error'));

app.TheoryToggle.Value = true;
callback = app.TheoryToggle.ValueChangedFcn;
callback(app.TheoryToggle, []);
theoryText = strjoin(string(app.TheoryText.Value(:)), newline);
verifyTrue(testCase, contains(theoryText, 'epsilon_global(z)'));
verifyTrue(testCase, contains(theoryText, 'eXt=Xt/E11'));
verifyTrue(testCase, contains(theoryText, 'epsilon0:'));
verifyTrue(testCase, contains(theoryText, 'kappa0_per_mm:'));
verifyTrue(testCase, contains(theoryText, ...
    'raw FI values are not comparable'));
app.Figure.Position = [-10000, windowY, 1600, 1000];
drawnow;
maximizedTablePosition = getpixelposition(tables(1), true);
maximizedResultsPosition = getpixelposition(app.ResultsPanel, true);
verifyGreaterThanOrEqual(testCase, maximizedTablePosition(3), ...
    maximizedResultsPosition(3) - 20);
verifyEqual(testCase, tables(1).ColumnWidth, expectedColumnWidths);
end

function testResponsiveLayoutAtMinimumAndLargerSize(testCase)
app = CLTPlusApp('Visible', 'off');
cleanup = onCleanup(@() app.close());
selectModule(app, 'clt-abd');
windowY = app.Figure.Position(2);
app.Figure.Position = [-10000, windowY, 1023, 639];
app.Figure.Visible = 'on';
drawnow;
app.Figure.Position = [-10000, windowY, 1024, 640];
drawnow;
app.TheoryToggle.Value = true;
callback = app.TheoryToggle.ValueChangedFcn;
callback(app.TheoryToggle, []);
sizes = [1024, 640; 1600, 1000];

for k = 1:size(sizes, 1)
    app.Figure.Position = [-10000, windowY, sizes(k, :)];
    result = app.run();
    app.Figure.Position = [-10000, windowY, sizes(k, :) - 1];
    drawnow;
    app.Figure.Position = [-10000, windowY, sizes(k, :)];
    drawnow;

    verifyTrue(testCase, isfield(result, 'A'));
    resultsPosition = getpixelposition(app.ResultsPanel, true);
    theoryPanelPosition = getpixelposition(app.TheoryPanel, true);
    theoryTextPosition = getpixelposition(app.TheoryText, true);
    verifyTrue(testCase, all(resultsPosition(3:4) > 0));
    verifyTrue(testCase, all(theoryPanelPosition(3:4) > 0));
    verifyTrue(testCase, all(theoryTextPosition(3:4) > 0));
    verifyEqual(testCase, app.TheoryPanel.Visible, ...
        matlab.lang.OnOffSwitchState.on);

    axesHandles = findall(app.ResultsPanel, 'Type', 'axes');
    verifyGreaterThan(testCase, numel(axesHandles), 0);
    axesPosition = getpixelposition(axesHandles(1), true);
    verifyTrue(testCase, all(axesPosition(3:4) > 0));
    warningLabels = findall(app.ResultsPanel, 'Type', 'uilabel');
    verifyGreaterThan(testCase, numel(warningLabels), 0);
    warningPosition = getpixelposition(warningLabels(1), true);
    verifyTrue(testCase, all(warningPosition(3:4) > 0));
    verifyFalse(testCase, contains(lower(app.StatusLine.Text), 'error'));
end
end

function testCompareAllUsesReserveFactorAcrossLinearAndQuadraticCriteria(testCase)
state = AppState();
module = PlyStressFailureModule();
layup = state.layup;
results = module.run(state.material, layup, state.loads, ...
    struct('criterion', 'compare-all'));

linearFI = 0.7;
quadraticFI = 0.6;
linearRF = 1 / linearFI;
quadraticRF = sqrt(1 / quadraticFI);
results.criteria.maximum_stress.failure_index(:) = linearFI;
results.criteria.maximum_stress.reserve_factor(:) = linearRF;
results.criteria.maximum_strain.reserve_factor(:) = Inf;
results.criteria.tsai_hill.failure_index(:) = quadraticFI;
results.criteria.tsai_hill.reserve_factor(:) = quadraticRF;
results.criteria.hashin_rotem.reserve_factor(:) = Inf;

verifyLessThan(testCase, quadraticFI, linearFI);
verifyLessThan(testCase, quadraticRF, linearRF);
selected = module.selectCriterion(results, 'compare-all');
verifyEqual(testCase, selected.critical.criterion, 'tsai_hill');
verifyEqual(testCase, selected.critical.failure_index, quadraticFI);
verifyEqual(testCase, selected.critical.reserve_factor, quadraticRF);
verifySubstring(testCase, selected.summary_text, ...
    'Compare all (selected by minimum reserve factor)');
end

function testFailureLoadsCommitAndTheoryFailureRetention(testCase)
app = CLTPlusApp('Visible', 'off');
cleanup = onCleanup(@() app.close());
app.Navigation.Value = 'ply-stress-failure';
callback = app.Navigation.ValueChangedFcn;
callback(app.Navigation, []);
oldState = app.State;

app.InputControls.loadFields.Nx.Value = -300;
delete(app.TheoryText);
result = app.run();
verifyTrue(testCase, isfield(result, 'stress'));
verifyEqual(testCase, app.State.loads.N(1), -300);
verifyEqual(testCase, app.State.loads.N(2:3), oldState.loads.N(2:3));
verifyEqual(testCase, app.State.material, oldState.material);
verifyEqual(testCase, app.State.layup, oldState.layup);
verifySubstring(testCase, app.StatusLine.Text, 'Theory display error:');
verifyGreaterThan(testCase, numel(app.ResultsPanel.Children), 0);

committedAfterSuccess = app.State;
app.InputControls.loadFields.Nx.Value = Inf;
result = app.run();
verifyFalse(testCase, isfield(result, 'stress'));
verifyEqual(testCase, app.State, committedAfterSuccess);
verifySubstring(testCase, app.StatusLine.Text, 'finite real N/mm');
end

function testStackColoursAreStableAndMaterialAware(testCase)
colors = stack_ply_colors( ...
    {'carbon', 'carbon', 'glass', 'carbon', 'carbon'}, ...
    [135, -45, -45, 180, 0]);
verifyEqual(testCase, colors(1, :), colors(2, :));
verifyEqual(testCase, colors(4, :), colors(5, :));
verifyNotEqual(testCase, colors(2, :), colors(3, :));

state = AppState();
defaultColors = stack_ply_colors( ...
    repmat({'single-material'}, 1, numel(state.layup.angles_deg)), ...
    state.layup.angles_deg);
normalizedAngles = mod(state.layup.angles_deg, 180);
uniqueAngles = unique(normalizedAngles);
representatives = zeros(numel(uniqueAngles), 1);
for k = 1:numel(uniqueAngles)
    representatives(k) = find(normalizedAngles == uniqueAngles(k), 1);
end
verifyEqual(testCase, size(unique(defaultColors(representatives, :), 'rows'), 1), ...
    numel(uniqueAngles));
end

function testSharedSummaryShowsTotalAndVariablePlyThickness(testCase)
app = CLTPlusApp('Visible', 'off');
cleanup = onCleanup(@() app.close());
selectModule(app, 'clt-abd');
previousState = app.State;
app.InputControls.materialFields.E11.Value = 100e3;
app.InputControls.plyTable.Data{1, 3} = 0.25;
results = app.run();

verifyTrue(testCase, isfield(results, 'A'));
verifySubstring(testCase, app.SharedSummary.Text, 'total thickness 1.125 mm');
verifySubstring(testCase, app.SharedSummary.Text, 'E11 100000 MPa');
verifySubstring(testCase, app.SharedSummary.Text, 'ply thickness [0.25 0.125');
verifyEqual(testCase, app.State.material.E11, 100e3);
verifyEqual(testCase, app.State.material.Xt, previousState.material.Xt);
verifyEqual(testCase, app.State.material.S, previousState.material.S);
verifyEqual(testCase, app.State.layup.thickness_mm(1), 0.25);
verifyEqual(testCase, app.State.layup.angles_deg, previousState.layup.angles_deg);
verifyEqual(testCase, app.State.loads, previousState.loads);
end

function testTheoryRenderFailurePreservesResults(testCase)
app = CLTPlusApp('Visible', 'off');
cleanup = onCleanup(@() app.close());
selectModule(app, 'clt-abd');
app.TheoryToggle.Value = true;
callback = app.TheoryToggle.ValueChangedFcn;
callback(app.TheoryToggle, []);
delete(app.TheoryText);

results = app.run();
verifyTrue(testCase, isfield(results, 'A'));
verifyGreaterThan(testCase, numel(app.ResultsPanel.Children), 0);
verifySubstring(testCase, app.StatusLine.Text, 'Theory display error:');
verifyFalse(testCase, contains(app.StatusLine.Text, 'Input/calculation error:'));
end

function testFailedRunDoesNotCommitEditedState(testCase)
app = CLTPlusApp('Visible', 'off');
cleanup = onCleanup(@() app.close());
selectModule(app, 'clt-abd');
previousState = app.State;
app.InputControls.materialFields.E11.Value = 100e3;
app.InputControls.plyTable.Data{1, 3} = 0;

result = app.run();
verifyFalse(testCase, isfield(result, 'A'));
verifyEqual(testCase, app.State, previousState);
verifySubstring(testCase, app.StatusLine.Text, 'positive millimetres');
end

function testInvalidLayupReturnsStatusInsteadOfEscapingCallback(testCase)
app = CLTPlusApp('Visible', 'off');
cleanup = onCleanup(@() app.close());
selectModule(app, 'clt-abd');
app.InputControls.plyTable.Data{1, 3} = 0;
result = app.run();
verifyFalse(testCase, isfield(result, 'A'));
verifySubstring(testCase, app.StatusLine.Text, 'positive millimetres');
end

function testLekhnitskiiRendersPlotsTableAndTheoryAt1280x800(testCase)
app = CLTPlusApp('Visible', 'off');
cleanup = onCleanup(@() app.close());
windowY = app.Figure.Position(2);
app.Figure.Position = [-10000, windowY, 1280, 800];
app.Figure.Visible = 'on';
drawnow;

selectModule(app, 'lekhnitskii');
verifyTrue(testCase, isa(app.ActiveModule, 'LekhnitskiiModule'));
verifyFalse(testCase, isfield(app.Results, 'warnings'));
verifyFalse(testCase, contains(lower(app.StatusLine.Text), 'error'));
verifySubstring(testCase, app.StatusLine.Text, 'Hole stress (Lekhnitskii)');
verifyFalse(testCase, contains(app.StatusLine.Text, 'ABD calculation completed'));

app.Figure.Position = [-10000, windowY, 1279, 799];
drawnow;
app.Figure.Position = [-10000, windowY, 1280, 800];
drawnow;

inputPosition = getpixelposition(app.InputsPanel, true);
verifyEqual(testCase, inputPosition(3), 220, 'AbsTol', 2);

tables = findall(app.ResultsPanel, 'Type', 'uitable');
verifyEqual(testCase, numel(tables), 1);
verifyEqual(testCase, size(tables(1).Data), [9, 5]);
verifyEqual(testCase, tables(1).ColumnWidth, {'8x', '4x', '2x', '3x', '8x'});
verifyEqual(testCase, tables(1).ColumnFormat, repmat({'char'}, 1, 5));
tablePos = getpixelposition(tables(1), true);
resultsPos = getpixelposition(app.ResultsPanel, true);
verifyGreaterThanOrEqual(testCase, tablePos(3), resultsPos(3) - 20);

axesHandles = findall(app.ResultsPanel, 'Type', 'axes');
verifyEqual(testCase, numel(axesHandles), 2);
for k = 1:numel(axesHandles)
    axPos = getpixelposition(axesHandles(k), true);
    verifyTrue(testCase, all(axPos(3:4) > 0));
    lines = findall(axesHandles(k), 'Type', 'line');
    verifyGreaterThanOrEqual(testCase, numel(lines), 2);
end

app.TheoryToggle.Value = true;
callback = app.TheoryToggle.ValueChangedFcn;
callback(app.TheoryToggle, []);
theoryText = strjoin(string(app.TheoryText.Value(:)), newline);
verifyTrue(testCase, contains(theoryText, 'solver_branch:'));
verifyTrue(testCase, contains(theoryText, 'root_separation:'));
verifyTrue(testCase, contains(theoryText, 'p_i > 0'));
verifyTrue(testCase, contains(theoryText, 'S_per_MPa:'));

% Maximized size check
app.Figure.Position = [-10000, windowY, 1600, 1000];
drawnow;
maxTablePos = getpixelposition(tables(1), true);
maxResultsPos = getpixelposition(app.ResultsPanel, true);
verifyGreaterThanOrEqual(testCase, maxTablePos(3), maxResultsPos(3) - 20);
end

function testLekhnitskiiUnsymmetricNoteShownInResults(testCase)
app = CLTPlusApp('Visible', 'off');
cleanup = onCleanup(@() app.close());
selectModule(app, 'clt-abd');
app.InputControls.plyTable.Data = {1, 0, 0.5, 'mat1'; 2, 90, 0.5, 'mat1'};
app.run();

selectModule(app, 'lekhnitskii');
verifyTrue(testCase, app.Results.is_unsymmetric_B);
notesPanels = findall(app.ResultsPanel, 'Type', 'uipanel', ...
    'Title', 'Notes & approximations');
verifyEqual(testCase, numel(notesPanels), 1);
verifyEqual(testCase, notesPanels(1).Visible, matlab.lang.OnOffSwitchState.on);
noteLabels = findall(notesPanels(1), 'Type', 'uilabel');
verifySubstring(testCase, noteLabels(1).Text, 'Membrane-only approximation');
end

function testLekhnitskiiCustomLoadsAndModuleInputsPersistence(testCase)
app = CLTPlusApp('Visible', 'off');
cleanup = onCleanup(@() app.close());
selectModule(app, 'lekhnitskii');
originalLoads = app.State.loads;
expectedShared = originalLoads.N / sum(app.State.layup.thickness_mm);
verifyEqual(testCase, app.Results.remote_stress_MPa, expectedShared, 'AbsTol', 1e-12);

% Switch to custom stress and verify shared loads stay untouched
app.InputControls.loadSource.Value = 'custom';
srcCb = app.InputControls.loadSource.ValueChangedFcn;
srcCb(app.InputControls.loadSource, []);
app.InputControls.semiA.Value = 25;
app.InputControls.remoteFields.sx.Value = 1;
app.InputControls.remoteFields.sy.Value = 0;
app.InputControls.remoteFields.txy.Value = 0;
app.InputControls.internalPressure.Value = 0.2;
app.InputControls.nTheta.Value = 180;
app.run();

verifyEqual(testCase, app.State.loads, originalLoads);
verifyEqual(testCase, app.State.moduleInputs.lekhnitskii.a_mm, 25);
verifyEqual(testCase, app.State.moduleInputs.lekhnitskii.load_source, 'custom');
verifyEqual(testCase, app.State.moduleInputs.lekhnitskii.remote_stress_MPa, [1; 0; 0]);
verifyEqual(testCase, app.State.moduleInputs.lekhnitskii.internal_pressure_MPa, 0.2);
verifyEqual(testCase, app.State.moduleInputs.lekhnitskii.n_theta, 180);

% Switch away and back; verify moduleInputs persist in controls
selectModule(app, 'clt-abd');
selectModule(app, 'lekhnitskii');
verifyEqual(testCase, app.InputControls.semiA.Value, 25);
verifyEqual(testCase, app.InputControls.loadSource.Value, 'custom');
verifyEqual(testCase, app.InputControls.remoteFields.sx.Value, 1);
verifyEqual(testCase, app.InputControls.internalPressure.Value, 0.2);
verifyEqual(testCase, app.InputControls.nTheta.Value, 180);
verifyEqual(testCase, app.State.loads, originalLoads);
end

function testLekhnitskiiInvalidInputDoesNotCommitState(testCase)
app = CLTPlusApp('Visible', 'off');
cleanup = onCleanup(@() app.close());
selectModule(app, 'lekhnitskii');
previousState = app.State;

app.InputControls.semiA.Value = 0;
result = app.run();
verifyFalse(testCase, isfield(result, 'Kt'));
verifyEqual(testCase, app.State, previousState);
verifyEmpty(testCase, app.ResultsPanel.Children);
verifySubstring(testCase, app.StatusLine.Text, 'positive scalar');
end

function testLekhnitskiiSwitchFromFailureAndDropdown(testCase)
app = CLTPlusApp('Visible', 'off');
cleanup = onCleanup(@() app.close());
windowY = app.Figure.Position(2);
app.Figure.Position = [-10000, windowY, 1280, 800];
app.Figure.Visible = 'on';
drawnow;

% Guard directly against a previous module's results struct passed to theory()
selectModule(app, 'ply-stress-failure');
failureResults = app.Results;
placeholder = LekhnitskiiModule().theory(failureResults);
verifyTrue(testCase, isfield(placeholder, 'equations'));
verifyTrue(testCase, isfield(placeholder, 'assumptions'));
verifyTrue(testCase, isfield(placeholder, 'intermediate'));
verifyEmpty(testCase, fieldnames(placeholder.intermediate));

% Switch to Lekhnitskii after running Ply stresses / Failure
selectModule(app, 'lekhnitskii');
drawnow;
verifyFalse(testCase, contains(lower(app.StatusLine.Text), 'error'));
verifyEqual(testCase, app.InputControls.loadSource.Items, {'Shared', 'Custom'});
verifyEqual(testCase, app.InputControls.loadSource.ItemsData, {'shared', 'custom'});

app.TheoryToggle.Value = true;
callback = app.TheoryToggle.ValueChangedFcn;
callback(app.TheoryToggle, []);
drawnow;
verifyFalse(testCase, contains(lower(app.StatusLine.Text), 'error'));
theoryText = strjoin(string(app.TheoryText.Value(:)), newline);
verifyTrue(testCase, contains(theoryText, 'solver_branch:'));
verifyTrue(testCase, contains(theoryText, 'Characteristic quartic:'));
end

function testLekhnitskiiEllipticalFwcPscAndInvalidWidth(testCase)
app = CLTPlusApp('Visible', 'off');
cleanup = onCleanup(@() app.close());
windowY = app.Figure.Position(2);
app.Figure.Position = [-10000, windowY, 1280, 800];
app.Figure.Visible = 'on';
drawnow;

selectModule(app, 'lekhnitskii');
app.InputControls.holeType.Value = 'elliptical';
htCb = app.InputControls.holeType.ValueChangedFcn;
htCb(app.InputControls.holeType, []);
app.InputControls.semiA.Value = 10;
app.InputControls.semiB.Value = 20;
app.InputControls.plateWidth.Value = '50';
app.InputControls.d0.Value = 2;
app.InputControls.rotation.Value = 15;
app.InputControls.loadSource.Value = 'custom';
srcCb = app.InputControls.loadSource.ValueChangedFcn;
srcCb(app.InputControls.loadSource, []);
app.InputControls.remoteFields.sx.Value = 100;
app.InputControls.remoteFields.sy.Value = 0;
app.InputControls.remoteFields.txy.Value = 0;
app.run();
drawnow;

verifyFalse(testCase, contains(lower(app.StatusLine.Text), 'error'));
verifyEqual(testCase, app.Results.hole_type, 'elliptical');
verifyTrue(testCase, app.Results.psc.active);
verifyEqual(testCase, app.Results.rotation_deg, 15);
notesPanels = findall(app.ResultsPanel, 'Type', 'uipanel', ...
    'Title', 'Notes & approximations');
verifyEqual(testCase, notesPanels(1).Visible, matlab.lang.OnOffSwitchState.on);
noteLabels = findall(notesPanels(1), 'Type', 'uilabel');
verifySubstring(testCase, noteLabels(1).Text, 'FWC not applied');
verifySubstring(testCase, noteLabels(1).Text, 'phi = 15');

tables = findall(app.ResultsPanel, 'Type', 'uitable');
verifyEqual(testCase, size(tables(1).Data), [9, 5]);
verifyEqual(testCase, tables(1).ColumnWidth, {'8x', '4x', '2x', '3x', '8x'});
tablePos = getpixelposition(tables(1), true);
resultsPos = getpixelposition(app.ResultsPanel, true);
verifyGreaterThanOrEqual(testCase, tablePos(3), resultsPos(3) - 20);

app.TheoryToggle.Value = true;
tCb = app.TheoryToggle.ValueChangedFcn;
tCb(app.TheoryToggle, []);
theoryText = strjoin(string(app.TheoryText.Value(:)), newline);
verifyTrue(testCase, contains(theoryText, 'Tan 1988'));
verifyTrue(testCase, contains(theoryText, 'psi = atan2'));

% Invalid finite width W <= 2*b rejected and commits nothing
committed = app.State;
app.InputControls.plateWidth.Value = '30';
resBad = app.run();
verifyFalse(testCase, isfield(resBad, 'Kt'));
verifyEqual(testCase, app.State, committed);
verifySubstring(testCase, app.StatusLine.Text, '2*b');

% Blank width parses as infinite plate
app.InputControls.plateWidth.Value = '';
resInf = app.run();
verifyTrue(testCase, isinf(resInf.plate_width_mm));
verifyFalse(testCase, contains(lower(app.StatusLine.Text), 'error'));
end

function testCltAbdRendersModuliOrientationAndTheoryAt1280x800(testCase)
app = CLTPlusApp('Visible', 'off');
cleanup = onCleanup(@() app.close());
windowY = app.Figure.Position(2);
app.Figure.Position = [-10000, windowY, 1280, 800];
app.Figure.Visible = 'on';
drawnow;

selectModule(app, 'clt-abd');
app.Figure.Position = [-10000, windowY, 1279, 799];
drawnow;
app.Figure.Position = [-10000, windowY, 1280, 800];
drawnow;

verifyFalse(testCase, contains(lower(app.StatusLine.Text), 'error'));
verifyEqual(testCase, app.Results.classification, 'symmetric-balanced');
verifyGreaterThan(testCase, app.Results.bending.nuxyb, 0);

tables = findall(app.ResultsPanel, 'Type', 'uitable');
verifyGreaterThanOrEqual(testCase, numel(tables), 5); % A, B, D, moduli, orientation

foundModuli = false;
foundOrientation = false;
for k = 1:numel(tables)
    cols = tables(k).ColumnName;
    if isequal(cols, {'Property'; 'Membrane'; 'Bending'; 'Unit'})
        foundModuli = true;
        verifyEqual(testCase, size(tables(k).Data), [5, 4]);
        verifyEqual(testCase, tables(k).ColumnWidth, {'2x', '3x', '3x', '2x'});
        verifyEqual(testCase, tables(k).Data{1, 1}, 'Ex');
        verifyGreaterThan(testCase, str2double(tables(k).Data{4, 3}), 0);
    elseif numel(cols) == 3 && strcmp(cols{1}, 'Bin')
        foundOrientation = true;
        verifyEqual(testCase, size(tables(k).Data), [6, 3]);
        verifyEqual(testCase, tables(k).ColumnWidth, {'2x', '3x', '2x'});
        verifyEqual(testCase, tables(k).Data{1, 3}, '25.00');
        verifyEqual(testCase, tables(k).Data{6, 3}, '100.00');
    end
end
verifyTrue(testCase, foundModuli);
verifyTrue(testCase, foundOrientation);

labels = findall(app.ResultsPanel, 'Type', 'uilabel');
allLabelText = strjoin(string({labels.Text}), newline);
verifyTrue(testCase, contains(allLabelText, 'symmetric-balanced'));
verifyTrue(testCase, contains(allLabelText, '10% rule guideline'));

app.TheoryToggle.Value = true;
cb = app.TheoryToggle.ValueChangedFcn;
cb(app.TheoryToggle, []);
theoryText = strjoin(string(app.TheoryText.Value(:)), newline);
verifyTrue(testCase, contains(theoryText, 'lam_moduli.m'));
verifyTrue(testCase, contains(theoryText, 'lam_type.m'));
verifyTrue(testCase, contains(theoryText, 'ten_percent_rule.m'));
verifyTrue(testCase, contains(theoryText, 'nuxyb = -d12/d11'));

% Maximized check
app.Figure.Position = [-10000, windowY, 1600, 1000];
drawnow;
verifyFalse(testCase, contains(lower(app.StatusLine.Text), 'error'));
end

function testTheoryRefreshesWhenSwitchingWithTheoryOpen(testCase)
app = CLTPlusApp('Visible', 'off');
cleanup = onCleanup(@() app.close());
windowY = app.Figure.Position(2);
app.Figure.Position = [-10000, windowY, 1280, 800];
app.Figure.Visible = 'on';
drawnow;

% Start on Ply stresses / Failure and tick Show theory
selectModule(app, 'ply-stress-failure');
app.TheoryToggle.Value = true;
tCb = app.TheoryToggle.ValueChangedFcn;
tCb(app.TheoryToggle, []);
drawnow;
verifyFalse(testCase, contains(lower(app.StatusLine.Text), 'error'));

% Switch Failure -> CLT / ABD with Show theory already ticked
selectModule(app, 'clt-abd');
drawnow;
verifyFalse(testCase, contains(lower(app.StatusLine.Text), 'error'));
abdTheory = strjoin(string(app.TheoryText.Value(:)), newline);
verifyFalse(testCase, contains(abdTheory, 'Run CLT / ABD to show'));
verifyFalse(testCase, contains(abdTheory, 'Run the module to show'));
verifyTrue(testCase, contains(abdTheory, 'A = sum_k Qbar_k'));
verifyTrue(testCase, contains(abdTheory, 'nuxyb = -d12/d11'));

% Switch back to Failure, then Failure -> Lekhnitskii with Show theory ticked
selectModule(app, 'ply-stress-failure');
drawnow;
selectModule(app, 'lekhnitskii');
drawnow;
verifyFalse(testCase, contains(lower(app.StatusLine.Text), 'error'));
lekhTheory = strjoin(string(app.TheoryText.Value(:)), newline);
verifyFalse(testCase, contains(lekhTheory, 'Run Hole stress (Lekhnitskii) to show'));
verifyFalse(testCase, contains(lekhTheory, 'Run the module to show'));
verifyTrue(testCase, contains(lekhTheory, 'Characteristic quartic:'));
verifyTrue(testCase, contains(lekhTheory, 'solver_branch:'));
end

function testCltAbdHybridMaterialLibraryAndLegendAt1280x800(testCase)
app = CLTPlusApp('Visible', 'off');
cleanup = onCleanup(@() app.close());
windowY = app.Figure.Position(2);
app.Figure.Position = [-10000, windowY, 1280, 800];
app.Figure.Visible = 'on';
drawnow;

selectModule(app, 'clt-abd');
addMatBtn = findall(app.InputsPanel, 'Type', 'uibutton', 'Text', 'Add mat.');
verifyEqual(testCase, numel(addMatBtn), 1);
cbAdd = addMatBtn.ButtonPushedFcn;
cbAdd(addMatBtn, []);

app.InputControls.materialName.Value = 'Glass/Epoxy';
app.InputControls.materialFields.E11.Value = 45e3;
app.InputControls.materialFields.E22.Value = 12e3;
app.InputControls.materialFields.G12.Value = 5e3;
app.InputControls.materialFields.v12.Value = 0.28;

data = app.InputControls.plyTable.Data;
data{4, 4} = 'mat2';
data{5, 4} = 'mat2';
app.InputControls.plyTable.Data = data;
app.run();
drawnow;

verifyFalse(testCase, contains(lower(app.StatusLine.Text), 'error'));
verifyEqual(testCase, numel(app.State.materials), 2);
verifyEqual(testCase, app.State.materials(2).name, 'Glass/Epoxy');
verifyTrue(testCase, app.Results.is_hybrid);
verifySubstring(testCase, app.SharedSummary.Text, '(2 materials)');
legends = findall(app.ResultsPanel, 'Type', 'legend');
legendLabels = string(legends(1).String);
verifyTrue(testCase, any(contains(legendLabels, 'Carbon/Epoxy /')));
verifyTrue(testCase, any(contains(legendLabels, 'Glass/Epoxy /')));

labels = findall(app.ResultsPanel, 'Type', 'uilabel');
allText = strjoin(string({labels.Text}), newline);
verifyTrue(testCase, contains(allText, 'Materials:'));

% Micromechanics Apply targets mat2 without touching mat1 or mat2 strengths
mat1Before = app.State.materials(1);
mat2Strengths = [app.State.materials(2).Xt, app.State.materials(2).Xc, ...
    app.State.materials(2).Yt, app.State.materials(2).Yc, app.State.materials(2).S];
selectModule(app, 'micromechanics');
verifyEqual(testCase, app.InputControls.targetMaterial.ItemsData, {'mat1', 'mat2'});
app.InputControls.targetMaterial.Value = 'mat2';
app.InputControls.VfPercent.Value = 50;
applyBtn = app.InputControls.applyButton;
cbApply = applyBtn.ButtonPushedFcn;
cbApply(applyBtn, []);

verifyEqual(testCase, app.State.materials(1), mat1Before);
verifyEqual(testCase, app.State.materials(2).E11, app.Results.selected.E11_MPa, 'AbsTol', 1e-10);
verifyTrue(testCase, isfinite(app.State.materials(2).rho_tonne_per_mm3));
verifyEqual(testCase, [app.State.materials(2).Xt, app.State.materials(2).Xc, ...
    app.State.materials(2).Yt, app.State.materials(2).Yc, app.State.materials(2).S], mat2Strengths);
end

function testHybridFailureAndLekhnitskiiAt1280x800(testCase)
app = CLTPlusApp('Visible', 'off');
cleanup = onCleanup(@() app.close());
windowY = app.Figure.Position(2);
app.Figure.Position = [-10000, windowY, 1280, 800];
app.Figure.Visible = 'on';
drawnow;

selectModule(app, 'clt-abd');
addMatBtn = findall(app.InputsPanel, 'Type', 'uibutton', 'Text', 'Add mat.');
cbAdd = addMatBtn.ButtonPushedFcn;
cbAdd(addMatBtn, []);

app.InputControls.materialName.Value = 'Glass/Epoxy';
app.InputControls.materialFields.E11.Value = 45e3;
app.InputControls.materialFields.E22.Value = 12e3;
app.InputControls.materialFields.G12.Value = 5e3;
app.InputControls.materialFields.v12.Value = 0.28;
app.InputControls.materialFields.Xt.Value = 100;
app.InputControls.materialFields.Xc.Value = 100;
app.InputControls.materialFields.Yt.Value = 20;
app.InputControls.materialFields.S.Value = 30;

data = app.InputControls.plyTable.Data;
data{1, 4} = 'mat2';
data{8, 4} = 'mat2';
app.InputControls.plyTable.Data = data;
app.run();
drawnow;

% Tick Show theory and switch to Failure
app.TheoryToggle.Value = true;
tCb = app.TheoryToggle.ValueChangedFcn;
tCb(app.TheoryToggle, []);

selectModule(app, 'ply-stress-failure');
drawnow;
verifyFalse(testCase, contains(lower(app.StatusLine.Text), 'error'));
verifyTrue(testCase, app.Results.stress.is_hybrid);
verifyEqual(testCase, app.Results.critical.material_name, 'Glass/Epoxy');
verifySubstring(testCase, app.Results.summary_text, 'Glass/Epoxy');
failTheory = strjoin(string(app.TheoryText.Value(:)), newline);
verifyTrue(testCase, contains(failTheory, 'is_hybrid: true'));

% Switch to Lekhnitskii with Show theory ticked
selectModule(app, 'lekhnitskii');
drawnow;
verifyFalse(testCase, contains(lower(app.StatusLine.Text), 'error'));
verifyTrue(testCase, app.Results.is_hybrid);
verifyEqual(testCase, app.Results.max_strain.critical_material_name, 'Glass/Epoxy');
notesPanels = findall(app.ResultsPanel, 'Type', 'uipanel', ...
    'Title', 'Notes & approximations');
verifyEqual(testCase, notesPanels(1).Visible, matlab.lang.OnOffSwitchState.on);
noteLabels = findall(notesPanels(1), 'Type', 'uilabel');
verifySubstring(testCase, noteLabels(1).Text, 'Hybrid laminate');
lekhTheory = strjoin(string(app.TheoryText.Value(:)), newline);
verifyTrue(testCase, contains(lekhTheory, 'Characteristic quartic:'));
verifyFalse(testCase, contains(lekhTheory, 'Run Hole stress (Lekhnitskii) to show'));
end

function selectModule(app, moduleId)
app.Navigation.Value = moduleId;
callback = app.Navigation.ValueChangedFcn;
callback(app.Navigation, []);
end
