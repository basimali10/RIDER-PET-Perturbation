function RIDER_Pilot_ROIPerturbation_Subject1_v1()
% RIDER_Pilot_ROIPerturbation_Subject1_v1
%
% SUBJECT 1 ROI-PERTURBATION PILOT
% ================================
%
% Two SEPARATE experiments are performed:
%
%   A) HOT-SPHERE ROI PERTURBATION
%      - Perturb labels 1-6 only.
%      - Keep background labels 7-8 fixed.
%
%   B) BACKGROUND ROI PERTURBATION
%      - Perturb labels 7-8 only.
%      - Keep hot-sphere labels 1-6 fixed.
%
% LOCKED SEVERITY LEVELS
% ----------------------
%   Moderate  : 10% target volume change
%   High      : 20% target volume change
%   Very_High : 28% target volume change
%
% At EACH severity and in EACH experiment:
%   - R01-R05 = SHRINKAGE
%   - R06-R10 = EXPANSION
%
% Thus:
%   3 severities x 10 realizations = 30 masks per experiment
%   60 perturbed masks total for Subject 1.
%
% PAIRING ACROSS SEVERITY
% -----------------------
% For a given experiment and realization, the same seed and same stochastic
% boundary-priority pattern are used at Moderate / High / Very_High.
% The requested target volume change is what differs with severity.
%
% NATIVE PET RULE
% ---------------
% Native PET is read-only and NEVER resampled.
% Only the PET-space label mask is changed.
%
% ROI VOLUME ADAPTATION
% ---------------------
% Shrinkage:
%   Existing ROI voxels are ranked by physical distance from the CLEAN ROI
%   centroid with a small seeded random tie-breaking perturbation. The target
%   number of voxels nearest the centroid are retained.
%
% Expansion:
%   Unoccupied voxels surrounding the CLEAN ROI are ranked by physical
%   distance from the CLEAN ROI centroid, again with seeded random
%   tie-breaking. The nearest required voxels are added while preserving all
%   non-target labels.
%
% This changes ROI boundary/volume without translating or rotating the PET.
% Small centroid changes caused by the discrete native PET grid are measured
% explicitly in QC.
%
% OUTPUT ROOT
% -----------
% I:\1.Rider Project\Pilot_Perturbation\02_ROI\
%
%   Hot_Sphere_ROI\
%       Moderate\Shrinkage\
%       Moderate\Expansion\
%       High\Shrinkage\
%       High\Expansion\
%       Very_High\Shrinkage\
%       Very_High\Expansion\
%       Results\
%
%   Background_ROI\
%       Moderate\Shrinkage\
%       Moderate\Expansion\
%       High\Shrinkage\
%       High\Expansion\
%       Very_High\Shrinkage\
%       Very_High\Expansion\
%       Results\
%
% Results are saved as Excel workbooks.
% A copy of this .m file is saved in the 02_ROI root.
%
% Conventional PET metrics are calculated. Radiomics are NOT included here.

clc;
close all;

runTimer = tic;

%% ========================================================================
% 1. Paths
% =========================================================================
projectRoot = 'I:\1.Rider Project';

petPath = fullfile( ...
    projectRoot,'Raw data','Subject 1','PET','Subject_1_PET.nii.gz');

maskPath = fullfile( ...
    projectRoot,'Raw data','Subject 1','PET', ...
    'Subject_1_ReferenceMask_On_PET.nii.gz');

roiRoot = fullfile(projectRoot,'Pilot_Perturbation','02_ROI');

hotRoot = fullfile(roiRoot,'Hot_Sphere_ROI');
bgRoot  = fullfile(roiRoot,'Background_ROI');

hotResults = fullfile(hotRoot,'Results');
bgResults  = fullfile(bgRoot,'Results');

assert(isfile(petPath),'Native PET not found:\n%s',petPath);
assert(isfile(maskPath),'PET-space reference mask not found:\n%s',maskPath);

%% ========================================================================
% 2. Locked design
% =========================================================================
severityNames = ["Moderate","High","Very_High"];
severityPct   = [10 20 28];

nRealizations = 10;

% R01-R05 shrink; R06-R10 expand.
perturbationType = [ ...
    repmat("Shrinkage",5,1)
    repmat("Expansion",5,1)];

