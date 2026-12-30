classdef CltAbdModule
    methods
        function value = id(~)
            value = 'clt-abd';
        end

        function value = title(~)
            value = 'CLT / ABD';
        end

        function controls = buildInputs(~, parent, state, runCallback)
            layout = uigridlayout(parent, [14, 2]);
            layout.RowHeight = [{24}, repmat({26}, 1, 9), {24, '1x', 34, 34}];
            layout.ColumnWidth = {'fit', '1x'};
            layout.Padding = [8, 8, 8, 8];
            layout.RowSpacing = 4;

            header = uilabel(layout, 'Text', 'Material properties', 'FontWeight', 'bold');
            header.Layout.Row = 1;
            header.Layout.Column = [1, 2];

            fieldNames = {'E11', 'E22', 'G12', 'v12', 'Xt', 'Xc', 'Yt', 'Yc', 'S'};
            fieldUnits = {'MPa', 'MPa', 'MPa', 'dimensionless', ...
                'MPa', 'MPa', 'MPa', 'MPa', 'MPa'};
            controls.materialFields = struct();
            for k = 1:numel(fieldNames)
                row = k + 1;
                label = uilabel(layout, ...
                    'Text', [fieldNames{k}, ' (', fieldUnits{k}, ')']);
                label.Layout.Row = row;
                label.Layout.Column = 1;
                if strcmp(fieldNames{k}, 'E11')
                    field = uieditfield(layout, 'numeric', ...
                        'Value', state.material.(fieldNames{k}), ...
                        'ValueDisplayFormat', '%.15g');
                else
                    field = uieditfield(layout, 'numeric', ...
                        'Value', state.material.(fieldNames{k}));
                end
                field.Layout.Row = row;
                field.Layout.Column = 2;
                controls.materialFields.(fieldNames{k}) = field;
            end

            plyHeader = uilabel(layout, 'Text', 'Ply table', 'FontWeight', 'bold');
            plyHeader.Layout.Row = 11;
            plyHeader.Layout.Column = [1, 2];

            plyData = [(1:numel(state.layup.angles_deg)).', ...
                state.layup.angles_deg(:), state.layup.thickness_mm(:)];
            controls.plyTable = uitable(layout, ...
                'Data', plyData, ...
                'ColumnName', {'Ply', sprintf('Angle\n(deg)'), ...
                    sprintf('Thickness\n(mm)')}, ...
                'ColumnWidth', {'1x', '2x', '3x'}, ...
                'RowName', [], ...
                'ColumnEditable', [false, true, true], ...
                'ColumnFormat', {'numeric', 'numeric', 'numeric'});
            controls.plyTable.Layout.Row = 12;
            controls.plyTable.Layout.Column = [1, 2];

            plyButtons = uigridlayout(layout, [1, 2]);
            plyButtons.Layout.Row = 13;
            plyButtons.Layout.Column = [1, 2];
            plyButtons.ColumnWidth = {'1x', '1x'};
            plyButtons.Padding = [0, 0, 0, 0];
            addButton = uibutton(plyButtons, 'Text', 'Add ply', ...
                'ButtonPushedFcn', @addPly);
            removeButton = uibutton(plyButtons, 'Text', 'Remove ply', ...
                'ButtonPushedFcn', @removePly);
            addButton.Layout.Column = 1;
            removeButton.Layout.Column = 2;

            runButton = uibutton(layout, ...
                'Text', 'Run ABD', ...
                'ButtonPushedFcn', @(~, ~) runCallback());
            runButton.Layout.Row = 14;
            runButton.Layout.Column = [1, 2];

            selectedRows = [];
            controls.plyTable.CellSelectionCallback = @selectRows;

            function selectRows(~, event)
                if isempty(event.Indices)
                    selectedRows = [];
                else
                    selectedRows = unique(event.Indices(:, 1));
                end
            end

            function addPly(~, ~)
                data = controls.plyTable.Data;
                if isempty(data)
                    data = zeros(0, 3);
                end
                data(end + 1, :) = [size(data, 1) + 1, 0, 0.125];
                controls.plyTable.Data = data;
            end

            function removePly(~, ~)
                data = controls.plyTable.Data;
                if isempty(data)
                    return
                end
                if isempty(selectedRows)
                    selectedRows = size(data, 1);
                end
                selectedRows = selectedRows(selectedRows >= 1 & selectedRows <= size(data, 1));
                data(selectedRows, :) = [];
                if ~isempty(data)
                    data(:, 1) = (1:size(data, 1)).';
                else
                    data = zeros(0, 3);
                end
                controls.plyTable.Data = data;
                selectedRows = [];
            end
        end

        function inputs = readInputs(~, controls)
            inputs.material = struct();
            names = fieldnames(controls.materialFields);
            for k = 1:numel(names)
                inputs.material.(names{k}) = controls.materialFields.(names{k}).Value;
            end

            data = controls.plyTable.Data;
            if iscell(data)
                numericData = nan(size(data));
                for row = 1:size(data, 1)
                    for column = 1:size(data, 2)
                        value = data{row, column};
                        if isnumeric(value) && isscalar(value)
                            numericData(row, column) = value;
                        elseif ischar(value) || (isstring(value) && isscalar(value))
                            numericData(row, column) = str2double(value);
                        end
                    end
                end
                data = numericData;
            end
            if ~isnumeric(data) || size(data, 2) ~= 3
                error('CLTPlus:InvalidPlyTable', ...
                    'Ply table must contain ply, angle (deg), and thickness (mm) columns.');
            end
            inputs.layup.angles_deg = data(:, 2).';
            inputs.layup.thickness_mm = data(:, 3).';
        end

        function results = run(~, material, layup, loads, inputs)
            if ~isstruct(material) || ~isstruct(layup) || ~isstruct(loads) || ~isstruct(inputs)
                error('CLTPlus:InvalidState', ...
                    'Material, layup, loads, and inputs must be structs.');
            end
            materialFields = {'E11', 'E22', 'G12', 'v12', 'Xt', 'Xc', 'Yt', 'Yc', 'S'};
            for k = 1:numel(materialFields)
                name = materialFields{k};
                if ~isfield(material, name) || ~isnumeric(material.(name)) || ...
                        ~isreal(material.(name)) || ~isscalar(material.(name)) || ...
                        ~isfinite(material.(name))
                    error('CLTPlus:InvalidMaterial', ...
                        'Material field %s must be a finite real scalar.', name);
                end
            end
            positiveFields = {'E11', 'E22', 'G12', 'Xt', 'Xc', 'Yt', 'Yc', 'S'};
            for k = 1:numel(positiveFields)
                name = positiveFields{k};
                if material.(name) <= 0
                    error('CLTPlus:InvalidMaterial', ...
                        'Material field %s must be greater than zero.', name);
                end
            end
            v21 = material.E22 / material.E11 * material.v12;
            if 1 - v21 * material.v12 <= 0
                error('CLTPlus:InvalidMaterial', ...
                    'Material Poisson ratio v12 must satisfy 1 - v12*v21 > 0.');
            end

            requiredLayupFields = {'angles_deg', 'thickness_mm'};
            for k = 1:numel(requiredLayupFields)
                if ~isfield(layup, requiredLayupFields{k})
                    error('CLTPlus:InvalidLayup', ...
                        'Layup is missing field %s.', requiredLayupFields{k});
                end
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
                    'The angle and thickness vectors must have the same number of plies.');
            end

            [A, B, D, Q, z, v21] = abd( ...
                thickness, theta, material.E11, material.E22, ...
                material.G12, material.v12);
            Qbar = zeros(3, 3, numel(theta));
            for ply = 1:numel(theta)
                [plyA, ~, ~] = abd(thickness(ply), theta(ply), ...
                    material.E11, material.E22, material.G12, material.v12);
                Qbar(:, :, ply) = plyA / thickness(ply);
            end

            warnings = objWarnings(theta, thickness, A, B, 1e-10, 1e-9);
            results = struct( ...
                'A', A, 'B', B, 'D', D, ...
                'Q', Q, 'Qbar', Qbar, 'z_mm', z, 'v21', v21, ...
                'angles_deg', theta, 'thickness_mm', thickness, ...
                'warnings', {warnings});
        end

        function view = buildResults(~, parent, results)
            delete(parent.Children);
            layout = uigridlayout(parent, [3, 2]);
            layout.RowHeight = {'1x', '1x', '0.6x'};
            layout.ColumnWidth = {'1x', '1x'};
            layout.Padding = [6, 6, 6, 6];
            layout.RowSpacing = 5;
            layout.ColumnSpacing = 5;

            makeMatrixPanel(layout, 'A (N/mm)', results.A, 1, 1);
            makeMatrixPanel(layout, 'B (N)', results.B, 1, 2);
            makeMatrixPanel(layout, 'D (N·mm)', results.D, 2, 1);
            makeStackPanel(layout, results, 2, 2);

            warningPanel = uipanel(layout, 'Title', 'Warnings');
            warningPanel.Layout.Row = 3;
            warningPanel.Layout.Column = [1, 2];
            warningGrid = uigridlayout(warningPanel, [1, 1]);
            warningGrid.Padding = [4, 4, 4, 4];
            if isempty(results.warnings)
                warningText = 'No symmetry, balance, or stiffness-coupling warnings.';
            else
                warningText = strjoin(results.warnings, newline);
            end
            view.warnings = uilabel(warningGrid, ...
                'Text', warningText, ...
                'WordWrap', 'on');
        end

        function theoryData = theory(~, results)
            theoryData.equations = { ...
                'A = sum_k Qbar_k * (z_k - z_(k-1))', ...
                'B = 1/2 * sum_k Qbar_k * (z_k^2 - z_(k-1)^2)', ...
                'D = 1/3 * sum_k Qbar_k * (z_k^3 - z_(k-1)^3)'};
            theoryData.assumptions = { ...
                'Kirchhoff-Love kinematics (normal remains straight and normal)', ...
                'Plane stress in each orthotropic lamina', ...
                'Perfect bonding between plies'};
            theoryData.intermediate = struct( ...
                'Q', results.Q, ...
                'Qbar', results.Qbar, ...
                'z_mm', results.z_mm);
        end
    end
