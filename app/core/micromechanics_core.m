function results = micromechanics_core(inputs)
%MICROMECHANICS_CORE Calculate lamina properties from constituent inputs.
if ~isstruct(inputs) || ~isscalar(inputs)
    error('CLTPlus:InvalidMicromechanicsInput', ...
        'Micromechanics inputs must be a scalar struct.');
end
requiredFields = { ...
    'fiber', 'resin', 'Vf_fraction', 'xi_dimensionless', 'method'};
for k = 1:numel(requiredFields)
    if ~isfield(inputs, requiredFields{k})
        error('CLTPlus:InvalidMicromechanicsInput', ...
            'Micromechanics inputs are missing %s.', requiredFields{k});
    end
end
if ~isstruct(inputs.fiber) || ~isscalar(inputs.fiber) || ...
        ~isstruct(inputs.resin) || ~isscalar(inputs.resin)
    error('CLTPlus:InvalidMicromechanicsInput', ...
        'Fiber and resin inputs must be scalar structs.');
end

fiber.El_MPa = positiveScalar(inputs.fiber, 'El_MPa', 'fiber El (MPa)');
fiber.Et_MPa = positiveScalar(inputs.fiber, 'Et_MPa', 'fiber Et (MPa)');
fiber.G_MPa = positiveScalar(inputs.fiber, 'G_MPa', 'fiber G (MPa)');
fiber.nu_dimensionless = poissonRatio( ...
    inputs.fiber, 'nu_dimensionless', 'fiber nu');
fiber.rho_tonne_per_mm3 = positiveScalar( ...
    inputs.fiber, 'rho_tonne_per_mm3', 'fiber density (tonne/mm3)');

resin.E_MPa = positiveScalar(inputs.resin, 'E_MPa', 'resin E (MPa)');
resin.nu_dimensionless = poissonRatio( ...
    inputs.resin, 'nu_dimensionless', 'resin nu');
resin.rho_tonne_per_mm3 = positiveScalar( ...
    inputs.resin, 'rho_tonne_per_mm3', 'resin density (tonne/mm3)');
resin.G_MPa = resin.E_MPa / (2 * (1 + resin.nu_dimensionless));

vf = finiteScalar(inputs.Vf_fraction, 'Vf fraction');
if vf < 0 || vf > 1
    error('CLTPlus:InvalidMicromechanicsInput', ...
        'Fiber volume fraction Vf must be between 0 and 1 (0 to 100%%).');
end
xi = positiveScalar(inputs, 'xi_dimensionless', 'Halpin-Tsai xi');
method = methodName(inputs.method);

micro = legacyInput(fiber, resin, vf, xi);
results = struct();
results.ROM = calculateMethod(micro, 'ROM');
results.HT = calculateMethod(micro, 'HT');
results.selectedMethod = method;
results.selected = results.(method);
results.resinG_MPa = resin.G_MPa;
results.Vf_fraction = vf;
results.xi_dimensionless = xi;

curveVf = linspace(0, 1, 101);
curveMicro = micro;
curveMicro.fiber.Vf = 0;
curveResults = struct( ...
    'Vf_fraction', curveVf, ...
    'ROM_E22_MPa', zeros(size(curveVf)), ...
    'HT_E22_MPa', zeros(size(curveVf)), ...
    'ROM_G12_MPa', zeros(size(curveVf)), ...
    'HT_G12_MPa', zeros(size(curveVf)));
for k = 1:numel(curveVf)
    curveMicro.fiber.Vf = curveVf(k);
    rom = calculateMethod(curveMicro, 'ROM');
    ht = calculateMethod(curveMicro, 'HT');
    curveResults.ROM_E22_MPa(k) = rom.E22_MPa;
    curveResults.HT_E22_MPa(k) = ht.E22_MPa;
    curveResults.ROM_G12_MPa(k) = rom.G12_MPa;
    curveResults.HT_G12_MPa(k) = ht.G12_MPa;
end
results.curves = curveResults;

if isfield(inputs, 'applyRequested')
    if ~islogical(inputs.applyRequested) || ~isscalar(inputs.applyRequested)
        error('CLTPlus:InvalidMicromechanicsInput', ...
            'Apply request must be a logical scalar.');
    end
    if inputs.applyRequested
        % Shared material moduli are MPa; v12 is dimensionless.
        results.stateUpdates.material = struct( ...
            'E11', results.selected.E11_MPa, ...
            'E22', results.selected.E22_MPa, ...
            'G12', results.selected.G12_MPa, ...
            'v12', results.selected.v12_dimensionless);
    end
end
end

function micro = legacyInput(fiber, resin, vf, xi)
% Legacy fields use MPa, tonne/mm3, dimensionless nu, and fractional Vf.
micro = struct();
micro.fiber = struct( ...
    'rho', fiber.rho_tonne_per_mm3, ...
    'El', fiber.El_MPa, ...
    'Et', fiber.Et_MPa, ...
    'G', fiber.G_MPa, ...
    'nu', fiber.nu_dimensionless, ...
    'Vf', vf);
micro.resin = struct( ...
    'rho', resin.rho_tonne_per_mm3, ...
    'E', resin.E_MPa, ...
    'G', resin.G_MPa, ...
    'nu', resin.nu_dimensionless);
micro.ht = struct('xi', xi);
end

function result = calculateMethod(micro, method)
[rho, E11, E22, G12, v12] = micro_mech_cal(micro, method);
result = struct( ...
    'rho_tonne_per_mm3', rho, ...
    'E11_MPa', E11, ...
    'E22_MPa', E22, ...
    'G12_MPa', G12, ...
    'v12_dimensionless', v12);
end

function value = positiveScalar(source, field, label)
value = finiteScalarField(source, field, label);
if value <= 0
    error('CLTPlus:InvalidMicromechanicsInput', ...
        '%s must be greater than zero.', label);
end
end

function value = poissonRatio(source, field, label)
value = finiteScalarField(source, field, label);
if value <= -1 || value > 0.5
    error('CLTPlus:InvalidMicromechanicsInput', ...
        '%s must be in the range (-1, 0.5].', label);
end
end

function value = finiteScalarField(source, field, label)
if ~isfield(source, field)
    error('CLTPlus:InvalidMicromechanicsInput', ...
        'Micromechanics inputs are missing %s.', field);
end
value = finiteScalar(source.(field), label);
end

function value = finiteScalar(value, label)
if ~isnumeric(value) || ~isreal(value) || ~isscalar(value) || ~isfinite(value)
    error('CLTPlus:InvalidMicromechanicsInput', ...
        '%s must be a finite real scalar.', label);
end
end

function method = methodName(value)
if isstring(value) && isscalar(value)
    value = char(value);
end
if ~ischar(value) || ~any(strcmp(value, {'ROM', 'HT'}))
    error('CLTPlus:InvalidMicromechanicsInput', ...
        'Select ROM or Halpin-Tsai as the calculation method.');
end
method = value;
end
