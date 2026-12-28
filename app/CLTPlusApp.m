classdef CLTPlusApp < handle
    properties (SetAccess = private)
        UIFigure
        State
        Modules
        ActiveModule
        InputPanel
        ResultsPanel
        TheoryPanel
        TheoryText
        StatusLabel
        SummaryLabel
        LastResults
    end

    methods
        function obj = CLTPlusApp(varargin)
            parser = inputParser;
            addParameter(parser, 'Visible', 'on', ...
                @(value)ischar(value) || (isstring(value) && isscalar(value)));
            parse(parser, varargin{:});
            visible = char(parser.Results.Visible);
            if ~ismember(visible, {'on', 'off'})
                error('CLTPLUS:InvalidVisibility', 'Visible must be ''on'' or ''off''.');
            end

            obj.State = AppState.default();
            obj.Modules = ModuleRegistry();
            obj.LastResults = struct();
            constructor = obj.Modules(1).constructor;
            obj.ActiveModule = constructor();
            obj.buildShell(visible);
            obj.selectModule(obj.ActiveModule.id);
            obj.run();
        end

        function run(obj)
            if isempty(obj.UIFigure) || ~isgraphics(obj.UIFigure)
                return
            end
            try
                results = obj.ActiveModule.run(obj.State, struct());
                obj.LastResults = results;
                obj.ActiveModule.buildResults(obj.ResultsPanel, results, obj.State);
                obj.updateTheory(results);
                if isempty(results.warnings)
                    obj.StatusLabel.Text = 'Ready.';
                else
                    obj.StatusLabel.Text = ['Warning: ', strjoin(results.warnings, ' ')];
                end
            catch exception
                obj.StatusLabel.Text = ['Error: ', exception.message];
            end
        end

        function close(obj)
            if ~isempty(obj.UIFigure) && isgraphics(obj.UIFigure)
                delete(obj.UIFigure);
            end
        end
    end

    methods (Access = private)
        function buildShell(obj, visible)
            obj.UIFigure = uifigure( ...
                'Name', 'CLTPLUS', ...
                'Visible', visible, ...
                'CloseRequestFcn', @(~, ~)obj.close());
            root = uigridlayout(obj.UIFigure, [4, 1]);
            root.RowHeight = {48, '1x', 132, 24};
            root.ColumnWidth = {'1x'};
            root.Padding = [8, 8, 8, 8];

            top = uigridlayout(root, [1, 3]);
            top.ColumnWidth = {'1x', 70, 90};
            top.Padding = [0, 0, 0, 0];
            obj.SummaryLabel = uilabel(top, 'Text', '');
            uibutton(top, 'push', 'Text', 'Run', ...
                'ButtonPushedFcn', @(~, ~)obj.run());
            theoryToggle = uicheckbox(top, ...
                'Text', 'Show theory', ...
                'Value', true, ...
                'ValueChangedFcn', @(source, ~)obj.setTheoryVisible(source.Value));

            workspace = uigridlayout(root, [1, 3]);
            workspace.ColumnWidth = {180, '1x', '1.2x'};
            workspace.Padding = [0, 0, 0, 0];
            navPanel = uipanel(workspace, 'Title', 'Modules');
            obj.InputPanel = uipanel(workspace, 'Title', 'Inputs');
            obj.ResultsPanel = uipanel(workspace, 'Title', 'Results');

            nav = uigridlayout(navPanel, [max(1, numel(obj.Modules)), 1]);
            nav.RowHeight = repmat({'fit'}, 1, max(1, numel(obj.Modules)));
            nav.Padding = [6, 6, 6, 6];
            for k = 1:numel(obj.Modules)
                moduleInfo = obj.Modules(k);
                button = uibutton(nav, 'push', 'Text', moduleInfo.title, ...
                    'ButtonPushedFcn', @(~, ~)obj.selectModule(moduleInfo.id));
                button.Layout.Row = k;
            end

            obj.TheoryPanel = uipanel(root, 'Title', 'Theory');
            theoryLayout = uigridlayout(obj.TheoryPanel, [1, 1]);
            theoryLayout.Padding = [6, 4, 6, 4];
            obj.TheoryText = uitextarea(theoryLayout, ...
                'Editable', 'off', 'Value', {'Run the module to show equations and intermediates.'});
            obj.StatusLabel = uilabel(root, 'Text', 'Ready.');
            obj.updateSummary();
            obj.setTheoryVisible(theoryToggle.Value);
        end

        function selectModule(obj, moduleId)
            index = find(strcmp({obj.Modules.id}, moduleId), 1);
            if isempty(index)
                obj.StatusLabel.Text = ['Error: Unknown module ', moduleId, '.'];
                return
            end
            constructor = obj.Modules(index).constructor;
            obj.ActiveModule = constructor();
            obj.InputPanel.Title = [obj.ActiveModule.title, ' inputs'];
            obj.ResultsPanel.Title = [obj.ActiveModule.title, ' results'];
            obj.ActiveModule.buildInputs(obj.InputPanel, obj.State, ...
                @()obj.getState(), @(candidate)obj.updateState(candidate));
        end

        function state = getState(obj)
            state = obj.State;
        end

        function [accepted, currentState] = updateState(obj, candidate)
            currentState = obj.State;
            try
                AppState.validate(candidate);
                obj.State = candidate;
                currentState = obj.State;
                accepted = true;
                obj.updateSummary();
                obj.StatusLabel.Text = 'Inputs updated. Run to refresh results.';
            catch exception
                accepted = false;
                obj.StatusLabel.Text = ['Error: ', exception.message];
            end
        end

        function updateSummary(obj)
            angles = strjoin(string(obj.State.layup.angles_deg), ' / ');
            obj.SummaryLabel.Text = sprintf( ...
                'Material: E11 %.4g MPa, E22 %.4g MPa, G12 %.4g MPa | Layup (deg): %s', ...
                obj.State.material.E11_MPa, obj.State.material.E22_MPa, ...
                obj.State.material.G12_MPa, char(angles));
        end

        function setTheoryVisible(obj, visible)
            if visible
                obj.TheoryPanel.Visible = 'on';
            else
                obj.TheoryPanel.Visible = 'off';
            end
        end

        function updateTheory(obj, results)
            details = obj.ActiveModule.theory(obj.State, results);
            lines = [{'Equations:'}, details.equations, ...
                {''}, {'Assumptions:'}, details.assumptions, {''}, ...
                {'Intermediate values:'}, ...
                {sprintf('Q (MPa): %s', mat2str(details.intermediate.Q_MPa, 6))}, ...
                {sprintf('Qbar per ply (MPa; columns grouped by ply): %s', ...
                    mat2str(reshape(details.intermediate.Qbar_MPa, 3, []), 6))}, ...
                {sprintf('z coordinates (mm): %s', mat2str(details.intermediate.z_mm, 6))}];
            obj.TheoryText.Value = lines;
        end
    end
end
