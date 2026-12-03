function S19_Noise_Perturbation_Batch()
% S19_Noise_Perturbation_Batch
%
% FULL 20-SUBJECT PET BACKGROUND-NOISE PERTURBATION BATCH
% =======================================================
%
% LOCKED DESIGN
% -------------
% Subjects               : 20
% Severities              : Moderate / High / Very_High
% Target background COV   : 15% / 20% / 25%
% Realizations            : 10 per severity per subject
% Total noisy PET images  : 20 x 3 x 10 = 600
%
% NOISE MODEL
% -----------
% Additive zero-mean Gaussian noise applied directly to native PET voxel
% values. The PET-space ROI mask is never modified.
%
% For each subject:
%
%   SD_target = BGmean_clean * TargetCOV / 100
%
%   SD_added  = sqrt(SD_target^2 - BGsd_clean^2)
%
% where BGsd_clean is the equal-weight RMS combination of the SDs from
% background ROIs 7 and 8.
%
% For each realization, one seeded standard-normal noise field is generated.
% The SAME noise field is used at Moderate, High and Very High severity; only
% the amplitude changes. This gives a paired/nested severity design.
%
% IMPORTANT LOCKED RULES
% ----------------------
% - Native PET is not spatially resampled.
% - ROI mask is unchanged.
% - No registration perturbation is mixed in.
% - No ROI boundary perturbation is mixed in.
% - Negative PET voxels are NOT clipped.
% - No denoising is performed.
% - Requested and achieved background COV are both recorded.
%
% OUTPUT STRUCTURE
% ----------------
% I:\1.Rider Project\Noise_Perturbation_Batch\
%
%   Subject_01\
%       Moderate\      10 noisy PET images
%       High\          10 noisy PET images
%       Very_High\     10 noisy PET images
%   ...
%   Subject_20\
%       Moderate\
%       High\
%       Very_High\
%
%   Results\
%       Noise_AllSubjects_Quantitative_Metrics.xlsx
%       Noise_AllSubjects_Background_Metrics.xlsx
%       Noise_AllSubjects_QC_Metrics.xlsx
%       Noise_AllSubjects_Percentiles_P0_P100.xlsx
%
% The .m file is also copied into the batch root.
%
% EXPECTED COMBINED ROW COUNTS
% ----------------------------
% Clean quantitative rows       : 20 x 6          = 120
% Perturbed quantitative rows   : 20 x 3 x 10 x 6 = 3600
% Clean background rows         : 20
% Perturbed background rows     : 20 x 3 x 10      = 600
% QC rows                       : 600
% Clean percentile rows         : 20 x 8           = 160
% Perturbed percentile rows     : 20 x 3 x 10 x 8 = 4800

clc;
close all;

batchTimer = tic;

%% ========================================================================
% 1. Project paths
% =========================================================================
projectRoot = 'I:\1.Rider Project';
rawRoot = fullfile(projectRoot,'Raw data');

batchRoot = fullfile(projectRoot,'Noise_Perturbation_Batch');
resultsRoot = fullfile(batchRoot,'Results');

assert(isfolder(projectRoot),'Project root not found:\n%s',projectRoot);
assert(isfolder(rawRoot),'Raw-data root not found:\n%s',rawRoot);

%% ========================================================================
% 2. Locked design
% =========================================================================
subjects = 1:20;

severityNames = ["Moderate","High","Very_High"];
targetCOV_percent = [15 20 25];

nRealizations = 10;

% Subject-specific unique seeds.
% Subject 01 => 1001:1010
% Subject 02 => 2001:2010
% ...
% Subject 20 => 20001:20010
seedFor = @(subject,r) subject*1000 + r;

%% ========================================================================
% 3. Refuse to mix with existing partial/full batch outputs
% =========================================================================
if isfolder(batchRoot)

    oldNoisyPET = dir(fullfile(batchRoot,'Subject_*','**','*.nii.gz'));
    oldXlsx = dir(fullfile(batchRoot,'Results','*.xlsx'));

    if ~isempty(oldNoisyPET) || ~isempty(oldXlsx)
        error(['Existing noise-batch outputs were found under:\n%s\n\n' ...
            'This script intentionally does not resume or mix with a ' ...
            'partial previous run.\nDelete/move the existing ' ...
            'Noise_Perturbation_Batch folder, then rerun.'],batchRoot);
    end
