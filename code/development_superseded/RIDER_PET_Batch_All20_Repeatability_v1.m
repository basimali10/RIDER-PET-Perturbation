function RIDER_PET_Batch_All20_Repeatability_v1()
% RIDER_PET_Batch_All20_Repeatability_v1
%
% BATCH PET QUANTIFICATION + REPEATABILITY
%
% DATA UNIT
% The locked DICOM metadata audit established PET Units = BQML (Bq/mL).
% The native PET NIfTI volumes are floating-point quantitative images.
% This script therefore reports:
%   Native PET values = Bq/mL
%   Converted values  = kBq/mL = Bq/mL / 1000
%
% INPUTS FOR EACH SUBJECT 1-20
%   I:\1.Rider Project\Raw data\Subject N\PET\Subject_N_PET.nii.gz
%   I:\1.Rider Project\Raw data\Subject N\PET\
%       Subject_N_ReferenceMask_On_PET.nii.gz
%
% LABELS
%   1 = 36 mm sphere
%   2 = 27 mm sphere
%   3 = 21 mm sphere
%   4 = 16 mm sphere
%   5 = 12 mm sphere
%   6 = 9 mm sphere
%   7 = center 20-mm background ROI
%   8 = other 20-mm background ROI
%
% OUTPUTS
%   I:\1.Rider Project\output\PET_Quantification\Batch_All20\
%       PET_ROI_Statistics_All20.csv
%       PET_Repeatability_ROI_Mean_HotSpheres.csv
%       PET_Repeatability_ROI_Max_HotSpheres.csv
%       PET_Background_ROI_Summary_All20.csv
%       PET_Batch_Repeatability_Summary.txt
%
% IMPORTANT ANALYTICAL BOUNDARY
% - Percentile values are not calculated here because the locked
%   methodology does not specify percentile levels.
% - ICC is NOT calculated here. A per-sphere ICC is not identifiable from
%   one fixed sphere measured once in each of 20 repeated acquisitions.
%   Choosing a pooled ICC model would be a separate methodological choice.
% - RC95 and MDC95 use the same within-repeat SD under this repeated-scan
%   design, so they are numerically identical here.
% - No derived RCmean/RCmax/CRC/SNR/CNR/bias metrics are calculated yet.
% - PET voxel values are never modified.

clc;
close all;

projectRoot = 'I:\1.Rider Project';
dataRoot = fullfile(projectRoot,'Raw data');
outputFolder = fullfile(projectRoot,'output','PET_Quantification','Batch_All20');

if ~isfolder(outputFolder)
    mkdir(outputFolder);
end

allStatsPath = fullfile(outputFolder,'PET_ROI_Statistics_All20.csv');
repeatMeanPath = fullfile(outputFolder,'PET_Repeatability_ROI_Mean_HotSpheres.csv');
repeatMaxPath = fullfile(outputFolder,'PET_Repeatability_ROI_Max_HotSpheres.csv');
backgroundPath = fullfile(outputFolder,'PET_Background_ROI_Summary_All20.csv');
summaryPath = fullfile(outputFolder,'PET_Batch_Repeatability_Summary.txt');

fprintf('\n============================================================\n');
fprintf(' RIDER PET BATCH QUANTIFICATION + REPEATABILITY\n');
fprintf('============================================================\n');
fprintf('Subjects      : 1-20\n');
fprintf('PET input unit: Bq/mL (DICOM Units = BQML)\n');
fprintf('Report unit   : kBq/mL\n');
fprintf('Hot spheres   : labels 1-6\n');
fprintf('Background    : labels 7-8\n');
fprintf('PET modified  : NO\n');
fprintf('============================================================\n\n');

assert(isfolder(projectRoot),'Project folder not found:\n%s',projectRoot);

roiNames = {
    '36 mm sphere'
    '27 mm sphere'
    '21 mm sphere'
    '16 mm sphere'
    '12 mm sphere'
    '9 mm sphere'
    '20 mm center background ROI'
    '20 mm other background ROI'
    };

sphereDiameterMM = [36;27;21;16;12;9;20;20];

%% ------------------------------------------------------------
% Preflight all subjects
%% ------------------------------------------------------------
for subjectNumber = 1:20

    petPath = fullfile(dataRoot,sprintf('Subject %d',subjectNumber), ...
        'PET',sprintf('Subject_%d_PET.nii.gz',subjectNumber));

    maskPath = fullfile(dataRoot,sprintf('Subject %d',subjectNumber), ...
        'PET',sprintf('Subject_%d_ReferenceMask_On_PET.nii.gz',subjectNumber));

    assert(isfile(petPath), ...
        'PET missing for Subject %d:\n%s',subjectNumber,petPath);

    assert(isfile(maskPath), ...
        'PET-space mask missing for Subject %d:\n%s',subjectNumber,maskPath);