% Separate seed families for the two independent experiments.
hotSeeds = (1101:1110)';
bgSeeds  = (2101:2110)';

assert(numel(hotSeeds)==nRealizations);
assert(numel(bgSeeds)==nRealizations);

%% ========================================================================
% 3. READ-ONLY preflight
% =========================================================================
pInfo = niftiinfo(petPath);
mInfo = niftiinfo(maskPath);

PET = double(squeeze(niftiread(pInfo))) / 1000; % Bq/mL -> kBq/mL
M0  = uint8(squeeze(niftiread(mInfo)));

assert(ndims(PET)==3 && ndims(M0)==3,'PET/mask must be 3-D.');
assert(isequal(size(PET),size(M0)),'PET/mask matrix mismatch.');

spacing = double(pInfo.PixelDimensions(1:3));
maskSpacing = double(mInfo.PixelDimensions(1:3));

assert(all(abs(spacing-maskSpacing)<1e-9),'PET/mask spacing mismatch.');

labels = double(unique(M0(:)))';

assert(all(ismember(0:8,labels)),'Labels 0-8 are not all present.');

assert(all(isfinite(PET(:))),'Native PET contains non-finite values.');

voxelVolume_mL = prod(spacing)/1000;

fprintf('\n============================================================\n');
fprintf(' RIDER SUBJECT 1 ROI PERTURBATION PILOT — PREFLIGHT\n');
fprintf('============================================================\n');
fprintf('PET matrix               : %d x %d x %d\n', ...
    size(PET,1),size(PET,2),size(PET,3));
fprintf('PET spacing              : %.6f x %.6f x %.6f mm\n', ...
    spacing(1),spacing(2),spacing(3));
fprintf('Voxel volume             : %.6f mL\n',voxelVolume_mL);
fprintf('Labels                   : 0-8 PRESENT\n');
fprintf('Hot experiment labels    : 1-6\n');
fprintf('Background experiment    : 7-8\n');
fprintf('Severity levels          : 10%% / 20%% / 28%%\n');
fprintf('Shrinkage per severity   : 5\n');
fprintf('Expansion per severity   : 5\n');
fprintf('Native PET resampled     : NO\n');
fprintf('============================================================\n\n');

%% ========================================================================
% 4. Prevent accidental mixing with an existing ROI pilot
% =========================================================================
if isfolder(roiRoot)
    oldMasks = dir(fullfile(roiRoot,'**','*.nii.gz'));
    oldXlsx  = dir(fullfile(roiRoot,'**','*.xlsx'));

    if ~isempty(oldMasks) || ~isempty(oldXlsx)
        error(['Existing ROI pilot outputs were found under:\n%s\n' ...
            'Move/delete the previous ROI pilot deliberately before rerunning.\n' ...
            'No files were overwritten.'],roiRoot);
    end
end

%% ========================================================================
% 5. Create output folders
% =========================================================================
if ~isfolder(roiRoot), mkdir(roiRoot); end
if ~isfolder(hotRoot), mkdir(hotRoot); end
if ~isfolder(bgRoot), mkdir(bgRoot); end
if ~isfolder(hotResults), mkdir(hotResults); end
if ~isfolder(bgResults), mkdir(bgResults); end

for s = 1:numel(severityNames)

    sev = char(severityNames(s));

    hotShrink = fullfile(hotRoot,sev,'Shrinkage');
    hotExpand = fullfile(hotRoot,sev,'Expansion');
    bgShrink  = fullfile(bgRoot,sev,'Shrinkage');
    bgExpand  = fullfile(bgRoot,sev,'Expansion');

    if ~isfolder(hotShrink), mkdir(hotShrink); end
    if ~isfolder(hotExpand), mkdir(hotExpand); end
    if ~isfolder(bgShrink), mkdir(bgShrink); end
    if ~isfolder(bgExpand), mkdir(bgExpand); end
end

% Save exact MATLAB script used.
sourceScriptPath = [mfilename('fullpath') '.m'];
savedScriptPath = fullfile( ...
    roiRoot,'RIDER_Pilot_ROIPerturbation_Subject1_v1.m');

