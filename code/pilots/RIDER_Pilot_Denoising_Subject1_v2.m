function RIDER_Pilot_Denoising_Subject1_v2()
% RIDER_Pilot_Denoising_Subject1_v2
%
% SUBJECT 1 DENOISING PARAMETER-REFINEMENT PILOT
% =============================================================
%
% PURPOSE
% -------
% Re-run the Subject 1 denoising pilot using weaker/adaptive bilateral and
% NLM settings after the first pilot showed over-smoothing, while retaining
% 4-mm Gaussian smoothing as the conventional benchmark.
%
% INPUTS
% ------
% Existing Subject 1 noisy PET images from:
% I:\1.Rider Project\Pilot_Perturbation\03_BackgroundNoise\
%
% Noise severities:
%   Moderate  = target background COV 15% (10 realizations)
%   High      = target background COV 20% (10 realizations)
%   Very_High = target background COV 25% (10 realizations)
%
% REFINED FILTER SETTINGS
% -----------------------
% Gaussian benchmark:
%   4.0-mm FWHM for all severities.
%
% Bilateral range-sigma factor (x measured noisy background RMS SD):
%   Moderate  = 1.25
%   High      = 1.75
%   Very_High = 2.25
%
% NLM h factor (x measured noisy background RMS SD):
%   Moderate  = 0.35
%   High      = 0.45
%   Very_High = 0.55
%
% Bilateral neighborhood: radius 1 voxel (3x3x3), spatial sigma 1 voxel.
% NLM search radius: 1 voxel; patch radius: 1 voxel.
%
% IMPORTANT OUTPUT BEHAVIOR
% -------------------------
% - This version intentionally OVERWRITES the existing denoised PET files
%   in the original 04_Denoising folder.
% - It deletes stale .xlsx and .csv result files in 04_Denoising\Results
%   before writing the new results.
% - Results are written as CSV files only (no Excel workbooks).
%
% OUTPUT CSV FILES
% ----------------
% Denoising_Pilot_Quantitative_Metrics.csv
% Denoising_Pilot_Background_Metrics.csv
% Denoising_Pilot_QC_Metrics.csv
% Denoising_Pilot_Percentiles_P0_P100.csv
% Denoising_Pilot_Filter_Severity_Summary.csv
%
% LOCKED COMPARISON RULES
% -----------------------
% - Clean native PET is the reference.
% - Denoising is applied ONLY to the already-generated noisy PET images.
% - ROI mask is unchanged.
% - PET geometry is not resampled.
% - Negative PET voxels are not clipped.
% - No registration or ROI perturbation is mixed in.
%
% EXPECTED OUTPUTS
% ----------------
% 30 noisy PETs x 3 filters = 90 denoised PET images.

clc;
close all;

pilotTimer = tic;

%% ========================================================================
% 1. Paths
% =========================================================================
projectRoot = 'I:\1.Rider Project';

cleanPETPath = fullfile( ...
    projectRoot,'Raw data','Subject 1','PET','Subject_1_PET.nii.gz');

maskPath = fullfile( ...
    projectRoot,'Raw data','Subject 1','PET', ...
    'Subject_1_ReferenceMask_On_PET.nii.gz');

noiseRoot = fullfile( ...
    projectRoot,'Pilot_Perturbation','03_BackgroundNoise');

denoiseRoot = fullfile( ...
    projectRoot,'Pilot_Perturbation','04_Denoising');

resultsRoot = fullfile(denoiseRoot,'Results');

assert(isfile(cleanPETPath),'Clean Subject 1 PET not found:\n%s',cleanPETPath);
assert(isfile(maskPath),'Subject 1 PET-space mask not found:\n%s',maskPath);
assert(isfolder(noiseRoot),'Noise pilot folder not found:\n%s',noiseRoot);

if ~isfolder(denoiseRoot), mkdir(denoiseRoot); end
if ~isfolder(resultsRoot), mkdir(resultsRoot); end

%% ========================================================================
% 2. Refined pilot design
% =========================================================================
severityNames = ["Moderate","High","Very_High"];
targetCOV = [15 20 25];
filterNames = ["Gaussian","Bilateral","NLM"];
nRealizations = 10;

% Gaussian benchmark
GaussianFWHM_mm = 4.0;

% Bilateral
bilateralRadius_vox = 1;
bilateralSpatialSigma_vox = 1.0;
bilateralRangeSigmaFactors = [1.25 1.75 2.25];

% NLM
nlmSearchRadius_vox = 1;
nlmPatchRadius_vox = 1;
nlmHFactors = [0.35 0.45 0.55];

