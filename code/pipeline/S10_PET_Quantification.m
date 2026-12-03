function S10_PET_Quantification()
% S10_PET_Quantification
%
% STAGE 1 â€” PET QUANTITATIVE EXTRACTION AFTER FINAL SPATIAL LOCK
% ==============================================================
%
% PURPOSE
% -------
% Re-extract PET activity-concentration statistics from the FINAL corrected
% PET-space ROI masks for Subjects 1-20.
%
% INPUTS
% ------
% Native PET:
%   I:\1.Rider Project\Raw data\Subject N\PET\Subject_N_PET.nii.gz
%
% Final corrected PET-space mask:
%   I:\1.Rider Project\Raw data\Subject N\PET\
%       Subject_N_ReferenceMask_On_PET.nii.gz
%
% OUTPUT FOLDER
% -------------
% Existing folder only:
%   I:\1.Rider Project\output\PET_Quantification\Batch_All20
%
% OUTPUTS
% -------
%   Corrected_PET_ROI_Statistics_All20.csv
%   Corrected_PET_Subject_QC_All20.csv
%   Corrected_PET_Quantification_Summary.txt
%
% STATISTICS EXTRACTED
% --------------------
% For labels 1-8:
%   voxel count
%   physical ROI volume on PET grid
%   mean
%   median
%   standard deviation
%   minimum
%   maximum
%
% Units are reported in kBq/mL.
%
% IMPORTANT METHODOLOGY LIMIT
% ---------------------------
% The manuscript says "percentile values" but does NOT specify the
% percentile levels. Therefore percentiles are NOT invented here.
%
% Derived metrics (TBR, RC, CRC, SNR, CNR, background CV, bias) are NOT
% calculated in this Stage 1 script. They require the decay-corrected
% expected Ge-68 activity and are handled in the next statistical stage.
%
% Repeatability metrics are also NOT calculated here.
%
% PET images and masks are READ ONLY and are never changed.

clc;
close all;

totalTimer = tic;

%% ============================================================
% 1. Paths
% =============================================================
projectRoot = 'I:\1.Rider Project';
dataRoot = fullfile(projectRoot,'Raw data');

outputFolder = fullfile( ...
    projectRoot,'output','PET_Quantification','Batch_All20');

assert(isfolder(projectRoot), ...
    'Project root not found:\n%s',projectRoot);

assert(isfolder(outputFolder), ...
    ['Existing Batch_All20 folder not found:\n%s\n' ...
     'Stopped instead of creating a new folder.'],outputFolder);

roiCsvPath = fullfile(outputFolder, ...
    'Corrected_PET_ROI_Statistics_All20.csv');

subjectQcPath = fullfile(outputFolder, ...
    'Corrected_PET_Subject_QC_All20.csv');

summaryPath = fullfile(outputFolder, ...
    'Corrected_PET_Quantification_Summary.txt');

%% ============================================================
% 2. Locked label mapping
% =============================================================
labelNames = {
    '36 mm sphere'
    '27 mm sphere'
    '21 mm sphere'
    '16 mm sphere'
    '12 mm sphere'
    '9 mm sphere'
    '20 mm background center'
    '20 mm background other'
    };

nominalDiameter_mm = [36;27;21;16;12;9;20;20];

%% ============================================================
% 3. Unit convention
% =============================================================
% Locked dataset audit: PET activity concentration is Bq/mL (DICOM BQML).
% Manuscript reporting unit: kBq/mL.
BqPerkBq = 1000;

fprintf('\n============================================================\n');
fprintf(' RIDER PET QUANTIFICATION â€” FINAL CORRECTED MASKS\n');
fprintf('============================================================\n');
fprintf('Subjects           : 1-20\n');
fprintf('ROI labels         : 1-8\n');
fprintf('PET images         : native / READ ONLY\n');
fprintf('Masks              : final corrected PET-space masks\n');
fprintf('Input activity unit: Bq/mL\n');
fprintf('Reported unit      : kBq/mL\n');
fprintf('Percentiles        : NOT calculated; levels unspecified\n');
fprintf('Derived metrics    : NOT calculated in Stage 1\n');
fprintf('Repeatability      : NOT calculated in Stage 1\n');
fprintf('Output folder      : %s\n',outputFolder);
fprintf('============================================================\n\n');

%% ============================================================
% 4. Preflight
% =============================================================
fprintf('PREFLIGHT\n');
fprintf('---------\n');