end

if ~isfolder(batchRoot), mkdir(batchRoot); end
if ~isfolder(resultsRoot), mkdir(resultsRoot); end

sourceScriptPath = [mfilename('fullpath') '.m'];
savedScriptPath = fullfile(batchRoot,'19_Noise_Perturbation_Batch.m');

if isfile(sourceScriptPath)
    if ~strcmpi(sourceScriptPath,savedScriptPath)
        copyfile(sourceScriptPath,savedScriptPath,'f');
    end
end

%% ========================================================================
% 4. Initialize combined result tables
% =========================================================================
CleanQuant = table();
AllQuant = table();

CleanBackground = table();
AllBackground = table();

AllQC = table();

CleanPct = table();
AllPct = table();

SubjectFileAudit = table();

%% ========================================================================
% 5. Main 20-subject loop
% =========================================================================
fprintf('\n============================================================\n');
fprintf(' RIDER FULL BACKGROUND-NOISE PERTURBATION BATCH\n');
fprintf('============================================================\n');
fprintf('Subjects                 : 20\n');
fprintf('Target background COV    : 15%% / 20%% / 25%%\n');
fprintf('Realizations / severity : 10\n');
fprintf('Expected noisy PET files: 600\n');
fprintf('ROI masks modified      : NO\n');
fprintf('PET resampled           : NO\n');
fprintf('Negative clipping       : NO\n');
fprintf('Denoising               : NO\n');
fprintf('============================================================\n\n');

