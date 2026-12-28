function tests = test_cltplus_app
tests = functiontests(localfunctions);
end

function setupOnce(testCase)
testCase.TestData.originalPath = path;
repoRoot = fileparts(fileparts(mfilename('fullpath')));
addpath( ...
    fullfile(repoRoot, 'app'), ...
    fullfile(repoRoot, 'app', 'modules'), ...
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

function testRegistryReturnsAbdModule(testCase)
registry = ModuleRegistry();
index = find(strcmp({registry.id}, 'clt-abd'), 1);
verifyTrue(testCase, ~isempty(index));
descriptor = registry(index);
verifyEqual(testCase, descriptor.title, 'CLT / ABD');
verifyEqual(testCase, descriptor.courseOrder, 1);
verifyTrue(testCase, isa(descriptor.constructor(), 'CltAbdModule'));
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

module = CltAbdModule();
results = module.run(state.material, state.layup, state.loads, struct());
verifySize(testCase, results.A, [3, 3]);
verifyEmpty(testCase, results.warnings);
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
verifyEqual(testCase, app.Figure.Visible, matlab.lang.OnOffSwitchState.off);
verifyEqual(testCase, app.RootGrid.RowHeight{3}, 0);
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

function testSharedSummaryShowsTotalAndVariablePlyThickness(testCase)
app = CLTPlusApp('Visible', 'off');
cleanup = onCleanup(@() app.close());
app.InputControls.plyTable.Data(1, 3) = 0.25;
results = app.run();

verifyTrue(testCase, isfield(results, 'A'));
verifySubstring(testCase, app.SharedSummary.Text, 'total thickness 1.125 mm');
verifySubstring(testCase, app.SharedSummary.Text, 'ply thickness [0.25 0.125');
end

function testTheoryRenderFailurePreservesResults(testCase)
app = CLTPlusApp('Visible', 'off');
cleanup = onCleanup(@() app.close());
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
previousState = app.State;
app.InputControls.materialFields.E11.Value = 100e3;
app.InputControls.plyTable.Data(1, 3) = 0;

result = app.run();
verifyFalse(testCase, isfield(result, 'A'));
verifyEqual(testCase, app.State, previousState);
verifySubstring(testCase, app.StatusLine.Text, 'positive millimetres');
end

function testInvalidLayupReturnsStatusInsteadOfEscapingCallback(testCase)
app = CLTPlusApp('Visible', 'off');
cleanup = onCleanup(@() app.close());
app.InputControls.plyTable.Data(1, 3) = 0;
result = app.run();
verifyFalse(testCase, isfield(result, 'A'));
verifySubstring(testCase, app.StatusLine.Text, 'positive millimetres');
end
