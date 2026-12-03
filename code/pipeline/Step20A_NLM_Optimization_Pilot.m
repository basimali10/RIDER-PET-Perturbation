function Step20A_NLM_Optimization_Pilot()
% Step20A_NLM_Optimization_Pilot
%
% FINAL SUBJECT-1 NLM PARAMETER-OPTIMIZATION PILOT
% =============================================================
%
% PURPOSE
% -------
% Resolve the NLM parameter before the final 20-subject denoising analysis.
% Earlier Subject-1 pilots established two useful bounds:
%   - h = 1.00 x measured noisy background RMS SD was too strong and
%     over-smoothed the background and small targets.
%   - lower settings used previously (0.35 / 0.45 / 0.55 for Moderate /
%     High / Very_High) were too weak.
%
% This pilot tests intermediate NLM strengths while preserving the original
% denoising study design. It does NOT alter Gaussian or bilateral filtering,
% the noisy PET realizations, ROI masks, image geometry, or quantitative
% definitions.
%
% INPUTS
% ------
% Clean Subject-1 PET and fixed PET-space ROI mask:
%   I:\1.Rider Project\1.Raw data\Subject 1\PET\
%
% Existing Subject-1 noisy PET realizations are found recursively inside:
%   I:\1.Rider Project\Noise_Perturbation_Batch\
%
% NLM PARAMETER LEVELS
% --------------------
% h = factor x measured noisy background RMS SD
%
% Moderate  (15% target BG COV): 0.50, 0.60, 0.70
% High      (20% target BG COV): 0.60, 0.70, 0.80
% Very_High (25% target BG COV): 0.70, 0.80, 0.90
%
% NLM search radius: 1 voxel
% NLM patch radius : 1 voxel
%
% DESIGN
% ------
% 3 severities x 3 NLM levels x 10 paired realizations = 90 denoised PETs.
% Same noisy realization is used across all candidate levels.
% Same fixed PET-space ROI mask is used for all measurements.
% PET is never resampled. Negative values are not clipped.
% No registration or ROI perturbations are mixed into this pilot.
%
% SELECTION PRINCIPLE
% -------------------
% This script does NOT automatically select a winning NLM factor.
% The final setting should be chosen from the generated evidence using the
% same quantitative logic applied to the bilateral optimization:
%   1) closeness of denoised BG COV to clean BG COV,
%   2) preservation of mean and maximum activity,
%   3) RC/CRC preservation,
%   4) SNR/CNR behavior,
%   5) explicit 12-mm and 9-mm target preservation.
%
% OUTPUT
% ------
% I:\1.Rider Project\Perturbations\Denoising_NLM_Optimization_Pilot\
%   Moderate\Factor_...\*.nii.gz
%   High\Factor_...\*.nii.gz
%   Very_High\Factor_...\*.nii.gz
%   Results\
%       NLM_Optimization_Quantitative_Metrics.csv
%       NLM_Optimization_Background_Metrics.csv
%       NLM_Optimization_QC_Metrics.csv
%       NLM_Optimization_Percentiles_P0_P100.csv
%       NLM_Optimization_Severity_Level_Summary.csv
%
clc;
close all;
pilotTimer = tic;

%% ========================================================================
% 1. Paths
% =========================================================================
projectRoot = 'I:\1.Rider Project';

cleanPETPath = fullfile( ...
    projectRoot,'1.Raw data','Subject 1','PET','Subject_1_PET.nii.gz');

maskPath = fullfile( ...
    projectRoot,'1.Raw data','Subject 1','PET', ...
    'Subject_1_ReferenceMask_On_PET.nii.gz');

noiseRoot = fullfile(projectRoot,'Noise_Perturbation_Batch');

finalRoot = fullfile(projectRoot,'Perturbations','Denoising_NLM_Optimization_Pilot');
resultsRoot = fullfile(finalRoot,'Results');

assert(isfile(cleanPETPath),'Clean Subject 1 PET not found:\n%s',cleanPETPath);
assert(isfile(maskPath),'Subject 1 PET-space mask not found:\n%s',maskPath);
assert(isfolder(noiseRoot),'Noise perturbation batch folder not found:\n%s',noiseRoot);


%% ========================================================================
% 2. Final parameter levels
% =========================================================================
severityNames = ["Moderate","High","Very_High"];
targetCOV = [15 20 25];
nRealizations = 10;

% One row per severity; three intermediate candidate h factors per row.
factorGrid = [ ...
    0.50 0.60 0.70; ... % Moderate
    0.60 0.70 0.80; ... % High
    0.70 0.80 0.90];    % Very High

nlmSearchRadius_vox = 1;
nlmPatchRadius_vox = 1;
filterName = "NLM";
parameterDescription = "NLM h factor x noisy BG SD";

%% ========================================================================
% 3. Overwrite only final optimization images + all result tables
% =========================================================================
if isfolder(finalRoot)
    rmdir(finalRoot,'s');
end
mkdir(finalRoot);
mkdir(resultsRoot);

for s = 1:numel(severityNames)
    severity = severityNames(s);
    for p = 1:size(factorGrid,2)
        factorTag = factorToTag(factorGrid(s,p));
        outDir = fullfile(finalRoot,char(severity),['Factor_' factorTag]);
        mkdir(outDir);
    end
