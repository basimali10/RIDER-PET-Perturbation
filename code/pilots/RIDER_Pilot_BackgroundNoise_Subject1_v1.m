function RIDER_Pilot_BackgroundNoise_Subject1_v1()
% RIDER_Pilot_BackgroundNoise_Subject1_v1
%
% SUBJECT 1 PET BACKGROUND-NOISE PERTURBATION PILOT
% =================================================
%
% PURPOSE
% -------
% Test sensitivity of PET quantitative measurements to controlled additive
% image noise while keeping the PET-space ROI mask completely unchanged.
%
% LOCKED PILOT SEVERITIES
% -----------------------
% Moderate  : target background COV = 15%
% High      : target background COV = 20%
% Very_High : target background COV = 25%
%
% REALIZATIONS
% ------------
% 10 independent seeded noise realizations per severity.
% The SAME standard-normal noise field is paired across the three severity
% levels for a given realization; only its amplitude changes.
%
% NOISE MODEL
% -----------
% Additive zero-mean Gaussian noise.
%
% For each target background COV:
%
%   SD_target = BGmean_clean * TargetCOV / 100
%
%   SD_added  = sqrt(SD_target^2 - BGsd_clean^2)
%
% where BGsd_clean is the equal-weight RMS combination of the SDs from
% background ROIs 7 and 8.
%
% The formula assumes independent added noise. Because each finite random
% realization can have non-zero sample covariance with the existing PET
% background, achieved COV is MEASURED and saved rather than forced to equal
% the requested value exactly.
%
% IMPORTANT RULES
% ---------------
% - Original native PET is NEVER overwritten.
% - Original ROI mask is NEVER modified.
% - PET is not spatially resampled.
% - No clipping of negative voxel values is performed.
% - No denoising is performed.
% - Registration and ROI perturbations are NOT mixed into this branch.
%
% OUTPUT ROOT
% -----------
% I:\1.Rider Project\Pilot_Perturbation\03_BackgroundNoise\
%
%   Moderate\     10 noisy PET NIfTI files
%   High\         10 noisy PET NIfTI files
%   Very_High\    10 noisy PET NIfTI files
%   Results\
%       Noise_Pilot_Quantitative_Metrics.xlsx
%       Noise_Pilot_Background_Metrics.xlsx
%       Noise_Pilot_QC_Metrics.xlsx
%       Noise_Pilot_Percentiles_P0_P100.xlsx
%
% A copy of this .m file is saved in the 03_BackgroundNoise root.

clc;
close all;

pilotTimer = tic;

%% ========================================================================
% 1. Paths
% =========================================================================
projectRoot = 'I:\1.Rider Project';

petPath = fullfile( ...
    projectRoot,'Raw data','Subject 1','PET','Subject_1_PET.nii.gz');

maskPath = fullfile( ...
    projectRoot,'Raw data','Subject 1','PET', ...
    'Subject_1_ReferenceMask_On_PET.nii.gz');

noiseRoot = fullfile( ...
    projectRoot,'Pilot_Perturbation','03_BackgroundNoise');

resultsRoot = fullfile(noiseRoot,'Results');

assert(isfile(petPath),'Native PET not found:\n%s',petPath);
assert(isfile(maskPath),'PET-space mask not found:\n%s',maskPath);

%% ========================================================================
% 2. Locked pilot design
% =========================================================================
severityNames = ["Moderate","High","Very_High"];
targetCOV_percent = [15 20 25];

nRealizations = 10;
seeds = (5101:5110)';

assert(numel(seeds)==nRealizations);

%% ========================================================================
% 3. Read-only preflight
% =========================================================================
pInfo = niftiinfo(petPath);
mInfo = niftiinfo(maskPath);

PET_Bq_mL = double(squeeze(niftiread(pInfo)));
PET_kBq_mL = PET_Bq_mL / 1000;

M = uint8(squeeze(niftiread(mInfo)));

