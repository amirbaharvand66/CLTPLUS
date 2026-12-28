function tests = test_cltplus_app
tests = functiontests(localfunctions);
end

function setupOnce(testCase)
testCase.TestData.originalPath = path;
repoRoot = fileparts(fileparts(mfilename('fullpath')));
addpath(genpath(repoRoot));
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

function testRegistryAndDefaultState(testCase)
registry = ModuleRegistry();
verifyEqual(testCase, numel(registry), 1);
verifyEqual(testCase, registry(1).id, 'clt-abd');
verifyEqual(testCase, registry(1).courseOrder, 1);

state = AppState.default();
AppState.validate(state);
verifyEqual(testCase, state.layup.angles_deg, [0, 45, -45, 90, 90, -45, 45, 0]);
verifyEqual(testCase, state.layup.thickness_mm, 0.125 * ones(1, 8));
verifyEqual(testCase, state.material.E11_MPa, 145e3);
verifyEqual(testCase, state.material.E22_MPa, 7e3);
verifyEqual(testCase, state.material.G12_MPa, 3.5e3);
verifyEqual(testCase, state.material.v12, 0.34);
end

function testModuleRunMatchesPhase0GoldenMatrices(testCase)
% Captured current-output baselines from tests/test_cltplus_golden.m;
% these are not independently validated physical references.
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
state = AppState.default();
constructor = ModuleRegistry().constructor;
module = constructor();
baselineRelTol = 1e-10;
for k = 1:numel(layups)
    state.layup.angles_deg = layups{k};
    state.layup.thickness_mm = 0.125 * ones(size(layups{k}));
    actual = module.run(state, struct());
    verifyEqual(testCase, actual.A, expected(k).A, ...
        'AbsTol', baselineRelTol * max(1, norm(expected(k).A, 'fro')));
    verifyEqual(testCase, actual.B, expected(k).B, 'AbsTol', 1e-12);
    verifyEqual(testCase, actual.D, expected(k).D, ...
        'AbsTol', baselineRelTol * max(1, norm(expected(k).D, 'fro')));
end
end

function testInvisibleAppRunsAndCloses(testCase)
app = CLTPlusApp('Visible', 'off');
cleanup = onCleanup(@()app.close());
verifyTrue(testCase, isgraphics(app.UIFigure));
verifyEqual(testCase, string(app.UIFigure.Visible), "off");
verifyTrue(testCase, isfield(app.LastResults, 'A'));
verifyTrue(testCase, isfield(app.LastResults, 'B'));
verifyTrue(testCase, isfield(app.LastResults, 'D'));
verifyTrue(testCase, contains(app.StatusLabel.Text, 'Ready.'));
app.close();
verifyFalse(testCase, isgraphics(app.UIFigure));
clear cleanup
end

function testInvalidStateIsRejected(testCase)
state = AppState.default();
state.layup.thickness_mm(1) = 0;
verifyError(testCase, @()AppState.validate(state), 'CLTPLUS:InvalidLayup');
end