if isfile(sourceScriptPath)
    if ~strcmpi(sourceScriptPath,savedScriptPath)
        copyfile(sourceScriptPath,savedScriptPath,'f');
    end
end

%% ========================================================================
% 6. Subject 1 decay-corrected truth
% =========================================================================
daysSinceAssay = 5;
halfLife_days = 271;

decayFactor = 2^(-daysSinceAssay/halfLife_days);

ExpectedHot = 64.75*decayFactor;
ExpectedBG  = 16.28*decayFactor;
TrueTBR = 4.00;

%% ========================================================================
% 7. Clean baseline metrics
% =========================================================================
[cleanHot,cleanBG,cleanPct] = quantifyPET( ...
    PET,M0,voxelVolume_mL,ExpectedHot,ExpectedBG,TrueTBR);

%% ========================================================================
% 8. Run HOT-SPHERE experiment: labels 1-6 only
% =========================================================================
fprintf('\n============================================================\n');
fprintf(' EXPERIMENT A: HOT-SPHERE ROI PERTURBATION\n');
fprintf(' Labels 1-6 perturbed | labels 7-8 fixed\n');
fprintf('============================================================\n');

[hotQuant,hotBG,hotQC,hotWholeQC,hotPct] = runROIExperiment( ...
    PET,M0,mInfo,spacing,voxelVolume_mL, ...
    ExpectedHot,ExpectedBG,TrueTBR, ...
    cleanHot,cleanBG,cleanPct, ...
    1:6, ...
    "Hot_Sphere_ROI", ...
    hotRoot,severityNames,severityPct, ...
    perturbationType,hotSeeds);

%% ========================================================================
% 9. Run BACKGROUND experiment: labels 7-8 only
% =========================================================================
fprintf('\n============================================================\n');
fprintf(' EXPERIMENT B: BACKGROUND ROI PERTURBATION\n');
fprintf(' Labels 7-8 perturbed | labels 1-6 fixed\n');
fprintf('============================================================\n');

[bgQuant,bgBG,bgQC,bgWholeQC,bgPct] = runROIExperiment( ...
    PET,M0,mInfo,spacing,voxelVolume_mL, ...
    ExpectedHot,ExpectedBG,TrueTBR, ...
    cleanHot,cleanBG,cleanPct, ...
    7:8, ...
    "Background_ROI", ...
    bgRoot,severityNames,severityPct, ...
    perturbationType,bgSeeds);

%% ========================================================================
% 10. Integrity checks
% =========================================================================
% Each experiment:
% 30 masks
% 30 x 6 quantitative rows = 180
% 30 background rows
% 30 x number-target-labels QC rows
% 30 whole-mask QC rows
assert(height(hotQuant)==180,'Hot quantitative row count mismatch.');
assert(height(hotBG)==30,'Hot background row count mismatch.');
assert(height(hotQC)==30*6,'Hot label-QC row count mismatch.');
assert(height(hotWholeQC)==30,'Hot whole-QC row count mismatch.');
assert(height(hotPct)==30*8,'Hot percentile row count mismatch.');

assert(height(bgQuant)==180,'Background quantitative row count mismatch.');
assert(height(bgBG)==30,'Background background-metric row count mismatch.');
assert(height(bgQC)==30*2,'Background label-QC row count mismatch.');
assert(height(bgWholeQC)==30,'Background whole-QC row count mismatch.');
assert(height(bgPct)==30*8,'Background percentile row count mismatch.');

hotMasks = dir(fullfile(hotRoot,'**','*.nii.gz'));
bgMasks  = dir(fullfile(bgRoot,'**','*.nii.gz'));

assert(numel(hotMasks)==30, ...
    'Expected 30 hot-sphere perturbation masks, found %d.',numel(hotMasks));

assert(numel(bgMasks)==30, ...
    'Expected 30 background perturbation masks, found %d.',numel(bgMasks));

%% ========================================================================
% 11. Save HOT-SPHERE Excel results
% =========================================================================
hotQuantXlsx = fullfile( ...
    hotResults,'ROI_Pilot_HotSphere_Quantitative_Metrics.xlsx');

hotBGXlsx = fullfile( ...
    hotResults,'ROI_Pilot_HotSphere_Background_Metrics.xlsx');

