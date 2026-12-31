classdef CLTPlusApp < handle
    properties (SetAccess = private)
        Figure
        State
        Registry
        ActiveModule
        InputControls
        Results
        Navigation
        SharedSummary
        StatusLine
        TheoryToggle
        TheoryPanel
        TheoryText
        RootGrid
        InputsPanel
        ResultsPanel
    end

    methods
        function obj = CLTPlusApp(varargin)
            parser = inputParser;
            addParameter(parser, 'Visible', 'on', ...
                @(value) ischar(value) || (isstring(value) && isscalar(value)));
            parse(parser, varargin{:});
            visible = validatestring(char(parser.Results.Visible), {'on', 'off'});

            obj.State = AppState();
            obj.Registry = ModuleRegistry();
            [~, order] = sort([obj.Registry.courseOrder]);
            obj.Registry = obj.Registry(order);
            obj.Results = struct();

            monitorPositions = get(groot, 'MonitorPositions');
            screen = monitorPositions(1, :);
            windowSize = min([1280, 800], screen(3:4));
            windowPosition = [ ...
                screen(1:2) + (screen(3:4) - windowSize) / 2, windowSize];
            obj.Figure = uifigure( ...
                'Name', 'CLTPLUS', ...
                'Position', windowPosition, ...
                'Resize', 'on', ...
                'Visible', visible);
            obj.RootGrid = uigridlayout(obj.Figure, [4, 1]);
            obj.RootGrid.RowHeight = {48, '1x', 0, 26};
            obj.RootGrid.ColumnWidth = {'1x'};
            obj.RootGrid.Padding = [8, 8, 8, 8];
            obj.RootGrid.RowSpacing = 6;

            obj.buildShell();
            drawnow;
            obj.selectModule(obj.Registry(1).id);
        end

        function result = run(obj)
            try
                inputs = obj.ActiveModule.readInputs(obj.InputControls);
                candidateMaterial = obj.State.material;
                candidateLayup = obj.State.layup;
                candidateLoads = obj.State.loads;
                if isfield(inputs, 'material')
                    candidateMaterial = inputs.material;
                end
                if isfield(inputs, 'layup')
                    candidateLayup = inputs.layup;
                end
                if isfield(inputs, 'loads')
                    if isfield(inputs.loads, 'N')
                        candidateLoads.N = inputs.loads.N;
                    end
                    if isfield(inputs.loads, 'M')
                        candidateLoads.M = inputs.loads.M;
                    end
                end
                candidateState = obj.State;
                if isfield(inputs, 'materials')
                    candidateState.materials = inputs.materials;
                    candidateMaterial = materialAlias(inputs.materials(1));
                elseif isfield(candidateState, 'materials')
                    inputs.materials = candidateState.materials;
                end
                candidateState.material = candidateMaterial;
                candidateState.layup = candidateLayup;
                candidateState.loads = candidateLoads;
                if isfield(inputs, 'moduleState')
                    if ~isstruct(inputs.moduleState) || ~isscalar(inputs.moduleState)
                        error('CLTPlus:InvalidModuleState', ...
                            'Module input state must be a scalar struct.');
                    end
                    if ~isfield(candidateState, 'moduleInputs')
                        candidateState.moduleInputs = struct();
                    end
                    moduleKey = matlab.lang.makeValidName( ...
                        char(obj.ActiveModule.id()));
                    candidateState.moduleInputs.(moduleKey) = inputs.moduleState;
                end
                result = obj.ActiveModule.run( ...
                    candidateMaterial, candidateLayup, candidateLoads, inputs);
                obj.ActiveModule.buildResults(obj.ResultsPanel, result);
                obj.refreshPanelLayouts(obj.ResultsPanel);
                if isfield(result, 'stateUpdates')
                    candidateState = obj.mergeStateUpdates( ...
                        candidateState, result.stateUpdates);
                    if isfield(result.stateUpdates, 'materials') && ...
                            ~isempty(candidateState.materials)
                        candidateState.material = materialAlias( ...
                            candidateState.materials(1));
                    elseif isfield(result.stateUpdates, 'material') && ...
                            isfield(candidateState, 'materials') && ...
                            ~isempty(candidateState.materials)
                        candidateState.materials(1) = patchMaterial( ...
                            candidateState.materials(1), ...
                            result.stateUpdates.material);
                    end
                end
                obj.State = candidateState;
                obj.Results = result;
                obj.updateSharedSummary();
                if isfield(result, 'warnings') && isempty(result.warnings)
                    obj.setStatus('ABD calculation completed.');
                elseif isfield(result, 'warnings')
                    obj.setStatus(strjoin(result.warnings, '  |  '));
                else
                    obj.setStatus([obj.ActiveModule.title(), ...
                        ' calculation completed.']);
                end
            catch exception
                result = struct();
                obj.Results = struct();
                delete(obj.ResultsPanel.Children);
                obj.setStatus(['Input/calculation error: ', exception.message]);
                return
            end

            try
                obj.updateTheoryText(result);
            catch exception
                obj.setStatus(['Theory display error: ', exception.message]);
            end
        end

        function close(obj)
            if ~isempty(obj.Figure) && isvalid(obj.Figure)
                delete(obj.Figure);
            end
        end
    end

    methods (Access = private)
        function buildShell(obj)
            top = uipanel(obj.RootGrid, 'BorderType', 'none');
            top.Layout.Row = 1;
            topGrid = uigridlayout(top, [1, 2]);
            topGrid.ColumnWidth = {'1x', 150};
            topGrid.Padding = [4, 2, 4, 2];
            obj.SharedSummary = uilabel(topGrid, ...
                'Text', '', ...
                'WordWrap', 'on');
            obj.SharedSummary.Layout.Column = 1;
            obj.TheoryToggle = uicheckbox(topGrid, ...
                'Text', 'Show theory', ...
                'Value', false, ...
                'ValueChangedFcn', @(~, ~) obj.toggleTheory());
            obj.TheoryToggle.Layout.Column = 2;

            main = uigridlayout(obj.RootGrid, [1, 3]);
            main.Layout.Row = 2;
            main.ColumnWidth = {150, 220, '1x'};
            main.RowHeight = {'1x'};
            main.ColumnSpacing = 8;
            main.Padding = [0, 0, 0, 0];

            navigationPanel = uipanel(main, 'Title', 'Modules');
            navigationPanel.Layout.Column = 1;
            navigationGrid = uigridlayout(navigationPanel, [1, 1]);
            navigationGrid.Padding = [4, 4, 4, 4];
            titles = {obj.Registry.title};
            ids = {obj.Registry.id};
            obj.Navigation = uilistbox(navigationGrid, ...
                'Items', titles, ...
                'ItemsData', ids, ...
                'Value', ids{1}, ...
                'ValueChangedFcn', @(source, ~) obj.selectModule(source.Value));

            obj.InputsPanel = uipanel(main, 'Title', 'Inputs');
            obj.InputsPanel.Layout.Column = 2;
            obj.ResultsPanel = uipanel(main, 'Title', 'Results');
            obj.ResultsPanel.Layout.Column = 3;

            obj.TheoryPanel = uipanel(obj.RootGrid, 'Title', 'Theory');
            obj.TheoryPanel.Layout.Row = 3;
            theoryGrid = uigridlayout(obj.TheoryPanel, [1, 1]);
            theoryGrid.Padding = [4, 4, 4, 4];
            obj.TheoryText = uitextarea(theoryGrid, ...
                'Editable', 'off', ...
                'Value', {'Select Show theory to view equations and intermediate values.'});
            obj.TheoryPanel.Visible = 'off';

            obj.StatusLine = uilabel(obj.RootGrid, ...
                'Text', 'Ready.', ...
                'WordWrap', 'on');
            obj.StatusLine.Layout.Row = 4;
            obj.updateSharedSummary();
        end

        function selectModule(obj, moduleId)
            index = find(strcmp({obj.Registry.id}, char(moduleId)), 1);
            if isempty(index)
                obj.setStatus(['Unknown module: ', char(moduleId)]);
                return
            end

            descriptor = obj.Registry(index);
            obj.Results = struct();
            obj.ActiveModule = descriptor.constructor();
            delete(obj.InputsPanel.Children);
            delete(obj.ResultsPanel.Children);
            obj.InputControls = obj.ActiveModule.buildInputs( ...
                obj.InputsPanel, obj.State, @() obj.run());
            obj.refreshPanelLayouts(obj.InputsPanel);
            if isstruct(obj.InputControls) && ...
                    isfield(obj.InputControls, 'criterion')
                obj.InputControls.criterion.ValueChangedFcn = ...
                    @(source, ~) obj.updateCriterionSelection(source.Value);
            end
            obj.run();
        end

        function updateSharedSummary(obj)
            if isempty(obj.State)
                return
            end
            angles = sprintf('%g ', obj.State.layup.angles_deg);
            angles = strtrim(angles);
            thicknesses = obj.State.layup.thickness_mm;
            if all(thicknesses == thicknesses(1))
                thicknessSummary = sprintf('%.4g mm/ply', thicknesses(1));
            else
                thicknessSummary = [mat2str(thicknesses, 4), ' mm/ply'];
            end
            material = obj.State.material;
            if isfield(obj.State, 'materials') && numel(obj.State.materials) > 1
                libraryNote = sprintf(' (%d materials)', numel(obj.State.materials));
            else
                libraryNote = '';
            end
            obj.SharedSummary.Text = sprintf( ...
                'Material%s: E11 %.15g MPa, E22 %.4g MPa, G12 %.4g MPa, v12 %.4g  |  Layup bottom-to-top: [%s] deg; total thickness %.4g mm; ply thickness %s', ...
                libraryNote, material.E11, material.E22, material.G12, material.v12, ...
                angles, sum(thicknesses), thicknessSummary);
        end

        function toggleTheory(obj)
            isVisible = logical(obj.TheoryToggle.Value);
            rowHeight = obj.RootGrid.RowHeight;
            if isVisible
                obj.TheoryPanel.Visible = 'on';
                rowHeight{2} = '3x';
                rowHeight{3} = '1x';
            else
                obj.TheoryPanel.Visible = 'off';
                rowHeight{2} = '1x';
                rowHeight{3} = 0;
            end
            obj.RootGrid.RowHeight = rowHeight;
            obj.updateTheoryText();
            if isVisible
                obj.refreshPanelLayouts(obj.TheoryPanel);
            end
        end

        function updateTheoryText(obj, results)
            if nargin < 2
                results = obj.Results;
            end
            if isempty(obj.ActiveModule) || ~isstruct(results) || ...
                    isempty(fieldnames(results))
                obj.TheoryText.Value = {'Run the module to show equations and intermediate values.'};
                return
            end
            theory = obj.ActiveModule.theory(results);
            lines = vertcat( ...
                theory.equations(:), ...
                {'Assumptions:'}, ...
                strcat('  - ', theory.assumptions(:)));
            if isfield(theory.intermediate, 'Q')
                lines = vertcat(lines, {'Q (MPa):'}, ...
                    obj.matrixLines(theory.intermediate.Q));
            end
            if isfield(theory.intermediate, 'Qbar')
                qbar = theory.intermediate.Qbar;
                qbarLines = cell(size(qbar, 3), 1);
                for ply = 1:size(qbar, 3)
                    qbarLines{ply} = sprintf('  Ply %d: %s', ply, ...
                        mat2str(qbar(:, :, ply), 6));
                end
                lines = vertcat(lines, {'Qbar per ply (MPa):'}, qbarLines(:));
            end
            intermediateNames = fieldnames(theory.intermediate);
            extraNames = intermediateNames(~ismember( ...
                intermediateNames, {'Q', 'Qbar'}));
            lines = [lines; cell(numel(extraNames), 1)];
            lineIndex = numel(lines) - numel(extraNames);
            for k = 1:numel(extraNames)
                name = extraNames{k};
                value = theory.intermediate.(name);
                lineIndex = lineIndex + 1;
                if strcmp(name, 'z_mm')
                    lines{lineIndex, 1} = ['z coordinates (mm): ', ...
                        mat2str(value, 6)];
                else
                    lines{lineIndex, 1} = ...
                        [name, ': ', obj.intermediateText(value)];
                end
            end
            obj.TheoryText.Value = lines;
        end

        function updateCriterionSelection(obj, criterion)
            if isempty(fieldnames(obj.Results))
                return
            end
            try
                obj.Results = obj.ActiveModule.selectCriterion( ...
                    obj.Results, criterion);
                obj.ActiveModule.buildResults(obj.ResultsPanel, obj.Results);
                obj.refreshPanelLayouts(obj.ResultsPanel);
                obj.updateTheoryText();
            catch exception
                obj.setStatus(['Selection display error: ', exception.message]);
            end
        end

        function text = intermediateText(~, value)
            if isnumeric(value) || islogical(value)
                text = mat2str(value, 6);
            elseif ischar(value)
                text = value;
            elseif isstring(value)
                text = strjoin(cellstr(value(:)), ', ');
            elseif iscell(value)
                text = strjoin(string(value(:)).', ', ');
            elseif isstruct(value) && isscalar(value)
                names = fieldnames(value);
                parts = cell(numel(names), 1);
                for k = 1:numel(names)
                    part = value.(names{k});
                    if isnumeric(part) || islogical(part)
                        partText = mat2str(part, 6);
                    elseif ischar(part)
                        partText = part;
                    else
                        partText = char(string(part));
                    end
                    parts{k} = [names{k}, '=', partText];
                end
                text = strjoin(parts, ', ');
            else
                text = char(string(value));
            end
        end

        function lines = matrixLines(~, matrix)
            lines = cell(size(matrix, 1), 1);
            for row = 1:size(matrix, 1)
                lines{row} = ['  ', mat2str(matrix(row, :), 6)];
            end
        end

        function refreshPanelLayouts(~, panel)
            % R2022a defers nested grid and table sizing after dynamic rebuilds.
            for pass = 1:2
                panel.AutoResizeChildren = 'off';
                panel.AutoResizeChildren = 'on';
                nestedPanels = findall(panel, 'Type', 'uipanel');
                for k = 1:numel(nestedPanels)
                    nestedPanels(k).AutoResizeChildren = 'off';
                    nestedPanels(k).AutoResizeChildren = 'on';
                end
                drawnow;

                tables = findall(panel, 'Type', 'uitable');
                for k = 1:numel(tables)
                    editable = tables(k).ColumnEditable;
                    tables(k).ColumnEditable = ...
                        true(1, numel(tables(k).ColumnName));
                    tables(k).ColumnEditable = editable;
                end
                drawnow;
            end
        end

        function setStatus(obj, message)
            if isvalid(obj.StatusLine)
                obj.StatusLine.Text = char(message);
            end
        end

        function state = mergeStateUpdates(obj, state, updates)
            if ~isstruct(updates) || ~isscalar(updates)
                error('CLTPlus:InvalidStateUpdates', ...
                    'Module state updates must be a scalar struct.');
            end
            names = fieldnames(updates);
            for k = 1:numel(names)
                name = names{k};
                patch = updates.(name);
                if isfield(state, name) && isstruct(state.(name)) && ...
                        isscalar(state.(name)) && isstruct(patch) && isscalar(patch)
                    state.(name) = obj.mergeStateUpdates(state.(name), patch);
                else
                    state.(name) = patch;
                end
            end
        end
    end
end

function alias = materialAlias(entry)
alias = struct( ...
    'E11', entry.E11, 'E22', entry.E22, 'G12', entry.G12, 'v12', entry.v12, ...
    'Xt', entry.Xt, 'Xc', entry.Xc, 'Yt', entry.Yt, 'Yc', entry.Yc, 'S', entry.S);
end

function entry = patchMaterial(entry, patch)
names = fieldnames(patch);
for k = 1:numel(names)
    entry.(names{k}) = patch.(names{k});
end
end
