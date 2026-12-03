function S11_PET_Derived_Metrics()
% S11_PET_Derived_Metrics
%
% STAGE 2 â€” LOCKED DERIVED PET QUANTITATIVE METRICS
% =================================================
%
% v2 CHANGE
% ---------
% The original DICOM files are no longer required.
% Acquisition dates/times are read from the PRESERVED DICOM AUDIT OUTPUTS.
%
% Preferred timing source:
%   01_DICOM_Instance_Metadata.csv
%
% Fallback timing source:
%   06_PET_Series.csv
%
% The script searches recursively under:
%   I:\1.Rider Project\output\Data_Audit
%
% and, if necessary, under:
%   I:\1.Rider Project
%
% No raw DICOM object is read.
%
% INPUT
% -----
% Stage-1 statistics:
%   I:\1.Rider Project\output\PET_Quantification\Batch_All20\
%       Corrected_PET_ROI_Statistics_All20.csv
%
% OUTPUT
% ------
% Existing folder:
%   I:\1.Rider Project\output\PET_Quantification\Batch_All20
%
% Files:
%   Corrected_PET_Derived_Metrics_All20.csv
%   Corrected_PET_Background_Metrics_All20.csv
%   Corrected_PET_Derived_Metrics_Summary.txt
%
% LOCKED FORMULAS
% ---------------
% Assay date               = 22-Jan-2007
% Ge-68 physical half-life = 271 days
% Initial hot activity     = 1.75 uCi/mL = 64.75 kBq/mL
% Initial background       = 0.44 uCi/mL = 16.28 kBq/mL
% True T/B ratio for CRC   = 4.00
%
% Decay factor:
%   DF = 2^(-days_since_assay / 271)
%
% Expected hot:
%   A_hot_expected = 64.75 * DF
%
% Expected background:
%   A_bg_expected = 16.28 * DF
%
% Equal-weight background mean:
%   BGmean = (BGmean_label7 + BGmean_label8) / 2
%
% Equal-weight background noise SD:
%   BGsd = sqrt((BGsd_label7^2 + BGsd_label8^2) / 2)
%
% Target-to-background ratio:
%   TBRmean = sphere_mean / BGmean
%   TBRmax  = sphere_max  / BGmean
%
% Recovery coefficient:
%   RCmean = sphere_mean / A_hot_expected
%   RCmax  = sphere_max  / A_hot_expected
%
% Contrast recovery coefficient:
%   CRCmean_percent = 100 * (TBRmean - 1) / (4.00 - 1)
%   CRCmax_percent  = 100 * (TBRmax  - 1) / (4.00 - 1)
%
% Background coefficient of variation:
%   BG_COV_percent = 100 * BGsd / BGmean
%
% Signal-to-noise ratio:
%   SNR = sphere_mean / BGsd
%
% Contrast-to-noise ratio:
%   CNR = (sphere_mean - BGmean) / BGsd
%
% Percentage bias:
%   BiasMean_percent = 100*(sphere_mean-A_hot_expected)/A_hot_expected
%   BiasMax_percent  = 100*(sphere_max-A_hot_expected)/A_hot_expected
%
% IMPORTANT
% ---------
% - Hot-sphere labels: 1-6.
% - Background labels: 7-8.
% - Decay interval uses the acquisition DATE, matching the locked
%   manuscript wording.
% - Acquisition time is preserved in the output when the instance-level
%   audit contains it, but is not used in the decay interval.
% - No PET/CT/mask/transform file is modified.
% - Percentiles are not invented.
% - Repeatability and ICC are not calculated in this script.

clc;
close all;
totalTimer = tic;

%% ============================================================
% 1. Paths
% =============================================================
projectRoot = 'I:\1.Rider Project';

batchFolder = fullfile( ...
    projectRoot,'output','PET_Quantification','Batch_All20');

dataAuditRoot = fullfile( ...
    projectRoot,'output','Data_Audit');

stage1Path = fullfile( ...
    batchFolder,'Corrected_PET_ROI_Statistics_All20.csv');

derivedPath = fullfile( ...
    batchFolder,'Corrected_PET_Derived_Metrics_All20.csv');