for subject = subjects

    subjectTimer = tic;

    fprintf('\n------------------------------------------------------------\n');
    fprintf(' SUBJECT %02d / 20\n',subject);
    fprintf('------------------------------------------------------------\n');

    subjectFolder = fullfile(rawRoot,sprintf('Subject %d',subject),'PET');

    assert(isfolder(subjectFolder), ...
        'Subject %02d PET folder not found:\n%s',subject,subjectFolder);

    %% --------------------------------------------------------------------
    % 5A. Locate native PET and PET-space mask robustly
    % ---------------------------------------------------------------------
    [petPath,maskPath] = findSubjectFiles(subjectFolder,subject);

    pInfo = niftiinfo(petPath);
    mInfo = niftiinfo(maskPath);

    PET_Bq_mL = double(squeeze(niftiread(pInfo)));
    PET_kBq_mL = PET_Bq_mL/1000;

    M = uint8(squeeze(niftiread(mInfo)));

    assert(ndims(PET_kBq_mL)==3 && ndims(M)==3, ...
        'Subject %02d PET and mask must both be 3-D.',subject);

    assert(isequal(size(PET_kBq_mL),size(M)), ...
        'Subject %02d PET/mask matrix mismatch.',subject);

    spacing = double(pInfo.PixelDimensions(1:3));
    maskSpacing = double(mInfo.PixelDimensions(1:3));

    assert(all(abs(spacing-maskSpacing)<1e-9), ...
        'Subject %02d PET/mask spacing mismatch.',subject);

    labelsPresent = double(unique(M(:)))';

    assert(all(ismember(0:8,labelsPresent)), ...
        'Subject %02d mask does not contain all labels 0-8.',subject);

    assert(all(isfinite(PET_kBq_mL(:))), ...
        'Subject %02d native PET contains non-finite voxels.',subject);

    voxelVolume_mL = prod(spacing)/1000;

    fileAuditRow = table( ...
        subject,string(petPath),string(maskPath), ...
        size(PET_kBq_mL,1),size(PET_kBq_mL,2),size(PET_kBq_mL,3), ...
        spacing(1),spacing(2),spacing(3), ...
        'VariableNames',{ ...
        'Subject','PET_Path','Mask_Path', ...
        'Matrix_X','Matrix_Y','Matrix_Z', ...
        'Spacing_X_mm','Spacing_Y_mm','Spacing_Z_mm'});

    SubjectFileAudit = [SubjectFileAudit; fileAuditRow]; %#ok<AGROW>

    %% --------------------------------------------------------------------
    % 5B. Expected activity truth
    % ---------------------------------------------------------------------
    if subject <= 16
        daysSinceAssay = 5;
    else
        daysSinceAssay = 6;
    end

    decayFactor = 2^(-daysSinceAssay/271);

    ExpectedHot = 64.75*decayFactor;
    ExpectedBG = 16.28*decayFactor;
    TrueTBR = 4.00;

    %% --------------------------------------------------------------------
    % 5C. Clean subject quantification
    % ---------------------------------------------------------------------
    [cleanHot,cleanBG,cleanPct] = quantifyPET( ...
        PET_kBq_mL,M,voxelVolume_mL, ...
        ExpectedHot,ExpectedBG,TrueTBR);

    cleanHot.Subject = repmat(subject,height(cleanHot),1);
    cleanHot.DaysSinceAssay = repmat(daysSinceAssay,height(cleanHot),1);

    cleanBG.Subject = subject;
    cleanBG.DaysSinceAssay = daysSinceAssay;

    cleanPct.Subject = repmat(subject,height(cleanPct),1);
    cleanPct.DaysSinceAssay = repmat(daysSinceAssay,height(cleanPct),1);

    CleanQuant = [CleanQuant; cleanHot]; %#ok<AGROW>
    CleanBackground = [CleanBackground; cleanBG]; %#ok<AGROW>
    CleanPct = [CleanPct; cleanPct]; %#ok<AGROW>

    cleanBGmean = cleanBG.BackgroundMean_kBq_mL;
    cleanBGsd = cleanBG.BackgroundSD_kBq_mL;
    cleanBGCOV = cleanBG.BackgroundCOV_percent;

    assert(all(targetCOV_percent > cleanBGCOV), ...
        ['Subject %02d clean background COV is %.4f%%, which is not below ' ...
        'all requested targets [15 20 25]%%.'],subject,cleanBGCOV);

    %% --------------------------------------------------------------------
    % 5D. Subject-specific target/added noise SD
    % ---------------------------------------------------------------------
    targetSD_kBq_mL = ...
        cleanBGmean .* targetCOV_percent / 100;

    addedSD_kBq_mL = sqrt( ...
        max(0,targetSD_kBq_mL.^2 - cleanBGsd.^2));

    fprintf('Clean BG mean             : %.6f kBq/mL\n',cleanBGmean);
    fprintf('Clean BG RMS SD           : %.6f kBq/mL\n',cleanBGsd);
    fprintf('Clean BG COV              : %.4f %%\n',cleanBGCOV);
    fprintf('Added SD M/H/VH           : %.6f / %.6f / %.6f kBq/mL\n', ...
        addedSD_kBq_mL(1),addedSD_kBq_mL(2),addedSD_kBq_mL(3));

    %% --------------------------------------------------------------------
    % 5E. Create subject output folders
    % ---------------------------------------------------------------------
    subjectOut = fullfile(batchRoot,sprintf('Subject_%02d',subject));

    if ~isfolder(subjectOut), mkdir(subjectOut); end

    for s = 1:numel(severityNames)

        outDir = fullfile(subjectOut,char(severityNames(s)));

        if ~isfolder(outDir)
            mkdir(outDir);
        end
    end

    %% --------------------------------------------------------------------
    % 5F. Ten paired random realizations
    % ---------------------------------------------------------------------
    for r = 1:nRealizations

        seed = seedFor(subject,r);

        rng(seed,'twister');

        % Paired spatial noise field used at all three severities.
        Z = randn(size(PET_kBq_mL));

        % Make the finite whole-image realization exactly zero mean.
        Z = Z - mean(Z(:));

        zSD = std(Z(:),0);
        assert(zSD>0,'Subject %02d R%02d generated zero-variance noise.',subject,r);

        Z = Z/zSD;

        for s = 1:numel(severityNames)

            severity = severityNames(s);
            requestedCOV = targetCOV_percent(s);
            requestedTargetSD = targetSD_kBq_mL(s);
            requestedAddedSD = addedSD_kBq_mL(s);

            %% ---------------------------------------------------------
            % Add zero-mean Gaussian noise
            % ----------------------------------------------------------
            addedNoise = requestedAddedSD * Z;
            noisyPET = PET_kBq_mL + addedNoise;

            % Explicitly no clipping.
            originalNegativeVoxelCount = nnz(PET_kBq_mL<0);
            noisyNegativeVoxelCount = nnz(noisyPET<0);
            noisyNegativeVoxelFraction_percent = ...
                100*noisyNegativeVoxelCount/numel(noisyPET);

            %% ---------------------------------------------------------
            % Save noisy PET
            % ----------------------------------------------------------
            outDir = fullfile(subjectOut,char(severity));

            outBase = fullfile(outDir, ...
                sprintf('Subject_%02d_Noise_%s_R%02d_PET', ...
                subject,char(severity),r));

            outGz = [outBase '.nii.gz'];

            if isfile(outGz)
                error('Refusing to overwrite existing noisy PET:\n%s',outGz);
            end

            outInfo = pInfo;
            outInfo.Datatype = 'single';
            outInfo.BitsPerPixel = 32;

            if isfield(outInfo,'MultiplicativeScaling')
                outInfo.MultiplicativeScaling = 1;
            end

            if isfield(outInfo,'AdditiveOffset')
                outInfo.AdditiveOffset = 0;
            end

            noisyPET_Bq_mL = single(noisyPET*1000);

            niftiwrite(noisyPET_Bq_mL,outBase,outInfo,'Compressed',true);

            assert(isfile(outGz), ...
                'Subject %02d failed to save noisy PET:\n%s',subject,outGz);

            %% ---------------------------------------------------------
            % Quantify with unchanged mask
            % ----------------------------------------------------------
            [H,BG,Pct] = quantifyPET( ...
                noisyPET,M,voxelVolume_mL, ...
                ExpectedHot,ExpectedBG,TrueTBR);

            %% ---------------------------------------------------------
            % Quantitative metadata + deltas
            % ----------------------------------------------------------
            H.Subject = repmat(subject,height(H),1);
            H.Severity = repmat(severity,height(H),1);
            H.TargetBackgroundCOV_percent = ...
                repmat(requestedCOV,height(H),1);
            H.Realization = repmat(r,height(H),1);
            H.Seed = repmat(seed,height(H),1);
            H.DaysSinceAssay = repmat(daysSinceAssay,height(H),1);

            H.TheoreticalTargetBackgroundSD_kBq_mL = ...
                repmat(requestedTargetSD,height(H),1);

            H.AddedNoiseSD_kBq_mL = ...
                repmat(requestedAddedSD,height(H),1);

            H.AchievedBackgroundCOV_percent = ...
                repmat(BG.BackgroundCOV_percent,height(H),1);

            H = addCleanDeltas(H,cleanHot);

            AllQuant = [AllQuant; H]; %#ok<AGROW>

            %% ---------------------------------------------------------
            % Background metadata + deltas
            % ----------------------------------------------------------
            BG.Subject = subject;
            BG.Severity = severity;
            BG.TargetBackgroundCOV_percent = requestedCOV;
            BG.Realization = r;
            BG.Seed = seed;
            BG.DaysSinceAssay = daysSinceAssay;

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

            %% ---------------------------------------------------------
            % Noise QC
            % ----------------------------------------------------------
            bg7 = M==7;
            bg8 = M==8;

            addedBG7 = addedNoise(bg7);
            addedBG8 = addedNoise(bg8);

            noiseBG7Mean = mean(addedBG7);
            noiseBG8Mean = mean(addedBG8);

            noiseBG7SD = std(addedBG7,0);
            noiseBG8SD = std(addedBG8,0);

            noiseBGRMSsd = sqrt((noiseBG7SD^2+noiseBG8SD^2)/2);

            qcRow = table( ...
                subject,severity,requestedCOV,r,seed, ...
                cleanBGmean,cleanBGsd,cleanBGCOV, ...
                requestedTargetSD,requestedAddedSD, ...
                mean(addedNoise(:)),std(addedNoise(:),0), ...
                noiseBG7Mean,noiseBG8Mean, ...
                noiseBG7SD,noiseBG8SD,noiseBGRMSsd, ...
                BG.BackgroundMean_kBq_mL, ...
                BG.BackgroundSD_kBq_mL, ...
                BG.BackgroundCOV_percent, ...
                BG.BackgroundCOV_percent-requestedCOV, ...
                originalNegativeVoxelCount,noisyNegativeVoxelCount, ...
                noisyNegativeVoxelFraction_percent, ...
                string(outGz), ...
                'VariableNames',{ ...
                'Subject','Severity','TargetBackgroundCOV_percent', ...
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
                'COV_Error_percentagePoints', ...
                'OriginalNegativeVoxelCount', ...
                'NoisyNegativeVoxelCount', ...
                'NoisyNegativeVoxelFraction_percent', ...
                'NoisyPET_Path'});

            AllQC = [AllQC; qcRow]; %#ok<AGROW>

            %% ---------------------------------------------------------
            % Percentiles
            % ----------------------------------------------------------
            Pct.Subject = repmat(subject,height(Pct),1);
            Pct.Severity = repmat(severity,height(Pct),1);
            Pct.TargetBackgroundCOV_percent = ...
                repmat(requestedCOV,height(Pct),1);
            Pct.Realization = repmat(r,height(Pct),1);
            Pct.Seed = repmat(seed,height(Pct),1);
            Pct.DaysSinceAssay = repmat(daysSinceAssay,height(Pct),1);

            AllPct = [AllPct; Pct]; %#ok<AGROW>
        end
    end

    fprintf('Subject %02d COMPLETE | %.2f min\n', ...
        subject,toc(subjectTimer)/60);