%% ========================================================================
% 3. Create/retain output folders and clear stale result files
% =========================================================================
for f = 1:numel(filterNames)
    for s = 1:numel(severityNames)
        outDir = fullfile(denoiseRoot,char(filterNames(f)),char(severityNames(s)));
        if ~isfolder(outDir), mkdir(outDir); end
    end
end

% User explicitly requested replacement of old result files.
staleXlsx = dir(fullfile(resultsRoot,'*.xlsx'));
staleCsv = dir(fullfile(resultsRoot,'*.csv'));

for k = 1:numel(staleXlsx)
    delete(fullfile(staleXlsx(k).folder,staleXlsx(k).name));
end
for k = 1:numel(staleCsv)
    delete(fullfile(staleCsv(k).folder,staleCsv(k).name));
end

sourceScriptPath = [mfilename('fullpath') '.m'];
savedScriptPath = fullfile(denoiseRoot,'RIDER_Pilot_Denoising_Subject1_v2.m');
if isfile(sourceScriptPath) && ~strcmpi(sourceScriptPath,savedScriptPath)
    copyfile(sourceScriptPath,savedScriptPath,'f');
end

%% ========================================================================
% 4. Read clean native PET and unchanged mask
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
% 5. Subject 1 truth and clean baseline
% =========================================================================
daysSinceAssay = 5;
decayFactor = 2^(-daysSinceAssay/271);
ExpectedHot = 64.75*decayFactor;
ExpectedBG = 16.28*decayFactor;
TrueTBR = 4.00;

[cleanHot,cleanBG,cleanPct] = quantifyPET( ...
    cleanPET,M,voxelVolume_mL,ExpectedHot,ExpectedBG,TrueTBR);

fprintf('\n============================================================\n');
fprintf(' RIDER SUBJECT 1 DENOISING REFINEMENT PILOT\n');
fprintf('============================================================\n');
fprintf('Clean BG COV             : %.4f %%\n',cleanBG.BackgroundCOV_percent);
fprintf('Gaussian                 : 4.0-mm FWHM\n');
fprintf('Bilateral factors M/H/VH : %.2f / %.2f / %.2f x noisy BG SD\n', ...
    bilateralRangeSigmaFactors(1),bilateralRangeSigmaFactors(2),bilateralRangeSigmaFactors(3));
fprintf('NLM h factors M/H/VH     : %.2f / %.2f / %.2f x noisy BG SD\n', ...
    nlmHFactors(1),nlmHFactors(2),nlmHFactors(3));
fprintf('Existing denoised PETs   : OVERWRITTEN\n');
fprintf('Results format            : CSV only\n');
fprintf('Expected denoised PETs    : 90\n');
fprintf('============================================================\n\n');

%% ========================================================================
% 6. Initialize unified output tables
% =========================================================================
QuantAll = table();
BackgroundAll = table();
PctAll = table();
QC = table();
Summary = table();

% Add clean baseline once.
cleanHot.Subject = repmat(1,height(cleanHot),1);
cleanHot.State = repmat("Clean",height(cleanHot),1);
cleanHot.Filter = repmat("None",height(cleanHot),1);
cleanHot.Severity = repmat("Clean",height(cleanHot),1);
cleanHot.TargetBackgroundCOV_percent = nan(height(cleanHot),1);
cleanHot.Realization = zeros(height(cleanHot),1);
cleanHot.FilterParameterFactor = nan(height(cleanHot),1);
cleanHot.FilterParameterDescription = repmat("None",height(cleanHot),1);
cleanHot = addEmptyComparisonColumns(cleanHot);
QuantAll = [QuantAll; cleanHot];

cleanBG.Subject = 1;
cleanBG.State = "Clean";
cleanBG.Filter = "None";
cleanBG.Severity = "Clean";
cleanBG.TargetBackgroundCOV_percent = NaN;
cleanBG.Realization = 0;
cleanBG.FilterParameterFactor = NaN;
cleanBG.FilterParameterDescription = "None";
cleanBG = addEmptyBackgroundComparisonColumns(cleanBG);
BackgroundAll = [BackgroundAll; cleanBG];

cleanPct.Subject = repmat(1,height(cleanPct),1);
cleanPct.State = repmat("Clean",height(cleanPct),1);
cleanPct.Filter = repmat("None",height(cleanPct),1);
cleanPct.Severity = repmat("Clean",height(cleanPct),1);
cleanPct.TargetBackgroundCOV_percent = nan(height(cleanPct),1);
cleanPct.Realization = zeros(height(cleanPct),1);
cleanPct.FilterParameterFactor = nan(height(cleanPct),1);
PctAll = [PctAll; cleanPct];