backgroundPath = fullfile( ...
    batchFolder,'Corrected_PET_Background_Metrics_All20.csv');

summaryPath = fullfile( ...
    batchFolder,'Corrected_PET_Derived_Metrics_Summary.txt');

assert(isfolder(projectRoot), ...
    'Project root not found:\n%s',projectRoot);

assert(isfolder(batchFolder), ...
    'Existing Batch_All20 folder not found:\n%s',batchFolder);

assert(isfile(stage1Path), ...
    'Stage-1 corrected PET statistics not found:\n%s',stage1Path);

%% ============================================================
% 2. Locate preserved audit metadata
% =============================================================
instanceAuditPath = findExistingFile( ...
    dataAuditRoot,projectRoot,'01_DICOM_Instance_Metadata.csv');

petSeriesAuditPath = findExistingFile( ...
    dataAuditRoot,projectRoot,'06_PET_Series.csv');

if strlength(instanceAuditPath)>0
    timingSourcePath = instanceAuditPath;
    timingMode = "INSTANCE_AUDIT";
elseif strlength(petSeriesAuditPath)>0
    timingSourcePath = petSeriesAuditPath;
    timingMode = "PET_SERIES_AUDIT";
else
    error([ ...
        'Neither preserved timing audit file was found.' newline ...
        'Expected one of:' newline ...
        '  01_DICOM_Instance_Metadata.csv' newline ...
        '  06_PET_Series.csv' newline ...
        'under I:\1.Rider Project\output\Data_Audit or elsewhere in the project.' ]);
end

%% ============================================================
% 3. Locked constants
% =============================================================
assayDate = datetime(2007,1,22);

halfLife_days = 271;

uCi_to_kBq = 37;

initialHot_uCi_mL = 1.75;
initialBackground_uCi_mL = 0.44;

initialHot_kBq_mL = ...
    initialHot_uCi_mL*uCi_to_kBq;

initialBackground_kBq_mL = ...
    initialBackground_uCi_mL*uCi_to_kBq;

trueTBR = 4.00;

fprintf('\n============================================================\n');
fprintf(' RIDER PET STAGE 2 â€” DERIVED QUANTITATIVE METRICS v2\n');
fprintf('============================================================\n');
fprintf('Raw DICOM required    : NO\n');
fprintf('Timing source mode    : %s\n',timingMode);
fprintf('Timing audit file     : %s\n',timingSourcePath);
fprintf('Stage-1 input         : %s\n',stage1Path);
fprintf('Assay date            : %s\n',datestr(assayDate,'dd-mmm-yyyy'));
fprintf('Ge-68 half-life       : %.1f days\n',halfLife_days);
fprintf('Initial hot activity  : %.4f kBq/mL\n',initialHot_kBq_mL);
fprintf('Initial background    : %.4f kBq/mL\n',initialBackground_kBq_mL);
fprintf('CRC true T/B          : %.2f\n',trueTBR);
fprintf('Background mean       : equal-weight labels 7 and 8\n');
fprintf('Background SD         : equal-weight RMS of labels 7 and 8 SDs\n');
fprintf('Files/images modified : NONE\n');
fprintf('============================================================\n\n');

%% ============================================================
% 4. Load and validate Stage-1 table
% =============================================================
T = readtable(stage1Path, ...
    'VariableNamingRule','preserve');

requiredVariables = { ...
    'Subject','Label','ROI','Diameter_mm', ...
    'VoxelCount','ROI_Volume_mL', ...
    'Mean_kBq_mL','Median_kBq_mL','SD_kBq_mL', ...
    'Minimum_kBq_mL','Maximum_kBq_mL', ...
    'NonFiniteVoxelCount'};

for k = 1:numel(requiredVariables)
    assert(ismember(requiredVariables{k},T.Properties.VariableNames), ...
        'Stage-1 table is missing variable: %s',requiredVariables{k});
end

assert(height(T)==160, ...
    'Expected 160 Stage-1 ROI rows; found %d.',height(T));

