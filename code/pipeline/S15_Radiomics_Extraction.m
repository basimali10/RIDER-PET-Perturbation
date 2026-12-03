function S15_Radiomics_Extraction()
% S15_Radiomics_Extraction
%
% OBJECTIVE 5A â€” MATLAB-ONLY RADIOMIC FEATURE EXTRACTION + QC
% ============================================================
%
% PURPOSE
% -------
% Extract the locked 12-feature radiomic panel from PET and CT for:
%   20 repeated RIDER phantom acquisitions
%   x 6 hot-sphere ROIs
%   x 2 modalities (PET + CT)
%
% Expected output:
%   240 rows = 20 subjects x 6 spheres x 2 modalities
%   12 radiomic features per row
%   2880 feature measurements total
%
% This version includes explicit per-ROI and overall QC.
%
% NO PYTHON / PYRADIOMICS IS USED.
%
% -------------------------------------------------------------------------
% LOCKED EXTRACTION SETTINGS
% -------------------------------------------------------------------------
%
% Spatial processing
%   - PET: native PET image + corrected PET-space mask
%   - CT : native CT image + corrected native-CT-space mask
%   - No image resampling
%   - 3-D texture calculation
%
% Discretization
%   PET:
%       fixed bin width = 1.0 kBq/mL
%       fixed bin origin = 0 kBq/mL
%
%   CT:
%       fixed bin width = 25 HU
%       fixed bin origin = -1024 HU
%
% Texture geometry
%   - GLCM: 13 unique 3-D directions, distance = 1 voxel,
%           pooled and symmetrized
%   - GLRLM: same 13 unique 3-D directions, pooled
%   - GLSZM: 26-connected 3-D zones
%
% LOCKED FEATURE PANEL (12 per ROI)
% ---------------------------------
% First-order:
%   1. Mean
%   2. Maximum
%   3. StandardDeviation
%   4. Skewness
%   5. Kurtosis
%   6. Entropy
%   7. Uniformity
%
% GLCM:
%   8. Contrast
%   9. Correlation
%  10. Homogeneity_IDM
%
% GLRLM:
%  11. ShortRunEmphasis
%
% GLSZM:
%  12. SmallAreaEmphasis
%
% -------------------------------------------------------------------------
% QC ADDED IN THIS VERSION
% -------------------------------------------------------------------------
%
% PRE-EXTRACTION QC
%   1. Required image and mask files exist.
%   2. Image and mask matrices match.
%   3. Image and mask voxel spacing match.
%   4. Image and mask affine/world transforms are compared when available.
%      SPECIAL CASE â€” Subject 1 CT reference mask:
%      "Reference Roi.nii.gz" is the authoritative mask manually defined on
%      Subject 1 CT. If its matrix and voxel spacing match Subject 1 CT but
%      its stored NIfTI affine differs, the script records that header
%      mismatch and allows extraction in voxel-index space. It does NOT
%      rewrite or modify the reference mask.
%   5. Required labels 1-6 are present.
%
% PER-ROI QC
%   6. ROI voxel count > 1.
%   7. All ROI image values are finite.
%   8. Discretization produces >=1 occupied gray level.
%   9. GLCM has at least one valid voxel pair.
%  10. GLRLM has at least one valid run.
%  11. GLSZM has at least one valid zone.
%  12. All 12 extracted features are finite.
%  13. Mathematical range checks:
%         Entropy >= 0
%         0 < Uniformity <= 1
%         Contrast >= 0
%        -1 <= Correlation <= 1
%         0 < IDM <= 1
%         0 < SRE <= 1
%         0 < SAE <= 1
%
% OUTPUT-LEVEL QC
%  14. Exactly 120 PET rows + 120 CT rows = 240 rows.
%  15. Exactly 2880 feature values.
%  16. Exactly 12/12 finite feature values per ROI.
%  17. Overall QC status is PASS only if every ROI passes all checks.
%
% -------------------------------------------------------------------------
% INPUTS
% -------------------------------------------------------------------------
%
% PET:
% I:\1.Rider Project\Raw data\Subject X\PET\Subject_X_PET.nii.gz
% I:\1.Rider Project\Raw data\Subject X\PET\
%       Subject_X_ReferenceMask_On_PET.nii.gz
%
% CT Subjects 2-20:
% I:\1.Rider Project\Raw data\Subject X\CT\Subject_X_CT.nii.gz
% I:\1.Rider Project\Raw data\Subject X\CT\
%       Subject_X_ReferenceMask_On_NativeCT.nii.gz
%
% CT Subject 1:
% I:\1.Rider Project\Raw data\Subject 1\CT\Subject_1_CT.nii.gz
% I:\1.Rider Project\Raw data\Subject 1\CT\Reference Roi.nii.gz
%
% -------------------------------------------------------------------------
% OUTPUTS
% -------------------------------------------------------------------------
% I:\1.Rider Project\output\
%
% 1) Objective5_MATLAB_Radiomics_Features_All20.csv
% 2) Objective5_MATLAB_Radiomics_QC_All20.csv
% 3) Objective5_MATLAB_Radiomics_Extraction_Summary.txt
%
% No PET, CT, mask, transform, or metadata file is modified.
% -------------------------------------------------------------------------

clc;
close all;

tAll = tic;

%% ========================================================================
% 1. Paths
% =========================================================================
projectRoot = 'I:\1.Rider Project';
rawRoot = fullfile(projectRoot,'Raw data');
outputRoot = fullfile(projectRoot,'output');

assert(isfolder(rawRoot),'Raw-data folder not found:\n%s',rawRoot);
assert(isfolder(outputRoot),'Output folder not found:\n%s',outputRoot);

outputCsv = fullfile(outputRoot,...
    'Objective5_MATLAB_Radiomics_Features_All20.csv');

qcCsv = fullfile(outputRoot,...
    'Objective5_MATLAB_Radiomics_QC_All20.csv');

outputTxt = fullfile(outputRoot,...
    'Objective5_MATLAB_Radiomics_Extraction_Summary.txt');

%% ========================================================================
% 2. Locked settings
% =========================================================================
subjects = 1:20;
labels = 1:6;
diameters = [36 27 21 16 12 9];

PET_binWidth = 1.0;       % kBq/mL
PET_binOrigin = 0.0;      % kBq/mL

CT_binWidth = 25.0;       % HU
CT_binOrigin = -1024.0;   % HU

spacingTolerance = 1e-6;
affineTolerance = 1e-5;
rangeTolerance = 1e-10;

directions13 = [ ...
     1  0  0
     0  1  0
     0  0  1
     1  1  0
     1 -1  0
     1  0  1
     1  0 -1
     0  1  1
     0  1 -1
     1  1  1
     1  1 -1
     1 -1  1
     1 -1 -1 ];

