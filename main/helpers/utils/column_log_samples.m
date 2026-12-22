function data = column_log_samples(data)
% SLRT logs a row-vector Mux as 1 x channels x time. Keep older N x C logs.
if ndims(data) == 3
    data = reshape(data, [], size(data, 3)).';
end
end
