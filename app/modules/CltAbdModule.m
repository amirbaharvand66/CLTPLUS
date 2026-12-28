classdef CltAbdModule
    properties (SetAccess = private)
        id = 'clt-abd'
        title = 'Classical Laminate Theory: ABD'
    end

    methods
        function buildInputs(~, parent, state, getStateFcn, stateChangedFcn)
            delete(parent.Children);
            layout = uigridlayout(parent, [3, 1]);
            layout.RowHeight = {20, 230, '1x'};
            layout.Padding = [8, 8, 8, 8];

            uilabel(layout, 'Text', 'Material properties and strengths');
            materialGrid = uigridlayout(layout, [9, 2]);
            materialGrid.ColumnWidth = {'1x', '1x'};
            materialGrid.RowHeight = repmat({22}, 1, 9);
            materialGrid.Padding = [0, 0, 0, 0];
            materialFields = { ...
                'E11_MPa', 'E11 (MPa)'; ...
                'E22_MPa', 'E22 (MPa)'; ...
                'G12_MPa', 'G12 (MPa)'; ...
                'v12', 'v12 (-)'; ...
                'Xt_MPa', 'Xt (MPa)'; ...
                'Xc_MPa', 'Xc (MPa)'; ...
                'Yt_MPa', 'Yt (MPa)'; ...
                'Yc_MPa', 'Yc (MPa)'; ...
                'S_MPa', 'S (MPa)'};
            for k = 1:size(materialFields, 1)
                field = materialFields{k, 1};
                uilabel(materialGrid, 'Text', materialFields{k, 2});
                uieditfield(materialGrid, 'numeric', ...
                    'Value', state.material.(field), ...
                    'ValueChangedFcn', @(source, ~)onMaterialChanged( ...
                        source, field, getStateFcn, stateChangedFcn));
            end

            uilabel(layout, 'Text', 'Ply stack: angle (deg), thickness (mm)');
            plyData = [state.layup.angles_deg(:), state.layup.thickness_mm(:)];
            uitable(layout, ...
                'Data', plyData, ...
                'ColumnName', {'Angle (deg)', 'Thickness (mm)'}, ...
                'ColumnEditable', [true, true], ...
                'CellEditCallback', @(source, ~)onPlyStackChanged( ...
                    source, getStateFcn, stateChangedFcn));
        end

        function results = run(~, state, inputs)
            if nargin < 3 || isempty(inputs)
                inputs = struct();
            end
            if ~isstruct(inputs)
                error('CLTPLUS:InvalidInputs', 'Module inputs must be supplied as a struct.');
            end
            if isfield(inputs, 'material')
                state.material = inputs.material;
            end
            if isfield(inputs, 'layup')
                state.layup = inputs.layup;
            end
            AppState.validate(state);

            [A, B, D, Q, z, v21] = abd( ...
                state.layup.thickness_mm, state.layup.angles_deg, ...
                state.material.E11_MPa, state.material.E22_MPa, ...
                state.material.G12_MPa, state.material.v12);

            results = struct();
            results.A = A; % Extensional stiffness (N/mm).
            results.B = B; % Extension-bending coupling stiffness (N).
            results.D = D; % Bending stiffness (N*mm).
            results.Q_MPa = Q; % Reduced ply stiffness (MPa).
            results.Qbar_MPa = transformedStiffness(Q, state.layup.angles_deg); % Per-ply transformed Q (MPa).
            results.z_mm = z; % Ply interface coordinates (mm).
            results.v21 = v21; % Reciprocal in-plane Poisson ratio (dimensionless).
            results.warnings = layupWarnings(state.layup, A, B);
        end

        function buildResults(~, parent, results, state)
            delete(parent.Children);
            layout = uigridlayout(parent, [2, 2]);
            layout.RowHeight = {'1x', '1x'};
            layout.ColumnWidth = {'1x', '1x'};
            layout.Padding = [6, 6, 6, 6];
            addMatrix(layout, 'A (N/mm)', results.A, 1, 1);
            addMatrix(layout, 'B (N)', results.B, 1, 2);
            addMatrix(layout, 'D (N·mm)', results.D, 2, 1);

            stackPanel = uipanel(layout, 'Title', 'Laminate stack');
            stackLayout = uigridlayout(stackPanel, [1, 1]);
            stackLayout.Padding = [4, 4, 4, 4];
            stackAxes = uiaxes(stackLayout);
            hold(stackAxes, 'on');
            angles = state.layup.angles_deg;
            z = results.z_mm;
            colors = lines(max(1, numel(angles)));
            for k = 1:numel(angles)
                patch(stackAxes, [0, 1, 1, 0], ...
                    [z(k), z(k), z(k + 1), z(k + 1)], colors(k, :), ...
                    'EdgeColor', [0.2, 0.2, 0.2]);
                text(stackAxes, 0.5, (z(k) + z(k + 1)) / 2, ...
                    sprintf('%g°', angles(k)), ...
                    'HorizontalAlignment', 'center', 'VerticalAlignment', 'middle');
            end
            xlim(stackAxes, [0, 1]);
            ylim(stackAxes, [z(1), z(end)]);
            xlabel(stackAxes, 'Ply width (schematic)');
            ylabel(stackAxes, 'z (mm)');
            hold(stackAxes, 'off');
        end

        function details = theory(~, state, results)
            if nargin < 3 || isempty(results)
                results = struct();
            end
            details = struct();
            details.equations = { ...
                'Q11 = E11/(1 - v12*v21),  Q22 = E22/(1 - v12*v21)', ...
                'Q12 = v12*E22/(1 - v12*v21),  Q66 = G12', ...
                'Qbar_k = M_k^{-1} Q R M_k R^{-1}', ...
                'A = sum_k Qbar_k (z_{k+1} - z_k)', ...
                'B = 1/2 sum_k Qbar_k (z_{k+1}^2 - z_k^2)', ...
                'D = 1/3 sum_k Qbar_k (z_{k+1}^3 - z_k^3)'};
            details.assumptions = { ...
                'Kirchhoff-Love thin-laminate kinematics', ...
                'Plane stress in each orthotropic lamina', ...
                'Perfect bonding between plies'};
            if isfield(results, 'Q_MPa') && isfield(results, 'Qbar_MPa') && ...
                    isfield(results, 'z_mm')
                details.intermediate = struct( ...
                    'Q_MPa', results.Q_MPa, ...
                    'Qbar_MPa', results.Qbar_MPa, ...
                    'z_mm', results.z_mm);
            else
                [~, ~, ~, Q, z] = abd( ...
                    state.layup.thickness_mm, state.layup.angles_deg, ...
                    state.material.E11_MPa, state.material.E22_MPa, ...
                    state.material.G12_MPa, state.material.v12);
                details.intermediate = struct( ...
                    'Q_MPa', Q, ...
                    'Qbar_MPa', transformedStiffness(Q, state.layup.angles_deg), ...
                    'z_mm', z);
            end
        end
    end
