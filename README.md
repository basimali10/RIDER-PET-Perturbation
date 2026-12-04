# RIDER Phantom PET/CT: repeatability and perturbation sensitivity

[![DOI](https://zenodo.org/badge/DOI/10.5281/zenodo.24815822.svg)](https://doi.org/10.5281/zenodo.24815822)

Code, region-of-interest (ROI) masks, rigid transforms, quality-control (QC) outputs and numerical results for the study:

> *Repeatability and sensitivity of quantitative and radiomic PET/CT measurements to registration, ROI, noise and denoising perturbations in the RIDER phantom* (manuscript under review).

The analysis uses the public **RIDER Phantom PET-CT** collection from The Cancer Imaging Archive (TCIA): 20 repeated PET/CT acquisitions of one Ge-68 NEMA NU-2–type phantom with six hot spheres.

---

## Authors

- **Muhammad Basim Ali** (first and corresponding author): Department of Biomedical Engineering, Air University, Islamabad, Pakistan. ba639330@gmail.com
- **Muhammad Aleem Khan**: Department of Nuclear Medicine, Ibn Sina Hospital, Kuwait City, Kuwait. draleemkhan@yahoo.com, ORCID [0000-0001-5576-0304](https://orcid.org/0000-0001-5576-0304)
- **Musfirah Fatima**: International Islamic Medical College, Rawalpindi, Pakistan. musfirahfatima46@gmail.com

---

## Data source (not redistributed here)

The original images are **not** included. Download them from TCIA:

- Muzi P, Wanner M, Kinahan P. *Data From RIDER PHANTOM PET-CT* (Version 2). The Cancer Imaging Archive; 2015. https://doi.org/10.7937/K9/TCIA.2015.8WG2KN4W
- Clark K, Vendt B, Smith K, et al. The Cancer Imaging Archive (TCIA): maintaining and operating a public information repository. *J Digit Imaging*. 2013;26(6):1045-1057. https://doi.org/10.1007/s10278-013-9622-7

Derived image volumes (registered CTs, CT resampled to PET, noise-perturbed and denoised PET) are also not included. They can be regenerated from the code, the transforms in `data/transforms/` and the recorded random seeds.

---

## Workflow: code and outputs

```mermaid
flowchart TD
    TCIA[("TCIA RIDER Phantom PET-CT<br/>20 PET/CT acquisitions<br/>(download separately)")]

    subgraph S1["1 · Data audit"]
        A01["S01–S04 DICOM integrity,<br/>metadata, annotation, geometry"]
    end
    subgraph S2["2 · Registration and ROI mapping"]
        R0["development_superseded/<br/>RIDER_Rigid_Register_CTs_To_Subject1"]
        R05["S05 Sphere-guided rigid refinement"]
        R06["S06 Targeted correction<br/>(acq. 8, 16, 20)"]
        R05B["Step05B Overlap recheck in HU"]
        M07["S07 ROIs → native CT"]
        M08["S08 ROIs → native PET grid"]
        Q09["S09 CT → PET resampling (QC only)"]
    end
    subgraph S3["3 · Baseline quantification"]
        P10["S10–S14 PET quantification,<br/>derived metrics, RC95, ICC, percentiles"]
        F15["S15–S16 PET and CT radiomics<br/>and repeatability"]
    end
    subgraph S4["4 · Controlled perturbations"]
        X17["S17 Registration"]
        X18["S18 ROI volume"]
        X19["S19 Gaussian noise"]
        D20["S20 / Step20 Denoising<br/>Gaussian · bilateral · NLM"]
        D20A["Step20A NLM pilot (acq. 1)"]
        D20B["Step20B_v3 Final NLM rerun"]
        D20C["Step20C Sensitivity<br/>excluding acq. 1"]
        PIL["pilots/ Acquisition-1 pilots<br/>(bilateral factors, severities)"]
    end
    subgraph S5["5 · Figures"]
        FIG["figures/ RIDER_Generate_Publication_Figures<br/>+ RIDER_Lock_Final_Publication_Figures"]
    end
    subgraph S6["6 · Revision checks (Run_Revision_Checks)"]
        V21["Step21 Achieved ROI volume changes"]
        V22["Step22 Boundary-voxel fraction"]
        V23["Step23 Unfiltered denoising comparator"]
        V24["Step24 36-mm profile and activity scale"]
        V25["Step25 Registration sphere displacement"]
        V26["Step26 rRC95 exceedance"]
    end

    TCIA --> A01 --> OA[/"results/output/Data_Audit"/]
    TCIA --> R0 --> T1[/"data/transforms/*_To_Subject1.mat"/]
    T1 --> R05 --> R06 --> T2[/"data/transforms/*_InternalSphereCorrected.mat"/]
    R05 --> OR[/"results/output/Rigid_CT_Registration/QC"/]
    R06 --> OR
    T1 --> R05B
    T2 --> R05B --> OR
    T2 --> M07 --> MK[/"data/masks/Acquisition_XX"/]
    M07 --> OR
    MK --> M08 --> MK
    M08 --> OP[/"results/output/PET_Quantification/Alignment_QC_All20"/]
    Q09 --> OP
    MK --> P10 --> OB[/"results/output/PET_Quantification/Batch_All20"/]
    MK --> F15 --> ORad[/"results/output/Radiomics Extraction"/]
    MK --> X17 & X18 & X19
    X17 --> OX[/"results/perturbations/Registration Perturbation Batch"/]
    X18 --> OX2[/"results/perturbations/ROI_Perturbation_Batch"/]
    X19 --> OX3[/"results/perturbations/Noise_Perturbation_Batch"/]
    X19 --> D20 --> OD[/"results/perturbations/Denoising_Perturbation_Batch"/]
    D20A --> D20B --> OD
    D20A --> ON[/"results/perturbations/Denoising_NLM_Optimization_Pilot"/]
    PIL --> OPil[/"results/perturbations/Pilot_Perturbation"/]
    PIL -. "bilateral factors" .-> D20
    OD --> D20C --> OD
    OB & ORad & OX & OX2 & OX3 & OD --> FIG
    FIG --> NS[/"figures/numerical_summaries"/]
    FIG --> FF[/"figures/final"/]
    OX2 --> V21
    MK --> V22 & V25
    OD --> V23
    OB --> V24
    OX --> V25
    OB & OX & OX2 & OX3 & OD --> V26
    V21 & V22 & V23 & V24 & V25 & V26 --> OV[/"results/output/Revision_*"/]
```

Rectangles are scripts in `code/`; slanted boxes are folders in this repository. Solid arrows show inputs and outputs; the dotted arrow marks a parameter choice carried from a pilot into the main batch.

---

## Repository layout

```
code/
  pipeline/                  Final analysis scripts (S01–S20, Step05B, Step20A–C) and revision checks (Step21–Step26)
  pilots/                    Acquisition-1 pilot scripts used to choose perturbation and filter settings
  development_superseded/    Earlier versions kept for traceability (one is still needed, see below)
  figures/                   Figure and summary-table regeneration, and the figure-lock script
data/
  masks/Acquisition_XX/      Reference ROI masks: on native CT and on native PET, labels 1–8
  transforms/                Rigid CT-to-acquisition-1 transforms (original and corrected), .mat
results/
  output/                    DICOM audits, registration QC, PET quantification, radiomics,
                             revision checks (Revision_*) and their run log
  perturbations/             Registration, ROI, noise and denoising batch results; pilot results
figures/
  final/                     Locked final figures (PDF + PNG preview), legends, manifest
    generation_record/       Run notes and input inventory from the figure-generation run (4 Oct 2026)
  numerical_summaries/       CSV tables underlying every figure and table
```

### ROI labels
Labels 1–6 are the hot-sphere analysis ROIs with diameters 36, 27, 21, 16, 12 and 9 mm (1 mm smaller than the physical spheres). Labels 7 and 8 are the two 20-mm background ROIs (7 = central).

---

## Pipeline (`code/pipeline/`)

| Step | Script | Purpose |
|---|---|---|
| 01–04 | `S01_DICOM_Integrity` … `S04_DICOM_Geometry_Audit` | DICOM integrity, metadata, annotation-object and geometry audits |
| 05 | `S05_CT_Rigid_Registration` | Sphere-guided rigid refinement of each CT to acquisition 1 (starts from the original transforms, see note below) |
| 06 | `S06_CT_Targeted_Corrections` | Targeted second-pass recheck of acquisitions 8, 16 and 20: about 5 mm z-translation applied to 8 and 20; no change needed for 16 (CT only) |
| 07 | `S07_Propagate_ROIs_To_NativeCT` | Inverse-transform the reference ROIs to each native CT (nearest neighbour) |
| 08 | `S08_Map_ROIs_To_NativePET` | Map CT masks to the native PET grid via physical coordinates (PET never resampled) |
| 09 | `S09_Resample_CT_To_PET_QC` | CT resampled to PET, for visual alignment QC only |
| 10–14 | `S10_PET_Quantification` … `S14_PET_Percentiles` | PET quantification, derived metrics, repeatability (RC95), ICC(2,1), percentiles |
| 15–16 | `S15_Radiomics_Extraction`, `S16_Radiomics_Repeatability` | PET and CT radiomic features (12 features) and their repeatability |
| 17–19 | `S17_Registration_…`, `S18_ROI_…`, `S19_Noise_Perturbation_Batch` | Controlled registration, ROI-volume and noise perturbations (seeded) |
| 20 | `S20_Denoising_Batch`, `Step20_Denoising_Resume` | Gaussian, bilateral and NLM denoising of the 600 noisy images |
| 20A | `Step20A_NLM_Optimization_Pilot` | Acquisition-1 NLM strength pilot |
| 20B | `Step20B_Optimized_NLM_Update_v3` | Final NLM rerun with the selected factors (v1, v2 kept for traceability) |
| 05B | `Step05B_Registration_Overlap_HU_Recheck` | Post hoc recheck of whole-phantom Dice/Jaccard with the threshold in true HU |
| 20C | `Step20C_Denoising_Sensitivity_Excluding_Acq1.py` | Post hoc sensitivity of all denoising summaries to excluding acquisition 1 |
| 21 | `Step21_Achieved_ROI_Summary` | Requested vs achieved ROI volume change for every S18 mask (Supplementary Table S19) |
| 22 | `Step22_Boundary_Voxel_Fraction` | Fraction of each ROI's PET voxels lying on its boundary |
| 23 | `Step23_Denoising_Unfiltered_Comparator` | Unfiltered noisy input beside the three filters; revised Figure 4 and Table 3 rows |
| 24 | `Step24_Sphere36_Profile_And_Scaling_Check` | 36-mm profiles and core/shell recovery; measured vs nominal background; PET scale checks |
| 25 | `Step25_Registration_Sphere_Displacement` | Physical sphere-centre displacement implied by each S17 transform |
| 26 | `Step26_RC95_Exceedance` | How often each perturbation exceeded the baseline rRC95 of the same sphere and endpoint |

`Active_Code_Rename_Map.csv` maps each script to its original development file name. The scripts were numbered `01_…`–`20_…` during development; in this repository they carry an `S` prefix (`S01_…`–`S20_…`) because MATLAB function and script names must start with a letter.

**Note on figures.** `code/figures/RIDER_Generate_Publication_Figures.m` regenerates the ten tables in `figures/numerical_summaries/` and Figures 1–6 from the files in `results/`, then compares every regenerated table with the locked version and writes `Summary_Comparison_To_Locked.csv` and `Consistency_Checks.csv`. The original figure script used on 4 October 2026 was not preserved; this script was rebuilt from the locked tables, legends and run notes (`figures/final/generation_record/`). The 3 December 2026 regeneration run is recorded there in `Regeneration_Run_Notes_20261203.txt`, `Summary_Comparison_To_Locked.csv` and `Consistency_Checks.csv`. The locked figure files in `figures/final/` remain the published versions; `RIDER_Lock_Final_Publication_Figures.m` verified, hashed and locked them.

**Note on step S05.** The original whole-volume rigid transforms (`data/transforms/*_RigidTransform_To_Subject1.mat`) were produced by `code/development_superseded/RIDER_Rigid_Register_CTs_To_Subject1.m` (MATLAB `imregconfig('monomodal')` defaults). Step S05 loads these and adds the sphere-guided correction (`*_InternalSphereCorrected.mat`).

**Note on CT units in the radiomics outputs.** In `results/output/Radiomics Extraction/`, CT values are in stored units (HU + 1024), not HU. The column `BinOrigin = -1024` and the line "CT fixed bin origin: -1024.000 HU" in the extraction summary refer to that stored scale, so the executed CT bin origin is −2048 HU (bin width 25 HU; edges 1 HU off a −1024 HU grid). To express the CT `FirstOrder_Mean` and `FirstOrder_Maximum` in HU, subtract 1024. All other CT features (SD, skewness, kurtosis, entropy, uniformity, texture) are unaffected by the offset. See Supplementary Methods S8.

---

## Revision checks (Step21–Step26)

These scripts were added during internal review. They only read the stored outputs (and, for Step24, the native PET images) and write to new `results/output/Revision_*` folders; no existing result is changed. They locate the repository from their own position, so no paths need editing. Run all six at once in MATLAB:

```matlab
run('<repository>/code/pipeline/Run_Revision_Checks.m')
% or, with a different raw-data folder and the original DICOM download:
% Run_Revision_Checks('<folder with Subject 1..20>', '<folder containing manifest-RpzaqzBE6198993297250302512>')
```

The run of 4 December 2026 is recorded in `results/output/Revision_Run_Log_20261204_100618.txt`. All built-in checks passed. These include agreement of every recomputed mean change with the locked tables in `figures/numerical_summaries/`, and of the masks with the clean masks used by S17 and S18. Step24 was run without the original DICOM files, so its voxel-by-voxel NIfTI–DICOM comparison is marked as skipped in that log. `Figure_4_Revised` (PDF and PNG) is in `results/output/Revision_Denoising_Comparator/`.

---

## Requirements

- MATLAB R2024a (24.1) with Image Processing Toolbox 24.1 (developed on Windows 10).
- Python ≥ 3.8 with `pandas`, for `Step20C_…py` only.

## Before running

1. **Paths.** Each script S01–S20 sets `projectRoot = 'I:\1.Rider Project'` and uses the folder names from development (`Raw data`, `output`, `Pilot_Perturbation`, …). Edit `projectRoot` and the sub-folder names to match your copy of the TCIA data and this repository. The revision checks (Step21–Step26) need no editing (see above).
2. **CT intensity scaling.** CT NIfTI files carry `scl_inter = −1024`, which `niftiread` does not apply. Stored CT values are therefore HU + 1024. The manuscript and Supplementary Methods S4 and S8 describe how this affects CT radiomics binning and the whole-phantom overlap QC; `Step05B` recomputes the overlap with the threshold converted correctly.
3. **Random seeds** for every perturbation realization are recorded in the QC result files and in the scripts, so all perturbations can be regenerated exactly.

---

## Use of AI assistance

ChatGPT (OpenAI; July–November 2026) and Claude (Opus 5.5, Anthropic; November–December 2026) assisted with drafting and debugging the MATLAB and Python code, checking consistency between reported results and stored outputs, checking references, and suggesting initial wording. All code was run by the corresponding author in MATLAB R2024a (and Python for `Step20C`); no AI tool accessed the source data or executed the analyses. The regeneration check is recorded in `figures/final/generation_record/`: 10 of 10 numerical summaries matched the locked tables (`Summary_Comparison_To_Locked.csv`) and 13 of 13 consistency checks passed (`Consistency_Checks.csv`).

## Citation

If you use this code or these masks, please cite the article (citation to be added on publication) and the TCIA dataset and TCIA references above.

## License

Code: MIT License (see `LICENSE`). ROI masks, transforms, results and figures: CC BY 4.0.