%% ========================================================================
% 7. Process 30 noisy PET images
% =========================================================================
for s = 1:numel(severityNames)

    severity = severityNames(s);
    bilateralFactor = bilateralRangeSigmaFactors(s);
    nlmFactor = nlmHFactors(s);

    for r = 1:nRealizations

        noisyPath = fullfile( ...
            noiseRoot,char(severity), ...
            sprintf('Subject_01_Noise_%s_R%02d_PET.nii.gz',char(severity),r));

        assert(isfile(noisyPath),'Noisy PET not found:\n%s',noisyPath);

        nInfo = niftiinfo(noisyPath);
        noisyPET = double(squeeze(niftiread(nInfo)))/1000;

        assert(isequal(size(noisyPET),size(cleanPET)), ...
            'Noisy PET size mismatch: %s',noisyPath);
        assert(all(isfinite(noisyPET(:))), ...
            'Noisy PET contains non-finite voxels: %s',noisyPath);

        [noisyHot,noisyBG,noisyPct] = quantifyPET( ...
            noisyPET,M,voxelVolume_mL,ExpectedHot,ExpectedBG,TrueTBR);

        %% Save noisy state once per realization/severity
        nq = noisyHot;
        nq.Subject = repmat(1,height(nq),1);
        nq.State = repmat("Noisy",height(nq),1);
        nq.Filter = repmat("None",height(nq),1);
        nq.Severity = repmat(severity,height(nq),1);
        nq.TargetBackgroundCOV_percent = repmat(targetCOV(s),height(nq),1);
        nq.Realization = repmat(r,height(nq),1);
        nq.FilterParameterFactor = nan(height(nq),1);
        nq.FilterParameterDescription = repmat("None",height(nq),1);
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
        PctAll = [PctAll; np]; %#ok<AGROW>

        noisyBGsd = noisyBG.BackgroundSD_kBq_mL;

        %% ------------------------------------------------------------
        % Generate refined denoised PET volumes
        % -------------------------------------------------------------
        denG = gaussianFilterPhysical3D(noisyPET,spacing,GaussianFWHM_mm);

        bilateralRangeSigma = bilateralFactor * noisyBGsd;
        denB = bilateralFilter3D( ...
            noisyPET,bilateralRadius_vox,bilateralSpatialSigma_vox, ...
            bilateralRangeSigma);

        nlmH = nlmFactor * noisyBGsd;
        denN = nlmFilter3D( ...
            noisyPET,nlmSearchRadius_vox,nlmPatchRadius_vox,nlmH);

        filteredVolumes = {denG,denB,denN};
        parameterFactors = [GaussianFWHM_mm,bilateralFactor,nlmFactor];
        parameterDescriptions = [ ...
            "Gaussian FWHM mm", ...
            "Bilateral range sigma factor x noisy BG SD", ...
            "NLM h factor x noisy BG SD"];

        for f = 1:numel(filterNames)

            filterName = filterNames(f);
            denPET = filteredVolumes{f};
            parameterFactor = parameterFactors(f);
            parameterDescription = parameterDescriptions(f);

            assert(all(isfinite(denPET(:))), ...
                '%s produced non-finite voxels.',filterName);

            outDir = fullfile(denoiseRoot,char(filterName),char(severity));
            outBase = fullfile(outDir, ...
                sprintf('Subject_01_%s_%s_R%02d_PET',char(filterName),char(severity),r));
            outGz = [outBase '.nii.gz'];

            % Intentional overwrite of the previous pilot image.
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

            %% Quantitative result row set
            H.Subject = repmat(1,height(H),1);
            H.State = repmat("Denoised",height(H),1);
            H.Filter = repmat(filterName,height(H),1);
            H.Severity = repmat(severity,height(H),1);
            H.TargetBackgroundCOV_percent = repmat(targetCOV(s),height(H),1);
            H.Realization = repmat(r,height(H),1);
            H.FilterParameterFactor = repmat(parameterFactor,height(H),1);
            H.FilterParameterDescription = repmat(parameterDescription,height(H),1);
            H = addEmptyComparisonColumns(H);
            H = addDenoisedComparisonColumns(H,noisyHot,cleanHot);
            QuantAll = [QuantAll; H]; %#ok<AGROW>

            %% Background result row
            BG.Subject = 1;
            BG.State = "Denoised";
            BG.Filter = filterName;
            BG.Severity = severity;
            BG.TargetBackgroundCOV_percent = targetCOV(s);
            BG.Realization = r;
            BG.FilterParameterFactor = parameterFactor;
            BG.FilterParameterDescription = parameterDescription;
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
            Pct.FilterParameterFactor = repmat(parameterFactor,height(Pct),1);
            PctAll = [PctAll; Pct]; %#ok<AGROW>

            %% QC
            qcRow = table( ...
                1,severity,targetCOV(s),r,filterName, ...
                parameterFactor,parameterDescription, ...
                noisyBG.BackgroundMean_kBq_mL,noisyBG.BackgroundSD_kBq_mL, ...
                noisyBG.BackgroundCOV_percent, ...
                BG.BackgroundMean_kBq_mL,BG.BackgroundSD_kBq_mL, ...
                BG.BackgroundCOV_percent, ...
                cleanBG.BackgroundCOV_percent, ...
                BG.BackgroundCOV_percent-cleanBG.BackgroundCOV_percent, ...
                nnz(noisyPET<0),nnz(denPET<0), ...
                100*nnz(denPET<0)/numel(denPET),string(outGz), ...
                'VariableNames',{ ...
                'Subject','Severity','TargetBackgroundCOV_percent','Realization','Filter', ...
                'FilterParameterFactor','FilterParameterDescription', ...
                'Noisy_BGMean_kBq_mL','Noisy_BGSD_kBq_mL','Noisy_BGCOV_percent', ...
                'Denoised_BGMean_kBq_mL','Denoised_BGSD_kBq_mL', ...
                'Denoised_BGCOV_percent','Clean_BGCOV_percent', ...
                'DenoisedMinusClean_COV_percentagePoints', ...
                'NoisyNegativeVoxelCount','DenoisedNegativeVoxelCount', ...
                'DenoisedNegativeVoxelFraction_percent','DenoisedPET_Path'});
            QC = [QC; qcRow]; %#ok<AGROW>

            fprintf('R%02d %-9s %-9s : BG COV %.2f%% -> %.2f%% (clean %.2f%%)\n', ...
                r,severity,filterName,noisyBG.BackgroundCOV_percent, ...
                BG.BackgroundCOV_percent,cleanBG.BackgroundCOV_percent);
        end
    end