end


%% ========================================================================
% 4. Read clean native PET + unchanged reference mask
% =========================================================================
pInfo = niftiinfo(cleanPETPath);
mInfo = niftiinfo(maskPath);

cleanPET = double(squeeze(niftiread(pInfo)))/1000; % kBq/mL
M = uint8(squeeze(niftiread(mInfo)));

assert(isequal(size(cleanPET),size(M)),'Clean PET/mask size mismatch.');
assert(all(isfinite(cleanPET(:))),'Clean PET contains non-finite voxels.');

spacing = double(pInfo.PixelDimensions(1:3));
maskSpacing = double(mInfo.PixelDimensions(1:3));
assert(all(abs(spacing-maskSpacing)<1e-9),'PET/mask spacing mismatch.');
assert(all(ismember(0:8,double(unique(M(:)))')),'Mask labels 0-8 not all present.');

voxelVolume_mL = prod(spacing)/1000;

%% ========================================================================
% 5. Subject 1 truth + clean baseline
% =========================================================================
daysSinceAssay = 5;
decayFactor = 2^(-daysSinceAssay/271);
ExpectedHot = 64.75*decayFactor;
ExpectedBG = 16.28*decayFactor;
TrueTBR = 4.00;

[cleanHot,cleanBG,cleanPct] = quantifyPET( ...
    cleanPET,M,voxelVolume_mL,ExpectedHot,ExpectedBG,TrueTBR);

fprintf('\n============================================================\n');
fprintf(' RIDER FINAL SUBJECT 1 NLM-LEVEL PILOT\n');
fprintf('============================================================\n');
fprintf('Clean BG COV : %.4f %%\n',cleanBG.BackgroundCOV_percent);
fprintf('Moderate     : 0.50 / 0.60 / 0.70 x noisy BG SD\n');
fprintf('High         : 0.60 / 0.70 / 0.80 x noisy BG SD\n');
fprintf('Very High    : 0.70 / 0.80 / 0.90 x noisy BG SD\n');
fprintf('Realizations : 10 per severity per level\n');
fprintf('Expected PET : 90 NLM-denoised images\n');
fprintf('Results      : CSV only, existing result files overwritten\n');
fprintf('============================================================\n\n');

%% ========================================================================
% 6. Initialize output tables
% =========================================================================
QuantAll = table();
BackgroundAll = table();
PctAll = table();
QC = table();
Summary = table();

% Clean hot baseline once.
cleanHot.Subject = repmat(1,height(cleanHot),1);
cleanHot.State = repmat("Clean",height(cleanHot),1);
cleanHot.Filter = repmat("None",height(cleanHot),1);
cleanHot.Severity = repmat("Clean",height(cleanHot),1);
cleanHot.TargetBackgroundCOV_percent = nan(height(cleanHot),1);
cleanHot.Realization = zeros(height(cleanHot),1);
cleanHot.FilterParameterFactor = nan(height(cleanHot),1);
cleanHot.FilterParameterDescription = repmat("None",height(cleanHot),1);
cleanHot.ParameterLevel = repmat("None",height(cleanHot),1);
cleanHot = addEmptyComparisonColumns(cleanHot);
QuantAll = [QuantAll; cleanHot];

% Clean background baseline once.
cleanBG.Subject = 1;
cleanBG.State = "Clean";
cleanBG.Filter = "None";
cleanBG.Severity = "Clean";
cleanBG.TargetBackgroundCOV_percent = NaN;
cleanBG.Realization = 0;
cleanBG.FilterParameterFactor = NaN;
cleanBG.FilterParameterDescription = "None";
cleanBG.ParameterLevel = "None";
cleanBG = addEmptyBackgroundComparisonColumns(cleanBG);
BackgroundAll = [BackgroundAll; cleanBG];

% Clean P0-P100 once.
cleanPct.Subject = repmat(1,height(cleanPct),1);
cleanPct.State = repmat("Clean",height(cleanPct),1);
cleanPct.Filter = repmat("None",height(cleanPct),1);
cleanPct.Severity = repmat("Clean",height(cleanPct),1);
cleanPct.TargetBackgroundCOV_percent = nan(height(cleanPct),1);
cleanPct.Realization = zeros(height(cleanPct),1);
cleanPct.FilterParameterFactor = nan(height(cleanPct),1);
cleanPct.ParameterLevel = repmat("None",height(cleanPct),1);
PctAll = [PctAll; cleanPct];

%% ========================================================================
% 7. Process all noisy PETs and all final NLM levels
% =========================================================================
for s = 1:numel(severityNames)

    severity = severityNames(s);

    for r = 1:nRealizations

        noisyName = sprintf('Subject_01_Noise_%s_R%02d_PET.nii.gz',char(severity),r);
        noisyPath = resolveUniqueFile(noiseRoot,noisyName);

        nInfo = niftiinfo(noisyPath);
        noisyPET = double(squeeze(niftiread(nInfo)))/1000;

        assert(isequal(size(noisyPET),size(cleanPET)), ...
            'Noisy PET size mismatch: %s',noisyPath);
        assert(all(isfinite(noisyPET(:))), ...
            'Noisy PET contains non-finite voxels: %s',noisyPath);

        [noisyHot,noisyBG,noisyPct] = quantifyPET( ...
            noisyPET,M,voxelVolume_mL,ExpectedHot,ExpectedBG,TrueTBR);

        %% Save noisy state ONCE for this realization/severity
        nq = noisyHot;
        nq.Subject = repmat(1,height(nq),1);
        nq.State = repmat("Noisy",height(nq),1);
        nq.Filter = repmat("None",height(nq),1);
        nq.Severity = repmat(severity,height(nq),1);
        nq.TargetBackgroundCOV_percent = repmat(targetCOV(s),height(nq),1);
        nq.Realization = repmat(r,height(nq),1);
        nq.FilterParameterFactor = nan(height(nq),1);
        nq.FilterParameterDescription = repmat("None",height(nq),1);
        nq.ParameterLevel = repmat("None",height(nq),1);
        nq = addEmptyComparisonColumns(nq);
        nq = addNoisyVsCleanColumns(nq,cleanHot);
        QuantAll = [QuantAll; nq]; %#ok<AGROW>

        nb = noisyBG;
        nb.Subject = 1;
        nb.State = "Noisy";
        nb.Filter = "None";
        nb.Severity = severity;
        nb.TargetBackgroundCOV_percent = targetCOV(s);
        nb.Realization = r;
        nb.FilterParameterFactor = NaN;
        nb.FilterParameterDescription = "None";
        nb.ParameterLevel = "None";
        nb = addEmptyBackgroundComparisonColumns(nb);
        nb.ResidualFromClean_BGMean_percent = pctChange(nb.BackgroundMean_kBq_mL,cleanBG.BackgroundMean_kBq_mL);
        nb.ResidualFromClean_BGSD_percent = pctChange(nb.BackgroundSD_kBq_mL,cleanBG.BackgroundSD_kBq_mL);
        nb.ResidualFromClean_BGCOV_percent = pctChange(nb.BackgroundCOV_percent,cleanBG.BackgroundCOV_percent);
        BackgroundAll = [BackgroundAll; nb]; %#ok<AGROW>

        np = noisyPct;
        np.Subject = repmat(1,height(np),1);
        np.State = repmat("Noisy",height(np),1);
        np.Filter = repmat("None",height(np),1);
        np.Severity = repmat(severity,height(np),1);
        np.TargetBackgroundCOV_percent = repmat(targetCOV(s),height(np),1);
        np.Realization = repmat(r,height(np),1);
        np.FilterParameterFactor = nan(height(np),1);
        np.ParameterLevel = repmat("None",height(np),1);
        PctAll = [PctAll; np]; %#ok<AGROW>

        noisyBGsd = noisyBG.BackgroundSD_kBq_mL;

        %% Test all three final parameter levels for this severity
        for p = 1:size(factorGrid,2)

            factor = factorGrid(s,p);
            nlmH = factor * noisyBGsd;
            denPET = nlmFilter3D( ...
                noisyPET,nlmSearchRadius_vox,nlmPatchRadius_vox,nlmH);

            assert(all(isfinite(denPET(:))), ...
                'NLM factor %.2f produced non-finite voxels.',factor);

            factorTag = factorToTag(factor);
            levelName = "Level_" + string(p);
            outDir = fullfile(finalRoot,char(severity),['Factor_' factorTag]);
            outBase = fullfile(outDir, ...
                sprintf('Subject_01_NLM_%s_F%s_R%02d_PET', ...
                char(severity),factorTag,r));
            outGz = [outBase '.nii.gz'];

            if isfile(outGz), delete(outGz); end

            outInfo = nInfo;
            outInfo.Datatype = 'single';
            outInfo.BitsPerPixel = 32;
            if isfield(outInfo,'MultiplicativeScaling'), outInfo.MultiplicativeScaling = 1; end
            if isfield(outInfo,'AdditiveOffset'), outInfo.AdditiveOffset = 0; end

            niftiwrite(single(denPET*1000),outBase,outInfo,'Compressed',true);
            assert(isfile(outGz),'Failed to save denoised PET:\n%s',outGz);

            [H,BG,Pct] = quantifyPET( ...
                denPET,M,voxelVolume_mL,ExpectedHot,ExpectedBG,TrueTBR);

            %% Quantitative rows
            H.Subject = repmat(1,height(H),1);
            H.State = repmat("Denoised",height(H),1);
            H.Filter = repmat(filterName,height(H),1);
            H.Severity = repmat(severity,height(H),1);
            H.TargetBackgroundCOV_percent = repmat(targetCOV(s),height(H),1);
            H.Realization = repmat(r,height(H),1);
            H.FilterParameterFactor = repmat(factor,height(H),1);
            H.FilterParameterDescription = repmat(parameterDescription,height(H),1);
            H.ParameterLevel = repmat(levelName,height(H),1);
            H = addEmptyComparisonColumns(H);
            H = addDenoisedComparisonColumns(H,noisyHot,cleanHot);
            QuantAll = [QuantAll; H]; %#ok<AGROW>

            %% Background row
            BG.Subject = 1;
            BG.State = "Denoised";
            BG.Filter = filterName;
            BG.Severity = severity;
            BG.TargetBackgroundCOV_percent = targetCOV(s);
            BG.Realization = r;
            BG.FilterParameterFactor = factor;
            BG.FilterParameterDescription = parameterDescription;
            BG.ParameterLevel = levelName;
            BG = addEmptyBackgroundComparisonColumns(BG);
            BG.DeltaFromNoisy_BGMean_percent = pctChange(BG.BackgroundMean_kBq_mL,noisyBG.BackgroundMean_kBq_mL);
            BG.DeltaFromNoisy_BGSD_percent = pctChange(BG.BackgroundSD_kBq_mL,noisyBG.BackgroundSD_kBq_mL);
            BG.DeltaFromNoisy_BGCOV_percent = pctChange(BG.BackgroundCOV_percent,noisyBG.BackgroundCOV_percent);
            BG.ResidualFromClean_BGMean_percent = pctChange(BG.BackgroundMean_kBq_mL,cleanBG.BackgroundMean_kBq_mL);
            BG.ResidualFromClean_BGSD_percent = pctChange(BG.BackgroundSD_kBq_mL,cleanBG.BackgroundSD_kBq_mL);
            BG.ResidualFromClean_BGCOV_percent = pctChange(BG.BackgroundCOV_percent,cleanBG.BackgroundCOV_percent);
            BackgroundAll = [BackgroundAll; BG]; %#ok<AGROW>

            %% Percentiles
            Pct.Subject = repmat(1,height(Pct),1);
            Pct.State = repmat("Denoised",height(Pct),1);
            Pct.Filter = repmat(filterName,height(Pct),1);
            Pct.Severity = repmat(severity,height(Pct),1);
            Pct.TargetBackgroundCOV_percent = repmat(targetCOV(s),height(Pct),1);
            Pct.Realization = repmat(r,height(Pct),1);
            Pct.FilterParameterFactor = repmat(factor,height(Pct),1);
            Pct.ParameterLevel = repmat(levelName,height(Pct),1);
            PctAll = [PctAll; Pct]; %#ok<AGROW>

            %% QC row
            qcRow = table( ...
                1,severity,targetCOV(s),r,filterName,factor,levelName, ...
                parameterDescription,nlmH, ...
                noisyBG.BackgroundMean_kBq_mL,noisyBG.BackgroundSD_kBq_mL, ...
                noisyBG.BackgroundCOV_percent, ...
                BG.BackgroundMean_kBq_mL,BG.BackgroundSD_kBq_mL, ...
                BG.BackgroundCOV_percent,cleanBG.BackgroundCOV_percent, ...
                BG.BackgroundCOV_percent-cleanBG.BackgroundCOV_percent, ...
                abs(BG.BackgroundCOV_percent-cleanBG.BackgroundCOV_percent), ...
                nnz(noisyPET<0),nnz(denPET<0), ...
                100*nnz(denPET<0)/numel(denPET),string(outGz), ...
                'VariableNames',{ ...
                'Subject','Severity','TargetBackgroundCOV_percent','Realization', ...
                'Filter','FilterParameterFactor','ParameterLevel', ...
                'FilterParameterDescription','NLM_h_kBq_mL', ...
                'Noisy_BGMean_kBq_mL','Noisy_BGSD_kBq_mL','Noisy_BGCOV_percent', ...
                'Denoised_BGMean_kBq_mL','Denoised_BGSD_kBq_mL', ...
                'Denoised_BGCOV_percent','Clean_BGCOV_percent', ...
                'DenoisedMinusClean_COV_percentagePoints', ...
                'AbsoluteCOVErrorFromClean_percentagePoints', ...
                'NoisyNegativeVoxelCount','DenoisedNegativeVoxelCount', ...
                'DenoisedNegativeVoxelFraction_percent','DenoisedPET_Path'});
            QC = [QC; qcRow]; %#ok<AGROW>

            fprintf('R%02d %-9s factor %.2f : BG COV %.2f%% -> %.2f%% | 9mm mean residual %+6.2f%%\n', ...
                r,severity,factor,noisyBG.BackgroundCOV_percent, ...
                BG.BackgroundCOV_percent, ...
                H.ResidualFromClean_MeanActivity_percent(H.Label==6));
        end
    end
end

%% ========================================================================
% 8. Integrity checks
% =========================================================================
expectedQuantRows = 6 + (3*10*6) + (3*3*10*6); % 726
expectedBGRows = 1 + (3*10) + (3*3*10);         % 121
expectedPctRows = 8 + (3*10*8) + (3*3*10*8);   % 968
expectedQCRows = 3*3*10;                         % 90

assert(height(QuantAll)==expectedQuantRows, ...
    'Quantitative row-count mismatch: %d vs %d.',height(QuantAll),expectedQuantRows);
assert(height(BackgroundAll)==expectedBGRows, ...
    'Background row-count mismatch: %d vs %d.',height(BackgroundAll),expectedBGRows);
assert(height(PctAll)==expectedPctRows, ...
    'Percentile row-count mismatch: %d vs %d.',height(PctAll),expectedPctRows);
assert(height(QC)==expectedQCRows, ...
    'QC row-count mismatch: %d vs %d.',height(QC),expectedQCRows);

savedPET = dir(fullfile(finalRoot,'**','*.nii.gz'));
assert(numel(savedPET)==90,'Expected 90 final NLM PET files, found %d.',numel(savedPET));

%% ========================================================================
% 9. Final 9-row severity/factor summary
% =========================================================================
for s = 1:numel(severityNames)
    severity = severityNames(s);

    for p = 1:size(factorGrid,2)
        factor = factorGrid(s,p);
        levelName = "Level_" + string(p);

        qIdx = QuantAll.State=="Denoised" & QuantAll.Filter==filterName & ...
            QuantAll.Severity==severity & abs(QuantAll.FilterParameterFactor-factor)<1e-12;
        bgIdx = BackgroundAll.State=="Denoised" & BackgroundAll.Filter==filterName & ...
            BackgroundAll.Severity==severity & abs(BackgroundAll.FilterParameterFactor-factor)<1e-12;

        idx12 = qIdx & QuantAll.Label==5;
        idx9  = qIdx & QuantAll.Label==6;

        assert(nnz(bgIdx)==10,'Expected 10 BG rows for %s factor %.2f.',severity,factor);
        assert(nnz(idx12)==10,'Expected 10 12-mm rows for %s factor %.2f.',severity,factor);
        assert(nnz(idx9)==10,'Expected 10 9-mm rows for %s factor %.2f.',severity,factor);

        row = table( ...
            filterName,severity,targetCOV(s),factor,levelName,parameterDescription, ...
            cleanBG.BackgroundCOV_percent, ...
            mean(BackgroundAll.BackgroundCOV_percent(bgIdx)), ...
            mean(abs(BackgroundAll.BackgroundCOV_percent(bgIdx)-cleanBG.BackgroundCOV_percent)), ...
            mean(QuantAll.ResidualFromClean_MeanActivity_percent(qIdx)), ...
            mean(abs(QuantAll.ResidualFromClean_MeanActivity_percent(qIdx))), ...
            mean(QuantAll.ResidualFromClean_MaxActivity_percent(qIdx)), ...
            mean(abs(QuantAll.ResidualFromClean_MaxActivity_percent(qIdx))), ...
            mean(QuantAll.ResidualFromClean_RCmean_percent(qIdx)), ...
            mean(QuantAll.ResidualFromClean_RCmax_percent(qIdx)), ...
            mean(QuantAll.ResidualFromClean_SNR_percent(qIdx)), ...
            mean(QuantAll.ResidualFromClean_CNR_percent(qIdx)), ...
            mean(QuantAll.ResidualFromClean_MeanActivity_percent(idx12)), ...
            mean(abs(QuantAll.ResidualFromClean_MeanActivity_percent(idx12))), ...
            max(abs(QuantAll.ResidualFromClean_MeanActivity_percent(idx12))), ...
            mean(QuantAll.ResidualFromClean_MaxActivity_percent(idx12)), ...
            mean(abs(QuantAll.ResidualFromClean_MaxActivity_percent(idx12))), ...
            mean(QuantAll.ResidualFromClean_CRCmean_percentagePoints(idx12)), ...
            mean(QuantAll.ResidualFromClean_CNR_percent(idx12)), ...
            mean(QuantAll.ResidualFromClean_MeanActivity_percent(idx9)), ...
            mean(abs(QuantAll.ResidualFromClean_MeanActivity_percent(idx9))), ...
            max(abs(QuantAll.ResidualFromClean_MeanActivity_percent(idx9))), ...
            mean(QuantAll.ResidualFromClean_MaxActivity_percent(idx9)), ...
            mean(abs(QuantAll.ResidualFromClean_MaxActivity_percent(idx9))), ...
            max(abs(QuantAll.ResidualFromClean_MaxActivity_percent(idx9))), ...
            mean(QuantAll.ResidualFromClean_CRCmean_percentagePoints(idx9)), ...
            mean(QuantAll.ResidualFromClean_CNR_percent(idx9)), ...
            'VariableNames',{ ...
            'Filter','Severity','InputTargetCOV_percent','FilterParameterFactor', ...
            'ParameterLevel','FilterParameterDescription','CleanBGCOV_percent', ...
            'MeanDenoisedBGCOV_percent','MeanAbsoluteBGCOVErrorFromClean_percentagePoints', ...
            'MeanResidual_MeanActivity_AllSpheres_percent', ...
            'MeanAbsoluteResidual_MeanActivity_AllSpheres_percent', ...
            'MeanResidual_MaxActivity_AllSpheres_percent', ...
            'MeanAbsoluteResidual_MaxActivity_AllSpheres_percent', ...
            'MeanResidual_RCmean_AllSpheres_percent','MeanResidual_RCmax_AllSpheres_percent', ...
            'MeanResidual_SNR_AllSpheres_percent','MeanResidual_CNR_AllSpheres_percent', ...
            'MeanResidual_12mm_MeanActivity_percent', ...
            'MeanAbsoluteResidual_12mm_MeanActivity_percent', ...
            'MaxAbsoluteResidual_12mm_MeanActivity_percent', ...
            'MeanResidual_12mm_MaxActivity_percent', ...
            'MeanAbsoluteResidual_12mm_MaxActivity_percent', ...
            'MeanResidual_12mm_CRCmean_percentagePoints', ...
            'MeanResidual_12mm_CNR_percent', ...
            'MeanResidual_9mm_MeanActivity_percent', ...
            'MeanAbsoluteResidual_9mm_MeanActivity_percent', ...
            'MaxAbsoluteResidual_9mm_MeanActivity_percent', ...
            'MeanResidual_9mm_MaxActivity_percent', ...
            'MeanAbsoluteResidual_9mm_MaxActivity_percent', ...
            'MaxAbsoluteResidual_9mm_MaxActivity_percent', ...
            'MeanResidual_9mm_CRCmean_percentagePoints', ...
            'MeanResidual_9mm_CNR_percent'});

        Summary = [Summary; row]; %#ok<AGROW>
    end
end

assert(height(Summary)==9,'Expected 9 summary rows, found %d.',height(Summary));

%% ========================================================================
% 10. Write CSV files - overwrite same result filenames
% =========================================================================
quantCsv = fullfile(resultsRoot,'NLM_Optimization_Quantitative_Metrics.csv');
bgCsv = fullfile(resultsRoot,'NLM_Optimization_Background_Metrics.csv');
qcCsv = fullfile(resultsRoot,'NLM_Optimization_QC_Metrics.csv');
pctCsv = fullfile(resultsRoot,'NLM_Optimization_Percentiles_P0_P100.csv');
summaryCsv = fullfile(resultsRoot,'NLM_Optimization_Severity_Level_Summary.csv');

writetable(QuantAll,quantCsv);
writetable(BackgroundAll,bgCsv);
writetable(QC,qcCsv);
writetable(PctAll,pctCsv);
writetable(Summary,summaryCsv);

assert(isfile(quantCsv) && isfile(bgCsv) && isfile(qcCsv) && ...
    isfile(pctCsv) && isfile(summaryCsv), ...
    'One or more final pilot CSV files were not created.');

%% ========================================================================
% 11. Completion
% =========================================================================
elapsed = toc(pilotTimer);

fprintf('\n============================================================\n');
fprintf(' FINAL SUBJECT 1 NLM-LEVEL PILOT COMPLETE\n');
fprintf('============================================================\n');
fprintf('Final NLM PETs : %d\n',numel(savedPET));
fprintf('Quantitative rows     : %d\n',height(QuantAll));
fprintf('Background rows       : %d\n',height(BackgroundAll));
fprintf('QC rows               : %d\n',height(QC));
fprintf('Percentile rows       : %d\n',height(PctAll));
fprintf('Summary rows          : %d\n',height(Summary));
fprintf('Runtime               : %.2f minutes\n',elapsed/60);
fprintf('Results               : %s\n',resultsRoot);
fprintf('Images                : %s\n',finalRoot);
fprintf('============================================================\n\n');

disp(Summary);

end


%% =========================================================================
% Compact 3-D NLM filter (same implementation used in the prior NLM pilots)
% =========================================================================
function Y = nlmFilter3D(X,searchRadius,patchRadius,h)

assert(h>0,'NLM h must be positive.');
sz = size(X);
padR = searchRadius + patchRadius;
Xp = padarray(X,[padR padR padR],'replicate','both');
cx = (1:sz(1)) + padR;
cy = (1:sz(2)) + padR;
cz = (1:sz(3)) + padR;
C = Xp(cx,cy,cz);
num = zeros(sz);
den = zeros(sz);
patchSize = 2*patchRadius+1;

for dx = -searchRadius:searchRadius
    for dy = -searchRadius:searchRadius
        for dz = -searchRadius:searchRadius
            sx = cx + dx;
            sy = cy + dy;
            szidx = cz + dz;
            S = Xp(sx,sy,szidx);
            D2 = (C-S).^2;
            patchMSE = imboxfilt3(D2,[patchSize patchSize patchSize], ...
                'Padding','replicate');
            corrected = max(patchMSE - 2*h^2,0);
            W = exp(-corrected/(h^2 + eps));
            num = num + W.*S;
            den = den + W;
        end
    end
end

Y = num ./ max(den,eps);
Y(~isfinite(Y)) = X(~isfinite(Y));

end


%% =========================================================================
% Resolve exactly one noisy PET by filename anywhere under the batch root
% =========================================================================
function fullPath = resolveUniqueFile(rootDir,fileName)

hits = dir(fullfile(rootDir,'**',fileName));
assert(~isempty(hits),'Noisy PET not found recursively under:\n%s\nExpected name: %s', ...
    rootDir,fileName);
assert(numel(hits)==1, ...
    'Expected exactly one match for %s under %s, found %d.', ...
    fileName,rootDir,numel(hits));
fullPath = fullfile(hits(1).folder,hits(1).name);

end


%% =========================================================================
% PET quantification + P0-P100
% =========================================================================
function [H,B,Pct] = quantifyPET(PET,M,voxelVolume_mL,ExpectedHot,ExpectedBG,TrueTBR)

roiNames = [ ...
    "36 mm sphere";"27 mm sphere";"21 mm sphere";"16 mm sphere"; ...
    "12 mm sphere";"9 mm sphere";"20 mm background center"; ...
    "20 mm background other"];

diameterMM = [36;27;21;16;12;9;20;20];
Label = (1:8)';
ROI = roiNames;
Diameter_mm = diameterMM;
VoxelCount = zeros(8,1);
ROI_Volume_mL = zeros(8,1);
Mean_kBq_mL = nan(8,1);
Median_kBq_mL = nan(8,1);
SD_kBq_mL = nan(8,1);
Minimum_kBq_mL = nan(8,1);
Maximum_kBq_mL = nan(8,1);
P = nan(8,101);

for L = 1:8
    x = double(PET(M==L));
    assert(~isempty(x),'Label %d contains zero voxels.',L);
    assert(all(isfinite(x)),'Label %d contains non-finite samples.',L);
    VoxelCount(L) = numel(x);
    ROI_Volume_mL(L) = numel(x)*voxelVolume_mL;
    Mean_kBq_mL(L) = mean(x);
    Median_kBq_mL(L) = median(x);
    SD_kBq_mL(L) = std(x,0);
    Minimum_kBq_mL(L) = min(x);
    Maximum_kBq_mL(L) = max(x);
    P(L,:) = prctile(x,0:100);
end

BGmean = (Mean_kBq_mL(7)+Mean_kBq_mL(8))/2;
BGsd = sqrt((SD_kBq_mL(7)^2 + SD_kBq_mL(8)^2)/2);
BGCOV = 100*BGsd/BGmean;

B = table(BGmean,BGsd,BGCOV, ...
    Mean_kBq_mL(7),Mean_kBq_mL(8),SD_kBq_mL(7),SD_kBq_mL(8), ...
    VoxelCount(7),VoxelCount(8),ROI_Volume_mL(7),ROI_Volume_mL(8), ...
    'VariableNames',{ ...
    'BackgroundMean_kBq_mL','BackgroundSD_kBq_mL','BackgroundCOV_percent', ...
    'Background7_Mean_kBq_mL','Background8_Mean_kBq_mL', ...
    'Background7_SD_kBq_mL','Background8_SD_kBq_mL', ...
    'Background7_VoxelCount','Background8_VoxelCount', ...
    'Background7_Volume_mL','Background8_Volume_mL'});

H = table(Label(1:6),ROI(1:6),Diameter_mm(1:6),VoxelCount(1:6), ...
    ROI_Volume_mL(1:6),Mean_kBq_mL(1:6),Median_kBq_mL(1:6), ...
    SD_kBq_mL(1:6),Minimum_kBq_mL(1:6),Maximum_kBq_mL(1:6), ...
    'VariableNames',{ ...
    'Label','ROI','Diameter_mm','VoxelCount','ROI_Volume_mL', ...
    'Mean_kBq_mL','Median_kBq_mL','SD_kBq_mL','Minimum_kBq_mL','Maximum_kBq_mL'});

H.BackgroundMean_kBq_mL = repmat(BGmean,6,1);
H.BackgroundSD_kBq_mL = repmat(BGsd,6,1);
H.BackgroundCOV_percent = repmat(BGCOV,6,1);
H.ExpectedHot_kBq_mL = repmat(ExpectedHot,6,1);
H.ExpectedBackground_kBq_mL = repmat(ExpectedBG,6,1);
H.TBRmean = H.Mean_kBq_mL/BGmean;
H.TBRmax = H.Maximum_kBq_mL/BGmean;
H.RCmean = H.Mean_kBq_mL/ExpectedHot;
H.RCmax = H.Maximum_kBq_mL/ExpectedHot;
H.CRCmean_percent = 100*(H.TBRmean-1)/(TrueTBR-1);
H.CRCmax_percent = 100*(H.TBRmax-1)/(TrueTBR-1);
H.SNR = H.Mean_kBq_mL/BGsd;
H.CNR = (H.Mean_kBq_mL-BGmean)/BGsd;
H.BiasMean_percent = 100*(H.Mean_kBq_mL-ExpectedHot)/ExpectedHot;
H.BiasMax_percent = 100*(H.Maximum_kBq_mL-ExpectedHot)/ExpectedHot;
H.AbsoluteBiasMean_percent = abs(H.BiasMean_percent);
H.AbsoluteBiasMax_percent = abs(H.BiasMax_percent);

pNames = arrayfun(@(q)sprintf('P%d',q),0:100,'UniformOutput',false);
Pct = [table(Label,ROI,Diameter_mm,VoxelCount,ROI_Volume_mL), ...
    array2table(P,'VariableNames',pNames)];

end


%% =========================================================================
% Standardized quantitative comparison columns
% =========================================================================
function H = addEmptyComparisonColumns(H)

names = { ...
    'ResidualFromClean_MeanActivity_percent','ResidualFromClean_MaxActivity_percent', ...
    'ResidualFromClean_TBRmean_percent','ResidualFromClean_TBRmax_percent', ...
    'ResidualFromClean_RCmean_percent','ResidualFromClean_RCmax_percent', ...
    'ResidualFromClean_SNR_percent','ResidualFromClean_CNR_percent', ...
    'DeltaFromNoisy_MeanActivity_percent','DeltaFromNoisy_MaxActivity_percent', ...
    'DeltaFromNoisy_TBRmean_percent','DeltaFromNoisy_TBRmax_percent', ...
    'DeltaFromNoisy_RCmean_percent','DeltaFromNoisy_RCmax_percent', ...
    'DeltaFromNoisy_SNR_percent','DeltaFromNoisy_CNR_percent', ...
    'ResidualFromClean_CRCmean_percentagePoints','ResidualFromClean_CRCmax_percentagePoints', ...
    'ResidualFromClean_BiasMean_percentagePoints','ResidualFromClean_BiasMax_percentagePoints', ...
    'DeltaFromNoisy_CRCmean_percentagePoints','DeltaFromNoisy_CRCmax_percentagePoints', ...
    'DeltaFromNoisy_BiasMean_percentagePoints','DeltaFromNoisy_BiasMax_percentagePoints'};

for k = 1:numel(names)
    H.(names{k}) = nan(height(H),1);
end

end


function H = addNoisyVsCleanColumns(H,cleanHot)

metricPairs = { ...
    'MeanActivity','Mean_kBq_mL';'MaxActivity','Maximum_kBq_mL'; ...
    'TBRmean','TBRmean';'TBRmax','TBRmax';'RCmean','RCmean';'RCmax','RCmax'; ...
    'SNR','SNR';'CNR','CNR'};

for m = 1:size(metricPairs,1)
    short = metricPairs{m,1}; var = metricPairs{m,2};
    nm = ['ResidualFromClean_' short '_percent'];
    for L = 1:6
        hi = H.Label==L; ci = cleanHot.Label==L;
        H.(nm)(hi) = pctChange(H.(var)(hi),cleanHot.(var)(ci));
    end
end

pointPairs = { ...
    'CRCmean','CRCmean_percent';'CRCmax','CRCmax_percent'; ...
    'BiasMean','BiasMean_percent';'BiasMax','BiasMax_percent'};

for m = 1:size(pointPairs,1)
    short = pointPairs{m,1}; var = pointPairs{m,2};
    nm = ['ResidualFromClean_' short '_percentagePoints'];
    for L = 1:6
        hi = H.Label==L; ci = cleanHot.Label==L;
        H.(nm)(hi) = H.(var)(hi)-cleanHot.(var)(ci);
    end
end

end


function H = addDenoisedComparisonColumns(H,noisyHot,cleanHot)

metricPairs = { ...
    'MeanActivity','Mean_kBq_mL';'MaxActivity','Maximum_kBq_mL'; ...
    'TBRmean','TBRmean';'TBRmax','TBRmax';'RCmean','RCmean';'RCmax','RCmax'; ...
    'SNR','SNR';'CNR','CNR'};

for m = 1:size(metricPairs,1)
    short = metricPairs{m,1}; var = metricPairs{m,2};
    cleanNm = ['ResidualFromClean_' short '_percent'];
    noisyNm = ['DeltaFromNoisy_' short '_percent'];
    for L = 1:6
        hi = H.Label==L; ni = noisyHot.Label==L; ci = cleanHot.Label==L;
        H.(cleanNm)(hi) = pctChange(H.(var)(hi),cleanHot.(var)(ci));
        H.(noisyNm)(hi) = pctChange(H.(var)(hi),noisyHot.(var)(ni));
    end
end

pointPairs = { ...
    'CRCmean','CRCmean_percent';'CRCmax','CRCmax_percent'; ...
    'BiasMean','BiasMean_percent';'BiasMax','BiasMax_percent'};

for m = 1:size(pointPairs,1)
    short = pointPairs{m,1}; var = pointPairs{m,2};
    cleanNm = ['ResidualFromClean_' short '_percentagePoints'];
    noisyNm = ['DeltaFromNoisy_' short '_percentagePoints'];
    for L = 1:6
        hi = H.Label==L; ni = noisyHot.Label==L; ci = cleanHot.Label==L;
        H.(cleanNm)(hi) = H.(var)(hi)-cleanHot.(var)(ci);
        H.(noisyNm)(hi) = H.(var)(hi)-noisyHot.(var)(ni);
    end
end

end


%% =========================================================================
% Standardized background comparison columns
% =========================================================================
function B = addEmptyBackgroundComparisonColumns(B)

names = { ...
    'DeltaFromNoisy_BGMean_percent','DeltaFromNoisy_BGSD_percent', ...
    'DeltaFromNoisy_BGCOV_percent','ResidualFromClean_BGMean_percent', ...
    'ResidualFromClean_BGSD_percent','ResidualFromClean_BGCOV_percent'};

for k = 1:numel(names)
    B.(names{k}) = nan(height(B),1);
end

end


%% =========================================================================
% Percent-change helper
% =========================================================================
function p = pctChange(newValue,referenceValue)
p = 100*(newValue-referenceValue)/abs(referenceValue);
end


%% =========================================================================
% File/folder-safe factor tag, e.g. 0.90 -> 0p90
% =========================================================================
function tag = factorToTag(factor)
tag = strrep(sprintf('%.2f',factor),'.','p');
end
