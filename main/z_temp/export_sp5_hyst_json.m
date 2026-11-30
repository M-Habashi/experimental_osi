root = fullfile(fileparts(fileparts(mfilename('fullpath'))), 'saved_results', 'tests');
files = {fullfile('20261124', 'sp4_2.mat'), fullfile('20261125', 'sp5.mat')};
dt = 0.35; fid = fopen(fullfile(fileparts(mfilename('fullpath')), 'sp5_hyst_web.txt'), 'w');
for k = 1:2
    s = load(fullfile(root, files{k}), 'result'); r = s.result;
    n = min([numel(r.dm), numel(r.fm), numel(r.dd_pause_enable_log)]);
    a = find(r.dd_pause_enable_log(1:n) == 0); t = r.t(a) - r.t(a(1));
    tq = (0:dt:t(end))'; [tu, iu] = unique(t);
    d = round(10*interp1(tu, r.dm(a(iu)), tq)); f = round(100*interp1(tu, r.fm(a(iu))/4448.2216152605, tq));
    fprintf(fid, '%s\n', strjoin(compose('%d,%d', [d f]), ','));
end
fclose(fid);