end

fprintf('Preflight file check: PASS (20/20 PET + mask pairs found)\n\n');

%% ------------------------------------------------------------
% Preallocate long-format extraction arrays
%% ------------------------------------------------------------
nSubjects = 20;
nROIs = 8;
nRows = nSubjects * nROIs;

Subject = zeros(nRows,1);
Label = zeros(nRows,1);
ROI = strings(nRows,1);
Diameter_mm = zeros(nRows,1);
VoxelCount = zeros(nRows,1);
ROI_Volume_mL = zeros(nRows,1);

Mean_Bq_per_mL = zeros(nRows,1);
Maximum_Bq_per_mL = zeros(nRows,1);
Median_Bq_per_mL = zeros(nRows,1);
SD_Bq_per_mL = zeros(nRows,1);
Minimum_Bq_per_mL = zeros(nRows,1);

Mean_kBq_per_mL = zeros(nRows,1);
Maximum_kBq_per_mL = zeros(nRows,1);
Median_kBq_per_mL = zeros(nRows,1);
SD_kBq_per_mL = zeros(nRows,1);
Minimum_kBq_per_mL = zeros(nRows,1);

row = 0;

%% ------------------------------------------------------------
% Batch extraction
%% ------------------------------------------------------------
for subjectNumber = 1:20

    fprintf('============================================================\n');
    fprintf(' SUBJECT %02d / 20\n',subjectNumber);
    fprintf('============================================================\n');

    petPath = fullfile(dataRoot,sprintf('Subject %d',subjectNumber), ...
        'PET',sprintf('Subject_%d_PET.nii.gz',subjectNumber));

    maskPath = fullfile(dataRoot,sprintf('Subject %d',subjectNumber), ...
        'PET',sprintf('Subject_%d_ReferenceMask_On_PET.nii.gz',subjectNumber));

    petInfo = niftiinfo(petPath);
    maskInfo = niftiinfo(maskPath);

    pet = double(squeeze(niftiread(petInfo)));
    mask = squeeze(niftiread(maskInfo));

    assert(ndims(pet)==3 && ndims(mask)==3, ...
        'Subject %d PET/mask must both be 3-D.',subjectNumber);

    assert(isequal(size(pet),size(mask)), ...
        'Subject %d PET/mask matrices do not match.',subjectNumber);

    assert(max(abs(double(petInfo.PixelDimensions(1:3)) - ...
        double(maskInfo.PixelDimensions(1:3)))) < 1e-6, ...
        'Subject %d PET/mask voxel spacing does not match.',subjectNumber);

    if ~isempty(petInfo.Transform) && ~isempty(maskInfo.Transform)
        assert(max(abs(double(petInfo.Transform.T(:)) - ...
            double(maskInfo.Transform.T(:)))) < 1e-4, ...
            'Subject %d PET/mask affine does not match.',subjectNumber);
    end

    labelsPresent = unique(double(mask(:)))';
    assert(isequal(labelsPresent,0:8), ...
        'Subject %d mask labels are not exactly 0-8. Found: %s', ...
        subjectNumber,mat2str(labelsPresent));

    voxelVolumeML = prod(double(petInfo.PixelDimensions(1:3))) / 1000;

    for L = 1:8

        valuesBq = pet(mask==L);

        assert(~isempty(valuesBq), ...
            'Subject %d label %d has no PET voxels.',subjectNumber,L);

        assert(all(isfinite(valuesBq)), ...
            'Subject %d label %d contains non-finite PET values.', ...
            subjectNumber,L);

        row = row + 1;

        Subject(row) = subjectNumber;
        Label(row) = L;
        ROI(row) = roiNames{L};
        Diameter_mm(row) = sphereDiameterMM(L);
        VoxelCount(row) = numel(valuesBq);
        ROI_Volume_mL(row) = numel(valuesBq) * voxelVolumeML;

        Mean_Bq_per_mL(row) = mean(valuesBq);
        Maximum_Bq_per_mL(row) = max(valuesBq);
        Median_Bq_per_mL(row) = median(valuesBq);
        SD_Bq_per_mL(row) = std(valuesBq,0);
        Minimum_Bq_per_mL(row) = min(valuesBq);

        Mean_kBq_per_mL(row) = Mean_Bq_per_mL(row) / 1000;
        Maximum_kBq_per_mL(row) = Maximum_Bq_per_mL(row) / 1000;
        Median_kBq_per_mL(row) = Median_Bq_per_mL(row) / 1000;
        SD_kBq_per_mL(row) = SD_Bq_per_mL(row) / 1000;
        Minimum_kBq_per_mL(row) = Minimum_Bq_per_mL(row) / 1000;
    end

    fprintf('Matrix/spacing/affine : PASS\n');
    fprintf('Labels 0-8            : PASS\n');
    fprintf('ROI extraction         : PASS\n\n');