end

function warnings = objWarnings(theta, thickness, A, B, relativeTolerance, angleTolerance)
warnings = {};
normalizedTheta = mod(theta + 90, 180) - 90;
normalizedTheta(abs(normalizedTheta) <= angleTolerance) = 0;
nPlies = numel(theta);
totalThickness = sum(thickness);
isSymmetric = true;
for ply = 1:floor(nPlies / 2)
    mirror = nPlies + 1 - ply;
    angleMatch = abs(normalizedTheta(ply) - normalizedTheta(mirror)) <= angleTolerance;
    thicknessMatch = abs(thickness(ply) - thickness(mirror)) <= ...
        relativeTolerance * max(abs(thickness(ply)), abs(thickness(mirror)));
    if ~(angleMatch && thicknessMatch)
        isSymmetric = false;
        break
    end
end
if ~isSymmetric
    warnings{end + 1} = sprintf( ...
        'Layup is unsymmetric (angle tolerance %.1g deg absolute; thickness tolerance %.1g relative).', ...
        angleTolerance, relativeTolerance);
end

angleMagnitudes = unique(abs(normalizedTheta));
isBalanced = true;
for k = 1:numel(angleMagnitudes)
    magnitude = angleMagnitudes(k);
    if magnitude <= angleTolerance || abs(magnitude - 90) <= angleTolerance
        continue
    end
    positive = sum(thickness(normalizedTheta > 0 & ...
        abs(abs(normalizedTheta) - magnitude) <= angleTolerance));
    negative = sum(thickness(normalizedTheta < 0 & ...
        abs(abs(normalizedTheta) - magnitude) <= angleTolerance));
    if abs(positive - negative) > relativeTolerance * max(positive, negative)
        isBalanced = false;
        break
    end