end

function onMaterialChanged(source, field, getStateFcn, stateChangedFcn)
state = getStateFcn();
candidate = state;
candidate.material.(field) = source.Value;
[accepted, currentState] = stateChangedFcn(candidate);
if ~accepted
    source.Value = currentState.material.(field);
end
end

function onPlyStackChanged(source, getStateFcn, stateChangedFcn)
state = getStateFcn();
data = source.Data;
candidate = state;
if isnumeric(data) && ismatrix(data) && size(data, 2) == 2
    candidate.layup.angles_deg = data(:, 1).';
    candidate.layup.thickness_mm = data(:, 2).';
else
    [accepted, currentState] = stateChangedFcn(candidate);
    if ~accepted
        source.Data = [currentState.layup.angles_deg(:), currentState.layup.thickness_mm(:)];
    end
    return
end
[accepted, currentState] = stateChangedFcn(candidate);
if ~accepted
    source.Data = [currentState.layup.angles_deg(:), currentState.layup.thickness_mm(:)];
end
end

function addMatrix(parent, titleText, values, row, column)
panel = uipanel(parent, 'Title', titleText);
panel.Layout.Row = row;
panel.Layout.Column = column;
content = uigridlayout(panel, [1, 1]);
content.Padding = [4, 4, 4, 4];
table = uitable(content, ...
    'Data', values, ...
    'RowName', {'1', '2', '3'}, ...
    'ColumnName', {'1', '2', '3'});
table.ColumnEditable = false;
end

function Qbar = transformedStiffness(Q, angles)
R = reuter_matrix();
Qbar = zeros(3, 3, numel(angles));
for k = 1:numel(angles)
    M = transformation_matrix_plane_stress(angles(k));
    Qbar(:, :, k) = M \ Q * R * M / R;
end
end

function warnings = layupWarnings(layup, A, B)
warnings = {};
totalThickness = sum(layup.thickness_mm);
scaleB = max(1, norm(A, 'fro') * totalThickness);
if norm(B, 'fro') > 1e-10 * scaleB
    warnings{end + 1} = 'B matrix is non-negligible; extension-bending coupling is present.';
end
if ~isSymmetric(layup)
    warnings{end + 1} = 'Layup is unsymmetric through the thickness.';
end
if ~isBalanced(layup.angles_deg)
    warnings{end + 1} = 'Layup is unbalanced; off-axis plies do not occur in matching +/- pairs.';
end
end

function result = isSymmetric(layup)
angles = layup.angles_deg;
thickness = layup.thickness_mm;
result = numel(angles) == numel(thickness);
if ~result
    return
end
angleDifference = mod(angles - fliplr(angles) + 90, 180) - 90;
result = all(abs(angleDifference) <= 1e-8) && ...
    all(abs(thickness - fliplr(thickness)) <= 1e-10);
end

function result = isBalanced(angles)
normalized = mod(angles + 90, 180) - 90;
result = true;
for k = 1:numel(normalized)
    angle = normalized(k);
    if abs(angle) <= 1e-8 || abs(abs(angle) - 90) <= 1e-8
        continue
    end
    positiveCount = sum(abs(normalized - angle) <= 1e-8);
    negativeCount = sum(abs(normalized + angle) <= 1e-8);
    if positiveCount ~= negativeCount
        result = false;
        return
    end
end
end