end

AllStats = table( ...
    Subject,Label,ROI,Diameter_mm,VoxelCount,ROI_Volume_mL, ...
    Mean_Bq_per_mL,Maximum_Bq_per_mL,Median_Bq_per_mL, ...
    SD_Bq_per_mL,Minimum_Bq_per_mL, ...
    Mean_kBq_per_mL,Maximum_kBq_per_mL,Median_kBq_per_mL, ...
    SD_kBq_per_mL,Minimum_kBq_per_mL);

writetable(AllStats,allStatsPath);

%% ------------------------------------------------------------
% Repeatability for hot-sphere ROI MEAN values
%% ------------------------------------------------------------
RepeatMean = buildRepeatabilityTable( ...
    AllStats,'Mean_kBq_per_mL',roiNames,sphereDiameterMM);

RepeatMean = RepeatMean(RepeatMean.Label <= 6,:);
writetable(RepeatMean,repeatMeanPath);

%% ------------------------------------------------------------
% Repeatability for hot-sphere ROI MAX values
%% ------------------------------------------------------------
RepeatMax = buildRepeatabilityTable( ...
    AllStats,'Maximum_kBq_per_mL',roiNames,sphereDiameterMM);

RepeatMax = RepeatMax(RepeatMax.Label <= 6,:);
writetable(RepeatMax,repeatMaxPath);

%% ------------------------------------------------------------
% Background ROI summary
%% ------------------------------------------------------------
backgroundRows = AllStats.Label >= 7;

BackgroundAll = AllStats(backgroundRows, ...
    {'Subject','Label','ROI','VoxelCount','ROI_Volume_mL', ...
     'Mean_kBq_per_mL','Maximum_kBq_per_mL','Median_kBq_per_mL', ...
     'SD_kBq_per_mL','Minimum_kBq_per_mL'});

writetable(BackgroundAll,backgroundPath);

%% ------------------------------------------------------------
% Human-readable summary
%% ------------------------------------------------------------
fid = fopen(summaryPath,'w');
assert(fid~=-1,'Could not create batch summary.');

fprintf(fid,'RIDER PET BATCH QUANTIFICATION + REPEATABILITY\n');
fprintf(fid,'================================================\n\n');
fprintf(fid,'Subjects: 20\n');
fprintf(fid,'ROI labels per subject: 8\n');
fprintf(fid,'Total subject-ROI rows: %d\n',height(AllStats));
fprintf(fid,'Input activity unit: Bq/mL (DICOM Units = BQML)\n');
fprintf(fid,'Reported activity unit: kBq/mL\n');
fprintf(fid,'Percentiles: not calculated; percentile levels not specified in locked methodology.\n');
fprintf(fid,'ICC: not calculated; per-sphere ICC is not identifiable from one fixed sphere measured once per repeated acquisition.\n');
fprintf(fid,'RC95 formula: 1.96 * sqrt(2) * within-repeat SD.\n');
fprintf(fid,'Relative RC95: 100 * RC95 / repeat mean.\n');
fprintf(fid,'MDC95 formula used here: 1.96 * sqrt(2) * within-repeat SD.\n');
fprintf(fid,'Under this design RC95 and MDC95 are numerically identical.\n\n');

fprintf(fid,'HOT-SPHERE ROI-MEAN REPEATABILITY\n');
fprintf(fid,'---------------------------------\n');
for i = 1:height(RepeatMean)
    fprintf(fid,['Label %d | %s | Mean %.6f kBq/mL | SD %.6f | ' ...
        'CV %.3f%% | RC95 %.6f | Relative RC95 %.3f%%\n'], ...
        RepeatMean.Label(i),RepeatMean.ROI(i), ...
        RepeatMean.RepeatMean_kBq_per_mL(i), ...
        RepeatMean.WithinRepeatSD_kBq_per_mL(i), ...
        RepeatMean.CV_percent(i), ...
        RepeatMean.RC95_kBq_per_mL(i), ...
        RepeatMean.RelativeRC95_percent(i));
end