end

%% ========================================================================
% 6. Full-batch integrity checks
% =========================================================================
expectedNoisyPET = 20*3*10;          % 600
expectedCleanQuantRows = 20*6;       % 120
expectedPertQuantRows = 20*3*10*6;  % 3600
expectedCleanBGRows = 20;            % 20
expectedPertBGRows = 20*3*10;        % 600
expectedQCRows = 20*3*10;            % 600
expectedCleanPctRows = 20*8;         % 160
expectedPertPctRows = 20*3*10*8;     % 4800

assert(height(CleanQuant)==expectedCleanQuantRows, ...
    'Clean quantitative row-count mismatch.');

assert(height(AllQuant)==expectedPertQuantRows, ...
    'Perturbed quantitative row-count mismatch.');

assert(height(CleanBackground)==expectedCleanBGRows, ...
    'Clean background row-count mismatch.');

assert(height(AllBackground)==expectedPertBGRows, ...
    'Perturbed background row-count mismatch.');

assert(height(AllQC)==expectedQCRows, ...
    'QC row-count mismatch.');

assert(height(CleanPct)==expectedCleanPctRows, ...
    'Clean percentile row-count mismatch.');

assert(height(AllPct)==expectedPertPctRows, ...
    'Perturbed percentile row-count mismatch.');

