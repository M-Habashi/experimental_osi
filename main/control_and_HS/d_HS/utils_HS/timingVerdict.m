function r = timingVerdict(largest, period, limit, name, run)
%TIMINGVERDICT PASS or FAIL of dual_rate_timing_check from the measured values.
% largest: largest execution time per rate [s] (0: not reported); run: stopped
% (error text), trip (guard code), coarse_step (logged, in solver periods; an extended
% solve has more than one), seconds logged, duration asked.
run.long_solves = nnz(diff([0; run.coarse_step(:) > 1]) > 0);
rate_ok = largest > 0 & largest <= limit.*period;
word = {'FAIL', 'PASS'};
for k = 1:numel(period)
    fprintf('%-10s largest %7.1f us, period %7.1f us, %3.0f %% (limit %2.0f %%): %s\n', name{k}, 1e6*largest(k), ...
        1e6*period(k), 100*largest(k)/period(k), 100*limit(k), word{rate_ok(k) + 1})
end
checks = {isempty(run.stopped), sprintf('no overload or early stop %s', run.stopped)
    run.seconds >= 0.95*run.duration, sprintf('log of %.0f s of %.0f s', run.seconds, run.duration)
    run.long_solves > 0, sprintf('%d intervals with a coarse step longer than one period (at least 1 required)', run.long_solves)
    run.trip == 0, sprintf('guard code %d', run.trip)};
for k = 1:size(checks, 1), fprintf('%s: %s\n', checks{k, 2}, word{checks{k, 1} + 1}), end
r = struct('largest', largest, 'period', period, 'limit', limit, 'run', run, ...
    'pass', all(rate_ok) && all([checks{:, 1}]));
fprintf('TIMING CHECK: %s\n', word{r.pass + 1})
end