%% ========================================================================
% 3. Preflight file QC
% =========================================================================
fprintf('\n============================================================\n');
fprintf(' RIDER OBJECTIVE 5A â€” MATLAB RADIOMICS + QC\n');
fprintf('============================================================\n');
fprintf('Subjects               : 20\n');
fprintf('Hot spheres            : 6\n');
fprintf('Modalities              : PET + CT\n');
fprintf('Expected output rows    : 240\n');
fprintf('Features per row        : 12\n');
fprintf('Expected measurements   : 2880\n');
fprintf('PET bin width/origin    : 1.0 kBq/mL / 0 kBq/mL\n');
fprintf('CT bin width/origin     : 25 HU / -1024 HU\n');
fprintf('Texture dimensionality  : 3-D\n');
fprintf('GLCM/GLRLM directions   : 13 pooled directions\n');
fprintf('GLSZM connectivity      : 26\n');
fprintf('Resampling              : NONE\n\n');

for s = subjects

    petImage = fullfile(rawRoot,sprintf('Subject %d',s),'PET',...
        sprintf('Subject_%d_PET.nii.gz',s));

    petMask = fullfile(rawRoot,sprintf('Subject %d',s),'PET',...
        sprintf('Subject_%d_ReferenceMask_On_PET.nii.gz',s));

    ctImage = fullfile(rawRoot,sprintf('Subject %d',s),'CT',...
        sprintf('Subject_%d_CT.nii.gz',s));

    if s == 1
        ctMask = fullfile(rawRoot,'Subject 1','CT','Reference Roi.nii.gz');
    else
        ctMask = fullfile(rawRoot,sprintf('Subject %d',s),'CT',...
            sprintf('Subject_%d_ReferenceMask_On_NativeCT.nii.gz',s));
    end

    assert(isfile(petImage),'Missing PET image for Subject %d:\n%s',s,petImage);
    assert(isfile(petMask),'Missing PET mask for Subject %d:\n%s',s,petMask);
    assert(isfile(ctImage),'Missing CT image for Subject %d:\n%s',s,ctImage);
    assert(isfile(ctMask),'Missing CT mask for Subject %d:\n%s',s,ctMask);
end

fprintf('PRE-FLIGHT FILE QC: PASS â€” all required files found.\n\n');

%% ========================================================================
% 4. Preallocate feature table
% =========================================================================
nRowsExpected = 20 * 6 * 2;

Subject = nan(nRowsExpected,1);
Modality = strings(nRowsExpected,1);
Label = nan(nRowsExpected,1);
Diameter_mm = nan(nRowsExpected,1);
VoxelCount = nan(nRowsExpected,1);

VoxelSpacing_X_mm = nan(nRowsExpected,1);
VoxelSpacing_Y_mm = nan(nRowsExpected,1);
VoxelSpacing_Z_mm = nan(nRowsExpected,1);

BinWidth = nan(nRowsExpected,1);
BinOrigin = nan(nRowsExpected,1);
NumberOfOccupiedGrayLevels = nan(nRowsExpected,1);

FirstOrder_Mean = nan(nRowsExpected,1);
FirstOrder_Maximum = nan(nRowsExpected,1);
FirstOrder_StandardDeviation = nan(nRowsExpected,1);
FirstOrder_Skewness = nan(nRowsExpected,1);
FirstOrder_Kurtosis = nan(nRowsExpected,1);
FirstOrder_Entropy = nan(nRowsExpected,1);
FirstOrder_Uniformity = nan(nRowsExpected,1);

GLCM_Contrast = nan(nRowsExpected,1);
GLCM_Correlation = nan(nRowsExpected,1);
GLCM_Homogeneity_IDM = nan(nRowsExpected,1);

GLRLM_ShortRunEmphasis = nan(nRowsExpected,1);
GLSZM_SmallAreaEmphasis = nan(nRowsExpected,1);

%% ========================================================================
% 5. Preallocate QC table
% =========================================================================
QC_Subject = nan(nRowsExpected,1);
QC_Modality = strings(nRowsExpected,1);
QC_Label = nan(nRowsExpected,1);
QC_Diameter_mm = nan(nRowsExpected,1);

QC_MatrixMatch = false(nRowsExpected,1);
QC_SpacingMatch = false(nRowsExpected,1);
QC_AffineChecked = false(nRowsExpected,1);
QC_AffineMatch = false(nRowsExpected,1);
QC_AffineAcceptedForExtraction = false(nRowsExpected,1);
QC_AffineMaxAbsDifference = nan(nRowsExpected,1);
QC_AffineTranslationDifference_mm = nan(nRowsExpected,1);
QC_LabelPresent = false(nRowsExpected,1);

QC_VoxelCount = nan(nRowsExpected,1);
QC_VoxelCountPass = false(nRowsExpected,1);
QC_AllVoxelValuesFinite = false(nRowsExpected,1);

QC_OccupiedGrayLevels = nan(nRowsExpected,1);
QC_GrayLevelPass = false(nRowsExpected,1);

QC_GLCMPairCount = nan(nRowsExpected,1);
QC_GLCMPairsPass = false(nRowsExpected,1);

QC_GLRLMRunCount = nan(nRowsExpected,1);
QC_GLRLMRunsPass = false(nRowsExpected,1);

QC_GLSZMZoneCount = nan(nRowsExpected,1);
QC_GLSZMZonesPass = false(nRowsExpected,1);

QC_FiniteFeatureCount = nan(nRowsExpected,1);
QC_All12FeaturesFinite = false(nRowsExpected,1);
QC_FeatureRangeChecksPass = false(nRowsExpected,1);

QC_OverallPass = false(nRowsExpected,1);
QC_Notes = strings(nRowsExpected,1);

row = 0;