end

%% ========================================================================
% 8. Integrity checks
% =========================================================================
expectedQuantRows = 6 + (3*10*6) + (3*10*3*6); % 726
expectedBGRows = 1 + (3*10) + (3*10*3);         % 121
expectedPctRows = 8 + (3*10*8) + (3*10*3*8);   % 968
expectedQCRows = 3*10*3;                         % 90

assert(height(QuantAll)==expectedQuantRows, ...
    'Quantitative row-count mismatch: %d vs %d.',height(QuantAll),expectedQuantRows);
assert(height(BackgroundAll)==expectedBGRows, ...
    'Background row-count mismatch: %d vs %d.',height(BackgroundAll),expectedBGRows);
assert(height(PctAll)==expectedPctRows, ...
    'Percentile row-count mismatch: %d vs %d.',height(PctAll),expectedPctRows);
assert(height(QC)==expectedQCRows, ...
    'QC row-count mismatch: %d vs %d.',height(QC),expectedQCRows);

savedPET = dir(fullfile(denoiseRoot,'Gaussian','**','*.nii.gz'));
savedPET = [savedPET; dir(fullfile(denoiseRoot,'Bilateral','**','*.nii.gz'))]; %#ok<AGROW>
savedPET = [savedPET; dir(fullfile(denoiseRoot,'NLM','**','*.nii.gz'))]; %#ok<AGROW>
assert(numel(savedPET)==90,'Expected 90 denoised PET files, found %d.',numel(savedPET));

%% ========================================================================
% 9. Filter/severity summary
% =========================================================================
for f = 1:numel(filterNames)
    for s = 1:numel(severityNames)

        filterName = filterNames(f);
        severity = severityNames(s);

        qIdx = QuantAll.State=="Denoised" & QuantAll.Filter==filterName & QuantAll.Severity==severity;
        bgIdx = BackgroundAll.State=="Denoised" & BackgroundAll.Filter==filterName & BackgroundAll.Severity==severity;

        parameterFactor = unique(QuantAll.FilterParameterFactor(qIdx));
        assert(numel(parameterFactor)==1);

        parameterDescription = unique(QuantAll.FilterParameterDescription(qIdx));
        assert(numel(parameterDescription)==1);

        row = table( ...
            filterName,severity,targetCOV(s),parameterFactor,parameterDescription, ...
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
            'VariableNames',{ ...
            'Filter','Severity','InputTargetCOV_percent', ...
            'FilterParameterFactor','FilterParameterDescription', ...
            'MeanDenoisedBGCOV_percent', ...
            'MeanAbsoluteBGCOVErrorFromClean_percentagePoints', ...
            'MeanResidual_MeanActivity_percent', ...
            'MeanAbsoluteResidual_MeanActivity_percent', ...
            'MeanResidual_MaxActivity_percent', ...
            'MeanAbsoluteResidual_MaxActivity_percent', ...
            'MeanResidual_RCmean_percent','MeanResidual_RCmax_percent', ...
            'MeanResidual_SNR_percent','MeanResidual_CNR_percent'});

        Summary = [Summary; row]; %#ok<AGROW>
    end
