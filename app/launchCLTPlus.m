function app = launchCLTPlus()
% Launch the CLTPLUS teaching app after adding repository folders to the path.
repoRoot = fileparts(fileparts(mfilename('fullpath')));
addpath(genpath(repoRoot));
app = CLTPlusApp();
end
