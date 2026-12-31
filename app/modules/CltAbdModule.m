classdef CltAbdModule
    methods
        function value = id(~)
            value = 'clt-abd';
        end

        function value = title(~)
            value = 'CLT / ABD';
        end

        function controls = buildInputs(~, parent, state, runCallback)
            if isfield(state, 'materials') && ~isempty(state.materials)
                library = state.materials;
            else
                m = state.material;
                m.id = 'mat1';
                m.name = 'Material 1';
                m.rho_tonne_per_mm3 = NaN;
                library = m;
            end
            activeIdx = 1;
            nextMatNum = numel(library) + 1;

            layout = uigridlayout(parent, [16, 2]);
            layout.RowHeight = [{22, 24, 24, 24}, repmat({22}, 1, 9), {'1x', 28, 32}];
            layout.ColumnWidth = {104, '1x'};
            layout.Padding = [6, 6, 6, 6];
            layout.RowSpacing = 2;
            layout.ColumnSpacing = 3;

            header = uilabel(layout, 'Text', 'Material library', 'FontWeight', 'bold');
            header.Layout.Row = 1;
            header.Layout.Column = [1, 2];

            selLabel = uilabel(layout, 'Text', 'Active mat.');
            selLabel.Layout.Row = 2;
            selLabel.Layout.Column = 1;
            controls.materialSelector = uidropdown(layout, ...
                'Items', {library.name}, ...
                'ItemsData', {library.id}, ...
                'Value', library(activeIdx).id);
            controls.materialSelector.Layout.Row = 2;
            controls.materialSelector.Layout.Column = 2;

            nameLabel = uilabel(layout, 'Text', 'Name');
            nameLabel.Layout.Row = 3;
            nameLabel.Layout.Column = 1;
            controls.materialName = uieditfield(layout, 'text', ...
                'Value', library(activeIdx).name);
            controls.materialName.Layout.Row = 3;
            controls.materialName.Layout.Column = 2;

            matButtons = uigridlayout(layout, [1, 2]);
            matButtons.Layout.Row = 4;
            matButtons.Layout.Column = [1, 2];
            matButtons.ColumnWidth = {'1x', '1x'};
            matButtons.Padding = [0, 0, 0, 0];
            addMatBtn = uibutton(matButtons, 'Text', 'Add mat.', ...
                'ButtonPushedFcn', @addMaterial);
            removeMatBtn = uibutton(matButtons, 'Text', 'Del mat.', ...
                'ButtonPushedFcn', @removeMaterial);
            addMatBtn.Layout.Column = 1;
            removeMatBtn.Layout.Column = 2;

            fieldNames = {'E11', 'E22', 'G12', 'v12', 'Xt', 'Xc', 'Yt', 'Yc', 'S'};
            fieldUnits = {'MPa', 'MPa', 'MPa', '-', ...
                'MPa', 'MPa', 'MPa', 'MPa', 'MPa'};
            controls.materialFields = struct();
            for k = 1:numel(fieldNames)
                row = k + 4;
                label = uilabel(layout, ...
                    'Text', [fieldNames{k}, ' (', fieldUnits{k}, ')']);
                label.Layout.Row = row;
                label.Layout.Column = 1;
                if strcmp(fieldNames{k}, 'E11')
                    field = uieditfield(layout, 'numeric', ...
                        'Value', library(activeIdx).(fieldNames{k}), ...
                        'ValueDisplayFormat', '%.15g');
                else
                    field = uieditfield(layout, 'numeric', ...
                        'Value', library(activeIdx).(fieldNames{k}));
                end
                field.Layout.Row = row;
                field.Layout.Column = 2;
                controls.materialFields.(fieldNames{k}) = field;
            end

            nPlies = numel(state.layup.angles_deg);
            if isfield(state.layup, 'material_ids') && numel(state.layup.material_ids) == nPlies
                plyMatIds = reshape(cellstr(state.layup.material_ids), nPlies, 1);
            else
                plyMatIds = repmat({library(1).id}, nPlies, 1);
            end
            plyData = cell(nPlies, 4);
            for p = 1:nPlies
                plyData{p, 1} = p;
                plyData{p, 2} = state.layup.angles_deg(p);
                plyData{p, 3} = state.layup.thickness_mm(p);
                plyData{p, 4} = plyMatIds{p};
            end
            controls.plyTable = uitable(layout, ...
                'Data', plyData, ...
                'ColumnName', {'Ply', sprintf('Ang\n(deg)'), ...
                    sprintf('t\n(mm)'), 'Mat'}, ...
                'ColumnWidth', {'1x', '2x', '2x', '2x'}, ...
                'RowName', [], ...
                'ColumnEditable', [false, true, true, true], ...
                'ColumnFormat', {'numeric', 'numeric', 'numeric', {library.id}});
            controls.plyTable.Layout.Row = 14;
            controls.plyTable.Layout.Column = [1, 2];

            plyButtons = uigridlayout(layout, [1, 2]);
            plyButtons.Layout.Row = 15;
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
            runButton.Layout.Row = 16;
            runButton.Layout.Column = [1, 2];

            controls.materialSelector.UserData = struct( ...
                'library', library, 'activeIdx', activeIdx);
            selectedRows = [];
            controls.plyTable.CellSelectionCallback = @selectRows;
            controls.materialSelector.ValueChangedFcn = @switchMaterial;
            controls.materialName.ValueChangedFcn = @renameMaterial;
            for k = 1:numel(fieldNames)
                controls.materialFields.(fieldNames{k}).ValueChangedFcn = @(~, ~) saveActive();
            end

            function saveActive()
                store = controls.materialSelector.UserData;
                idx = store.activeIdx;
                newName = strtrim(char(controls.materialName.Value));
                if ~isempty(newName)
                    store.library(idx).name = newName;
                end
                for f = 1:numel(fieldNames)
                    fn = fieldNames{f};
                    store.library(idx).(fn) = controls.materialFields.(fn).Value;
                end
                controls.materialSelector.UserData = store;
                controls.materialSelector.Items = {store.library.name};
            end

            function loadActive(idx)
                store = controls.materialSelector.UserData;
                store.activeIdx = idx;
                controls.materialSelector.UserData = store;
                entry = store.library(idx);
                controls.materialSelector.Items = {store.library.name};
                controls.materialSelector.ItemsData = {store.library.id};
                controls.materialSelector.Value = entry.id;
                controls.materialName.Value = entry.name;
                for f = 1:numel(fieldNames)
                    fn = fieldNames{f};
                    controls.materialFields.(fn).Value = entry.(fn);
                end
                controls.plyTable.ColumnFormat = { ...
                    'numeric', 'numeric', 'numeric', {store.library.id}};
            end

            function switchMaterial(source, ~)
                saveActive();
                store = controls.materialSelector.UserData;
                newIdx = find(strcmp({store.library.id}, char(source.Value)), 1);
                if ~isempty(newIdx)
                    loadActive(newIdx);
                end
            end

            function renameMaterial(~, ~)
                saveActive();
            end

            function addMaterial(~, ~)
                saveActive();
                store = controls.materialSelector.UserData;
                while any(strcmp({store.library.id}, sprintf('mat%d', nextMatNum)))
                    nextMatNum = nextMatNum + 1;
                end
                newEntry = store.library(store.activeIdx);
                newEntry.id = sprintf('mat%d', nextMatNum);
                newEntry.name = sprintf('Material %d', nextMatNum);
                newEntry.rho_tonne_per_mm3 = NaN;
                nextMatNum = nextMatNum + 1;
                store.library(end + 1) = newEntry;
                controls.materialSelector.UserData = store;
                loadActive(numel(store.library));
            end

            function removeMaterial(~, ~)
                store = controls.materialSelector.UserData;
                if numel(store.library) <= 1
                    uialert(ancestor(parent, 'figure'), ...
                        'At least one material must remain in the library.', ...
                        'Cannot remove material');
                    return
                end
                delId = store.library(store.activeIdx).id;
                data = controls.plyTable.Data;
                if ~isempty(data)
                    usedIdx = find(strcmp(cellstr(data(:, 4)), delId));
                    if ~isempty(usedIdx)
                        uialert(ancestor(parent, 'figure'), ...
                            sprintf('Material %s is still assigned to plies [%s].', ...
                                delId, num2str(usedIdx(:).')), ...
                            'Material in use');
                        return
                    end
                end
                store.library(store.activeIdx) = [];
                newIdx = min(store.activeIdx, numel(store.library));
                controls.materialSelector.UserData = store;
                loadActive(newIdx);
            end

            function selectRows(~, event)
                if isempty(event.Indices)
                    selectedRows = [];
                else
                    selectedRows = unique(event.Indices(:, 1));
                end
            end

            function addPly(~, ~)
                data = controls.plyTable.Data;
                store = controls.materialSelector.UserData;
                curId = store.library(store.activeIdx).id;
                if isempty(data)
                    data = cell(0, 4);
                elseif isnumeric(data)
                    data = num2cell(data);
                end
                nextRow = size(data, 1) + 1;
                data(nextRow, :) = {nextRow, 0, 0.125, curId};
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
                    for r = 1:size(data, 1)
                        data{r, 1} = r;
                    end
                else
                    data = cell(0, 4);
                end
                controls.plyTable.Data = data;
                selectedRows = [];
            end
        end

        function inputs = readInputs(~, controls)
            store = controls.materialSelector.UserData;
            library = store.library;
            idx = store.activeIdx;
            newName = strtrim(char(controls.materialName.Value));
            if ~isempty(newName)
                library(idx).name = newName;
            end
            names = fieldnames(controls.materialFields);
            for k = 1:numel(names)
                fn = names{k};
                library(idx).(fn) = controls.materialFields.(fn).Value;
            end
            store.library = library;
            controls.materialSelector.UserData = store;
            controls.materialSelector.Items = {library.name};

            inputs.materials = library;
            inputs.material = struct( ...
                'E11', library(1).E11, 'E22', library(1).E22, ...
                'G12', library(1).G12, 'v12', library(1).v12, ...
                'Xt', library(1).Xt, 'Xc', library(1).Xc, ...
                'Yt', library(1).Yt, 'Yc', library(1).Yc, 'S', library(1).S);

            data = controls.plyTable.Data;
            if isnumeric(data)
                data = num2cell(data);
            end
            if ~iscell(data) || size(data, 2) ~= 4
                error('CLTPlus:InvalidPlyTable', ...
                    'Ply table must contain ply, angle (deg), thickness (mm), and material columns.');
            end
            nRows = size(data, 1);
            angles = nan(1, nRows);
            thicknesses = nan(1, nRows);
            matIds = cell(1, nRows);
            for row = 1:nRows
                angles(row) = parseNumericCell(data{row, 2});
                thicknesses(row) = parseNumericCell(data{row, 3});
                matIds{row} = strtrim(char(string(data{row, 4})));
            end
            inputs.layup.angles_deg = angles;
            inputs.layup.thickness_mm = thicknesses;
            inputs.layup.material_ids = matIds;
        end

        function results = run(~, material, layup, loads, inputs)
            if ~isstruct(material) || ~isstruct(layup) || ~isstruct(loads) || ~isstruct(inputs)
                error('CLTPlus:InvalidState', ...
                    'Material, layup, loads, and inputs must be structs.');
            end
            if isfield(inputs, 'materials') && ~isempty(inputs.materials)
                results = laminate_properties_core(inputs.materials, layup);
            else
                results = laminate_properties_core(material, layup);
            end
        end

        function view = buildResults(~, parent, results)
            delete(parent.Children);
            layout = uigridlayout(parent, [4, 2]);
            layout.RowHeight = {'1x', '1x', 175, 96};
            layout.ColumnWidth = {'1x', '1x'};
            layout.Padding = [6, 6, 6, 6];
            layout.RowSpacing = 5;
            layout.ColumnSpacing = 5;

            makeMatrixPanel(layout, 'A (N/mm)', results.A, 1, 1);
            makeMatrixPanel(layout, 'B (N)', results.B, 1, 2);
            makeMatrixPanel(layout, 'D (N·mm)', results.D, 2, 1);
            makeStackPanel(layout, results, 2, 2);

            view.moduliTable = makeModuliPanel(layout, results, 3, 1);
            view.orientationTable = makeOrientationPanel(layout, results, 3, 2);

            warningPanel = uipanel(layout, 'Title', 'Classification, warnings & 10% rule');
            warningPanel.Layout.Row = 4;
            warningPanel.Layout.Column = [1, 2];
            warningGrid = uigridlayout(warningPanel, [1, 1]);
            warningGrid.Padding = [4, 4, 4, 4];
            classLine = ['Classification: ', results.classification];
            if isfield(results, 'is_hybrid') && results.is_hybrid
                msParts = cell(1, numel(results.material_summary));
                for k = 1:numel(results.material_summary)
                    ms = results.material_summary(k);
                    msParts{k} = sprintf('%s %.4g mm (%.1f%%)', ...
                        ms.name, ms.thickness_mm, ms.share_pct);
                end
                classLine = [classLine, '  |  Materials: ', strjoin(msParts, ', ')];
            end
            lines = {classLine};
            if isempty(results.warnings)
                lines{end + 1} = 'No symmetry, balance, or stiffness-coupling warnings.';
            else
                lines = [lines, results.warnings];
            end
            if isfield(results, 'ten_percent_notes') && ~isempty(results.ten_percent_notes)
                lines = [lines, results.ten_percent_notes];
            else
                lines{end + 1} = '10% rule guideline (not a failure criterion): all four standard bins >= 10%.';
            end
            view.warnings = uilabel(warningGrid, ...
                'Text', strjoin(lines, newline), ...
                'WordWrap', 'on');
        end

        function theoryData = theory(~, results)
            if ~isstruct(results) || ~isscalar(results) || ~isfield(results, 'Q')
                theoryData.equations = { ...
                    'Run CLT / ABD to show equations and intermediate values.'};
                theoryData.assumptions = { ...
                    'Kirchhoff-Love kinematics; plane stress; MPa / mm units.'};
                theoryData.intermediate = struct();
                return
            end
            theoryData.equations = { ...
                'A = sum_k Qbar_k * (z_k - z_(k-1))  [per-ply Q_k via abd_hybrid_core]', ...
                'B = 1/2 * sum_k Qbar_k * (z_k^2 - z_(k-1)^2)', ...
                'D = 1/3 * sum_k Qbar_k * (z_k^3 - z_(k-1)^3)', ...
                'Membrane moduli (M = 0): Ex = 1/(h*a11), Ey = 1/(h*a22), Gxy = 1/(h*a33), nuxy = -a12/a11, nuyx = -a12/a22', ...
                'Bending moduli (N = 0, B = 0): Exb = 12/(h^3*d11), Eyb = 12/(h^3*d22), Gxyb = 12/(h^3*d33), nuxyb = -d12/d11, nuyxb = -d12/d22', ...
                'Orientation summary (mod 180 deg, thickness-weighted): pct_bin = 100 * sum(t_bin) / h (sums to 100%)'};
            theoryData.assumptions = { ...
                'Kirchhoff-Love kinematics (normal remains straight and normal)', ...
                'Plane stress in each orthotropic lamina; perfect bonding between plies', ...
                'Symmetry and balance checks are material-aware (same material_id required to mirror or balance)', ...
                'Membrane moduli are exact for N with M = 0; if B ~= 0, curvature develops under membrane load and bending moduli include coupling', ...
                '10% rule check is a design guideline (warn-only), NOT a failure criterion', ...
                'Legacy deviation (moduli/lam_moduli.m): legacy omits minus signs on bending Poisson ratios and skips bending for symmetric-only laminates; corrected here (nuxyb = -d12/d11, nuyxb = -d12/d22)', ...
                'Legacy deviation (moduli/lam_type.m): legacy misclassifies 2-ply [+theta,-theta] as symmetric-balanced and ignores magnitude/thickness matching; replaced here', ...
                'Legacy deviation (design_measures/ten_percent_rule.m): legacy divides by 2*length(t) (max 50%), counts plies, skips mod-180, and pops msgbox; corrected here'};
            o = results.orientation;
            if isempty(o.bins_below_10pct)
                belowText = 'none';
            else
                belowText = strjoin(o.bins_below_10pct, ', ');
            end
            orientSummary = struct( ...
                'deg_0_pct', o.deg_0_pct, ...
                'deg_p45_pct', o.deg_p45_pct, ...
                'deg_m45_pct', o.deg_m45_pct, ...
                'deg_90_pct', o.deg_90_pct, ...
                'other_pct', o.other_pct, ...
                'total_pct', o.total_pct, ...
                'bins_below_10pct', belowText);
            theoryData.intermediate = struct( ...
                'Q', results.Q, ...
                'Qbar', results.Qbar, ...
                'z_mm', results.z_mm, ...
                'classification', results.classification, ...
                'is_hybrid', results.is_hybrid, ...
                'membrane', results.membrane, ...
                'bending', results.bending, ...
                'orientation', orientSummary);
        end
    end
end

function value = parseNumericCell(cellValue)
if isnumeric(cellValue) && isscalar(cellValue)
    value = double(cellValue);
elseif ischar(cellValue) || (isstring(cellValue) && isscalar(cellValue))
    value = str2double(cellValue);
else
    value = NaN;
end
end

function tableHandle = makeModuliPanel(parent, results, row, column)
if results.has_B_coupling
    titleText = 'Effective moduli (B ~= 0: coupled)';
else
    titleText = 'Effective moduli (membrane & bending)';
end
panel = uipanel(parent, 'Title', titleText);
panel.Layout.Row = row;
panel.Layout.Column = column;
grid = uigridlayout(panel, [1, 1]);
grid.Padding = [3, 3, 3, 3];
m = results.membrane;
b = results.bending;
data = { ...
    'Ex',   sprintf('%.6g', m.Ex_MPa),   sprintf('%.6g', b.Exb_MPa),   'MPa'; ...
    'Ey',   sprintf('%.6g', m.Ey_MPa),   sprintf('%.6g', b.Eyb_MPa),   'MPa'; ...
    'Gxy',  sprintf('%.6g', m.Gxy_MPa),  sprintf('%.6g', b.Gxyb_MPa),  'MPa'; ...
    'nuxy', sprintf('%.5g', m.nuxy),     sprintf('%.5g', b.nuxyb),     '-'; ...
    'nuyx', sprintf('%.5g', m.nuyx),     sprintf('%.5g', b.nuyxb),     '-'};
colNames = {'Property', 'Membrane', 'Bending', 'Unit'};
tableHandle = uitable(grid, ...
    'Data', data, ...
    'ColumnName', colNames, ...
    'ColumnWidth', {'2x', '3x', '3x', '2x'}, ...
    'RowName', [], ...
    'ColumnFormat', repmat({'char'}, 1, 4), ...
    'ColumnEditable', false, ...
    'FontSize', 9);
end

function tableHandle = makeOrientationPanel(parent, results, row, column)
panel = uipanel(parent, 'Title', 'Ply orientation summary (mod 180 deg)');
panel.Layout.Row = row;
panel.Layout.Column = column;
grid = uigridlayout(panel, [1, 1]);
grid.Padding = [3, 3, 3, 3];
o = results.orientation;
data = { ...
    '0 deg',   sprintf('%.4g', o.thickness_0_mm),     sprintf('%.2f', o.deg_0_pct); ...
    '+45 deg', sprintf('%.4g', o.thickness_p45_mm),   sprintf('%.2f', o.deg_p45_pct); ...
    '-45 deg', sprintf('%.4g', o.thickness_m45_mm),   sprintf('%.2f', o.deg_m45_pct); ...
    '90 deg',  sprintf('%.4g', o.thickness_90_mm),    sprintf('%.2f', o.deg_90_pct); ...
    'Other',   sprintf('%.4g', o.thickness_other_mm), sprintf('%.2f', o.other_pct); ...
    'Total',   sprintf('%.4g', results.total_thickness_mm), sprintf('%.2f', o.total_pct)};
colNames = {'Bin', sprintf('Thickness\n(mm)'), sprintf('Share\n(%%)')};
tableHandle = uitable(grid, ...
    'Data', data, ...
    'ColumnName', colNames, ...
    'ColumnWidth', {'2x', '3x', '2x'}, ...
    'RowName', [], ...
    'ColumnFormat', repmat({'char'}, 1, 3), ...
    'ColumnEditable', false, ...
    'FontSize', 9);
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
if isfield(results, 'ply_material_id') && ~isempty(results.ply_material_id)
    materialKeys = results.ply_material_id;
    materialNames = results.ply_material_name;
else
    materialKeys = repmat({'single-material'}, 1, numel(results.angles_deg));
    materialNames = materialKeys;
end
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
                '%s / %g deg', materialNames{ply}, displayAngle);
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