%% ========================================================================
% 6. Main extraction loop
% =========================================================================
for s = subjects

    fprintf('============================================================\n');
    fprintf(' SUBJECT %02d / 20\n',s);
    fprintf('============================================================\n');

    %% --------------------------------------------------------------------
    % PET
    % ---------------------------------------------------------------------
    petImagePath = fullfile(rawRoot,sprintf('Subject %d',s),'PET',...
        sprintf('Subject_%d_PET.nii.gz',s));

    petMaskPath = fullfile(rawRoot,sprintf('Subject %d',s),'PET',...
        sprintf('Subject_%d_ReferenceMask_On_PET.nii.gz',s));

    petInfo = niftiinfo(petImagePath);
    petMaskInfo = niftiinfo(petMaskPath);

    PET = double(niftiread(petImagePath)) / 1000;   % Bq/mL -> kBq/mL
    PETmask = round(double(niftiread(petMaskPath)));

    petMatrixMatch = isequal(size(PET),size(PETmask));
    assert(petMatrixMatch,'PET/mask matrix mismatch for Subject %d.',s);

    petSpacingMatch = compare_spacing(petInfo,petMaskInfo,spacingTolerance);
    assert(petSpacingMatch,'PET/mask spacing mismatch for Subject %d.',s);

    [petAffineChecked,petAffineMatch,petAffineMaxDiff,petAffineTranslationDiff] = ...
        compare_affine_if_available(petInfo,petMaskInfo,affineTolerance);

    petAffineAccepted = (~petAffineChecked) || petAffineMatch;

    if petAffineChecked
        assert(petAffineMatch,'PET/mask affine mismatch for Subject %d.',s);
    end

    for lab = labels

        labelPresent = any(PETmask(:)==lab);
        assert(labelPresent,...
            'Subject %d PET missing label %d.',s,lab);

        roiMask = PETmask == lab;

        F = calculate_radiomics_3d( ...
            PET,roiMask,PET_binWidth,PET_binOrigin,directions13);

        row = row + 1;

        % ------------------ Feature table ------------------
        Subject(row) = s;
        Modality(row) = "PET";
        Label(row) = lab;
        Diameter_mm(row) = diameters(lab);
        VoxelCount(row) = nnz(roiMask);

        pd = get_pixel_dimensions_3d(petInfo);
        VoxelSpacing_X_mm(row) = pd(1);
        VoxelSpacing_Y_mm(row) = pd(2);
        VoxelSpacing_Z_mm(row) = pd(3);

        BinWidth(row) = PET_binWidth;
        BinOrigin(row) = PET_binOrigin;
        NumberOfOccupiedGrayLevels(row) = F.nGray;

        FirstOrder_Mean(row) = F.mean;
        FirstOrder_Maximum(row) = F.maximum;
        FirstOrder_StandardDeviation(row) = F.sd;
        FirstOrder_Skewness(row) = F.skewness;
        FirstOrder_Kurtosis(row) = F.kurtosis;
        FirstOrder_Entropy(row) = F.entropy;
        FirstOrder_Uniformity(row) = F.uniformity;

        GLCM_Contrast(row) = F.glcmContrast;
        GLCM_Correlation(row) = F.glcmCorrelation;
        GLCM_Homogeneity_IDM(row) = F.glcmIDM;

        GLRLM_ShortRunEmphasis(row) = F.glrlmSRE;
        GLSZM_SmallAreaEmphasis(row) = F.glszmSAE;

        % ------------------ QC table -----------------------
        featureVector = [ ...
            F.mean,F.maximum,F.sd,F.skewness,F.kurtosis, ...
            F.entropy,F.uniformity,F.glcmContrast, ...
            F.glcmCorrelation,F.glcmIDM,F.glrlmSRE,F.glszmSAE];

        finiteCount = nnz(isfinite(featureVector));

        rangePass = feature_range_qc(F,rangeTolerance);

        QC_Subject(row) = s;
        QC_Modality(row) = "PET";
        QC_Label(row) = lab;
        QC_Diameter_mm(row) = diameters(lab);

        QC_MatrixMatch(row) = petMatrixMatch;
        QC_SpacingMatch(row) = petSpacingMatch;
        QC_AffineChecked(row) = petAffineChecked;
        QC_AffineMatch(row) = petAffineMatch;
        QC_AffineAcceptedForExtraction(row) = petAffineAccepted;
        QC_AffineMaxAbsDifference(row) = petAffineMaxDiff;
        QC_AffineTranslationDifference_mm(row) = petAffineTranslationDiff;
        QC_LabelPresent(row) = labelPresent;

        QC_VoxelCount(row) = F.voxelCount;
        QC_VoxelCountPass(row) = F.voxelCount > 1;
        QC_AllVoxelValuesFinite(row) = F.allVoxelValuesFinite;

        QC_OccupiedGrayLevels(row) = F.nGray;
        QC_GrayLevelPass(row) = F.nGray >= 1;

        QC_GLCMPairCount(row) = F.glcmPairCount;
        QC_GLCMPairsPass(row) = F.glcmPairCount > 0;

        QC_GLRLMRunCount(row) = F.glrlmRunCount;
        QC_GLRLMRunsPass(row) = F.glrlmRunCount > 0;

        QC_GLSZMZoneCount(row) = F.glszmZoneCount;
        QC_GLSZMZonesPass(row) = F.glszmZoneCount > 0;

        QC_FiniteFeatureCount(row) = finiteCount;
        QC_All12FeaturesFinite(row) = finiteCount == 12;
        QC_FeatureRangeChecksPass(row) = rangePass;

        QC_OverallPass(row) = ...
            QC_MatrixMatch(row) && ...
            QC_SpacingMatch(row) && ...
            QC_AffineAcceptedForExtraction(row) && ...
            QC_LabelPresent(row) && ...
            QC_VoxelCountPass(row) && ...
            QC_AllVoxelValuesFinite(row) && ...
            QC_GrayLevelPass(row) && ...
            QC_GLCMPairsPass(row) && ...
            QC_GLRLMRunsPass(row) && ...
            QC_GLSZMZonesPass(row) && ...
            QC_All12FeaturesFinite(row) && ...
            QC_FeatureRangeChecksPass(row);

        QC_Notes(row) = make_qc_note( ...
            petAffineChecked,petAffineMatch,false,QC_OverallPass(row));

    end

    fprintf('  PET: extraction + QC completed for labels 1-6.\n');

    %% --------------------------------------------------------------------
    % CT
    % ---------------------------------------------------------------------
    ctImagePath = fullfile(rawRoot,sprintf('Subject %d',s),'CT',...
        sprintf('Subject_%d_CT.nii.gz',s));

    if s == 1
        ctMaskPath = fullfile(rawRoot,'Subject 1','CT','Reference Roi.nii.gz');
    else
        ctMaskPath = fullfile(rawRoot,sprintf('Subject %d',s),'CT',...
            sprintf('Subject_%d_ReferenceMask_On_NativeCT.nii.gz',s));
    end

    ctInfo = niftiinfo(ctImagePath);
    ctMaskInfo = niftiinfo(ctMaskPath);

    CT = double(niftiread(ctImagePath));
    CTmaskRaw = double(niftiread(ctMaskPath));

    ctMatrixMatch = isequal(size(CT),size(CTmaskRaw));
    assert(ctMatrixMatch,'CT/mask matrix mismatch for Subject %d.',s);

    ctSpacingMatch = compare_spacing(ctInfo,ctMaskInfo,spacingTolerance);
    assert(ctSpacingMatch,'CT/mask spacing mismatch for Subject %d.',s);

    [ctAffineChecked,ctAffineMatch,ctAffineMaxDiff,ctAffineTranslationDiff] = ...
        compare_affine_if_available(ctInfo,ctMaskInfo,affineTolerance);

    ctReferenceAffineException = false;

    if s == 1 && ctAffineChecked && ~ctAffineMatch
        % The Subject-1 ROI is the authoritative reference ROI drawn on the
        % Subject-1 CT. If matrix and spacing match, retain the reference
        % mask in voxel-index space and document the header-only mismatch.
        assert(ctMatrixMatch && ctSpacingMatch, ...
            ['Subject 1 reference mask has an affine mismatch AND a matrix/' ...
             'spacing mismatch. Extraction cannot proceed safely.']);

        ctReferenceAffineException = true;
        ctAffineAccepted = true;

        fprintf(['  CT Subject 1 QC note: stored NIfTI affine differs from CT ' ...
                 'header, but matrix and voxel spacing match.\n']);
        fprintf(['  Authoritative reference mask will be used in voxel-index ' ...
                 'space; source mask is NOT modified.\n']);
        fprintf('  Max affine element difference: %.6g\n',ctAffineMaxDiff);
        fprintf('  Translation difference magnitude: %.6f mm\n',ctAffineTranslationDiff);

    else
        ctAffineAccepted = (~ctAffineChecked) || ctAffineMatch;

        if ctAffineChecked
            assert(ctAffineMatch,'CT/mask affine mismatch for Subject %d.',s);
        end
    end

    if s == 1
        uniqueMaskValues = unique(CTmaskRaw(:));
        positiveValues = uniqueMaskValues(uniqueMaskValues>0);

        if numel(positiveValues)==1
            fprintf('  CT Subject 1: binary reference mask detected.\n');
            fprintf('  Reconstructing hot-sphere labels 1-6 in memory.\n');

            CTmask = reconstruct_subject1_hot_labels( ...
                CTmaskRaw>0,ctInfo,diameters);

            fprintf('  CT Subject 1: hot-sphere labels reconstructed.\n');
        else
            CTmask = round(CTmaskRaw);
        end
    else
        CTmask = round(CTmaskRaw);
    end

    for lab = labels

        labelPresent = any(CTmask(:)==lab);
        assert(labelPresent,...
            'Subject %d CT missing label %d.',s,lab);

        roiMask = CTmask == lab;

        F = calculate_radiomics_3d( ...
            CT,roiMask,CT_binWidth,CT_binOrigin,directions13);

        row = row + 1;

        % ------------------ Feature table ------------------
        Subject(row) = s;
        Modality(row) = "CT";
        Label(row) = lab;
        Diameter_mm(row) = diameters(lab);
        VoxelCount(row) = nnz(roiMask);

        pd = get_pixel_dimensions_3d(ctInfo);
        VoxelSpacing_X_mm(row) = pd(1);
        VoxelSpacing_Y_mm(row) = pd(2);
        VoxelSpacing_Z_mm(row) = pd(3);

        BinWidth(row) = CT_binWidth;
        BinOrigin(row) = CT_binOrigin;
        NumberOfOccupiedGrayLevels(row) = F.nGray;

        FirstOrder_Mean(row) = F.mean;
        FirstOrder_Maximum(row) = F.maximum;
        FirstOrder_StandardDeviation(row) = F.sd;
        FirstOrder_Skewness(row) = F.skewness;
        FirstOrder_Kurtosis(row) = F.kurtosis;
        FirstOrder_Entropy(row) = F.entropy;
        FirstOrder_Uniformity(row) = F.uniformity;

        GLCM_Contrast(row) = F.glcmContrast;
        GLCM_Correlation(row) = F.glcmCorrelation;
        GLCM_Homogeneity_IDM(row) = F.glcmIDM;

        GLRLM_ShortRunEmphasis(row) = F.glrlmSRE;
        GLSZM_SmallAreaEmphasis(row) = F.glszmSAE;

        % ------------------ QC table -----------------------
        featureVector = [ ...
            F.mean,F.maximum,F.sd,F.skewness,F.kurtosis, ...
            F.entropy,F.uniformity,F.glcmContrast, ...
            F.glcmCorrelation,F.glcmIDM,F.glrlmSRE,F.glszmSAE];

        finiteCount = nnz(isfinite(featureVector));

        rangePass = feature_range_qc(F,rangeTolerance);

        QC_Subject(row) = s;
        QC_Modality(row) = "CT";
        QC_Label(row) = lab;
        QC_Diameter_mm(row) = diameters(lab);

        QC_MatrixMatch(row) = ctMatrixMatch;
        QC_SpacingMatch(row) = ctSpacingMatch;
        QC_AffineChecked(row) = ctAffineChecked;
        QC_AffineMatch(row) = ctAffineMatch;
        QC_AffineAcceptedForExtraction(row) = ctAffineAccepted;
        QC_AffineMaxAbsDifference(row) = ctAffineMaxDiff;
        QC_AffineTranslationDifference_mm(row) = ctAffineTranslationDiff;
        QC_LabelPresent(row) = labelPresent;

        QC_VoxelCount(row) = F.voxelCount;
        QC_VoxelCountPass(row) = F.voxelCount > 1;
        QC_AllVoxelValuesFinite(row) = F.allVoxelValuesFinite;

        QC_OccupiedGrayLevels(row) = F.nGray;
        QC_GrayLevelPass(row) = F.nGray >= 1;

        QC_GLCMPairCount(row) = F.glcmPairCount;
        QC_GLCMPairsPass(row) = F.glcmPairCount > 0;

        QC_GLRLMRunCount(row) = F.glrlmRunCount;
        QC_GLRLMRunsPass(row) = F.glrlmRunCount > 0;

        QC_GLSZMZoneCount(row) = F.glszmZoneCount;
        QC_GLSZMZonesPass(row) = F.glszmZoneCount > 0;

        QC_FiniteFeatureCount(row) = finiteCount;
        QC_All12FeaturesFinite(row) = finiteCount == 12;
        QC_FeatureRangeChecksPass(row) = rangePass;

        QC_OverallPass(row) = ...
            QC_MatrixMatch(row) && ...
            QC_SpacingMatch(row) && ...
            QC_AffineAcceptedForExtraction(row) && ...
            QC_LabelPresent(row) && ...
            QC_VoxelCountPass(row) && ...
            QC_AllVoxelValuesFinite(row) && ...
            QC_GrayLevelPass(row) && ...
            QC_GLCMPairsPass(row) && ...
            QC_GLRLMRunsPass(row) && ...
            QC_GLSZMZonesPass(row) && ...
            QC_All12FeaturesFinite(row) && ...
            QC_FeatureRangeChecksPass(row);

        QC_Notes(row) = make_qc_note( ...
            ctAffineChecked,ctAffineMatch,ctReferenceAffineException,QC_OverallPass(row));

    end

    fprintf('  CT : extraction + QC completed for labels 1-6.\n\n');
