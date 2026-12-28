function state = AppState()
%APPSTATE Return the shared default material, layup, and load state.

state.material = struct( ...
    'E11', 145e3, ... % MPa
    'E22', 7e3, ...   % MPa
    'G12', 3.5e3, ... % MPa
    'v12', 0.34, ...  % dimensionless
    'Xt', 1500, ...   % MPa
    'Xc', 1000, ...   % MPa
    'Yt', 180, ...    % MPa
    'Yc', 240, ...    % MPa
    'S', 150);        % MPa

% angles_deg are ordered from bottom to top; thickness_mm is per ply.
state.layup = struct( ...
    'angles_deg', [0, 45, -45, 90, 90, -45, 45, 0], ... % degrees
    'thickness_mm', 0.125 * ones(1, 8));                 % mm

state.loads = struct( ...
    'N', [-200; 200; -20], ... % N/mm: [Nx; Ny; Nxy]
    'M', zeros(3, 1), ...      % N*mm/mm: [Mx; My; Mxy]
    'e0', zeros(3, 1), ...     % dimensionless: mid-plane strains
    'k0', zeros(3, 1));         % 1/mm: mid-plane curvatures
end