for subjectNumber = 1:20

    petPath = fullfile( ...
        dataRoot,sprintf('Subject %d',subjectNumber), ...
        'PET',sprintf('Subject_%d_PET.nii.gz',subjectNumber));

    maskPath = fullfile( ...
        dataRoot,sprintf('Subject %d',subjectNumber), ...
        'PET',sprintf('Subject_%d_ReferenceMask_On_PET.nii.gz', ...
        subjectNumber));

    assert(isfile(petPath), ...
        'Native PET missing for Subject %d:\n%s', ...
        subjectNumber,petPath);

    assert(isfile(maskPath), ...
        'Final PET mask missing for Subject %d:\n%s', ...
        subjectNumber,maskPath);
end

fprintf('PASS: 20/20 native PET files and corrected PET masks found.\n\n');

%% ============================================================
% 5. Preallocate ROI table
% =============================================================
nSubjects = 20;
nLabels = 8;
nRows = nSubjects*nLabels;

Subject = zeros(nRows,1);
Label = zeros(nRows,1);
ROI = strings(nRows,1);
Diameter_mm = zeros(nRows,1);

VoxelCount = zeros(nRows,1);
ROI_Volume_mL = nan(nRows,1);

Mean_kBq_mL = nan(nRows,1);
Median_kBq_mL = nan(nRows,1);
SD_kBq_mL = nan(nRows,1);
Minimum_kBq_mL = nan(nRows,1);
Maximum_kBq_mL = nan(nRows,1);

NonFiniteVoxelCount = zeros(nRows,1);

%% ============================================================
% 6. Preallocate subject QC
% =============================================================
SubjectNumber = (1:20)';

MatrixMatch = false(nSubjects,1);
SpacingMatch = false(nSubjects,1);
AffineMatch = false(nSubjects,1);
AllLabelsPresent = false(nSubjects,1);

PET_Min_Bq_mL = nan(nSubjects,1);
PET_Max_Bq_mL = nan(nSubjects,1);
Total_ROI_Voxels = zeros(nSubjects,1);
Runtime_seconds = nan(nSubjects,1);

row = 0;