for s = 1:20
    subjectRows = T(T.Subject==s,:);
    assert(height(subjectRows)==8, ...
        'Subject %d does not have exactly 8 ROI rows.',s);
    assert(isequal(sort(subjectRows.Label)',1:8), ...
        'Subject %d does not have exact labels 1-8.',s);
end

assert(all(T.NonFiniteVoxelCount==0), ...
    'Stage-1 table contains non-finite ROI samples.');

fprintf('Stage-1 validation: PASS â€” 160 rows, Subjects 1-20, labels 1-8.\n\n');

%% ============================================================
% 5. Read preserved PET timing metadata
% =============================================================
Subject = (1:20)';
PatientID = strings(20,1);
AcquisitionDate = NaT(20,1);
AcquisitionDateTime = NaT(20,1);
TimingFieldUsed = strings(20,1);

if timingMode=="INSTANCE_AUDIT"

    M = readtable( ...
        timingSourcePath, ...
        'VariableNamingRule','preserve');

    required = {'PatientID','Modality','AcquisitionDate'};

    assertVariables(M,required,'01_DICOM_Instance_Metadata.csv');

    petRows = strcmpi(string(M.Modality),'PT');
    M = M(petRows,:);

    assert(~isempty(M), ...
        'Instance audit contains no PET rows.');

    for s = 1:20

        subjectMask = trailingSubjectNumber(string(M.PatientID))==s;
        S = M(subjectMask,:);

        assert(~isempty(S), ...
            'No PET instance-audit rows found for Subject %d.',s);

        PatientID(s) = string(S.PatientID(1));

        dateValue = firstNonMissingValue(S.AcquisitionDate);

        if ismissingValue(dateValue) && ...
                ismember('SeriesDate',S.Properties.VariableNames)
            dateValue = firstNonMissingValue(S.SeriesDate);
            TimingFieldUsed(s) = "SeriesDate";
        else
            TimingFieldUsed(s) = "AcquisitionDate";
        end

        if ismissingValue(dateValue) && ...
                ismember('StudyDate',S.Properties.VariableNames)
            dateValue = firstNonMissingValue(S.StudyDate);
            TimingFieldUsed(s) = "StudyDate";
        end

        AcquisitionDate(s) = parseDicomDateValue(dateValue);

        if ismember('AcquisitionTime',S.Properties.VariableNames)

            timeValue = firstNonMissingValue(S.AcquisitionTime);

            if ~ismissingValue(timeValue)
                AcquisitionDateTime(s) = ...
                    combineAuditDateAndTime(dateValue,timeValue);
            end
        end

        if isnat(AcquisitionDateTime(s))
            AcquisitionDateTime(s) = AcquisitionDate(s);
        end
    end

else

    M = readtable( ...
        timingSourcePath, ...
        'VariableNamingRule','preserve');

    required = {'PatientID','Modality','AcquisitionDate'};

    assertVariables(M,required,'06_PET_Series.csv');

    petRows = strcmpi(string(M.Modality),'PT');
    M = M(petRows,:);

    assert(height(M)==20, ...
        'Expected 20 PET-series rows; found %d.',height(M));

    for s = 1:20

        subjectMask = trailingSubjectNumber(string(M.PatientID))==s;
        S = M(subjectMask,:);

        assert(height(S)==1, ...
            'Expected one PET-series row for Subject %d; found %d.', ...
            s,height(S));

        PatientID(s) = string(S.PatientID(1));

        dateValue = S.AcquisitionDate(1);
        TimingFieldUsed(s) = "AcquisitionDate";

        if ismissingValue(dateValue) && ...
                ismember('SeriesDate',S.Properties.VariableNames)
            dateValue = S.SeriesDate(1);
            TimingFieldUsed(s) = "SeriesDate";
        end

        if ismissingValue(dateValue) && ...
                ismember('StudyDate',S.Properties.VariableNames)
            dateValue = S.StudyDate(1);
            TimingFieldUsed(s) = "StudyDate";
        end

        AcquisitionDate(s) = parseDicomDateValue(dateValue);
        AcquisitionDateTime(s) = AcquisitionDate(s);
    end
end

assert(all(~isnat(AcquisitionDate)), ...
    'One or more acquisition dates could not be recovered from the audit.');

fprintf('PRESERVED TIMING METADATA\n');
fprintf('-------------------------\n');

for s = 1:20
    fprintf('Subject %02d | %-8s | %s', ...
        s,PatientID(s),datestr(AcquisitionDate(s),'dd-mmm-yyyy'));

    if ~isnat(AcquisitionDateTime(s))
        fprintf(' | %s',datestr(AcquisitionDateTime(s),'HH:MM:SS'));
    end

    fprintf(' | %s\n',TimingFieldUsed(s));
end

%% ============================================================
% 6. Decay-corrected expected activity
% =============================================================
DaysSinceAssay = days( ...
    dateshift(AcquisitionDate,'start','day') - assayDate);

assert(all(DaysSinceAssay>=0), ...
    'One or more acquisition dates precede the assay date.');

DecayFactor = 2.^(-DaysSinceAssay/halfLife_days);

ExpectedHot_kBq_mL = ...
    initialHot_kBq_mL.*DecayFactor;

ExpectedBackground_kBq_mL = ...
    initialBackground_kBq_mL.*DecayFactor;

%% ============================================================
% 7. Equal-weight subject background metrics
% =============================================================
BG7_Mean_kBq_mL = nan(20,1);
BG8_Mean_kBq_mL = nan(20,1);
BackgroundMean_kBq_mL = nan(20,1);

BG7_SD_kBq_mL = nan(20,1);
BG8_SD_kBq_mL = nan(20,1);
BackgroundSD_kBq_mL = nan(20,1);

BackgroundCOV_percent = nan(20,1);

BG7_VoxelCount = zeros(20,1);
BG8_VoxelCount = zeros(20,1);

for s = 1:20

    r7 = T.Subject==s & T.Label==7;
    r8 = T.Subject==s & T.Label==8;

    assert(nnz(r7)==1 && nnz(r8)==1, ...
        'Subject %d background labels are not unique.',s);

    BG7_Mean_kBq_mL(s) = T.Mean_kBq_mL(r7);
    BG8_Mean_kBq_mL(s) = T.Mean_kBq_mL(r8);

    BG7_SD_kBq_mL(s) = T.SD_kBq_mL(r7);
    BG8_SD_kBq_mL(s) = T.SD_kBq_mL(r8);

    BG7_VoxelCount(s) = T.VoxelCount(r7);
    BG8_VoxelCount(s) = T.VoxelCount(r8);

    BackgroundMean_kBq_mL(s) = ...
        (BG7_Mean_kBq_mL(s)+BG8_Mean_kBq_mL(s))/2;

    BackgroundSD_kBq_mL(s) = sqrt( ...
        (BG7_SD_kBq_mL(s)^2 + BG8_SD_kBq_mL(s)^2)/2);

    assert(BackgroundMean_kBq_mL(s)>0, ...
        'Subject %d background mean is non-positive.',s);

    assert(BackgroundSD_kBq_mL(s)>0, ...
        'Subject %d background SD is non-positive.',s);

    BackgroundCOV_percent(s) = ...
        100*BackgroundSD_kBq_mL(s)/BackgroundMean_kBq_mL(s);
end

BackgroundMetrics = table( ...
    Subject, ...
    PatientID, ...
    AcquisitionDate, ...
    AcquisitionDateTime, ...
    TimingFieldUsed, ...
    DaysSinceAssay, ...
    DecayFactor, ...
    ExpectedHot_kBq_mL, ...
    ExpectedBackground_kBq_mL, ...
    BG7_Mean_kBq_mL, ...
    BG8_Mean_kBq_mL, ...
    BackgroundMean_kBq_mL, ...
    BG7_SD_kBq_mL, ...
    BG8_SD_kBq_mL, ...
    BackgroundSD_kBq_mL, ...
    BackgroundCOV_percent, ...
    BG7_VoxelCount, ...
    BG8_VoxelCount);

%% ============================================================
% 8. Derived metrics for hot spheres 1-6
% =============================================================
hot = T(T.Label<=6,:);

assert(height(hot)==120, ...
    'Expected 120 hot-sphere rows; found %d.',height(hot));

nHot = height(hot);

MetricSubject = hot.Subject;
Label = hot.Label;
ROI = string(hot.ROI);
Diameter_mm = hot.Diameter_mm;
VoxelCount = hot.VoxelCount;
ROI_Volume_mL = hot.ROI_Volume_mL;

SphereMean_kBq_mL = hot.Mean_kBq_mL;
SphereMedian_kBq_mL = hot.Median_kBq_mL;
SphereSD_kBq_mL = hot.SD_kBq_mL;
SphereMinimum_kBq_mL = hot.Minimum_kBq_mL;
SphereMaximum_kBq_mL = hot.Maximum_kBq_mL;

MetricAcquisitionDate = NaT(nHot,1);
MetricDaysSinceAssay = nan(nHot,1);
MetricDecayFactor = nan(nHot,1);
MetricExpectedHot = nan(nHot,1);
MetricExpectedBackground = nan(nHot,1);
MetricBGMean = nan(nHot,1);
MetricBGSD = nan(nHot,1);
MetricBGCOV = nan(nHot,1);

TBRmean = nan(nHot,1);
TBRmax = nan(nHot,1);

RCmean = nan(nHot,1);
RCmax = nan(nHot,1);

CRCmean_percent = nan(nHot,1);
CRCmax_percent = nan(nHot,1);

SNR = nan(nHot,1);
CNR = nan(nHot,1);

BiasMean_percent = nan(nHot,1);
BiasMax_percent = nan(nHot,1);

for r = 1:nHot

    s = MetricSubject(r);

    MetricAcquisitionDate(r) = AcquisitionDate(s);
    MetricDaysSinceAssay(r) = DaysSinceAssay(s);
    MetricDecayFactor(r) = DecayFactor(s);

    MetricExpectedHot(r) = ExpectedHot_kBq_mL(s);
    MetricExpectedBackground(r) = ExpectedBackground_kBq_mL(s);

    MetricBGMean(r) = BackgroundMean_kBq_mL(s);
    MetricBGSD(r) = BackgroundSD_kBq_mL(s);
    MetricBGCOV(r) = BackgroundCOV_percent(s);

    TBRmean(r) = ...
        SphereMean_kBq_mL(r)/MetricBGMean(r);

    TBRmax(r) = ...
        SphereMaximum_kBq_mL(r)/MetricBGMean(r);

    RCmean(r) = ...
        SphereMean_kBq_mL(r)/MetricExpectedHot(r);

    RCmax(r) = ...
        SphereMaximum_kBq_mL(r)/MetricExpectedHot(r);

    CRCmean_percent(r) = ...
        100*(TBRmean(r)-1)/(trueTBR-1);

    CRCmax_percent(r) = ...
        100*(TBRmax(r)-1)/(trueTBR-1);

    SNR(r) = ...
        SphereMean_kBq_mL(r)/MetricBGSD(r);

    CNR(r) = ...
        (SphereMean_kBq_mL(r)-MetricBGMean(r))/MetricBGSD(r);

    BiasMean_percent(r) = ...
        100*(SphereMean_kBq_mL(r)-MetricExpectedHot(r))/ ...
        MetricExpectedHot(r);

    BiasMax_percent(r) = ...
        100*(SphereMaximum_kBq_mL(r)-MetricExpectedHot(r))/ ...
        MetricExpectedHot(r);
end

DerivedMetrics = table( ...
    MetricSubject, ...
    MetricAcquisitionDate, ...
    MetricDaysSinceAssay, ...
    MetricDecayFactor, ...
    Label,ROI,Diameter_mm,VoxelCount,ROI_Volume_mL, ...
    SphereMean_kBq_mL,SphereMedian_kBq_mL,SphereSD_kBq_mL, ...
    SphereMinimum_kBq_mL,SphereMaximum_kBq_mL, ...
    MetricExpectedHot,MetricExpectedBackground, ...
    MetricBGMean,MetricBGSD,MetricBGCOV, ...
    TBRmean,TBRmax,RCmean,RCmax, ...
    CRCmean_percent,CRCmax_percent,SNR,CNR, ...
    BiasMean_percent,BiasMax_percent, ...
    'VariableNames',{ ...
    'Subject','AcquisitionDate','DaysSinceAssay','DecayFactor', ...
    'Label','ROI','Diameter_mm','VoxelCount','ROI_Volume_mL', ...
    'SphereMean_kBq_mL','SphereMedian_kBq_mL','SphereSD_kBq_mL', ...
    'SphereMinimum_kBq_mL','SphereMaximum_kBq_mL', ...
    'ExpectedHot_kBq_mL','ExpectedBackground_kBq_mL', ...
    'BackgroundMean_kBq_mL','BackgroundSD_kBq_mL', ...
    'BackgroundCOV_percent','TBRmean','TBRmax','RCmean','RCmax', ...
    'CRCmean_percent','CRCmax_percent','SNR','CNR', ...
    'BiasMean_percent','BiasMax_percent'});

%% ============================================================
% 9. Numerical QC
% =============================================================
numericVariables = { ...
    'SphereMean_kBq_mL','SphereMaximum_kBq_mL', ...
    'ExpectedHot_kBq_mL','ExpectedBackground_kBq_mL', ...
    'BackgroundMean_kBq_mL','BackgroundSD_kBq_mL', ...
    'BackgroundCOV_percent','TBRmean','TBRmax','RCmean','RCmax', ...
    'CRCmean_percent','CRCmax_percent','SNR','CNR', ...
    'BiasMean_percent','BiasMax_percent'};

numericMatrix = DerivedMetrics{:,numericVariables};

assert(all(isfinite(numericMatrix(:))), ...
    'One or more derived metrics are non-finite.');

assert(all(DerivedMetrics.RCmean>0), ...
    'RCmean contains non-positive values.');

assert(all(DerivedMetrics.RCmax>0), ...
    'RCmax contains non-positive values.');

fprintf('\nDERIVED-METRIC NUMERICAL QC: PASS\n');
fprintf('120/120 hot-sphere rows contain finite metrics.\n\n');

%% ============================================================
% 10. Save
% =============================================================
writetable(DerivedMetrics,derivedPath);
writetable(BackgroundMetrics,backgroundPath);

%% ============================================================
% 11. Summary
% =============================================================
totalSeconds = toc(totalTimer);

fid = fopen(summaryPath,'w');
assert(fid~=-1,'Could not create Stage-2 summary.');

fprintf(fid,'RIDER PET STAGE 2 â€” LOCKED DERIVED QUANTITATIVE METRICS v2\n');
fprintf(fid,'============================================================\n\n');

fprintf(fid,'Raw DICOM required: no.\n');
fprintf(fid,'Timing metadata source mode: %s\n',timingMode);
fprintf(fid,'Timing audit file: %s\n\n',timingSourcePath);

fprintf(fid,'Stage-1 input rows: %d\n',height(T));
fprintf(fid,'Hot-sphere derived rows: %d\n',height(DerivedMetrics));
fprintf(fid,'Background subject rows: %d\n\n',height(BackgroundMetrics));

fprintf(fid,'LOCKED CONSTANTS\n');
fprintf(fid,'----------------\n');
fprintf(fid,'Assay date: 22-Jan-2007\n');
fprintf(fid,'Ge-68 physical half-life: %.1f days\n',halfLife_days);
fprintf(fid,'Initial hot activity: %.4f kBq/mL\n',initialHot_kBq_mL);
fprintf(fid,'Initial background activity: %.4f kBq/mL\n',initialBackground_kBq_mL);
fprintf(fid,'True target/background ratio for CRC: %.2f\n\n',trueTBR);

fprintf(fid,'LOCKED BACKGROUND DEFINITION\n');
fprintf(fid,'----------------------------\n');
fprintf(fid,'Background mean = equal-weight mean of labels 7 and 8.\n');
fprintf(fid,'Background SD = equal-weight RMS of label-7 and label-8 SD values.\n');
fprintf(fid,'Background COV = 100*background SD/background mean.\n\n');

fprintf(fid,'FORMULAS\n');
fprintf(fid,'--------\n');
fprintf(fid,'Decay factor = 2^(-days_since_assay/271).\n');
fprintf(fid,'TBRmean = sphere mean/background mean.\n');
fprintf(fid,'TBRmax = sphere maximum/background mean.\n');
fprintf(fid,'RCmean = sphere mean/expected hot activity.\n');
fprintf(fid,'RCmax = sphere maximum/expected hot activity.\n');
fprintf(fid,'CRCmean(%%) = 100*(TBRmean-1)/(4.00-1).\n');
fprintf(fid,'CRCmax(%%) = 100*(TBRmax-1)/(4.00-1).\n');
fprintf(fid,'SNR = sphere mean/background SD.\n');
fprintf(fid,'CNR = (sphere mean-background mean)/background SD.\n');
fprintf(fid,'BiasMean(%%) = 100*(sphere mean-expected hot)/expected hot.\n');
fprintf(fid,'BiasMax(%%) = 100*(sphere max-expected hot)/expected hot.\n\n');

fprintf(fid,'PRESERVED TIMING METADATA\n');
fprintf(fid,'-------------------------\n');

for s = 1:20

    fprintf(fid, ...
        ['Subject %02d | %s | acquisition date %s | ' ...
         'days since assay %.0f | decay factor %.8f | ' ...
         'expected hot %.6f | expected background %.6f kBq/mL | %s\n'], ...
        s,char(PatientID(s)), ...
        datestr(AcquisitionDate(s),'dd-mmm-yyyy'), ...
        DaysSinceAssay(s),DecayFactor(s), ...
        ExpectedHot_kBq_mL(s),ExpectedBackground_kBq_mL(s), ...
        char(TimingFieldUsed(s)));
end

fprintf(fid,'\nBACKGROUND SUMMARY\n');
fprintf(fid,'------------------\n');

for s = 1:20
    fprintf(fid, ...
        ['Subject %02d | BG7 mean %.6f | BG8 mean %.6f | ' ...
         'BG mean %.6f | BG SD %.6f | COV %.3f%%\n'], ...
        s,BG7_Mean_kBq_mL(s),BG8_Mean_kBq_mL(s), ...
        BackgroundMean_kBq_mL(s),BackgroundSD_kBq_mL(s), ...
        BackgroundCOV_percent(s));
end

fprintf(fid,'\nQC\n');
fprintf(fid,'--\n');
fprintf(fid,'Acquisition dates recovered from audit: %d/20\n', ...
    nnz(~isnat(AcquisitionDate)));
fprintf(fid,'Finite derived hot-sphere rows: %d/120\n', ...
    nnz(all(isfinite(numericMatrix),2)));
fprintf(fid,'Raw DICOM files read: 0\n');
fprintf(fid,'Images/masks/transforms modified: 0\n');
fprintf(fid,'Percentiles calculated: no.\n');
fprintf(fid,'Repeatability calculated: no.\n');
fprintf(fid,'ICC calculated: no.\n');
fprintf(fid,'Total runtime: %.2f seconds\n',totalSeconds);

fclose(fid);

fprintf('\n============================================================\n');
fprintf(' STAGE 2 DERIVED PET METRICS COMPLETE â€” v2\n');
fprintf('============================================================\n');
fprintf('Raw DICOM required          : NO\n');
fprintf('Timing metadata source      : %s\n',timingMode);
fprintf('Acquisition dates recovered : %d / 20\n',nnz(~isnat(AcquisitionDate)));
fprintf('Stage-1 ROI rows            : %d\n',height(T));
fprintf('Derived hot-sphere rows     : %d\n',height(DerivedMetrics));
fprintf('Background rows             : %d\n',height(BackgroundMetrics));
fprintf('Finite derived rows         : %d / 120\n', ...
    nnz(all(isfinite(numericMatrix),2)));
fprintf('Total runtime               : %.2f s\n\n',totalSeconds);

fprintf('Derived metrics:\n%s\n\n',derivedPath);
fprintf('Background metrics:\n%s\n\n',backgroundPath);
fprintf('Summary:\n%s\n\n',summaryPath);
fprintf('No raw DICOM, PET, CT, mask, or transform was modified.\n');
fprintf('Repeatability/ICC were NOT calculated in this stage.\n');
fprintf('============================================================\n');

end


%% ============================================================
% Find an existing audit file recursively
% =============================================================
function outputPath = findExistingFile(primaryRoot,fallbackRoot,fileName)

outputPath = "";

if isfolder(primaryRoot)

    hits = dir(fullfile(primaryRoot,'**',fileName));

    if ~isempty(hits)
        outputPath = string(fullfile(hits(1).folder,hits(1).name));
        return;
    end
end

if isfolder(fallbackRoot)

    hits = dir(fullfile(fallbackRoot,'**',fileName));

    if ~isempty(hits)
        outputPath = string(fullfile(hits(1).folder,hits(1).name));
        return;
    end
end

end


%% ============================================================
% Check table columns
% =============================================================
function assertVariables(T,names,label)

for k = 1:numel(names)
    assert(ismember(names{k},T.Properties.VariableNames), ...
        '%s is missing variable: %s',label,names{k});
end

end


%% ============================================================
% Extract trailing numeric subject number from PatientID
% SNMcb01 -> 1, SNMCB20 -> 20
% =============================================================
function numbers = trailingSubjectNumber(ids)

ids = string(ids);
numbers = nan(size(ids));

for k = 1:numel(ids)

    token = regexp( ...
        char(ids(k)),'(\d+)\s*$','tokens','once');

    if ~isempty(token)
        numbers(k) = str2double(token{1});
    end
end

end


%% ============================================================
% Return first nonmissing table-column value
% =============================================================
function value = firstNonMissingValue(column)

value = missing;

for k = 1:numel(column)

    candidate = column(k);

    if ~ismissingValue(candidate)
        value = candidate;
        return;
    end
end

end


%% ============================================================
% Generic missing check for numeric/string/cell values
% =============================================================
function tf = ismissingValue(value)

if iscell(value)
    if isempty(value)
        tf = true;
        return;
    end
    value = value{1};
end

if isnumeric(value)
    tf = isempty(value) || any(isnan(double(value(:))));
elseif isstring(value)
    tf = ismissing(value) || strlength(strtrim(value))==0 || ...
        strcmpi(strtrim(value),"NaN");
elseif ischar(value)
    tf = isempty(strtrim(value)) || strcmpi(strtrim(value),'NaN');
else
    try
        tf = ismissing(value);
    catch
        tf = false;
    end
end

end


%% ============================================================
% Parse DICOM date from numeric 20070127 or text "20070127"
% =============================================================
function dt = parseDicomDateValue(value)

dt = NaT;

if iscell(value)
    value = value{1};
end

if isnumeric(value)

    if isempty(value) || isnan(value)
        return;
    end

    textValue = sprintf('%.0f',double(value));

else
    textValue = char(string(value));
end

textValue = regexprep(strtrim(textValue),'[^0-9]','');

if numel(textValue)<8
    return;
end

textValue = textValue(1:8);

try
    dt = datetime(textValue,'InputFormat','yyyyMMdd');
catch
    dt = NaT;
end

end


%% ============================================================
% Combine audit date and time
% Handles leading-zero times that CSV import may turn numeric:
%   36 -> 00:00:36
%   1042 -> 00:10:42
%   183459 -> 18:34:59
% =============================================================
function dt = combineAuditDateAndTime(dateValue,timeValue)

dateOnly = parseDicomDateValue(dateValue);

if isnat(dateOnly)
    dt = NaT;
    return;
end

if iscell(timeValue)
    timeValue = timeValue{1};
end

if isnumeric(timeValue)

    if isempty(timeValue) || isnan(timeValue)
        dt = dateOnly;
        return;
    end

    timeText = sprintf('%06.0f',double(timeValue));

else

    timeText = char(string(timeValue));
    timeText = strtrim(timeText);

    if isempty(timeText)
        dt = dateOnly;
        return;
    end

    % Remove fractional seconds before normalization.
    dotIndex = strfind(timeText,'.');
    if ~isempty(dotIndex)
        timeText = timeText(1:dotIndex(1)-1);
    end

    timeText = regexprep(timeText,'[^0-9]','');

    if isempty(timeText)
        dt = dateOnly;
        return;
    end

    timeText = [repmat('0',1,max(0,6-numel(timeText))) timeText];
    timeText = timeText(end-5:end);
end

dateText = datestr(dateOnly,'yyyymmdd');

try
    dt = datetime( ...
        [dateText timeText], ...
        'InputFormat','yyyyMMddHHmmss');
catch
    dt = dateOnly;
end

end