savedNoisyPET = dir(fullfile(batchRoot,'Subject_*','**','*.nii.gz'));

assert(numel(savedNoisyPET)==expectedNoisyPET, ...
    'Expected %d noisy PET files, found %d.', ...
    expectedNoisyPET,numel(savedNoisyPET));

% Verify 20 subjects x 3 severities x 10 realizations.
for subject = subjects
    for s = 1:numel(severityNames)
        n = nnz( ...
            AllQC.Subject==subject & ...
            AllQC.Severity==severityNames(s));

        assert(n==10, ...
            'Subject %02d %s has %d QC rows; expected 10.', ...
            subject,severityNames(s),n);
    end
end

% Whole-image finite noise field should be zero mean to machine precision.
assert(max(abs(AllQC.WholeImageAddedNoiseMean_kBq_mL)) < 1e-10, ...
    'At least one noise realization does not have near-zero whole-image mean.');

% Every requested target must remain above clean subject COV.
for subject = subjects
    c = CleanBackground.BackgroundCOV_percent( ...
        CleanBackground.Subject==subject);

    assert(all(targetCOV_percent > c), ...
        'Subject %02d has clean COV at/above a requested target.',subject);
end

%% ========================================================================
% 7. Severity summary
% =========================================================================
SeveritySummary = table();