hotQCXlsx = fullfile( ...
    hotResults,'ROI_Pilot_HotSphere_QC_Metrics.xlsx');

hotPctXlsx = fullfile( ...
    hotResults,'ROI_Pilot_HotSphere_Percentiles_P0_P100.xlsx');

writetable(cleanHot,hotQuantXlsx,'Sheet','Clean_Baseline');
writetable(hotQuant,hotQuantXlsx,'Sheet','All_Perturbed');

writetable(cleanBG,hotBGXlsx,'Sheet','Clean_Baseline');
writetable(hotBG,hotBGXlsx,'Sheet','All_Perturbed');

writetable(hotQC,hotQCXlsx,'Sheet','Label_QC');
writetable(hotWholeQC,hotQCXlsx,'Sheet','WholeMask_QC');

writetable(cleanPct,hotPctXlsx,'Sheet','Clean_Baseline');
writetable(hotPct,hotPctXlsx,'Sheet','All_Perturbed');

%% ========================================================================
% 12. Save BACKGROUND Excel results
% =========================================================================
bgQuantXlsx = fullfile( ...
    bgResults,'ROI_Pilot_Background_Quantitative_Metrics.xlsx');

bgBGXlsx = fullfile( ...
    bgResults,'ROI_Pilot_Background_Background_Metrics.xlsx');

bgQCXlsx = fullfile( ...
    bgResults,'ROI_Pilot_Background_QC_Metrics.xlsx');

bgPctXlsx = fullfile( ...
    bgResults,'ROI_Pilot_Background_Percentiles_P0_P100.xlsx');

writetable(cleanHot,bgQuantXlsx,'Sheet','Clean_Baseline');
writetable(bgQuant,bgQuantXlsx,'Sheet','All_Perturbed');

writetable(cleanBG,bgBGXlsx,'Sheet','Clean_Baseline');
writetable(bgBG,bgBGXlsx,'Sheet','All_Perturbed');

writetable(bgQC,bgQCXlsx,'Sheet','Label_QC');
writetable(bgWholeQC,bgQCXlsx,'Sheet','WholeMask_QC');

writetable(cleanPct,bgPctXlsx,'Sheet','Clean_Baseline');
writetable(bgPct,bgPctXlsx,'Sheet','All_Perturbed');

%% ========================================================================
% 13. Completion
% =========================================================================
elapsed = toc(runTimer);

fprintf('\n============================================================\n');
fprintf(' ROI PERTURBATION PILOT COMPLETE\n');
fprintf('============================================================\n');
fprintf('Hot-sphere masks created       : %d\n',numel(hotMasks));
fprintf('Background masks created       : %d\n',numel(bgMasks));
fprintf('TOTAL perturbed masks          : %d\n', ...
    numel(hotMasks)+numel(bgMasks));
fprintf('Native PET resampled           : NO\n');
fprintf('Clean mask overwritten         : NO\n');
fprintf('\nHot-sphere results:\n%s\n',hotResults);
fprintf('\nBackground results:\n%s\n',bgResults);
fprintf('\nSaved MATLAB script:\n%s\n',savedScriptPath);
fprintf('\nRuntime: %.2f minutes\n',elapsed/60);
fprintf('============================================================\n');

end


%% =========================================================================
% Run one independent ROI-perturbation experiment
% =========================================================================
function [AllQuant,AllBG,AllQC,AllWholeQC,AllPct] = runROIExperiment( ...
    PET,M0,mInfo,spacing,voxelVolume_mL, ...
    ExpectedHot,ExpectedBG,TrueTBR, ...
    cleanHot,cleanBG,cleanPct, ...
    targetLabels,experimentName,experimentRoot, ...
    severityNames,severityPct,perturbationType,seeds)

AllQuant = table();
AllBG = table();
AllQC = table();
AllWholeQC = table();
AllPct = table();

nR = numel(seeds);

