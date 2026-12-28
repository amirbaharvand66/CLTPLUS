classdef PlyStressFailureModule
    methods
        function value = id(~)
            value = 'ply-stress-failure';
        end

        function value = title(~)
            value = 'Ply stresses / Failure';
        end

        function controls = buildInputs(~, parent, state, runCallback)
            layout = uigridlayout(parent, [9, 2]);
            layout.RowHeight = [{24}, repmat({26}, 1, 7), {34}];
            layout.ColumnWidth = {'fit', '1x'};
            layout.Padding = [8, 8, 8, 8];
            layout.RowSpacing = 4;

            header = uilabel(layout, 'Text', 'Loads', 'FontWeight', 'bold');
            header.Layout.Row = 1;
            header.Layout.Column = [1, 2];

            controls.loadFields = struct();
            names = {'Nx', 'Ny', 'Nxy', 'Mx', 'My', 'Mxy'};
            units = {'N/mm', 'N/mm', 'N/mm', ...
                'N·mm/mm', 'N·mm/mm', 'N·mm/mm'};
            values = [state.loads.N(:); state.loads.M(:)];
            for k = 1:numel(names)
                label = uilabel(layout, ...
                    'Text', [names{k}, ' (', units{k}, ')']);
                label.Layout.Row = k + 1;
                label.Layout.Column = 1;
                field = uieditfield(layout, 'numeric', 'Value', values(k));
                field.Layout.Row = k + 1;
                field.Layout.Column = 2;
                controls.loadFields.(names{k}) = field;
            end

            criterionLabel = uilabel(layout, 'Text', 'Criterion');
            criterionLabel.Layout.Row = 8;
            criterionLabel.Layout.Column = 1;
            controls.criterion = uidropdown(layout, ...
                'Items', {'Compare all', 'Maximum stress', 'Maximum strain', ...
                    'Tsai-Hill', 'Hashin-Rotem'}, ...
                'ItemsData', {'compare-all', 'maximum_stress', ...
                    'maximum_strain', 'tsai_hill', 'hashin_rotem'}, ...
                'Value', 'compare-all');
            controls.criterion.Layout.Row = 8;
            controls.criterion.Layout.Column = 2;

            runButton = uibutton(layout, ...
                'Text', 'Run ply stresses / failure', ...
                'ButtonPushedFcn', @(~, ~) runCallback());
            runButton.Layout.Row = 9;
            runButton.Layout.Column = [1, 2];
        end

        function inputs = readInputs(~, controls)
            fields = controls.loadFields;
            inputs.loads.N = [fields.Nx.Value; fields.Ny.Value; fields.Nxy.Value];
            inputs.loads.M = [fields.Mx.Value; fields.My.Value; fields.Mxy.Value];
            inputs.criterion = controls.criterion.Value;
        end

        function results = run(obj, material, layup, loads, inputs)
            if ~isstruct(inputs) || ~isscalar(inputs) || ...
                    ~isfield(inputs, 'criterion')
                error('CLTPlus:InvalidCriterion', ...
                    'A failure criterion selection is required.');
            end
            validCriteria = {'compare-all', 'maximum_stress', ...
                'maximum_strain', 'tsai_hill', 'hashin_rotem'};
            criterion = char(inputs.criterion);
            if ~any(strcmp(criterion, validCriteria))
                error('CLTPlus:InvalidCriterion', ...
                    'Select Compare all or one of the four failure criteria.');
            end

            stress = ply_stress_core(material, layup, loads);
            criteria = failure_criteria_core(stress, material);
            results = obj.selectCriterion( ...
                struct('stress', stress, 'criteria', criteria, ...
                'material', material), criterion);
        end

        function results = selectCriterion(~, results, criterion)
            validCriteria = {'compare-all', 'maximum_stress', ...
                'maximum_strain', 'tsai_hill', 'hashin_rotem'};
            criterion = char(criterion);
            if ~any(strcmp(criterion, validCriteria))
                error('CLTPlus:InvalidCriterion', ...
                    'Select Compare all or one of the four failure criteria.');
            end
            [criticalCriterion, criticalSample] = criticalCase( ...
                results.criteria, criterion);
            critical = results.criteria.(criticalCriterion);
            mode = governingMode( ...
                results.stress, results.material, results.criteria, ...
                criticalCriterion, criticalSample);
            factor = critical.reserve_factor(criticalSample);
            if isinf(factor)
                factorText = 'Inf';
            else
                factorText = sprintf('%.6g', factor);
            end
            results.selected_criterion = criterion;
            results.critical = struct( ...
                    'criterion', criticalCriterion, ...
                    'sample_index', criticalSample, ...
                    'ply', results.stress.ply_index(criticalSample), ...
                    'surface', results.stress.surface{criticalSample}, ...
                    'z_mm', results.stress.z_mm(criticalSample), ...
                    'failure_index', critical.failure_index(criticalSample), ...
                    'reserve_factor', factor, ...
                    'mode', mode);
            if strcmp(criterion, 'compare-all')
                selectionText = 'Compare all (selected by minimum reserve factor)';
                criticalText = [criterionTitle(criticalCriterion), ' governs'];
            else
                selectionText = [criterionTitle(criterion), ...
                    ' (selected by minimum reserve factor)'];
                criticalText = 'critical result';
            end
            results.summary_text = sprintf( ...
                    '%s: %s at ply %d, physical %s surface at z = %.6g mm; governing mode: %s; FI = %.6g; safety/reserve factor = %s', ...
                    selectionText, criticalText, ...
                    results.stress.ply_index(criticalSample), ...
                    lower(results.stress.surface{criticalSample}), ...
                    results.stress.z_mm(criticalSample), mode, ...
                    critical.failure_index(criticalSample), factorText);
        end

        function view = buildResults(~, parent, results)
            delete(parent.Children);
            layout = uigridlayout(parent, [2, 1]);
            layout.RowHeight = {48, '1x'};
            layout.ColumnWidth = {'1x'};
            layout.Padding = [6, 6, 6, 6];
            layout.RowSpacing = 4;

            view.summary = uilabel(layout, ...
                'Text', results.summary_text, ...
                'WordWrap', 'on', ...
                'FontWeight', 'bold');
            view.summary.Layout.Row = 1;

            stress = results.stress;
            criteria = results.criteria;
            sampleCount = numel(stress.ply_index);
            data = cell(sampleCount, 14);
            for sample = 1:sampleCount
                data{sample, 1} = stress.ply_index(sample);
                data{sample, 2} = stress.angle_deg(sample);
                data{sample, 3} = stress.surface{sample};
                data{sample, 4} = stress.z_mm(sample);
                data{sample, 5} = stress.local_stress_MPa(sample, 1);
                data{sample, 6} = stress.local_stress_MPa(sample, 2);
                data{sample, 7} = stress.local_stress_MPa(sample, 3);
                data{sample, 8} = stress.local_strain_engineering(sample, 1);
                data{sample, 9} = stress.local_strain_engineering(sample, 2);
                data{sample, 10} = stress.local_strain_engineering(sample, 3);
                data{sample, 11} = criteria.maximum_stress.failure_index(sample);
                data{sample, 12} = criteria.maximum_strain.failure_index(sample);
                data{sample, 13} = criteria.tsai_hill.failure_index(sample);
                data{sample, 14} = criteria.hashin_rotem.failure_index(sample);
            end
            columnNames = { ...
                'Ply (index bottom-to-top)', 'Angle (deg)', 'Surface (physical)', ...
                'z (mm)', 'sigma1 (MPa)', 'sigma2 (MPa)', 'tau12 (MPa)', ...
                'eps1 (-)', 'eps2 (-)', 'gamma12 (-)', ...
                'FI max stress (-)', 'FI max strain (-)', ...
                'FI Tsai-Hill (-)', 'FI Hashin-Rotem (-)'};
            columnFormats = {'numeric', 'numeric', 'char', 'numeric', ...
                'numeric', 'numeric', 'numeric', 'numeric', 'numeric', ...
                'numeric', 'numeric', 'numeric', 'numeric', 'numeric'};
            view.table = uitable(layout, ...
                'Data', data, ...
                'ColumnName', columnNames, ...
                'ColumnFormat', columnFormats, ...
                'ColumnEditable', false(1, 14));
            view.table.Layout.Row = 2;

            criterionColumns = struct( ...
                'maximum_stress', 11, ...
                'maximum_strain', 12, ...
                'tsai_hill', 13, ...
                'hashin_rotem', 14);
            criticalColumn = criterionColumns.(results.critical.criterion);
            criticalSample = results.critical.sample_index;
            if ~strcmp(results.selected_criterion, 'compare-all')
                addStyle(view.table, ...
                    uistyle('BackgroundColor', [0.83, 0.91, 1]), ...
                    'column', criterionColumns.(results.selected_criterion));
            end
            addStyle(view.table, ...
                uistyle('BackgroundColor', [0.88, 0.96, 0.86]), ...
                'row', criticalSample);
            addStyle(view.table, ...
                uistyle('BackgroundColor', [1, 0.88, 0.58], ...
                'FontWeight', 'bold'), ...
                'cell', [criticalSample, criticalColumn]);
        end

        function theoryData = theory(~, results)
            theoryData.equations = { ...
                '[epsilon0; kappa0] = [a b; c d] * [N; M] (abd_inv blocks)', ...
                'epsilon_global(z) = epsilon0 + z*kappa0', ...
                'Qbar(theta) = M(theta)\Q*R*M(theta)/R; sigma_global = Qbar*epsilon_global', ...
                'epsilon_local = R*M(theta)/R*epsilon_global; sigma_local = M(theta)*sigma_global', ...
                'R = diag(1, 1, 2); the third strain component is engineering gamma12; positive ply angle follows legacy M(theta)', ...
                'Maximum stress: Xt/Xc and Yt/Yc are tension/compression strengths; legacy FI uses all four normal denominators; RF=1/FI', ...
                'Maximum strain allowables: eXt=Xt/E11, eXc=Xc/E11, eYt=Yt/E22, eYc=Yc/E22, eXY=S/G12', ...
                'Maximum strain: sign selects tensile/compressive allowable; FI=max(abs(eps1/eXt, eps1/eXc, eps2/eYt, eps2/eYc, gamma12/eXY)); RF=1/FI', ...
                'Legacy maximum-strain status compares absolute compression strain against a negative eXc/eYc limit; preserve and report this discrepancy.', ...
                'Tsai-Hill: X=Xt or Xc from sign(sigma1), Y=Yt or Yc from sign(sigma2); FI=sigma1^2/X^2+sigma2^2/Y^2-sigma1*sigma2/X^2+tau12^2/S^2; RF=sqrt(1/FI)', ...
                'Hashin-Rotem: X=Xt/Xc and Y=Yt/Yc selected by stress sign; Ff=(sigma1/X)^2; Fm=(sigma2/Y)^2+(tau12/S)^2; RF=min(1/sqrt(Ff),1/sqrt(Fm))', ...
                'Hashin-Rotem FI shown here is max(Ff,Fm); legacy report prints NA in its FI field.', ...
                'Compare all selects by minimum safety/reserve factor; raw FI values are not comparable between linear maximum stress/strain and quadratic Tsai-Hill/Hashin criteria.', ...
                'Legacy discrepancy: failure reports call lower-z odd samples top and higher-z even samples bottom; UI labels use physical z.'};
            theoryData.assumptions = { ...
                'Linear elastic classical laminate theory with perfect ply bonding', ...
                'Plane stress in each orthotropic ply; E and strengths in MPa', ...
                'Ply order is bottom-to-top; angles follow the existing transformation convention', ...
                'Loads N are N/mm and M are N·mm/mm; strain is dimensionless and curvature is 1/mm', ...
                'Legacy local-strain assignment and failure-index inconsistencies are preserved and listed for PR human review'};
            theoryData.intermediate = struct( ...
                'Q', results.stress.Q, ...
                'Qbar', results.stress.Qbar, ...
                'z_mm', results.stress.z_boundaries_mm, ...
                'N_N_per_mm', results.stress.N_N_per_mm, ...
                'M_Nmm_per_mm', results.stress.M_Nmm_per_mm, ...
                'epsilon0', results.stress.epsilon0, ...
                'kappa0_per_mm', results.stress.kappa0_per_mm, ...
                'allowable_strain', results.criteria.allowable_strain, ...
                'critical', results.critical);
        end
    end