end
if ~isBalanced
    warnings{end + 1} = sprintf( ...
        'Layup is unbalanced (positive/negative angle-pair thickness tolerance %.1g relative; angle matching tolerance %.1g deg absolute).', ...
        relativeTolerance, angleTolerance);
end

stiffnessScale = norm(A, 'fro');
if norm(B, 'fro') > relativeTolerance * stiffnessScale * totalThickness
    warnings{end + 1} = sprintf( ...
        'B coupling is non-negligible relative to A and total thickness (relative tolerance %.1g).', ...
        relativeTolerance);
end
if abs(A(1, 3)) > relativeTolerance * stiffnessScale
    warnings{end + 1} = sprintf( ...
        'A16 coupling is non-negligible relative to norm(A) (relative tolerance %.1g).', ...
        relativeTolerance);
end
if abs(A(2, 3)) > relativeTolerance * stiffnessScale
    warnings{end + 1} = sprintf( ...
        'A26 coupling is non-negligible relative to norm(A) (relative tolerance %.1g).', ...
        relativeTolerance);
end
end

function makeMatrixPanel(parent, titleText, matrix, row, column)
panel = uipanel(parent, 'Title', titleText);
panel.Layout.Row = row;
panel.Layout.Column = column;
grid = uigridlayout(panel, [1, 1]);
grid.Padding = [3, 3, 3, 3];
uitable(grid, ...
    'Data', matrix, ...
    'RowName', {'1', '2', '6'}, ...
    'ColumnName', {'1', '2', '6'}, ...
    'ColumnEditable', [false, false, false]);