for r = 1:nR

    direction = perturbationType(r);
    seed = seeds(r);

    fprintf('\n%s | R%02d | %s | seed %d\n', ...
        experimentName,r,direction,seed);

    for s = 1:numel(severityNames)

        severity = severityNames(s);
        requestedMagnitude = severityPct(s);

        if direction=="Shrinkage"
            requestedSignedPct = -requestedMagnitude;
        else
            requestedSignedPct = requestedMagnitude;
        end

        % SAME seed for the same realization across severity so that
        % stochastic boundary priority is paired.
        rng(seed,'twister');

        [Mp,Q] = perturbSelectedLabelsByVolume( ...
            M0,targetLabels,requestedSignedPct,spacing);

        %% Save mask
        outDir = fullfile( ...
            experimentRoot,char(severity),char(direction));

        outBase = fullfile(outDir, ...
            sprintf('Subject_01_ROIPerturb_%s_%s_R%02d_Mask', ...
            char(severity),char(direction),r));

        outGz = [outBase '.nii.gz'];

        if isfile(outGz)
            error('Refusing to overwrite existing mask:\n%s',outGz);
        end

        outInfo = mInfo;
        outInfo.Datatype = 'uint8';
        outInfo.BitsPerPixel = 8;

        niftiwrite(uint8(Mp),outBase,outInfo,'Compressed',true);

        assert(isfile(outGz),'Failed to save:\n%s',outGz);

        %% QC metadata
        Q.Experiment = repmat(experimentName,height(Q),1);
        Q.Severity = repmat(severity,height(Q),1);
        Q.RequestedMagnitude_percent = ...
            repmat(requestedMagnitude,height(Q),1);
        Q.PerturbationType = repmat(direction,height(Q),1);
        Q.RequestedSignedVolumeChange_percent = ...
            repmat(requestedSignedPct,height(Q),1);
        Q.Realization = repmat(r,height(Q),1);
        Q.Seed = repmat(seed,height(Q),1);

        AllQC = [AllQC; Q]; %#ok<AGROW>

        %% Whole labeled-mask QC
        A = M0>0;
        B = Mp>0;

        inter = nnz(A&B);
        uni = nnz(A|B);

        wholeDice = 2*inter/(nnz(A)+nnz(B));
        wholeJaccard = inter/uni;

        c0 = centroidIdx(A);
        c1 = centroidIdx(B);

        wholeCentroidDisplacement_mm = ...
            centroidMM(c0,c1,spacing);

        wholeVolumeChange_percent = ...
            100*(nnz(B)-nnz(A))/nnz(A);

        wholeRow = table( ...
            experimentName,severity,requestedMagnitude, ...
            direction,requestedSignedPct,r,seed, ...
            nnz(A),nnz(B),wholeVolumeChange_percent, ...
            wholeDice,wholeJaccard,wholeCentroidDisplacement_mm, ...
            'VariableNames',{ ...
            'Experiment','Severity','RequestedMagnitude_percent', ...
            'PerturbationType','RequestedSignedVolumeChange_percent', ...
            'Realization','Seed', ...
            'CleanWholeMaskVoxelCount','PerturbedWholeMaskVoxelCount', ...
            'WholeMaskVolumeChange_percent', ...
            'WholeMaskDice','WholeMaskJaccard', ...
            'WholeMaskCentroidDisplacement_mm'});

        AllWholeQC = [AllWholeQC; wholeRow]; %#ok<AGROW>

        %% Quantification
        [H,BG,Pct] = quantifyPET( ...
            PET,Mp,voxelVolume_mL, ...
            ExpectedHot,ExpectedBG,TrueTBR);

        %% Quantitative metadata
        H.Experiment = repmat(experimentName,height(H),1);
        H.Severity = repmat(severity,height(H),1);
        H.RequestedMagnitude_percent = ...
            repmat(requestedMagnitude,height(H),1);
        H.PerturbationType = repmat(direction,height(H),1);
        H.RequestedSignedVolumeChange_percent = ...
            repmat(requestedSignedPct,height(H),1);
        H.Realization = repmat(r,height(H),1);
        H.Seed = repmat(seed,height(H),1);

        % Delta from clean Subject 1 baseline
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
        end

        AllQuant = [AllQuant; H]; %#ok<AGROW>

        %% Background metadata and deltas
        BG.Experiment = experimentName;
        BG.Severity = severity;
        BG.RequestedMagnitude_percent = requestedMagnitude;
        BG.PerturbationType = direction;
        BG.RequestedSignedVolumeChange_percent = requestedSignedPct;
        BG.Realization = r;
        BG.Seed = seed;

        BG.Delta_BackgroundMean_percent = ...
            pctChange( ...
            BG.BackgroundMean_kBq_mL, ...
            cleanBG.BackgroundMean_kBq_mL);

        BG.Delta_BackgroundSD_percent = ...
            pctChange( ...
            BG.BackgroundSD_kBq_mL, ...
            cleanBG.BackgroundSD_kBq_mL);

        BG.Delta_BackgroundCOV_percentagePoints = ...
            BG.BackgroundCOV_percent-cleanBG.BackgroundCOV_percent;

        AllBG = [AllBG; BG]; %#ok<AGROW>

        %% Percentiles metadata
        Pct.Experiment = repmat(experimentName,height(Pct),1);
        Pct.Severity = repmat(severity,height(Pct),1);
        Pct.RequestedMagnitude_percent = ...
            repmat(requestedMagnitude,height(Pct),1);
        Pct.PerturbationType = repmat(direction,height(Pct),1);
        Pct.RequestedSignedVolumeChange_percent = ...
            repmat(requestedSignedPct,height(Pct),1);
        Pct.Realization = repmat(r,height(Pct),1);
        Pct.Seed = repmat(seed,height(Pct),1);

        AllPct = [AllPct; Pct]; %#ok<AGROW>

        fprintf('  %-9s | requested %+6.1f%% | mask saved\n', ...
            severity,requestedSignedPct);
    end