for s = 1:numel(severityNames)

    severity = severityNames(s);

    idx = AllBackground.Severity==severity;

    achieved = AllBackground.BackgroundCOV_percent(idx);
    bgMeanDelta = AllBackground.Delta_BackgroundMean_percent(idx);
    bgSDDelta = AllBackground.Delta_BackgroundSD_percent(idx);

    row = table( ...
        severity,targetCOV_percent(s), ...
        mean(achieved),std(achieved,0),min(achieved),max(achieved), ...
        mean(bgMeanDelta),mean(abs(bgMeanDelta)), ...
        mean(bgSDDelta), ...
        'VariableNames',{ ...
        'Severity','TargetBackgroundCOV_percent', ...
        'MeanAchievedCOV_percent','SDAchievedCOV_percent', ...
        'MinAchievedCOV_percent','MaxAchievedCOV_percent', ...
        'MeanBackgroundMeanChange_percent', ...
        'MeanAbsoluteBackgroundMeanChange_percent', ...
        'MeanBackgroundSDChange_percent'});

    SeveritySummary = [SeveritySummary; row]; %#ok<AGROW>
end

%% ========================================================================
% 8. Save combined result workbooks
% =========================================================================
quantXlsx = fullfile( ...
    resultsRoot,'Noise_AllSubjects_Quantitative_Metrics.xlsx');

backgroundXlsx = fullfile( ...
    resultsRoot,'Noise_AllSubjects_Background_Metrics.xlsx');

qcXlsx = fullfile( ...
    resultsRoot,'Noise_AllSubjects_QC_Metrics.xlsx');

pctXlsx = fullfile( ...
    resultsRoot,'Noise_AllSubjects_Percentiles_P0_P100.xlsx');

writetable(CleanQuant,quantXlsx,'Sheet','Clean_Baseline');
writetable(AllQuant,quantXlsx,'Sheet','All_Perturbed');

writetable(CleanBackground,backgroundXlsx,'Sheet','Clean_Baseline');
writetable(AllBackground,backgroundXlsx,'Sheet','All_Perturbed');
writetable(SeveritySummary,backgroundXlsx,'Sheet','Severity_Summary');

writetable(AllQC,qcXlsx,'Sheet','Noise_QC');
writetable(SubjectFileAudit,qcXlsx,'Sheet','Subject_File_Audit');

writetable(CleanPct,pctXlsx,'Sheet','Clean_Baseline');
writetable(AllPct,pctXlsx,'Sheet','All_Perturbed');

%% ========================================================================
% 9. Final completion summary
% =========================================================================
elapsed = toc(batchTimer);

fprintf('\n============================================================\n');
fprintf(' FULL BACKGROUND-NOISE BATCH COMPLETE\n');
fprintf('============================================================\n');
fprintf('Subjects completed           : 20 / 20\n');
fprintf('Noisy PET images             : %d\n',numel(savedNoisyPET));
fprintf('Moderate                     : 200 images\n');
fprintf('High                         : 200 images\n');
fprintf('Very High                    : 200 images\n');
fprintf('Perturbed quantitative rows  : %d\n',height(AllQuant));
fprintf('Perturbed background rows    : %d\n',height(AllBackground));
fprintf('QC rows                      : %d\n',height(AllQC));
fprintf('Perturbed percentile rows    : %d\n',height(AllPct));
fprintf('ROI masks modified           : NO\n');
fprintf('PET resampled                : NO\n');
fprintf('Negative values clipped      : NO\n');
fprintf('Denoising performed          : NO\n');
fprintf('\nResults folder:\n%s\n',resultsRoot);
fprintf('\nSaved MATLAB script:\n%s\n',savedScriptPath);
fprintf('\nTotal runtime: %.2f minutes\n',elapsed/60);
fprintf('============================================================\n');

disp(SeveritySummary);

end


%% =========================================================================
% Find subject native PET and PET-space label mask
% =========================================================================
function [petPath,maskPath] = findSubjectFiles(subjectFolder,subject)

%% Native PET
exactPET = { ...
    fullfile(subjectFolder,sprintf('Subject_%d_PET.nii.gz',subject)), ...
    fullfile(subjectFolder,sprintf('Subject_%02d_PET.nii.gz',subject)), ...
    fullfile(subjectFolder,sprintf('Subject_%d_PET.nii',subject)), ...
    fullfile(subjectFolder,sprintf('Subject_%02d_PET.nii',subject))};

petPath = '';