end

assert(row==nRowsExpected,...
    'Expected %d output rows; generated %d.',nRowsExpected,row);

%% ========================================================================
% 7. Construct feature output table
% =========================================================================
Results = table( ...
    Subject,Modality,Label,Diameter_mm,VoxelCount, ...
    VoxelSpacing_X_mm,VoxelSpacing_Y_mm,VoxelSpacing_Z_mm, ...
    BinWidth,BinOrigin,NumberOfOccupiedGrayLevels, ...
    FirstOrder_Mean,FirstOrder_Maximum,FirstOrder_StandardDeviation, ...
    FirstOrder_Skewness,FirstOrder_Kurtosis, ...
    FirstOrder_Entropy,FirstOrder_Uniformity, ...
    GLCM_Contrast,GLCM_Correlation,GLCM_Homogeneity_IDM, ...
    GLRLM_ShortRunEmphasis,GLSZM_SmallAreaEmphasis);

%% ========================================================================
% 8. Construct QC output table
% =========================================================================
QC = table( ...
    QC_Subject,QC_Modality,QC_Label,QC_Diameter_mm, ...
    QC_MatrixMatch,QC_SpacingMatch,QC_AffineChecked,QC_AffineMatch, ...
    QC_AffineAcceptedForExtraction,QC_AffineMaxAbsDifference, ...
    QC_AffineTranslationDifference_mm,QC_LabelPresent, ...
    QC_VoxelCount,QC_VoxelCountPass,QC_AllVoxelValuesFinite, ...
    QC_OccupiedGrayLevels,QC_GrayLevelPass, ...
    QC_GLCMPairCount,QC_GLCMPairsPass, ...
    QC_GLRLMRunCount,QC_GLRLMRunsPass, ...
    QC_GLSZMZoneCount,QC_GLSZMZonesPass, ...
    QC_FiniteFeatureCount,QC_All12FeaturesFinite, ...
    QC_FeatureRangeChecksPass,QC_OverallPass,QC_Notes, ...
    'VariableNames',{ ...
    'Subject','Modality','Label','Diameter_mm', ...
    'MatrixMatch','SpacingMatch','AffineChecked','AffineMatch', ...
    'AffineAcceptedForExtraction','AffineMaxAbsDifference', ...
    'AffineTranslationDifference_mm','LabelPresent', ...
    'VoxelCount','VoxelCountPass','AllVoxelValuesFinite', ...
    'OccupiedGrayLevels','GrayLevelPass', ...
    'GLCMPairCount','GLCMPairsPass', ...
    'GLRLMRunCount','GLRLMRunsPass', ...
    'GLSZMZoneCount','GLSZMZonesPass', ...
    'FiniteFeatureCount','All12FeaturesFinite', ...
    'FeatureRangeChecksPass','OverallPass','Notes'});

