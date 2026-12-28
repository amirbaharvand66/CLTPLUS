classdef AppState
    methods (Static)
        function state = default()
            material = struct();
            material.E11_MPa = 145e3; % Longitudinal elastic modulus (MPa).
            material.E22_MPa = 7e3; % Transverse elastic modulus (MPa).
            material.G12_MPa = 3.5e3; % In-plane shear modulus (MPa).
            material.v12 = 0.34; % In-plane Poisson ratio (dimensionless).
            material.Xt_MPa = 1500; % Longitudinal tensile strength (MPa).
            material.Xc_MPa = 1000; % Longitudinal compressive strength (MPa).
            material.Yt_MPa = 180; % Transverse tensile strength (MPa).
            material.Yc_MPa = 240; % Transverse compressive strength (MPa).
            material.S_MPa = 150; % In-plane shear strength (MPa).

            state = struct();
            state.material = material;

            layup = struct();
            layup.angles_deg = [0, 45, -45, 90, 90, -45, 45, 0]; % Ply angles (deg).
            layup.thickness_mm = 0.125 * ones(size(layup.angles_deg)); % Ply thicknesses (mm).
            state.layup = layup;

            loads = struct();
            loads.N_N_per_mm = [0; 0; 0]; % Nx, Ny, Nxy resultants (N/mm).
            loads.M_N = [0; 0; 0]; % Mx, My, Mxy resultants (N).
            loads.midplaneStrain_mm_per_mm = [0; 0; 0]; % Mid-plane strains (mm/mm).
            loads.curvature_per_mm = [0; 0; 0]; % Curvatures (1/mm).
            state.loads = loads;
        end

        function validate(state)
            requiredState = {'material', 'layup', 'loads'};
            for k = 1:numel(requiredState)
                if ~isfield(state, requiredState{k})
                    error('CLTPLUS:InvalidState', 'State is missing the %s field.', requiredState{k});
                end
            end

            requiredMaterial = {'E11_MPa', 'E22_MPa', 'G12_MPa', 'v12', ...
                'Xt_MPa', 'Xc_MPa', 'Yt_MPa', 'Yc_MPa', 'S_MPa'};
            for k = 1:numel(requiredMaterial)
                field = requiredMaterial{k};
                if ~isfield(state.material, field) || ...
                        ~isscalar(state.material.(field)) || ...
                        ~isreal(state.material.(field)) || ...
                        ~isfinite(state.material.(field))
                    error('CLTPLUS:InvalidMaterial', ...
                        'Material field %s must be a finite real scalar.', field);
                end
            end

            moduli = [state.material.E11_MPa, state.material.E22_MPa, state.material.G12_MPa];
            if any(moduli <= 0)
                error('CLTPLUS:InvalidMaterial', 'Elastic moduli must be positive (MPa).');
            end
            strengths = [state.material.Xt_MPa, state.material.Xc_MPa, ...
                state.material.Yt_MPa, state.material.Yc_MPa, state.material.S_MPa];
            if any(strengths <= 0)
                error('CLTPLUS:InvalidMaterial', 'Strengths must be positive (MPa).');
            end
            v21 = state.material.E22_MPa / state.material.E11_MPa * state.material.v12;
            if 1 - v21 * state.material.v12 <= 0
                error('CLTPLUS:InvalidMaterial', 'Material constants do not define a stable plane-stress Q matrix.');
            end

            angles = state.layup.angles_deg;
            thickness = state.layup.thickness_mm;
            if ~isnumeric(angles) || ~isreal(angles) || isempty(angles) || ...
                    ~isvector(angles) || any(~isfinite(angles))
                error('CLTPLUS:InvalidLayup', 'Ply angles must be a nonempty finite real vector (deg).');
            end
            if ~isnumeric(thickness) || ~isreal(thickness) || ...
                    ~isvector(thickness) || numel(thickness) ~= numel(angles) || ...
                    any(~isfinite(thickness)) || any(thickness <= 0)
                error('CLTPLUS:InvalidLayup', ...
                    'Each ply needs a finite positive thickness (mm) matching its angle.');
            end

            loadFields = {'N_N_per_mm', 'M_N', 'midplaneStrain_mm_per_mm', 'curvature_per_mm'};
            for k = 1:numel(loadFields)
                field = loadFields{k};
                value = state.loads.(field);
                if ~isnumeric(value) || ~isreal(value) || numel(value) ~= 3 || ...
                        any(~isfinite(value))
                    error('CLTPLUS:InvalidLoads', ...
                        'Load field %s must contain three finite real values.', field);
                end
            end
        end
    end
end
