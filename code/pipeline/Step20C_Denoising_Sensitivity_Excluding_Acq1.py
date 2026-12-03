"""
Step20C_Denoising_Sensitivity_Excluding_Acq1.py

Sensitivity check for the paired denoising results.

The bilateral range-SD factors and the NLM h factors were selected in pilots
restricted to acquisition 1 (separate noise seeds 5101-5110; the main batch
used seeds 1001-20010, so no pilot realization was reused). Acquisition 1
nevertheless contributes to the reported denoising summaries. This script
recomputes every reported denoising summary with all 20 acquisitions and with
acquisitions 2-20 only, and checks whether the filter ordering changes.

Inputs (read-only):
  5.Perturbations/Denoising_Perturbation_Batch/Results/
      Denoising_AllSubjects_Quantitative_Metrics.csv
      Denoising_AllSubjects_Background_Metrics.csv

Outputs (new files only):
  Denoising_Sensitivity_Excluding_Acq1_Summary.csv
  Denoising_Sensitivity_Excluding_Acq1_Report.txt

Usage:
  python Step20C_Denoising_Sensitivity_Excluding_Acq1.py <ResultsFolder> <OutputFolder>
"""
import sys
import os
import pandas as pd

res_dir = sys.argv[1]
out_dir = sys.argv[2]
os.makedirs(out_dir, exist_ok=True)

q = pd.read_csv(os.path.join(res_dir, "Denoising_AllSubjects_Quantitative_Metrics.csv"))
b = pd.read_csv(os.path.join(res_dir, "Denoising_AllSubjects_Background_Metrics.csv"))

FILTERS = ["Gaussian", "Bilateral", "NLM"]
SEVS = ["Moderate", "High", "Very_High"]


def summarize(qs, bs, tag):
    rows = []
    dq = qs[qs.State == "Denoised"]
    db = bs[bs.State == "Denoised"]
    for sev in SEVS:
        for f in FILTERS:
            g = dq[(dq.Severity == sev) & (dq.Filter == f)]
            g9 = g[g.Diameter_mm == 9]
            g12 = g[g.Diameter_mm == 12]
            gb = db[(db.Severity == sev) & (db.Filter == f)]
            mres = g["ResidualFromClean_MeanActivity_percent"]
            xres = g["ResidualFromClean_MaxActivity_percent"]
            rows.append(dict(
                Set=tag, Severity=sev, Filter=f,
                N_outputs=len(gb),
                BG_COV_mean=gb["BackgroundCOV_percent"].mean(),
                Mean9_signed=g9["ResidualFromClean_MeanActivity_percent"].mean(),
                Max9_signed=g9["ResidualFromClean_MaxActivity_percent"].mean(),
                Mean9_meanabs=g9["ResidualFromClean_MeanActivity_percent"].abs().mean(),
                Max9_meanabs=g9["ResidualFromClean_MaxActivity_percent"].abs().mean(),
                Mean12_maxabs=g12["ResidualFromClean_MeanActivity_percent"].abs().max(),
                Mean9_maxabs=g9["ResidualFromClean_MeanActivity_percent"].abs().max(),
                Max9_maxabs=g9["ResidualFromClean_MaxActivity_percent"].abs().max(),
                AllSphere_Mean_meanabs=mres.abs().mean(),
                AllSphere_Max_meanabs=xres.abs().mean(),
            ))
    clean_cov = bs[bs.State == "Clean"]["BackgroundCOV_percent"].mean()
    return pd.DataFrame(rows), clean_cov


all20, clean20 = summarize(q, b, "All20")
ex1, clean19 = summarize(q[q.Subject != 1], b[b.Subject != 1], "Excl_Acq1")
summary = pd.concat([all20, ex1], ignore_index=True)
summary.to_csv(os.path.join(out_dir, "Denoising_Sensitivity_Excluding_Acq1_Summary.csv"),
               index=False)

# Filter ordering per endpoint (lower is better except BG COV, also lower)
endpoints = ["BG_COV_mean", "Mean9_meanabs", "Max9_meanabs",
             "AllSphere_Mean_meanabs", "AllSphere_Max_meanabs"]
lines = []
lines.append("Denoising sensitivity: all 20 acquisitions vs acquisitions 2-20")
lines.append(f"Clean background COV mean: all20 {clean20:.2f}%, excl. acq 1 {clean19:.2f}%")
changes = 0
maxdiff = 0.0
for sev in SEVS:
    for ep in endpoints:
        a = all20[all20.Severity == sev].set_index("Filter")[ep]
        e = ex1[ex1.Severity == sev].set_index("Filter")[ep]
        oa = list(a.sort_values().index)
        oe = list(e.sort_values().index)
        same = oa == oe
        changes += (not same)
        d = (e - a).abs().max()
        maxdiff = max(maxdiff, d)
        lines.append(f"{sev:10s} {ep:24s} order all20 {oa} | excl {oe} | "
                     f"{'same' if same else 'CHANGED'} | max |diff| {d:.2f}")
num_cols = [c for c in summary.columns if c not in ("Set", "Severity", "Filter", "N_outputs")]
diff = (ex1[num_cols].values - all20[num_cols].values)
lines.append("")
lines.append(f"Ordering changes: {changes} of {len(SEVS) * len(endpoints)}")
lines.append(f"Largest absolute change across all reported summaries: {abs(diff).max():.2f} "
             f"(percent or percentage points)")
with open(os.path.join(out_dir, "Denoising_Sensitivity_Excluding_Acq1_Report.txt"), "w") as fh:
    fh.write("\n".join(lines) + "\n")
print("\n".join(lines))
