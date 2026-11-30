root = fullfile(fileparts(fileparts(mfilename('fullpath'))), 'saved_results', 'tests');
out = fileparts(mfilename('fullpath'));
files = {fullfile('20261124', 'sp4_2.mat'), fullfile('20261125', 'sp5.mat')};
names = {'24 Nov 15:34', '25 Nov 15:46'};
cols = {[0 0 0], [0 0.4863 0.6588]};
f1 = figure('Color', 'w', 'Position', [100 100 900 700], 'Name', 'El Centro x3.5 hysteresis overlay');
ax1 = axes(f1, 'Position', [0.10 0.20 0.85 0.72]); hold(ax1, 'on'); grid(ax1, 'on')
for k = 1:2
    s = load(fullfile(root, files{k}), 'result'); r = s.result;
    n = min([numel(r.dm), numel(r.fm), numel(r.dd_pause_enable_log)]);
    a = find(r.dd_pause_enable_log(1:n) == 0); a = a(1:8:end);
    D{k} = r.dm(a); F{k} = r.fm(a)/4448.2216152605; T{k} = r.t(a) - r.t(a(1));
    plot(ax1, D{k}, F{k}, '-', 'Color', [cols{k} 0.12], 'LineWidth', 0.5, 'HandleVisibility', 'off');
    h(k) = plot(ax1, D{k}, F{k}, '-', 'Color', cols{k}, 'LineWidth', 1.0, 'DisplayName', names{k});
    p(k) = plot(ax1, D{k}(end), F{k}(end), 'o', 'Color', cols{k}, 'MarkerFaceColor', cols{k}, 'HandleVisibility', 'off');
end
xlabel(ax1, 'Measured displacement dm (mm)'); ylabel(ax1, 'Measured force fm (kip)')
legend(ax1, 'Location', 'best', 'Interpreter', 'none')
tmax = max(cellfun(@(x) x(end), T));
uicontrol(f1, 'Style', 'text', 'Units', 'normalized', 'Position', [0.10 0.07 0.10 0.04], 'String', 'Time (s)', 'BackgroundColor', 'w');
sl = uicontrol(f1, 'Style', 'slider', 'Units', 'normalized', 'Position', [0.20 0.075 0.62 0.04], 'Min', 0, 'Max', tmax, 'Value', tmax, 'SliderStep', [1 10]/tmax);
ed = uicontrol(f1, 'Style', 'edit', 'Units', 'normalized', 'Position', [0.84 0.075 0.11 0.04], 'String', sprintf('%.1f', tmax));
f1.UserData = struct('h', h, 'p', p, 'D', {D}, 'F', {F}, 'T', {T}, 'sl', sl, 'ed', ed, 'ax', ax1, 'tmax', tmax);
addlistener(sl, 'ContinuousValueChange', @(o, ~) step(f1, o.Value));
sl.Callback = @(o, ~) step(f1, o.Value);
ed.Callback = @(o, ~) step(f1, str2double(o.String));
step(f1, tmax); axis(ax1, 'manual')
exportgraphics(f1, fullfile(out, 'elcentro_3p5_hysteresis_overlay.png'), 'Resolution', 150)

function step(f, tc)
u = f.UserData; tc = min(max(tc, 0), u.tmax);
for k = 1:2
    m = u.T{k} <= tc; i = find(m, 1, 'last');
    set(u.h(k), 'XData', u.D{k}(m), 'YData', u.F{k}(m)); set(u.p(k), 'XData', u.D{k}(i), 'YData', u.F{k}(i));
end
u.sl.Value = tc; u.ed.String = sprintf('%.1f', tc);
title(u.ax, sprintf('Hysteresis, El Centro x3.5 full earthquake, t = %.1f s', tc))
end