%% ============================================================
% 7. Extract all Subjects 1-20
% =============================================================
for subjectNumber = 1:20

    subjectTimer = tic;

    fprintf('\n============================================================\n');
    fprintf(' SUBJECT %02d / 20\n',subjectNumber);
    fprintf('============================================================\n');

    petFolder = fullfile( ...
        dataRoot,sprintf('Subject %d',subjectNumber),'PET');

    petPath = fullfile( ...
        petFolder,sprintf('Subject_%d_PET.nii.gz',subjectNumber));

    maskPath = fullfile( ...
        petFolder,sprintf( ...
        'Subject_%d_ReferenceMask_On_PET.nii.gz',subjectNumber));

    %% Native PET
    petInfo = niftiinfo(petPath);
    pet = double(squeeze(niftiread(petInfo)));

    assert(ndims(pet)==3, ...
        'Subject %d PET must be 3-D.',subjectNumber);

    finitePet = pet(isfinite(pet));

    assert(~isempty(finitePet), ...
        'Subject %d PET contains no finite voxels.',subjectNumber);

    PET_Min_Bq_mL(subjectNumber) = min(finitePet);
    PET_Max_Bq_mL(subjectNumber) = max(finitePet);

    %% Final PET mask
    maskInfo = niftiinfo(maskPath);
    mask = uint8(squeeze(niftiread(maskInfo)));

    assert(ndims(mask)==3, ...
        'Subject %d PET mask must be 3-D.',subjectNumber);

    matrixMatch = isequal(size(mask),size(pet)) && ...
        isequal(maskInfo.ImageSize,petInfo.ImageSize);

    spacingMatch = max(abs( ...
        double(maskInfo.PixelDimensions(1:3)) - ...
        double(petInfo.PixelDimensions(1:3)))) < 1e-6;

    affineMatch = false;

    if ~isempty(maskInfo.Transform) && ~isempty(petInfo.Transform)
        affineMatch = max(abs( ...
            double(maskInfo.Transform.T(:)) - ...
            double(petInfo.Transform.T(:)))) < 1e-4;
    end

    maskLabels = unique(double(mask(:)))';
    labelsPresent = all(ismember(1:8,maskLabels)) && ...
        all(ismember(maskLabels,0:8));

    MatrixMatch(subjectNumber) = matrixMatch;
    SpacingMatch(subjectNumber) = spacingMatch;
    AffineMatch(subjectNumber) = affineMatch;
    AllLabelsPresent(subjectNumber) = labelsPresent;

    assert(matrixMatch, ...
        'Subject %d PET/mask matrix mismatch.',subjectNumber);

    assert(spacingMatch, ...
        'Subject %d PET/mask spacing mismatch.',subjectNumber);

    assert(affineMatch, ...
        'Subject %d PET/mask affine mismatch.',subjectNumber);

    assert(labelsPresent, ...
        'Subject %d PET mask labels failed 0-8 check.',subjectNumber);

    petVoxelVolume_mL = ...
        prod(double(petInfo.PixelDimensions(1:3))) / 1000;

    %% Extract labels 1-8
    subjectROIVoxels = 0;

    for L = 1:8

        row = row+1;

        roiMask = mask==L;
        nVoxels = nnz(roiMask);

        assert(nVoxels>0, ...
            'Subject %d label %d contains zero PET voxels.', ...
            subjectNumber,L);

        valuesBq = pet(roiMask);

        nonFiniteCount = nnz(~isfinite(valuesBq));
        valuesBq = valuesBq(isfinite(valuesBq));

        assert(~isempty(valuesBq), ...
            'Subject %d label %d contains no finite PET values.', ...
            subjectNumber,L);

        valueskBq = valuesBq/BqPerkBq;

        Subject(row) = subjectNumber;
        Label(row) = L;
        ROI(row) = string(labelNames{L});
        Diameter_mm(row) = nominalDiameter_mm(L);

        VoxelCount(row) = nVoxels;
        ROI_Volume_mL(row) = nVoxels*petVoxelVolume_mL;

        Mean_kBq_mL(row) = mean(valueskBq);
        Median_kBq_mL(row) = median(valueskBq);
        SD_kBq_mL(row) = std(valueskBq,0);
        Minimum_kBq_mL(row) = min(valueskBq);
        Maximum_kBq_mL(row) = max(valueskBq);

        NonFiniteVoxelCount(row) = nonFiniteCount;

        subjectROIVoxels = subjectROIVoxels+nVoxels;
    end

    Total_ROI_Voxels(subjectNumber) = subjectROIVoxels;

    Runtime_seconds(subjectNumber) = toc(subjectTimer);

    fprintf('Matrix/spacing/affine : PASS / PASS / PASS\n');
    fprintf('Labels 1-8            : PASS\n');
    fprintf('PET raw range          : %.3f to %.3f Bq/mL\n', ...
        PET_Min_Bq_mL(subjectNumber), ...
        PET_Max_Bq_mL(subjectNumber));
    fprintf('Total ROI voxels       : %d\n', ...
        Total_ROI_Voxels(subjectNumber));
    fprintf('Runtime                : %.2f s\n', ...
        Runtime_seconds(subjectNumber));

    %% Rolling outputs after every subject
    validRows = Subject>0;

    ROIStats = table( ...
        Subject(validRows), ...
        Label(validRows), ...
        ROI(validRows), ...
        Diameter_mm(validRows), ...
        VoxelCount(validRows), ...
        ROI_Volume_mL(validRows), ...
        Mean_kBq_mL(validRows), ...
        Median_kBq_mL(validRows), ...
        SD_kBq_mL(validRows), ...
        Minimum_kBq_mL(validRows), ...
        Maximum_kBq_mL(validRows), ...
        NonFiniteVoxelCount(validRows), ...
        'VariableNames',{ ...
        'Subject','Label','ROI','Diameter_mm', ...
        'VoxelCount','ROI_Volume_mL', ...
        'Mean_kBq_mL','Median_kBq_mL','SD_kBq_mL', ...
        'Minimum_kBq_mL','Maximum_kBq_mL', ...
        'NonFiniteVoxelCount'});

    writetable(ROIStats,roiCsvPath);

    completed = 1:subjectNumber;

    SubjectQC = table( ...
        SubjectNumber(completed), ...
        MatrixMatch(completed), ...
        SpacingMatch(completed), ...
        AffineMatch(completed), ...
        AllLabelsPresent(completed), ...
        PET_Min_Bq_mL(completed), ...
        PET_Max_Bq_mL(completed), ...
        Total_ROI_Voxels(completed), ...
        Runtime_seconds(completed), ...
        'VariableNames',{ ...
        'Subject','MatrixMatch','SpacingMatch','AffineMatch', ...
        'AllLabelsPresent','PET_Min_Bq_mL','PET_Max_Bq_mL', ...
        'Total_ROI_Voxels','Runtime_seconds'});

    writetable(SubjectQC,subjectQcPath);