end

function [criterion, sample] = criticalCase(criteria, selection)
fields = {'maximum_stress', 'maximum_strain', 'tsai_hill', 'hashin_rotem'};
if strcmp(selection, 'compare-all')
    reserveFactorMatrix = [ ...
        criteria.maximum_stress.reserve_factor, ...
        criteria.maximum_strain.reserve_factor, ...
        criteria.tsai_hill.reserve_factor, ...
        criteria.hashin_rotem.reserve_factor];
    [~, location] = min(reserveFactorMatrix(:));
    [sample, criterionIndex] = ind2sub(size(reserveFactorMatrix), location);
    criterion = fields{criterionIndex};
else
    criterion = selection;
    [~, sample] = min(criteria.(criterion).reserve_factor);
end
end

function mode = governingMode(stress, material, criteria, criterion, sample)
if strcmp(criterion, 'tsai_hill')
    mode = 'interactive criterion (no single mode)';
    return
elseif strcmp(criterion, 'hashin_rotem')
    mode = criteria.hashin_rotem.mode{sample};
    return
end

if strcmp(criterion, 'maximum_stress')
    components = stress.local_stress_MPa(sample, :);
    ratios = abs([components(1) / material.Xt, ...
        components(1) / material.Xc, components(2) / material.Yt, ...
        components(2) / material.Yc, components(3) / material.S]);
    component = maxComponent(ratios);
    first = components(1);
    second = components(2);
else
    components = stress.local_strain_engineering(sample, :);
    allowables = [material.Xt / material.E11, material.Xc / material.E11, ...
        material.Yt / material.E22, material.Yc / material.E22, ...
        material.S / material.G12];
    ratios = abs(components ./ allowables);
    component = maxComponent(ratios);
    first = components(1);
    second = components(2);
end

switch component
    case {1, 2}
        mode = ['Fiber ', signLabel(first)];
    case {3, 4}
        mode = ['Matrix ', signLabel(second)];
    otherwise
        mode = 'In-plane shear';
end
end

function index = maxComponent(values)
[~, index] = max(values);
end

function label = signLabel(component)
if component > 0
    label = 'tension';
elseif component < 0
    label = 'compression';
else
    label = 'zero normal component';
end
end

function titleText = criterionTitle(criterion)
switch criterion
    case 'compare-all'
        titleText = 'Compare all';
    case 'maximum_stress'
        titleText = 'Maximum stress';
    case 'maximum_strain'
        titleText = 'Maximum strain';
    case 'tsai_hill'
        titleText = 'Tsai-Hill';
    case 'hashin_rotem'
        titleText = 'Hashin-Rotem';
    otherwise
        titleText = criterion;
end
end