%% ========================================================================
% 9. Final output-level QC
% =========================================================================
featureVars = { ...
    'FirstOrder_Mean'
    'FirstOrder_Maximum'
    'FirstOrder_StandardDeviation'
    'FirstOrder_Skewness'
    'FirstOrder_Kurtosis'
    'FirstOrder_Entropy'
    'FirstOrder_Uniformity'
    'GLCM_Contrast'
    'GLCM_Correlation'
    'GLCM_Homogeneity_IDM'
    'GLRLM_ShortRunEmphasis'
    'GLSZM_SmallAreaEmphasis'};

featureMatrix = nan(height(Results),numel(featureVars));

for j = 1:numel(featureVars)
    featureMatrix(:,j) = Results.(featureVars{j});
end

finiteFeatureCount = nnz(isfinite(featureMatrix));
totalFeatureCount = numel(featureMatrix);
nonfiniteFeatureCount = totalFeatureCount - finiteFeatureCount;

assert(height(Results)==240,'Expected 240 output rows.');
assert(height(QC)==240,'Expected 240 QC rows.');

assert(nnz(Results.Modality=="PET")==120,'Expected 120 PET rows.');
assert(nnz(Results.Modality=="CT")==120,'Expected 120 CT rows.');

for s = subjects
    assert(nnz(Results.Subject==s & Results.Modality=="PET")==6,...
        'Subject %d PET does not have 6 rows.',s);
    assert(nnz(Results.Subject==s & Results.Modality=="CT")==6,...
        'Subject %d CT does not have 6 rows.',s);
end

allRowsPass = all(QC.OverallPass);
allFeaturesFinite = finiteFeatureCount==2880;

%% ========================================================================
% 10. Save outputs
% =========================================================================
writetable(Results,outputCsv);
writetable(QC,qcCsv);

%% ========================================================================
% 11. Summary TXT
% =========================================================================
elapsed = toc(tAll);

fid = fopen(outputTxt,'w');
assert(fid~=-1,'Could not create summary file.');

fprintf(fid,'RIDER OBJECTIVE 5A â€” MATLAB RADIOMICS EXTRACTION + QC\n');
fprintf(fid,'======================================================\n\n');

fprintf(fid,'Subjects included: 20 / 20\n');
fprintf(fid,'Hot-sphere labels per subject: 6 / 6\n');
fprintf(fid,'Modalities: PET + CT\n');
fprintf(fid,'PET rows: %d / 120\n',nnz(Results.Modality=="PET"));
fprintf(fid,'CT rows: %d / 120\n',nnz(Results.Modality=="CT"));
fprintf(fid,'Total output rows: %d / 240\n',height(Results));
fprintf(fid,'Features per row: 12\n');
fprintf(fid,'Total feature measurements: %d / 2880\n\n',totalFeatureCount);

fprintf(fid,'LOCKED MATLAB EXTRACTION SETTINGS\n');
fprintf(fid,'---------------------------------\n');
fprintf(fid,'PET image space: native PET\n');
fprintf(fid,'CT image space: native CT\n');
fprintf(fid,'Image resampling: none\n');
fprintf(fid,'Texture dimensionality: 3-D\n');
fprintf(fid,'PET fixed bin width: %.3f kBq/mL\n',PET_binWidth);
fprintf(fid,'PET fixed bin origin: %.3f kBq/mL\n',PET_binOrigin);
fprintf(fid,'CT fixed bin width: %.3f HU\n',CT_binWidth);
fprintf(fid,'CT fixed bin origin: %.3f HU\n',CT_binOrigin);
fprintf(fid,'GLCM directions: 13 unique 3-D directions, pooled and symmetrized\n');
fprintf(fid,'GLRLM directions: 13 unique 3-D directions, pooled\n');
fprintf(fid,'GLSZM connectivity: 26-connected 3-D zones\n\n');

fprintf(fid,'FEATURE PANEL\n');
fprintf(fid,'-------------\n');
for j = 1:numel(featureVars)
    fprintf(fid,'%2d. %s\n',j,featureVars{j});
end

fprintf(fid,'\nQC SUMMARY\n');
fprintf(fid,'----------\n');
fprintf(fid,'QC rows: %d / 240\n',height(QC));
fprintf(fid,'Matrix-match PASS: %d / 240\n',nnz(QC.MatrixMatch));
fprintf(fid,'Spacing-match PASS: %d / 240\n',nnz(QC.SpacingMatch));
fprintf(fid,'Affine check available: %d / 240\n',nnz(QC.AffineChecked));
fprintf(fid,'Exact affine match: %d / 240\n',nnz(QC.AffineMatch));
fprintf(fid,'Affine accepted for extraction: %d / 240\n',nnz(QC.AffineAcceptedForExtraction));
fprintf(fid,'Subject-1 CT reference-mask header exceptions: %d / 6 CT ROI rows\n', ...
    nnz(QC.Subject==1 & QC.Modality=="CT" & ~QC.AffineMatch & QC.AffineAcceptedForExtraction));