for k = 1:numel(exactPET)
    if isfile(exactPET{k})
        petPath = exactPET{k};
        break;
    end
end

if isempty(petPath)

    files = [ ...
        dir(fullfile(subjectFolder,'*.nii.gz')); ...
        dir(fullfile(subjectFolder,'*.nii'))];

    candidate = {};

    for k = 1:numel(files)

        nm = lower(files(k).name);

        if contains(nm,'pet') && ...
                ~contains(nm,'mask') && ...
                ~contains(nm,'roi') && ...
                ~contains(nm,'ct') && ...
                ~contains(nm,'resampled')

            candidate{end+1} = fullfile(files(k).folder,files(k).name); %#ok<AGROW>
        end
    end

    assert(numel(candidate)==1, ...
        ['Subject %02d native PET could not be uniquely identified in:\n%s\n' ...
        'Candidate count = %d'], ...
        subject,subjectFolder,numel(candidate));

    petPath = candidate{1};
end

%% PET-space ROI mask
preferredMaskNames = { ...
    sprintf('Subject_%d_ReferenceMask_On_PET.nii.gz',subject), ...
    sprintf('Subject_%02d_ReferenceMask_On_PET.nii.gz',subject), ...
    sprintf('Subject_%d_Corrected_NativeCT_Mask_On_NativePET.nii.gz',subject), ...
    sprintf('Subject_%02d_Corrected_NativeCT_Mask_On_NativePET.nii.gz',subject), ...
    sprintf('Subject_%d_NativeCT_Mask_On_NativePET.nii.gz',subject), ...
    sprintf('Subject_%02d_NativeCT_Mask_On_NativePET.nii.gz',subject), ...
    sprintf('Subject_%d_Mask_On_PET.nii.gz',subject), ...
    sprintf('Subject_%02d_Mask_On_PET.nii.gz',subject), ...
    sprintf('Subject_%d_ReferenceMask_On_PET.nii',subject), ...
    sprintf('Subject_%02d_ReferenceMask_On_PET.nii',subject)};

maskPath = '';

for k = 1:numel(preferredMaskNames)

    testPath = fullfile(subjectFolder,preferredMaskNames{k});

    if isfile(testPath)

        if isValidLabelMask(testPath,petPath)
            maskPath = testPath;
            break;
        end
    end
end

% Fallback: scan mask/ROI-like NIfTI files and validate labels.
if isempty(maskPath)

    files = [ ...
        dir(fullfile(subjectFolder,'*.nii.gz')); ...
        dir(fullfile(subjectFolder,'*.nii'))];

    validMasks = {};

    for k = 1:numel(files)

        nm = lower(files(k).name);

        if contains(nm,'mask') || contains(nm,'roi')

            testPath = fullfile(files(k).folder,files(k).name);

            if isValidLabelMask(testPath,petPath)
                validMasks{end+1} = testPath; %#ok<AGROW>
            end
        end
    end

    assert(numel(validMasks)==1, ...
        ['Subject %02d PET-space mask could not be uniquely identified in:\n%s\n' ...
        'Valid mask count = %d'], ...
        subject,subjectFolder,numel(validMasks));

    maskPath = validMasks{1};
end

end


%% =========================================================================
% Validate a candidate label mask
% =========================================================================
function tf = isValidLabelMask(maskPath,petPath)

tf = false;

try
    pInfo = niftiinfo(petPath);
    mInfo = niftiinfo(maskPath);

    P = squeeze(niftiread(pInfo));
    M = squeeze(niftiread(mInfo));

    if ~isequal(size(P),size(M))
        return;
    end

    vals = double(unique(M(:)))';

    if ~all(isfinite(vals))
        return;
    end

    if any(abs(vals-round(vals))>1e-8)
        return;
    end

    if ~all(ismember(vals,0:8))
        return;
    end

    if ~all(ismember(0:8,vals))
        return;
    end

    tf = true;

catch
    tf = false;
end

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

%% Background: equal-weight RMS combination of predefined BG ROI SDs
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

%% Hot-sphere metrics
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

H.CRCmean_percent = 100*(H.TBRmean-1)/(TrueTBR-1);
H.CRCmax_percent = 100*(H.TBRmax-1)/(TrueTBR-1);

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
% Add change from clean subject metrics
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

