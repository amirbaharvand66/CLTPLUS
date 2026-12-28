function tests = test_cltplus_golden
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

function testMaximumStressBaselines(testCase)
% Failure indices/safety factors are captured current outputs, not validated
% references. Material and load inputs come from lam_prop/lamina_prop.m.
% Units: E and strengths are MPa; ply thickness is mm; load resultants N are N/mm.
layups = {[0, 90, 90, 0], [0, 45, -45, 90, 90, -45, 45, 0]};
expectedPerPly = {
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

for k = 1:numel(layups)
    material = makeMaterial(layups{k}, k);
    laminate = clt(material, 'load', 'nm', 'global', 'off', 'local', 'off', ...
        'failure', 'mstrs', 'report', 'off', 'save_output', 'off');
    actual = cell2mat(laminate.rpt.failure(2:end, 5:6));
    expected = repelem(expectedPerPly{k}, 2, 1);
    verifyEqual(testCase, actual, expected, 'AbsTol', 1e-10);
    verifyEqual(testCase, cell2mat(laminate.rpt.failure(2:end, 4)), ...
        zeros(size(actual, 1), 1));
end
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