fprintf(fid,'Required label present: %d / 240\n',nnz(QC.LabelPresent));
fprintf(fid,'Voxel-count PASS: %d / 240\n',nnz(QC.VoxelCountPass));
fprintf(fid,'Finite ROI voxel values: %d / 240\n',nnz(QC.AllVoxelValuesFinite));
fprintf(fid,'Gray-level QC PASS: %d / 240\n',nnz(QC.GrayLevelPass));
fprintf(fid,'GLCM pair QC PASS: %d / 240\n',nnz(QC.GLCMPairsPass));
fprintf(fid,'GLRLM run QC PASS: %d / 240\n',nnz(QC.GLRLMRunsPass));
fprintf(fid,'GLSZM zone QC PASS: %d / 240\n',nnz(QC.GLSZMZonesPass));
fprintf(fid,'12/12 finite features: %d / 240\n',nnz(QC.All12FeaturesFinite));
fprintf(fid,'Feature range QC PASS: %d / 240\n',nnz(QC.FeatureRangeChecksPass));
fprintf(fid,'Overall ROI QC PASS: %d / 240\n',nnz(QC.OverallPass));

fprintf(fid,'\nFEATURE OUTPUT QC\n');
fprintf(fid,'-----------------\n');
fprintf(fid,'Expected feature values: 2880\n');
fprintf(fid,'Finite feature values: %d / 2880\n',finiteFeatureCount);
fprintf(fid,'Non-finite feature values: %d\n',nonfiniteFeatureCount);

fprintf(fid,'\nFILE-SAFETY QC\n');
fprintf(fid,'--------------\n');
fprintf(fid,'PET image files modified: 0\n');
fprintf(fid,'CT image files modified: 0\n');
fprintf(fid,'Mask files modified: 0\n');
fprintf(fid,'Transform files modified: 0\n');
fprintf(fid,'Metadata files modified: 0\n');
fprintf(fid,'Runtime: %.2f seconds\n',elapsed);

subject1HeaderExceptionPresent = any( ...
    QC.Subject==1 & QC.Modality=="CT" & ...
    ~QC.AffineMatch & QC.AffineAcceptedForExtraction);

if allRowsPass && allFeaturesFinite
    if subject1HeaderExceptionPresent
        fprintf(fid,['\nFINAL EXTRACTION + QC STATUS: PASS WITH DOCUMENTED ' ...
            'SUBJECT-1 REFERENCE-MASK AFFINE-HEADER EXCEPTION\n']);
    else
        fprintf(fid,'\nFINAL EXTRACTION + QC STATUS: PASS\n');
    end
else
    fprintf(fid,'\nFINAL EXTRACTION + QC STATUS: REVIEW REQUIRED\n');
    fprintf(fid,'Inspect Objective5_MATLAB_Radiomics_QC_All20.csv before repeatability analysis.\n');
end

fclose(fid);

%% ========================================================================
% 12. Console completion
% =========================================================================
fprintf('\n============================================================\n');
fprintf(' OBJECTIVE 5A EXTRACTION + QC COMPLETE\n');
fprintf('============================================================\n');
fprintf('PET rows                  : %d / 120\n',nnz(Results.Modality=="PET"));
fprintf('CT rows                   : %d / 120\n',nnz(Results.Modality=="CT"));
fprintf('Total rows                : %d / 240\n',height(Results));
fprintf('Feature values            : %d / 2880\n',totalFeatureCount);
fprintf('Finite feature values     : %d / 2880\n',finiteFeatureCount);
fprintf('Overall QC PASS rows      : %d / 240\n',nnz(QC.OverallPass));

if allRowsPass && allFeaturesFinite
    if subject1HeaderExceptionPresent
        fprintf('FINAL STATUS              : PASS WITH DOCUMENTED SUBJECT-1 AFFINE-HEADER EXCEPTION\n');
    else
        fprintf('FINAL STATUS              : PASS\n');
    end
else
    fprintf('FINAL STATUS              : REVIEW REQUIRED\n');
end

fprintf('Runtime                   : %.2f s\n\n',elapsed);

fprintf('Feature CSV:\n%s\n\n',outputCsv);
fprintf('QC CSV:\n%s\n\n',qcCsv);
fprintf('Summary:\n%s\n\n',outputTxt);

fprintf('No image, mask, transform, or metadata file was modified.\n');
fprintf('============================================================\n');

end


%% =========================================================================
% LOCAL FUNCTION: calculate complete 12-feature panel
% ==========================================================================
function F = calculate_radiomics_3d(imageVolume,roiMask,binWidth,binOrigin,directions13)

roiMask = logical(roiMask);

F.voxelCount = nnz(roiMask);
assert(F.voxelCount>=2,'ROI contains fewer than 2 voxels.');

% Crop to ROI bounding box.
[r,c,z] = ind2sub(size(roiMask),find(roiMask));

r1 = min(r); r2 = max(r);
c1 = min(c); c2 = max(c);
z1 = min(z); z2 = max(z);

img = imageVolume(r1:r2,c1:c2,z1:z2);
mask = roiMask(r1:r2,c1:c2,z1:z2);

xAll = double(img(mask));
F.allVoxelValuesFinite = all(isfinite(xAll));

assert(F.allVoxelValuesFinite,...
    'ROI contains non-finite image values.');

x = xAll;

% -------------------------------------------------------------------------
% First-order
% -------------------------------------------------------------------------
mu = mean(x);
mx = max(x);
sdSample = std(x,0);  % sample SD, N-1

centered = x - mu;
m2 = mean(centered.^2);

if m2 > 0
    skewVal = mean(centered.^3) / (m2^(3/2));
    kurtVal = mean(centered.^4) / (m2^2); % Pearson kurtosis
else
    skewVal = 0;
    kurtVal = 0;
end

% -------------------------------------------------------------------------
% Fixed-bin-width discretization
% -------------------------------------------------------------------------
rawBins = floor((img - binOrigin) ./ binWidth);

roiRawBins = rawBins(mask);
minOccupiedBin = min(roiRawBins);

shifted = roiRawBins - minOccupiedBin + 1;

assert(all(isfinite(shifted)) && all(shifted>=1),...
    'Invalid gray-level discretization.');

assert(max(shifted) <= double(intmax('uint16')),...
    'Too many discretized gray levels for uint16 storage.');

G = zeros(size(img),'uint16');
G(mask) = uint16(shifted);

nGray = double(max(G(mask)));
assert(nGray>=1,'No occupied gray levels after discretization.');

counts = accumarray(double(G(mask)),1,[nGray 1]);
p = counts / sum(counts);
pNonzero = p(p>0);

entropyVal = -sum(pNonzero .* log2(pNonzero));
uniformityVal = sum(p.^2);

% -------------------------------------------------------------------------
% Textures + texture QC counts
% -------------------------------------------------------------------------
[glcmContrast,glcmCorrelation,glcmIDM,glcmPairCount] = ...
    glcm_features_3d(G,mask,nGray,directions13);

[glrlmSRE,glrlmRunCount] = ...
    glrlm_sre_3d(G,mask,nGray,directions13);

[glszmSAE,glszmZoneCount] = ...
    glszm_sae_3d(G,mask,nGray);

% -------------------------------------------------------------------------
% Return
% -------------------------------------------------------------------------
F.mean = mu;
F.maximum = mx;
F.sd = sdSample;
F.skewness = skewVal;
F.kurtosis = kurtVal;
F.entropy = entropyVal;
F.uniformity = uniformityVal;