end

end


%% =========================================================================
% Perturb selected labels by target ROI volume
% =========================================================================
function [Mout,Q] = perturbSelectedLabelsByVolume( ...
    M0,targetLabels,requestedSignedPct,spacing)

Mout = M0;

nLabels = numel(targetLabels);

Label = targetLabels(:);
CleanVoxelCount = zeros(nLabels,1);
TargetVoxelCount = zeros(nLabels,1);
PerturbedVoxelCount = zeros(nLabels,1);

RequestedVolumeChange_percent = ...
    repmat(requestedSignedPct,nLabels,1);

AchievedVolumeChange_percent = nan(nLabels,1);

Dice = nan(nLabels,1);
Jaccard = nan(nLabels,1);
CentroidDisplacement_mm = nan(nLabels,1);

% Pre-generate one random field so paired severity runs using the same seed
% receive the same stochastic boundary-priority pattern.
randomField = rand(size(M0));

for k = 1:nLabels

    L = targetLabels(k);

    cleanROI = M0==L;

    n0 = nnz(cleanROI);

    assert(n0>0,'Label %d is empty.',L);

    targetN = round(n0*(1 + requestedSignedPct/100));

    % Never allow a perturbed ROI to disappear.
    targetN = max(targetN,1);

    CleanVoxelCount(k) = n0;
    TargetVoxelCount(k) = targetN;

    c0 = centroidIdx(cleanROI);

    % Physical distance from CLEAN ROI centroid.
    dist = physicalDistanceField(size(M0),c0,spacing);

    % Small stochastic ranking jitter. It only changes priority among
    % similarly located boundary candidates; distance remains dominant.
    positiveDistances = dist(isfinite(dist) & dist>0);

    if isempty(positiveDistances)
        jitterScale = 1e-6;
    else
        jitterScale = 0.10*min(spacing);
    end

    score = dist + jitterScale*(randomField-0.5);

    if targetN < n0
        %% SHRINKAGE
        idx = find(cleanROI);
        [~,order] = sort(score(idx),'ascend');

        keepIdx = idx(order(1:targetN));

        newROI = false(size(M0));
        newROI(keepIdx) = true;

        % Clear only this target label.
        Mout(Mout==L) = 0;
        Mout(newROI) = uint8(L);

    elseif targetN > n0
        %% EXPANSION
        nAdd = targetN-n0;

        % Only unlabeled background voxels may be added.
        % This preserves every other label exactly.
        available = M0==0;

        candidateIdx = find(available);

        [~,order] = sort(score(candidateIdx),'ascend');

        assert(numel(order)>=nAdd, ...
            'Insufficient expansion candidates for label %d.',L);

        addIdx = candidateIdx(order(1:nAdd));

        newROI = cleanROI;
        newROI(addIdx) = true;

        Mout(newROI) = uint8(L);

    else
        %% Integer rounding yielded no voxel-count change.
        newROI = cleanROI;
    end

    pertROI = Mout==L;

    PerturbedVoxelCount(k) = nnz(pertROI);

    AchievedVolumeChange_percent(k) = ...
        100*(PerturbedVoxelCount(k)-n0)/n0;

    inter = nnz(cleanROI & pertROI);
    uni = nnz(cleanROI | pertROI);

    Dice(k) = ...
        2*inter/(nnz(cleanROI)+nnz(pertROI));

    Jaccard(k) = inter/uni;

    c1 = centroidIdx(pertROI);

    CentroidDisplacement_mm(k) = ...
        centroidMM(c0,c1,spacing);