end

%% ============================================================
% 8. Final tables
% =============================================================
ROIStats = table( ...
    Subject,Label,ROI,Diameter_mm,VoxelCount,ROI_Volume_mL, ...
    Mean_kBq_mL,Median_kBq_mL,SD_kBq_mL, ...
    Minimum_kBq_mL,Maximum_kBq_mL,NonFiniteVoxelCount);

SubjectQC = table( ...
    SubjectNumber,MatrixMatch,SpacingMatch,AffineMatch, ...
    AllLabelsPresent,PET_Min_Bq_mL,PET_Max_Bq_mL, ...
    Total_ROI_Voxels,Runtime_seconds);

writetable(ROIStats,roiCsvPath);
writetable(SubjectQC,subjectQcPath);

%% ============================================================
% 9. Summary
% =============================================================
totalSeconds = toc(totalTimer);

fid = fopen(summaryPath,'w');
assert(fid~=-1,'Could not create PET quantification summary.');

fprintf(fid,'RIDER PET QUANTIFICATION â€” FINAL CORRECTED MASKS\n');
fprintf(fid,'=================================================\n\n');

fprintf(fid,'Subjects: 20\n');
fprintf(fid,'ROI labels per subject: 8\n');
fprintf(fid,'Total ROI rows: %d\n',height(ROIStats));
fprintf(fid,'Input unit: Bq/mL\n');
fprintf(fid,'Reported unit: kBq/mL\n');
fprintf(fid,'PET images modified: no\n');
fprintf(fid,'PET masks modified: no\n');
fprintf(fid,'Percentiles calculated: no; levels are not specified in the locked methodology.\n');
fprintf(fid,'Derived metrics calculated: no; reserved for Stage 2.\n');
fprintf(fid,'Repeatability calculated: no; reserved for later stage.\n\n');

fprintf(fid,'QC\n');
fprintf(fid,'--\n');
fprintf(fid,'Matrix matches: %d / 20\n',nnz(MatrixMatch));
fprintf(fid,'Spacing matches: %d / 20\n',nnz(SpacingMatch));
fprintf(fid,'Affine matches: %d / 20\n',nnz(AffineMatch));
fprintf(fid,'All labels present: %d / 20\n',nnz(AllLabelsPresent));
fprintf(fid,'Non-finite ROI samples: %d\n',sum(NonFiniteVoxelCount));
fprintf(fid,'Total runtime: %.2f seconds\n\n',totalSeconds);

fprintf(fid,'SUBJECT 1 SANITY CHECK\n');
fprintf(fid,'----------------------\n');

for L = 1:8
    idx = Subject==1 & Label==L;
    fprintf(fid, ...
        ['Label %d | %s | voxels %d | mean %.6f | median %.6f | ' ...
         'SD %.6f | min %.6f | max %.6f kBq/mL\n'], ...
        L,labelNames{L},VoxelCount(idx), ...
        Mean_kBq_mL(idx),Median_kBq_mL(idx),SD_kBq_mL(idx), ...
        Minimum_kBq_mL(idx),Maximum_kBq_mL(idx));
end

fclose(fid);

fprintf('\n============================================================\n');
fprintf(' STAGE 1 PET QUANTIFICATION COMPLETE\n');
fprintf('============================================================\n');
fprintf('ROI rows                 : %d\n',height(ROIStats));
fprintf('Matrix matches           : %d / 20\n',nnz(MatrixMatch));
fprintf('Spacing matches          : %d / 20\n',nnz(SpacingMatch));
fprintf('Affine matches           : %d / 20\n',nnz(AffineMatch));
fprintf('All labels present       : %d / 20\n',nnz(AllLabelsPresent));
fprintf('Non-finite ROI samples   : %d\n',sum(NonFiniteVoxelCount));
fprintf('Total runtime            : %.2f s\n\n',totalSeconds);

fprintf('ROI statistics:\n%s\n\n',roiCsvPath);
fprintf('Subject QC:\n%s\n\n',subjectQcPath);
fprintf('Summary:\n%s\n\n',summaryPath);

fprintf('No derived or repeatability statistics were calculated yet.\n');
fprintf('============================================================\n');

end