F.glcmContrast = glcmContrast;
F.glcmCorrelation = glcmCorrelation;
F.glcmIDM = glcmIDM;
F.glrlmSRE = glrlmSRE;
F.glszmSAE = glszmSAE;

F.nGray = nGray;
F.glcmPairCount = glcmPairCount;
F.glrlmRunCount = glrlmRunCount;
F.glszmZoneCount = glszmZoneCount;

end


%% =========================================================================
% LOCAL FUNCTION: GLCM + pair count
% ==========================================================================
function [contrastVal,correlationVal,idmVal,totalPairs] = ...
    glcm_features_3d(G,mask,nGray,directions13)

Pcounts = zeros(nGray,nGray);

sz = size(G);
[rr,cc,zz] = ind2sub(sz,find(mask));

for d = 1:size(directions13,1)

    dr = directions13(d,1);
    dc = directions13(d,2);
    dz = directions13(d,3);

    for q = 1:numel(rr)

        r1 = rr(q); c1 = cc(q); z1 = zz(q);

        r2 = r1 + dr;
        c2 = c1 + dc;
        z2 = z1 + dz;

        if r2<1 || r2>sz(1) || ...
           c2<1 || c2>sz(2) || ...
           z2<1 || z2>sz(3)
            continue;
        end

        if ~mask(r2,c2,z2)
            continue;
        end

        g1 = double(G(r1,c1,z1));
        g2 = double(G(r2,c2,z2));

        if g1<1 || g2<1
            continue;
        end

        Pcounts(g1,g2) = Pcounts(g1,g2) + 1;
        Pcounts(g2,g1) = Pcounts(g2,g1) + 1;
    end
end

totalPairs = sum(Pcounts(:));

if totalPairs==0
    contrastVal = NaN;
    correlationVal = NaN;
    idmVal = NaN;
    return;
end

P = Pcounts / totalPairs;

[iGrid,jGrid] = ndgrid(1:nGray,1:nGray);

contrastVal = sum(sum(((iGrid-jGrid).^2) .* P));
idmVal = sum(sum(P ./ (1 + (iGrid-jGrid).^2)));

piMarginal = sum(P,2);
pjMarginal = sum(P,1);