end

% Verify that every NON-TARGET label is unchanged voxel-for-voxel.
allLabels = 1:8;
fixedLabels = setdiff(allLabels,targetLabels);

for L = fixedLabels
    assert(isequal(M0==L,Mout==L), ...
        'Non-target label %d changed unexpectedly.',L);
end

Q = table( ...
    Label,CleanVoxelCount,TargetVoxelCount,PerturbedVoxelCount, ...
    RequestedVolumeChange_percent,AchievedVolumeChange_percent, ...
    Dice,Jaccard,CentroidDisplacement_mm);

end


%% =========================================================================
% Physical distance from a centroid in native voxel geometry
% =========================================================================
function D = physicalDistanceField(matrixSize,centroid,spacing)

[nRows,nCols,nSlices] = deal( ...
    matrixSize(1),matrixSize(2),matrixSize(3));

[r,c,z] = ndgrid(1:nRows,1:nCols,1:nSlices);

dy = spacing(1);
dx = spacing(2);
dz = spacing(3);

D = sqrt( ...
    ((double(r)-centroid(1))*dy).^2 + ...
    ((double(c)-centroid(2))*dx).^2 + ...
    ((double(z)-centroid(3))*dz).^2 );

end


%% =========================================================================
% PET quantification + P0-P100 percentiles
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

    assert(~isempty(x),'Label %d contains zero PET voxels.',L);
    assert(all(isfinite(x)), ...
        'Label %d contains non-finite PET samples.',L);

    VoxelCount(L) = numel(x);
    ROI_Volume_mL(L) = numel(x)*voxelVolume_mL;

    Mean_kBq_mL(L) = mean(x);
    Median_kBq_mL(L) = median(x);
    SD_kBq_mL(L) = std(x,0);
    Minimum_kBq_mL(L) = min(x);
    Maximum_kBq_mL(L) = max(x);

    P(L,:) = prctile(x,0:100);
end

%% Background
BGmean = (Mean_kBq_mL(7)+Mean_kBq_mL(8))/2;

BGsd = sqrt( ...
    (SD_kBq_mL(7)^2 + SD_kBq_mL(8)^2)/2);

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

%% P0-P100 for all 8 labels
pNames = arrayfun( ...
    @(q)sprintf('P%d',q),0:100,'UniformOutput',false);

Pct = [ ...
    table(Label,ROI,Diameter_mm,VoxelCount,ROI_Volume_mL), ...
    array2table(P,'VariableNames',pNames)];

end


%% =========================================================================
% Centroid [row col slice]
% =========================================================================
function c = centroidIdx(BW)

[r,c,z] = ind2sub(size(BW),find(BW));

assert(~isempty(r),'Centroid requested for empty mask.');

c = [mean(r) mean(c) mean(z)];

end


%% =========================================================================
% Centroid displacement in mm
% =========================================================================
function d = centroidMM(c0,c1,spacing)

delta = [ ...
    (c1(1)-c0(1))*spacing(1), ...
    (c1(2)-c0(2))*spacing(2), ...
    (c1(3)-c0(3))*spacing(3)];

d = sqrt(sum(delta.^2));

end


%% =========================================================================
% Percent change helper
% =========================================================================
function p = pctChange(newValue,referenceValue)

p = 100*(newValue-referenceValue)/abs(referenceValue);

end