assert(ndims(PET_kBq_mL)==3 && ndims(M)==3, ...
    'PET and mask must be 3-D.');

assert(isequal(size(PET_kBq_mL),size(M)), ...
    'PET/mask matrix mismatch.');

spacing = double(pInfo.PixelDimensions(1:3));
maskSpacing = double(mInfo.PixelDimensions(1:3));

assert(all(abs(spacing-maskSpacing)<1e-9), ...
    'PET/mask spacing mismatch.');

assert(all(ismember(0:8,double(unique(M(:)))')), ...
    'Labels 0-8 are not all present.');

assert(all(isfinite(PET_kBq_mL(:))), ...
    'Native PET contains non-finite voxels.');

voxelVolume_mL = prod(spacing)/1000;

fprintf('\n============================================================\n');
fprintf(' RIDER SUBJECT 1 BACKGROUND-NOISE PILOT — PREFLIGHT\n');
fprintf('============================================================\n');
fprintf('PET matrix                : %d x %d x %d\n', ...
    size(PET_kBq_mL,1),size(PET_kBq_mL,2),size(PET_kBq_mL,3));
fprintf('PET spacing               : %.6f x %.6f x %.6f mm\n', ...
    spacing(1),spacing(2),spacing(3));
fprintf('Target COV levels         : 15%% / 20%% / 25%%\n');
fprintf('Realizations / severity   : %d\n',nRealizations);
fprintf('Total noisy PET images    : %d\n', ...
    nRealizations*numel(severityNames));
fprintf('ROI mask modified         : NO\n');
fprintf('PET spatial resampling    : NO\n');
fprintf('Negative-value clipping   : NO\n');
fprintf('Denoising                 : NO\n');
fprintf('============================================================\n\n');

%% ========================================================================
% 4. Refuse to mix with an existing pilot
% =========================================================================
if isfolder(noiseRoot)

    oldNoisyPET = dir(fullfile(noiseRoot,'**','*.nii.gz'));
    oldXlsx = dir(fullfile(noiseRoot,'**','*.xlsx'));

    if ~isempty(oldNoisyPET) || ~isempty(oldXlsx)
        error(['Existing background-noise pilot outputs were found under:\n%s\n' ...
            'Move/delete the previous noise pilot before rerunning.\n' ...
            'No files were overwritten.'],noiseRoot);
    end
end

%% ========================================================================
% 5. Create output folders
% =========================================================================
if ~isfolder(noiseRoot), mkdir(noiseRoot); end
if ~isfolder(resultsRoot), mkdir(resultsRoot); end

for s = 1:numel(severityNames)

    outDir = fullfile(noiseRoot,char(severityNames(s)));

    if ~isfolder(outDir)
        mkdir(outDir);
    end
end

sourceScriptPath = [mfilename('fullpath') '.m'];

savedScriptPath = fullfile( ...
    noiseRoot,'RIDER_Pilot_BackgroundNoise_Subject1_v1.m');

if isfile(sourceScriptPath)
    if ~strcmpi(sourceScriptPath,savedScriptPath)
        copyfile(sourceScriptPath,savedScriptPath,'f');
    end
end

%% ========================================================================
% 6. Subject 1 activity truth and clean metrics
% =========================================================================
daysSinceAssay = 5;
decayFactor = 2^(-daysSinceAssay/271);

ExpectedHot = 64.75*decayFactor;
ExpectedBG = 16.28*decayFactor;
TrueTBR = 4.00;

[cleanHot,cleanBG,cleanPct] = quantifyPET( ...
    PET_kBq_mL,M,voxelVolume_mL, ...
    ExpectedHot,ExpectedBG,TrueTBR);

cleanBGmean = cleanBG.BackgroundMean_kBq_mL;
cleanBGsd = cleanBG.BackgroundSD_kBq_mL;
cleanBGCOV = cleanBG.BackgroundCOV_percent;

fprintf('Clean background mean      : %.6f kBq/mL\n',cleanBGmean);
fprintf('Clean background RMS SD    : %.6f kBq/mL\n',cleanBGsd);
fprintf('Clean background COV       : %.6f %%\n\n',cleanBGCOV);

assert(all(targetCOV_percent > cleanBGCOV), ...
    ['Every requested target COV must exceed the clean Subject 1 ' ...
    'background COV.']);

%% ========================================================================
% 7. Calculate theoretical added-noise amplitudes
% =========================================================================
targetSD_kBq_mL = ...
    cleanBGmean .* targetCOV_percent / 100;

addedSD_kBq_mL = sqrt( ...
    max(0,targetSD_kBq_mL.^2 - cleanBGsd.^2));

for s = 1:numel(severityNames)

    fprintf('%-9s target COV %.1f%% | target SD %.6f | added SD %.6f kBq/mL\n', ...
        severityNames(s), ...
        targetCOV_percent(s), ...
        targetSD_kBq_mL(s), ...
        addedSD_kBq_mL(s));
end

fprintf('\n');

%% ========================================================================
% 8. Initialize result tables
% =========================================================================
AllQuant = table();
AllBackground = table();
AllQC = table();
AllPct = table();

%% ========================================================================
% 9. Generate 10 paired noise realizations
% =========================================================================
for r = 1:nRealizations

    seed = seeds(r);

    rng(seed,'twister');

    % One standard-normal spatial noise realization shared across severity.
    Z = randn(size(PET_kBq_mL));

    % Preserve the requested zero-mean additive-noise model at the whole-
    % image level for this finite realization.
    Z = Z - mean(Z(:));

    % Standardize whole-image sample SD to 1 so severity amplitude is
    % controlled exactly by addedSD_kBq_mL.
    zSD = std(Z(:),0);

    assert(zSD>0,'Generated zero-variance noise field.');

    Z = Z/zSD;

    fprintf('REALIZATION %02d / %02d | seed %d\n', ...
        r,nRealizations,seed);

    for s = 1:numel(severityNames)

        severity = severityNames(s);
        requestedCOV = targetCOV_percent(s);
        requestedTargetSD = targetSD_kBq_mL(s);
        requestedAddedSD = addedSD_kBq_mL(s);

        %% -------------------------------------------------------------
        % Add Gaussian noise in kBq/mL
        % --------------------------------------------------------------
        addedNoise = requestedAddedSD * Z;

        noisyPET = PET_kBq_mL + addedNoise;

        % Explicitly NO clipping.
        negativeVoxelCount = nnz(noisyPET<0);
        negativeVoxelFraction_percent = ...
            100*negativeVoxelCount/numel(noisyPET);

        %% -------------------------------------------------------------
        % Save noisy PET as floating-point Bq/mL NIfTI
        % --------------------------------------------------------------
        outDir = fullfile(noiseRoot,char(severity));

        outBase = fullfile(outDir, ...
            sprintf('Subject_01_Noise_%s_R%02d_PET', ...
            char(severity),r));

        outGz = [outBase '.nii.gz'];

        if isfile(outGz)
            error('Refusing to overwrite existing noisy PET:\n%s',outGz);
        end

        outInfo = pInfo;
        outInfo.Datatype = 'single';
        outInfo.BitsPerPixel = 32;

        % We are writing already-scaled physical voxel values.
        if isfield(outInfo,'MultiplicativeScaling')
            outInfo.MultiplicativeScaling = 1;
        end

        if isfield(outInfo,'AdditiveOffset')
            outInfo.AdditiveOffset = 0;
        end

        noisyPET_Bq_mL = single(noisyPET*1000);

        niftiwrite(noisyPET_Bq_mL,outBase,outInfo,'Compressed',true);

        assert(isfile(outGz),'Failed to save noisy PET:\n%s',outGz);

        %% -------------------------------------------------------------
        % Quantify using the unchanged clean PET-space mask
        % --------------------------------------------------------------
        [H,BG,Pct] = quantifyPET( ...
            noisyPET,M,voxelVolume_mL, ...
            ExpectedHot,ExpectedBG,TrueTBR);

        achievedCOV = BG.BackgroundCOV_percent;

        %% -------------------------------------------------------------
        % Quantitative result metadata
        % --------------------------------------------------------------
        H.Severity = repmat(severity,height(H),1);
        H.TargetBackgroundCOV_percent = ...
            repmat(requestedCOV,height(H),1);
        H.Realization = repmat(r,height(H),1);
        H.Seed = repmat(seed,height(H),1);

        H.TheoreticalTargetBackgroundSD_kBq_mL = ...
            repmat(requestedTargetSD,height(H),1);

        H.AddedNoiseSD_kBq_mL = ...
            repmat(requestedAddedSD,height(H),1);

        H.AchievedBackgroundCOV_percent = ...
            repmat(achievedCOV,height(H),1);

        H = addCleanDeltas(H,cleanHot);

        AllQuant = [AllQuant; H]; %#ok<AGROW>

        %% -------------------------------------------------------------
        % Background metadata
        % --------------------------------------------------------------
        BG.Severity = severity;
        BG.TargetBackgroundCOV_percent = requestedCOV;
        BG.Realization = r;
        BG.Seed = seed;

        BG.TheoreticalTargetBackgroundSD_kBq_mL = ...
            requestedTargetSD;

        BG.AddedNoiseSD_kBq_mL = requestedAddedSD;

        BG.COV_Error_percentagePoints = ...
            BG.BackgroundCOV_percent-requestedCOV;

        BG.Delta_BackgroundMean_percent = ...
            pctChange(BG.BackgroundMean_kBq_mL, ...
            cleanBG.BackgroundMean_kBq_mL);

        BG.Delta_BackgroundSD_percent = ...
            pctChange(BG.BackgroundSD_kBq_mL, ...
            cleanBG.BackgroundSD_kBq_mL);

        BG.Delta_BackgroundCOV_percentagePoints = ...
            BG.BackgroundCOV_percent-cleanBG.BackgroundCOV_percent;

        AllBackground = [AllBackground; BG]; %#ok<AGROW>

        %% -------------------------------------------------------------
        % Noise QC
        % --------------------------------------------------------------
        bg7 = M==7;
        bg8 = M==8;

        addedBG7 = addedNoise(bg7);
        addedBG8 = addedNoise(bg8);

        noiseBG7Mean = mean(addedBG7);
        noiseBG8Mean = mean(addedBG8);

        noiseBG7SD = std(addedBG7,0);
        noiseBG8SD = std(addedBG8,0);

        noiseBGRMSsd = sqrt((noiseBG7SD^2 + noiseBG8SD^2)/2);

        originalNegativeVoxelCount = nnz(PET_kBq_mL<0);

        qcRow = table( ...
            severity,requestedCOV,r,seed, ...
            cleanBGmean,cleanBGsd,cleanBGCOV, ...
            requestedTargetSD,requestedAddedSD, ...
            mean(addedNoise(:)),std(addedNoise(:),0), ...
            noiseBG7Mean,noiseBG8Mean, ...
            noiseBG7SD,noiseBG8SD,noiseBGRMSsd, ...
            BG.BackgroundMean_kBq_mL, ...
            BG.BackgroundSD_kBq_mL, ...
            BG.BackgroundCOV_percent, ...
            BG.BackgroundCOV_percent-requestedCOV, ...
            originalNegativeVoxelCount,negativeVoxelCount, ...
            negativeVoxelFraction_percent, ...
            'VariableNames',{ ...
            'Severity','TargetBackgroundCOV_percent', ...
            'Realization','Seed', ...
            'CleanBackgroundMean_kBq_mL', ...
            'CleanBackgroundSD_kBq_mL', ...
            'CleanBackgroundCOV_percent', ...
            'TheoreticalTargetBackgroundSD_kBq_mL', ...
            'AddedNoiseSD_kBq_mL', ...
            'WholeImageAddedNoiseMean_kBq_mL', ...
            'WholeImageAddedNoiseSD_kBq_mL', ...
            'AddedNoise_BG7_Mean_kBq_mL', ...
            'AddedNoise_BG8_Mean_kBq_mL', ...
            'AddedNoise_BG7_SD_kBq_mL', ...
            'AddedNoise_BG8_SD_kBq_mL', ...
            'AddedNoise_BackgroundRMS_SD_kBq_mL', ...
            'AchievedBackgroundMean_kBq_mL', ...
            'AchievedBackgroundSD_kBq_mL', ...
            'AchievedBackgroundCOV_percent', ...
            'TargetMinusAchievedCOV_Error_percentagePoints', ...
            'OriginalNegativeVoxelCount', ...
            'NoisyNegativeVoxelCount', ...
            'NoisyNegativeVoxelFraction_percent'});

        AllQC = [AllQC; qcRow]; %#ok<AGROW>

        %% -------------------------------------------------------------
        % Percentiles
        % --------------------------------------------------------------
        Pct.Severity = repmat(severity,height(Pct),1);
        Pct.TargetBackgroundCOV_percent = ...
            repmat(requestedCOV,height(Pct),1);
        Pct.Realization = repmat(r,height(Pct),1);
        Pct.Seed = repmat(seed,height(Pct),1);

        AllPct = [AllPct; Pct]; %#ok<AGROW>

        fprintf('  %-9s target %.1f%% | achieved %.3f%% | negatives %d\n', ...
            severity,requestedCOV,achievedCOV,negativeVoxelCount);
    end
end

%% ========================================================================
% 10. Integrity checks
% =========================================================================
expectedImages = numel(severityNames)*nRealizations; % 30

expectedQuantRows = expectedImages*6; % 180
expectedBGRows = expectedImages;      % 30
expectedQCRows = expectedImages;      % 30
expectedPctRows = expectedImages*8;   % 240

assert(height(AllQuant)==expectedQuantRows, ...
    'Quantitative row-count mismatch.');

assert(height(AllBackground)==expectedBGRows, ...
    'Background row-count mismatch.');

assert(height(AllQC)==expectedQCRows, ...
    'QC row-count mismatch.');

assert(height(AllPct)==expectedPctRows, ...
    'Percentile row-count mismatch.');

savedNoisyPET = dir(fullfile(noiseRoot,'**','*.nii.gz'));

assert(numel(savedNoisyPET)==expectedImages, ...
    'Expected %d noisy PET files, found %d.', ...
    expectedImages,numel(savedNoisyPET));

%% ========================================================================
% 11. Save Excel workbooks
% =========================================================================
quantXlsx = fullfile( ...
    resultsRoot,'Noise_Pilot_Quantitative_Metrics.xlsx');

backgroundXlsx = fullfile( ...
    resultsRoot,'Noise_Pilot_Background_Metrics.xlsx');

qcXlsx = fullfile( ...
    resultsRoot,'Noise_Pilot_QC_Metrics.xlsx');

pctXlsx = fullfile( ...
    resultsRoot,'Noise_Pilot_Percentiles_P0_P100.xlsx');

writetable(cleanHot,quantXlsx,'Sheet','Clean_Baseline');
writetable(AllQuant,quantXlsx,'Sheet','All_Perturbed');

writetable(cleanBG,backgroundXlsx,'Sheet','Clean_Baseline');
writetable(AllBackground,backgroundXlsx,'Sheet','All_Perturbed');

writetable(AllQC,qcXlsx,'Sheet','Noise_QC');

writetable(cleanPct,pctXlsx,'Sheet','Clean_Baseline');
writetable(AllPct,pctXlsx,'Sheet','All_Perturbed');

%% ========================================================================
% 12. Completion
% =========================================================================
elapsed = toc(pilotTimer);

fprintf('\n============================================================\n');
fprintf(' BACKGROUND-NOISE PILOT COMPLETE\n');
fprintf('============================================================\n');
fprintf('Noisy PET images created    : %d\n',numel(savedNoisyPET));
fprintf('Moderate realizations       : %d\n',nRealizations);
fprintf('High realizations           : %d\n',nRealizations);
fprintf('Very-high realizations      : %d\n',nRealizations);
fprintf('ROI mask modified           : NO\n');
fprintf('PET spatially resampled     : NO\n');
fprintf('Negative values clipped     : NO\n');
fprintf('Denoising performed         : NO\n');
fprintf('\nResults:\n%s\n',resultsRoot);
fprintf('\nSaved MATLAB script:\n%s\n',savedScriptPath);
fprintf('\nRuntime: %.2f minutes\n',elapsed/60);
fprintf('============================================================\n');

end


%% =========================================================================
% PET quantification + P0-P100
% =========================================================================
function [H,B,Pct] = quantifyPET( ...
    PET,M,voxelVolume_mL,ExpectedHot,ExpectedBG,TrueTBR)

roiNames = [ ...
    "36 mm sphere"
    "27 mm sphere"
    "21 mm sphere"
    "16 mm sphere"
    "12 mm sphere"
    "9 mm sphere"
    "20 mm background center"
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

%% Background: equal-weight RMS combination
BGmean = (Mean_kBq_mL(7)+Mean_kBq_mL(8))/2;

BGsd = sqrt((SD_kBq_mL(7)^2 + SD_kBq_mL(8)^2)/2);

BGCOV = 100*BGsd/BGmean;

B = table( ...
    BGmean,BGsd,BGCOV, ...
    Mean_kBq_mL(7),Mean_kBq_mL(8), ...
    SD_kBq_mL(7),SD_kBq_mL(8), ...
    VoxelCount(7),VoxelCount(8), ...
    ROI_Volume_mL(7),ROI_Volume_mL(8), ...
    'VariableNames',{ ...
    'BackgroundMean_kBq_mL', ...
    'BackgroundSD_kBq_mL', ...
    'BackgroundCOV_percent', ...
    'Background7_Mean_kBq_mL', ...
    'Background8_Mean_kBq_mL', ...
    'Background7_SD_kBq_mL', ...
    'Background8_SD_kBq_mL', ...
    'Background7_VoxelCount', ...
    'Background8_VoxelCount', ...
    'Background7_Volume_mL', ...
    'Background8_Volume_mL'});

%% Hot-sphere conventional metrics
H = table( ...
    Label(1:6),ROI(1:6),Diameter_mm(1:6), ...
    VoxelCount(1:6),ROI_Volume_mL(1:6), ...
    Mean_kBq_mL(1:6),Median_kBq_mL(1:6), ...
    SD_kBq_mL(1:6),Minimum_kBq_mL(1:6), ...
    Maximum_kBq_mL(1:6), ...
    'VariableNames',{ ...
    'Label','ROI','Diameter_mm','VoxelCount','ROI_Volume_mL', ...
    'Mean_kBq_mL','Median_kBq_mL','SD_kBq_mL', ...
    'Minimum_kBq_mL','Maximum_kBq_mL'});

H.BackgroundMean_kBq_mL = repmat(BGmean,6,1);
H.BackgroundSD_kBq_mL = repmat(BGsd,6,1);
H.BackgroundCOV_percent = repmat(BGCOV,6,1);

H.ExpectedHot_kBq_mL = repmat(ExpectedHot,6,1);
H.ExpectedBackground_kBq_mL = repmat(ExpectedBG,6,1);

H.TBRmean = H.Mean_kBq_mL/BGmean;
H.TBRmax = H.Maximum_kBq_mL/BGmean;

H.RCmean = H.Mean_kBq_mL/ExpectedHot;
H.RCmax = H.Maximum_kBq_mL/ExpectedHot;

H.CRCmean_percent = ...
    100*(H.TBRmean-1)/(TrueTBR-1);

H.CRCmax_percent = ...
    100*(H.TBRmax-1)/(TrueTBR-1);

H.SNR = H.Mean_kBq_mL/BGsd;
H.CNR = (H.Mean_kBq_mL-BGmean)/BGsd;

H.BiasMean_percent = ...
    100*(H.Mean_kBq_mL-ExpectedHot)/ExpectedHot;

H.BiasMax_percent = ...
    100*(H.Maximum_kBq_mL-ExpectedHot)/ExpectedHot;

H.AbsoluteBiasMean_percent = abs(H.BiasMean_percent);
H.AbsoluteBiasMax_percent = abs(H.BiasMax_percent);

%% P0-P100
pNames = arrayfun( ...
    @(q)sprintf('P%d',q),0:100,'UniformOutput',false);

Pct = [ ...
    table(Label,ROI,Diameter_mm,VoxelCount,ROI_Volume_mL), ...
    array2table(P,'VariableNames',pNames)];

end


%% =========================================================================
% Add change from clean Subject 1 metrics
% =========================================================================
function H = addCleanDeltas(H,cleanHot)

H.Delta_MeanActivity_percent = nan(height(H),1);
H.Delta_MaxActivity_percent = nan(height(H),1);
H.Delta_TBRmean_percent = nan(height(H),1);
H.Delta_TBRmax_percent = nan(height(H),1);
H.Delta_RCmean_percent = nan(height(H),1);
H.Delta_RCmax_percent = nan(height(H),1);
H.Delta_CRCmean_percentagePoints = nan(height(H),1);
H.Delta_CRCmax_percentagePoints = nan(height(H),1);
H.Delta_SNR_percent = nan(height(H),1);
H.Delta_CNR_percent = nan(height(H),1);
H.Delta_BiasMean_percentagePoints = nan(height(H),1);
H.Delta_BiasMax_percentagePoints = nan(height(H),1);

for L = 1:6

    hi = H.Label==L;
    ci = cleanHot.Label==L;

    H.Delta_MeanActivity_percent(hi) = ...
        pctChange(H.Mean_kBq_mL(hi),cleanHot.Mean_kBq_mL(ci));

    H.Delta_MaxActivity_percent(hi) = ...
        pctChange(H.Maximum_kBq_mL(hi),cleanHot.Maximum_kBq_mL(ci));

    H.Delta_TBRmean_percent(hi) = ...
        pctChange(H.TBRmean(hi),cleanHot.TBRmean(ci));

    H.Delta_TBRmax_percent(hi) = ...
        pctChange(H.TBRmax(hi),cleanHot.TBRmax(ci));

    H.Delta_RCmean_percent(hi) = ...
        pctChange(H.RCmean(hi),cleanHot.RCmean(ci));

    H.Delta_RCmax_percent(hi) = ...
        pctChange(H.RCmax(hi),cleanHot.RCmax(ci));

    H.Delta_CRCmean_percentagePoints(hi) = ...
        H.CRCmean_percent(hi)-cleanHot.CRCmean_percent(ci);

    H.Delta_CRCmax_percentagePoints(hi) = ...
        H.CRCmax_percent(hi)-cleanHot.CRCmax_percent(ci);

    H.Delta_SNR_percent(hi) = ...
        pctChange(H.SNR(hi),cleanHot.SNR(ci));

    H.Delta_CNR_percent(hi) = ...
        pctChange(H.CNR(hi),cleanHot.CNR(ci));

    H.Delta_BiasMean_percentagePoints(hi) = ...
        H.BiasMean_percent(hi)-cleanHot.BiasMean_percent(ci);

    H.Delta_BiasMax_percentagePoints(hi) = ...
        H.BiasMax_percent(hi)-cleanHot.BiasMax_percent(ci);
end

end


%% =========================================================================
% Percent change helper
% =========================================================================
function p = pctChange(newValue,referenceValue)

p = 100*(newValue-referenceValue)/abs(referenceValue);

end
