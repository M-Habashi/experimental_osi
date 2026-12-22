function result = restore_column_log(result)
% Restore named fields saved from only the first frame of a 3-D SLRT log.
if ~isfield(result, 'Results') || ndims(result.Results) ~= 3
    return
end
data = column_log_samples(result.Results);
names = {'dd','dc','dm','fm','am','m_hat','c_hat','k_hat','tse_fallback', ...
    'dd_pause_enable_log','auth','b_osi','b_st','b_res','b_fast', ...
    'trip_reason','valid','decision','g_armed','u_osi'};
for k = 1:min(numel(names),size(data,2))
    result.(names{k}) = data(:,k);
end
if size(data,2) >= 31
    result.robin_log = data(:,22:31);
end
result.Results = data;
end