end

%% ========================================================================
% 10. Write CSV files (overwrite)
% =========================================================================
quantCsv = fullfile(resultsRoot,'Denoising_Pilot_Quantitative_Metrics.csv');
bgCsv = fullfile(resultsRoot,'Denoising_Pilot_Background_Metrics.csv');
qcCsv = fullfile(resultsRoot,'Denoising_Pilot_QC_Metrics.csv');
pctCsv = fullfile(resultsRoot,'Denoising_Pilot_Percentiles_P0_P100.csv');
summaryCsv = fullfile(resultsRoot,'Denoising_Pilot_Filter_Severity_Summary.csv');

writetable(QuantAll,quantCsv);
writetable(BackgroundAll,bgCsv);
writetable(QC,qcCsv);
writetable(PctAll,pctCsv);
writetable(Summary,summaryCsv);

assert(isfile(quantCsv) && isfile(bgCsv) && isfile(qcCsv) && isfile(pctCsv) && isfile(summaryCsv), ...
    'One or more CSV result files were not created.');

%% ========================================================================
% 11. Completion
% =========================================================================
elapsed = toc(pilotTimer);

fprintf('\n============================================================\n');
fprintf(' DENOISING REFINEMENT PILOT COMPLETE\n');
fprintf('============================================================\n');
fprintf('Denoised PETs overwritten : 90\n');
fprintf('Result format              : CSV only\n');
fprintf('Quantitative rows          : %d\n',height(QuantAll));
fprintf('Background rows            : %d\n',height(BackgroundAll));
fprintf('QC rows                    : %d\n',height(QC));
fprintf('Percentile rows            : %d\n',height(PctAll));
fprintf('Summary rows               : %d\n',height(Summary));
fprintf('Runtime                    : %.2f minutes\n',elapsed/60);
fprintf('\nResults:\n%s\n',resultsRoot);
fprintf('============================================================\n\n');

disp(Summary);

end


%% =========================================================================
% Physical-space separable 3-D Gaussian filtering
% =========================================================================
function Y = gaussianFilterPhysical3D(X,spacing,FWHM_mm)

sigma_mm = FWHM_mm/2.354820045;
sigma_vox = sigma_mm ./ spacing;
Y = X;

for dim = 1:3
    s = sigma_vox(dim);
    if s <= 0, continue; end
    radius = max(1,ceil(3*s));
    x = -radius:radius;
    g = exp(-(x.^2)/(2*s^2));
    g = g/sum(g);
    if dim==1
        K = reshape(g,[],1,1);
    elseif dim==2
        K = reshape(g,1,[],1);
    else
        K = reshape(g,1,1,[]);
    end
    Y = imfilter(Y,K,'replicate','same','conv');
end

end


%% =========================================================================
% Conservative local 3-D bilateral filter
% =========================================================================
function Y = bilateralFilter3D(X,radius,spatialSigma,rangeSigma)

assert(rangeSigma>0,'Bilateral range sigma must be positive.');
sz = size(X);
Xp = padarray(X,[radius radius radius],'replicate','both');
num = zeros(sz);
den = zeros(sz);

for dx = -radius:radius
    for dy = -radius:radius
        for dz = -radius:radius
            spatialW = exp(-(dx^2+dy^2+dz^2)/(2*spatialSigma^2));
            xs = (1:sz(1)) + radius + dx;
            ys = (1:sz(2)) + radius + dy;
            zs = (1:sz(3)) + radius + dz;
            N = Xp(xs,ys,zs);
            rangeW = exp(-((N-X).^2)/(2*rangeSigma^2));
            W = spatialW .* rangeW;
            num = num + W.*N;
            den = den + W;
        end
    end
end

Y = num ./ max(den,eps);

end


%% =========================================================================
% Compact 3-D NLM filter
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
            patchMSE = imboxfilt3(D2,[patchSize patchSize patchSize],'Padding','replicate');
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