end

function makeStackPanel(parent, results, row, column)
panel = uipanel(parent, 'Title', 'Laminate stack (bottom to top)');
panel.Layout.Row = row;
panel.Layout.Column = column;
grid = uigridlayout(panel, [1, 1]);
grid.Padding = [3, 3, 3, 3];
axesHandle = uiaxes(grid);
axesHandle.XTick = [];
axesHandle.YDir = 'normal';
axesHandle.Box = 'on';
axesHandle.YLabel.String = 'z (mm)';
hold(axesHandle, 'on');
materialKeys = repmat({'single-material'}, 1, numel(results.angles_deg));
colors = stack_ply_colors(materialKeys, results.angles_deg);
isHybridStack = numel(unique(materialKeys)) > 1;
maxLegendEntries = numel(results.angles_deg);
legendHandles = gobjects(maxLegendEntries, 1);
legendLabels = cell(maxLegendEntries, 1);
legendKeys = cell(maxLegendEntries, 1);
legendCount = 0;
for ply = 1:numel(results.angles_deg)
    bottom = results.z_mm(ply);
    height = results.thickness_mm(ply);
    rectangle(axesHandle, ...
        'Position', [0, bottom, 1, height], ...
        'FaceColor', colors(ply, :), ...
        'EdgeColor', [0.2, 0.2, 0.2]);
    text(axesHandle, 0.5, bottom + height / 2, ...
        sprintf('%g deg', results.angles_deg(ply)), ...
        'HorizontalAlignment', 'center', ...
        'VerticalAlignment', 'middle', ...
        'FontSize', 9);
    normalizedAngle = mod(results.angles_deg(ply), 180);
    legendKey = sprintf('%s|%.10g', materialKeys{ply}, normalizedAngle);
    if ~any(strcmp(legendKeys(1:legendCount), legendKey))
        legendCount = legendCount + 1;
        legendKeys{legendCount} = legendKey;
        legendHandles(legendCount, 1) = plot(axesHandle, NaN, NaN, 's', ...
            'MarkerFaceColor', colors(ply, :), ...
            'MarkerEdgeColor', [0.2, 0.2, 0.2], ...
            'LineStyle', 'none');
        if normalizedAngle > 90
            displayAngle = normalizedAngle - 180;
        else
            displayAngle = normalizedAngle;
        end
        if isHybridStack
            legendLabels{legendCount} = sprintf( ...
                '%s / %g deg', materialKeys{ply}, displayAngle);
        else
            legendLabels{legendCount} = sprintf('%g deg', displayAngle);
        end
    end
end
legend(axesHandle, legendHandles(1:legendCount), legendLabels(1:legendCount), ...
    'Location', 'eastoutside', 'Interpreter', 'none');
xlim(axesHandle, [0, 1]);
ylim(axesHandle, [results.z_mm(1), results.z_mm(end)]);
end
