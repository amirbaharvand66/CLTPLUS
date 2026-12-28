function app = launchCLTPlus(varargin)
%LAUNCHCLTPLUS Add project paths and launch the CLTPLUS teaching app.
repoRoot = fileparts(fileparts(mfilename('fullpath')));
addpath(genpath(repoRoot));
app = CLTPlusApp(varargin{:});
end
