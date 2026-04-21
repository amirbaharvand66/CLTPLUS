clc
clear
close all

addpath(genpath('./preamble'));
initials()

% material properties
% type in "help cltplus_doc" in command window for documentation on input
% parameters
micro_cal = 'off';
micro_method = 'ROM';
lamina_prop

% composite laminate theory
[laminate.(string(lamina_name))] = ...
    clt(mat, 'load', 'nm', 'global', 'off', 'local', 'off', 'failure', 'HR', 'report', 'off', 'save_output', 'off');

% Lekhnitskii theory for orthotrpic plate with a circular hole
% lekhnitskii(lamina_name, mat, laminate)