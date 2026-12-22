function r = dual_rate_go(k0_kN_mm, mass_kg, project_folder)
%DUAL_RATE_GO Go or no-go of tests 14a to 14d from the identification of test 1.
%   dual_rate_go(7.5, 28)   k0 [kN/mm] and mass [kg] by least squares
% Compares the values with the range simulated at command gain 1
% (MTS_RTHS/trail17/mts_tests_gain1.py; SP5: k0 = 6.788 kN/mm) and saves
% saved_results/dual_rate/go.mat, which main_ColumnSetup.m requires.
if nargin < 3, project_folder = fileparts(fileparts(fileparts(mfilename('fullpath')))); end
validateattributes(k0_kN_mm, {'numeric'}, {'scalar', 'positive', 'finite'})
validateattributes(mass_kg, {'numeric'}, {'scalar', 'positive', 'finite'})
assert(k0_kN_mm < 100, 'k0 is in kN/mm.')
ratio = k0_kN_mm/6.788;
names = {'14a', '14b', '14c', '14d'};
ok = ratio >= 0.9 && ratio <= 1.25 && mass_kg >= 20.8 && mass_kg <= 35;
fprintf('k0 = %.2f kN/mm (%.2f x SP5), m = %.1f kg\n', k0_kN_mm, ratio, mass_kg)
text = {'NO-GO', 'GO'};
fprintf('  tests 14a to 14d: %s\n', text{ok + 1})
if ~ok, fprintf('simulated: k0 from 0.9 to 1.25 x SP5, mass from 20.8 to 35 kg\n'), end
r = struct('k0', 1e6*k0_kN_mm, 'mass', mass_kg, 'tests', {names(repmat(ok, 1, 4))}, 'datenum', now);
folder = fullfile(project_folder, 'saved_results', 'dual_rate');
if ~isfolder(folder), mkdir(folder); end
save(fullfile(folder, 'go.mat'), 'r')
end
