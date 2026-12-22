function r = dual_rate_go(k0_kN_mm, mass_kg, project_folder)
%DUAL_RATE_GO Go or no-go of tests 14a to 14c from the identification of test 1.
%   dual_rate_go(6.79, 45.5)   k0 [kN/mm] and mass [kg] printed by pretest.py
% Compares the values with the simulated range (SP5: k0 = 6.788 kN/mm) and saves
% saved_results/dual_rate/go.mat, which main_ColumnSetup.m requires.
% Critical time delay: linear modes at command gain 2, coarse steps 1 to 16
% samples (smallest value; MTS_RTHS/trail16/modes_gain2.json).
if nargin < 3, project_folder = fileparts(fileparts(fileparts(mfilename('fullpath')))); end
validateattributes(k0_kN_mm, {'numeric'}, {'scalar', 'positive', 'finite'})
validateattributes(mass_kg, {'numeric'}, {'scalar', 'positive', 'finite'})
assert(k0_kN_mm < 100, 'k0 is in kN/mm.')
ratio = k0_kN_mm/6.788;
names = {'14a', '14b', '14c'};
largest = [1.3 1.3 1.1];                       % k0/SP5; 14c: conventional coupling, as test 13
ok = ratio >= 0.7 & ratio <= largest & mass_kg >= 45 & mass_kg <= 50.4;
rho = [0.5 1 1.5];
tau = [interp1(rho, [59.0 52.8 48.1], ratio), interp1(rho, [50.1 21.0 13.5], ratio)];
fprintf('k0 = %.2f kN/mm (%.2f x SP5), m = %.1f kg\n', k0_kN_mm, ratio, mass_kg)
fprintf('critical time delay: %.0f ms with K_R = 0.5 k, %.0f ms conventional\n', tau)
text = {'NO-GO', 'GO'};
for k = 1:3, fprintf('  test %s: %s\n', names{k}, text{ok(k) + 1}), end
if ~all(ok), fprintf('simulated: k0 from 0.7 to %.1f / %.1f / %.1f x SP5, mass from 45 to 50.4 kg\n', largest), end
r = struct('k0', 1e6*k0_kN_mm, 'mass', mass_kg, 'tests', {names(ok)}, 'datenum', now);
folder = fullfile(project_folder, 'saved_results', 'dual_rate');
if ~isfolder(folder), mkdir(folder); end
save(fullfile(folder, 'go.mat'), 'r')
end
