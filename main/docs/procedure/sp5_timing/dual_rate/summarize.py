"""Read the archived Speedgoat runs offline. Print one CSV row per task and run."""
import csv
from pathlib import Path
import sys

import h5py
import numpy as np
from scipy.io import loadmat


def rows(folder):
    r = loadmat(folder / "verdict.mat", simplify_cells=True)["r"]
    with h5py.File(folder / "capture.mat") as f:
        data = f["data"][:].T  # MATLAB v7.3 stores dimensions in reverse order
    extended = data[:, 31] > 1
    intervals = np.count_nonzero(np.diff(extended.astype(int), prepend=0) > 0)
    info = sorted(r["TETInfo"], key=lambda x: x["Rate"])
    for i, name in enumerate(("base", "solver", "estimator")):
        period = r["period"][i] * 1e6
        peak = float(r["largest"][i]) * 1e6
        limit = r["limit"][i] * period
        yield [folder.name, 20 if r["elements"] == 1 else 146, int(r["pass"]),
               len(data), data.shape[1], intervals, int(max(data[:, 31])),
               int(max(data[:, 32])), int(max(data[:, 30])), max(abs(data[:, 1])),
               max(data[:, 33]) if data.shape[1] > 33 else "", name, round(1e6 / period),
               round(period, 4), round(info[i]["TETAvg"] * 1e6, 3), round(peak, 3),
               round(info[i]["TETMaxTime"], 6), round(100 * peak / period, 3),
               round(limit, 4), round(limit - peak, 4)]


if __name__ == "__main__":
    writer = csv.writer(sys.stdout, lineterminator="\n")
    writer.writerow("run,dof,run_pass,samples,columns,extended_intervals,max_periods,"
                    "max_iterations,guard_code,peak_abs_dc_mm,peak_gamma,task,hz,"
                    "period_us,avg_us,peak_us,peak_time_s,peak_pct,limit_us,margin_us".split(","))
    for verdict in sorted(Path(__file__).parent.glob("*/verdict.mat")):
        writer.writerows(rows(verdict.parent))