muI = sum((1:nGray)' .* piMarginal);
muJ = sum((1:nGray) .* pjMarginal);

sigmaI = sqrt(sum((((1:nGray)'-muI).^2) .* piMarginal));
sigmaJ = sqrt(sum((((1:nGray)-muJ).^2) .* pjMarginal));

if sigmaI>0 && sigmaJ>0
    correlationVal = sum(sum( ...
        ((iGrid-muI).*(jGrid-muJ).*P))) / (sigmaI*sigmaJ);
else
    correlationVal = 1;
end

end


%% =========================================================================
% LOCAL FUNCTION: GLRLM SRE + run count
% ==========================================================================
function [sre,nRuns] = glrlm_sre_3d(G,mask,nGray,directions13)

sz = size(G);
maxRun = max(sz);

R = zeros(nGray,maxRun);

[rr,cc,zz] = ind2sub(sz,find(mask));

for d = 1:size(directions13,1)

    dr = directions13(d,1);
    dc = directions13(d,2);
    dz = directions13(d,3);

    for q = 1:numel(rr)

        r = rr(q); c = cc(q); z = zz(q);
        g = double(G(r,c,z));

        rp = r - dr;
        cp = c - dc;
        zp = z - dz;

        predecessorSame = false;

        if rp>=1 && rp<=sz(1) && ...
           cp>=1 && cp<=sz(2) && ...
           zp>=1 && zp<=sz(3)

            predecessorSame = mask(rp,cp,zp) && ...
                double(G(rp,cp,zp))==g;
        end

        if predecessorSame
            continue;
        end

        runLength = 1;

        rn = r + dr;
        cn = c + dc;
        zn = z + dz;

        while rn>=1 && rn<=sz(1) && ...
              cn>=1 && cn<=sz(2) && ...
              zn>=1 && zn<=sz(3) && ...
              mask(rn,cn,zn) && ...
              double(G(rn,cn,zn))==g

            runLength = runLength + 1;

            rn = rn + dr;
            cn = cn + dc;
            zn = zn + dz;
        end

        R(g,runLength) = R(g,runLength) + 1;
    end
end

nRuns = sum(R(:));

if nRuns==0
    sre = NaN;
    return;
end

j = 1:size(R,2);
weights = 1 ./ (j.^2);

weightedR = R .* repmat(weights,size(R,1),1);
sre = sum(weightedR(:)) / nRuns;

end


%% =========================================================================
% LOCAL FUNCTION: GLSZM SAE + zone count
% ==========================================================================
function [sae,totalZones] = glszm_sae_3d(G,mask,nGray)

totalZones = 0;
weightedZoneSum = 0;

for g = 1:nGray

    levelMask = mask & (G==g);

    if ~any(levelMask(:))
        continue;
    end

    sizes = connected_component_sizes_26(levelMask);

    if isempty(sizes)
        continue;
    end

    totalZones = totalZones + numel(sizes);
    weightedZoneSum = weightedZoneSum + sum(1 ./ (double(sizes).^2));
end

if totalZones==0
    sae = NaN;
else
    sae = weightedZoneSum / totalZones;
end

end


%% =========================================================================
% LOCAL FUNCTION: feature mathematical range QC
% ==========================================================================
function pass = feature_range_qc(F,tol)

checks = true(7,1);

checks(1) = F.entropy >= -tol;
checks(2) = F.uniformity > 0-tol && F.uniformity <= 1+tol;
checks(3) = F.glcmContrast >= -tol;
checks(4) = F.glcmCorrelation >= -1-tol && F.glcmCorrelation <= 1+tol;
checks(5) = F.glcmIDM > 0-tol && F.glcmIDM <= 1+tol;
checks(6) = F.glrlmSRE > 0-tol && F.glrlmSRE <= 1+tol;
checks(7) = F.glszmSAE > 0-tol && F.glszmSAE <= 1+tol;

pass = all(checks);

end


%% =========================================================================
% LOCAL FUNCTION: QC note
% ==========================================================================
function note = make_qc_note(affineChecked,affineMatch,referenceException,overallPass)

if ~overallPass
    note = "REVIEW REQUIRED";
    return;
end

if referenceException
    note = "PASS; Subject-1 authoritative reference mask used in voxel-index space; stored affine header differs from CT";
elseif affineChecked && affineMatch
    note = "PASS";
elseif ~affineChecked
    note = "PASS; affine unavailable in NIfTI header, matrix+spacing checked";
else
    note = "PASS";
end

end


%% =========================================================================
% LOCAL FUNCTION: compare voxel spacing
% ==========================================================================
function match = compare_spacing(infoA,infoB,tol)

a = get_pixel_dimensions_3d(infoA);
b = get_pixel_dimensions_3d(infoB);

match = all(abs(a-b) <= tol);

end


%% =========================================================================
% LOCAL FUNCTION: compare affine if both headers expose Transform.T
% ==========================================================================
function [checked,match,maxAbsDifference,translationDifferenceMM] = ...
    compare_affine_if_available(infoA,infoB,tol)

checked = false;
match = false;
maxAbsDifference = NaN;
translationDifferenceMM = NaN;

try
    hasA = isfield(infoA,'Transform') && ...
        ~isempty(infoA.Transform) && ...
        isprop(infoA.Transform,'T');

    hasB = isfield(infoB,'Transform') && ...
        ~isempty(infoB.Transform) && ...
        isprop(infoB.Transform,'T');

    if hasA && hasB
        A = double(infoA.Transform.T);
        B = double(infoB.Transform.T);

        if isequal(size(A),size(B)) && all(isfinite(A(:))) && all(isfinite(B(:)))
            checked = true;
            delta = A-B;
            maxAbsDifference = max(abs(delta(:)));
            match = maxAbsDifference <= tol;

            % MATLAB affine3d convention stores translation in row 4,
            % columns 1:3 for Transform.T.
            if size(A,1)>=4 && size(A,2)>=3
                translationDifferenceMM = norm(A(4,1:3)-B(4,1:3));
            end
        end
    end
catch
    checked = false;
    match = false;
    maxAbsDifference = NaN;
    translationDifferenceMM = NaN;
end

end


%% =========================================================================
% LOCAL FUNCTION: 26-connected component sizes
% ==========================================================================
function sizes = connected_component_sizes_26(BW)

BW = logical(BW);
sz = size(BW);

visited = false(sz);
foreground = find(BW);

if isempty(foreground)
    sizes = [];
    return;
end

neighborOffsets = zeros(26,3);
k = 0;

for dr = -1:1
    for dc = -1:1
        for dz = -1:1
            if dr==0 && dc==0 && dz==0
                continue;
            end
            k = k + 1;
            neighborOffsets(k,:) = [dr dc dz];
        end
    end
end

sizes = zeros(0,1);

for seedIndex = foreground(:)'

    if visited(seedIndex)
        continue;
    end

    [sr,sc,sz0] = ind2sub(sz,seedIndex);

    queue = zeros(nnz(BW),3);
    head = 1;
    tail = 1;

    queue(1,:) = [sr sc sz0];
    visited(sr,sc,sz0) = true;

    componentSize = 0;

    while head <= tail

        r = queue(head,1);
        c = queue(head,2);
        z = queue(head,3);
        head = head + 1;

        componentSize = componentSize + 1;

        for n = 1:26

            rn = r + neighborOffsets(n,1);
            cn = c + neighborOffsets(n,2);
            zn = z + neighborOffsets(n,3);

            if rn<1 || rn>sz(1) || ...
               cn<1 || cn>sz(2) || ...
               zn<1 || zn>sz(3)
                continue;
            end

            if BW(rn,cn,zn) && ~visited(rn,cn,zn)
                tail = tail + 1;
                queue(tail,:) = [rn cn zn];
                visited(rn,cn,zn) = true;
            end
        end
    end

    sizes(end+1,1) = componentSize; %#ok<AGROW>
end

end


%% =========================================================================
% LOCAL FUNCTION: reconstruct Subject-1 hot labels 1-6 in memory
% ==========================================================================
function labeledMask = reconstruct_subject1_hot_labels(binaryMask,niftiInfo,targetDiameters)

binaryMask = logical(binaryMask);

components = connected_components_indices_26(binaryMask);

assert(numel(components)>=8,...
    ['Subject-1 reference mask was expected to contain at least 8 ' ...
     'disconnected spherical components; found %d.'],numel(components));

pd = get_pixel_dimensions_3d(niftiInfo);
voxelVolume = prod(pd);

nComp = numel(components);
eqDiameter = nan(nComp,1);

for c = 1:nComp
    volumeMM3 = numel(components{c}) * voxelVolume;
    eqDiameter(c) = (6*volumeMM3/pi)^(1/3);
end

labeledMask = zeros(size(binaryMask),'uint8');
available = true(nComp,1);

for lab = 1:6

    target = targetDiameters(lab);

    diffs = abs(eqDiameter-target);
    diffs(~available) = inf;

    [bestDiff,bestComp] = min(diffs);

    assert(isfinite(bestDiff) && bestDiff<=1.5,...
        ['Unable to identify Subject-1 component for label %d (%d mm). ' ...
         'Nearest equivalent-diameter difference = %.3f mm.'],...
         lab,target,bestDiff);

    labeledMask(components{bestComp}) = uint8(lab);
    available(bestComp) = false;

    fprintf('    Label %d -> target %2d mm | component equivalent diameter %.3f mm\n',...
        lab,target,eqDiameter(bestComp));
end

for lab = 1:6
    assert(any(labeledMask(:)==lab),...
        'Subject-1 reconstructed label %d is missing.',lab);
end

end


%% =========================================================================
% LOCAL FUNCTION: connected component index lists, 26 connectivity
% ==========================================================================
function components = connected_components_indices_26(BW)

BW = logical(BW);
sz = size(BW);

visited = false(sz);
foreground = find(BW);

neighborOffsets = zeros(26,3);
k = 0;

for dr = -1:1
    for dc = -1:1
        for dz = -1:1
            if dr==0 && dc==0 && dz==0
                continue;
            end
            k = k + 1;
            neighborOffsets(k,:) = [dr dc dz];
        end
    end
end

components = cell(0,1);

for seedIndex = foreground(:)'

    if visited(seedIndex)
        continue;
    end

    [sr,sc,sz0] = ind2sub(sz,seedIndex);

    queue = zeros(nnz(BW),3);
    componentIndices = zeros(nnz(BW),1);

    head = 1;
    tail = 1;
    count = 0;

    queue(1,:) = [sr sc sz0];
    visited(sr,sc,sz0) = true;

    while head <= tail

        r = queue(head,1);
        c = queue(head,2);
        z = queue(head,3);
        head = head + 1;

        count = count + 1;
        componentIndices(count) = sub2ind(sz,r,c,z);

        for n = 1:26

            rn = r + neighborOffsets(n,1);
            cn = c + neighborOffsets(n,2);
            zn = z + neighborOffsets(n,3);

            if rn<1 || rn>sz(1) || ...
               cn<1 || cn>sz(2) || ...
               zn<1 || zn>sz(3)
                continue;
            end

            if BW(rn,cn,zn) && ~visited(rn,cn,zn)
                tail = tail + 1;
                queue(tail,:) = [rn cn zn];
                visited(rn,cn,zn) = true;
            end
        end
    end

    components{end+1,1} = componentIndices(1:count); %#ok<AGROW>
end

end


%% =========================================================================
% LOCAL FUNCTION: safe 3-D pixel dimensions
% ==========================================================================
function pd = get_pixel_dimensions_3d(info)

pd = double(info.PixelDimensions(:)');

if numel(pd)<3
    pd(3) = 1;
end

pd = pd(1:3);

assert(all(isfinite(pd)) && all(pd>0),...
    'Invalid NIfTI PixelDimensions.');

end