fprintf(fid,'\nHOT-SPHERE ROI-MAX REPEATABILITY\n');
fprintf(fid,'--------------------------------\n');
for i = 1:height(RepeatMax)
    fprintf(fid,['Label %d | %s | Mean %.6f kBq/mL | SD %.6f | ' ...
        'CV %.3f%% | RC95 %.6f | Relative RC95 %.3f%%\n'], ...
        RepeatMax.Label(i),RepeatMax.ROI(i), ...
        RepeatMax.RepeatMean_kBq_per_mL(i), ...
        RepeatMax.WithinRepeatSD_kBq_per_mL(i), ...
        RepeatMax.CV_percent(i), ...
        RepeatMax.RC95_kBq_per_mL(i), ...
        RepeatMax.RelativeRC95_percent(i));
end

fclose(fid);

%% ------------------------------------------------------------
% Console summary
%% ------------------------------------------------------------
fprintf('============================================================\n');
fprintf(' BATCH EXTRACTION COMPLETE\n');
fprintf('============================================================\n');
fprintf('Subject-ROI rows : %d / 160\n',height(AllStats));
fprintf('All 20 subjects  : PASS\n\n');

fprintf('HOT-SPHERE ROI-MEAN REPEATABILITY\n');
disp(RepeatMean);

fprintf('HOT-SPHERE ROI-MAX REPEATABILITY\n');
disp(RepeatMax);

fprintf('Saved all-subject ROI statistics:\n%s\n\n',allStatsPath);
fprintf('Saved ROI-mean repeatability:\n%s\n\n',repeatMeanPath);
fprintf('Saved ROI-max repeatability:\n%s\n\n',repeatMaxPath);
fprintf('Saved background summary:\n%s\n\n',backgroundPath);
fprintf('Saved summary:\n%s\n\n',summaryPath);

fprintf('ICC was intentionally NOT calculated in this batch.\n');
fprintf('Percentiles were intentionally NOT invented.\n');
fprintf('No derived RC/CRC/SNR/CNR/bias metrics were calculated yet.\n');
fprintf('PET voxel values were not modified.\n');
fprintf('============================================================\n\n');

end


function R = buildRepeatabilityTable(AllStats,measurementVariable,roiNames,sphereDiameterMM)

labels = (1:8)';

ROI = strings(8,1);
Diameter_mm = zeros(8,1);
N_Repeats = zeros(8,1);
RepeatMean_kBq_per_mL = zeros(8,1);
WithinRepeatSD_kBq_per_mL = zeros(8,1);
CV_percent = zeros(8,1);
RC95_kBq_per_mL = zeros(8,1);
RelativeRC95_percent = zeros(8,1);
MDC95_kBq_per_mL = zeros(8,1);
MinimumAcrossRepeats_kBq_per_mL = zeros(8,1);
MaximumAcrossRepeats_kBq_per_mL = zeros(8,1);

for L = 1:8

    rows = AllStats.Label == L;
    x = AllStats.(measurementVariable)(rows);

    assert(numel(x)==20, ...
        'Label %d does not have exactly 20 repeated measurements.',L);

    ROI(L) = roiNames{L};
    Diameter_mm(L) = sphereDiameterMM(L);
    N_Repeats(L) = numel(x);

    RepeatMean_kBq_per_mL(L) = mean(x);
    WithinRepeatSD_kBq_per_mL(L) = std(x,0);

    if RepeatMean_kBq_per_mL(L) ~= 0
        CV_percent(L) = ...
            100 * WithinRepeatSD_kBq_per_mL(L) / ...
            abs(RepeatMean_kBq_per_mL(L));
    else
        CV_percent(L) = NaN;
    end

    RC95_kBq_per_mL(L) = ...
        1.96 * sqrt(2) * WithinRepeatSD_kBq_per_mL(L);

    if RepeatMean_kBq_per_mL(L) ~= 0
        RelativeRC95_percent(L) = ...
            100 * RC95_kBq_per_mL(L) / ...
            abs(RepeatMean_kBq_per_mL(L));
    else
        RelativeRC95_percent(L) = NaN;
    end

    MDC95_kBq_per_mL(L) = ...
        1.96 * sqrt(2) * WithinRepeatSD_kBq_per_mL(L);

    MinimumAcrossRepeats_kBq_per_mL(L) = min(x);
    MaximumAcrossRepeats_kBq_per_mL(L) = max(x);
end

Label = labels;

R = table( ...
    Label,ROI,Diameter_mm,N_Repeats, ...
    RepeatMean_kBq_per_mL,WithinRepeatSD_kBq_per_mL,CV_percent, ...
    RC95_kBq_per_mL,RelativeRC95_percent,MDC95_kBq_per_mL, ...
    MinimumAcrossRepeats_kBq_per_mL,MaximumAcrossRepeats_kBq_per_mL);

end
