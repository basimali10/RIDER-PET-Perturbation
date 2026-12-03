function S17_Registration_Perturbation_Batch()
% S17_Registration_Perturbation_Batch
%
% FINAL LOCKED REGISTRATION-PERTURBATION BATCH
% ============================================
% Subjects: 20
% Realizations per severity per subject: 10
% Severity levels:
%   Moderate : +/-2 mm translation/axis, +/-1 degree rotation/axis
%   High     : +/-4 mm translation/axis, +/-2 degrees rotation/axis
%   Very_High: +/-6 mm translation/axis, +/-3 degrees rotation/axis
%
% Paired design:
%   For each subject and realization, one base random rigid perturbation is
%   generated. High = 2x Moderate and Very_High = 3x Moderate.
%
% Reproducible seeds:
%   Subject 1  -> 1001:1010  (matches the pilot seed pattern)
%   Subject 2  -> 2001:2010
%   ...
%   Subject 20 -> 20001:20010
%
% LOCKED RULES
% ------------
% - Native PET is NEVER resampled or modified.
% - Only the PET-space ROI label mask is perturbed.
% - Label interpolation is nearest-neighbor.
% - Clean source files are never overwritten.
% - 600 perturbed masks total = 20 x 3 x 10.
%
% OUTPUT STRUCTURE
% ----------------
% I:\1.Rider Project\Registration_Perturbation_Batch\
%   Subject_01\
%       Moderate\
%       High\
%       Very_High\
%   ...
%   Subject_20\
%       Moderate\
%       High\
%       Very_High\
%   Results\
%       Registration_AllSubjects_Quantitative_Metrics.xlsx
%       Registration_AllSubjects_Background_Metrics.xlsx
%       Registration_AllSubjects_QC_Metrics.xlsx
%
% The script also saves a copy of itself in the batch root.
%
% IMPORTANT
% ---------
% This script performs conventional PET quantitative metrics + background +
% spatial QC only. It does not add other perturbation branches or radiomics.

clc;
close all;

batchTimer = tic;

%% ========================================================================
% 1. Project paths
% =========================================================================
projectRoot = 'I:\1.Rider Project';
rawRoot = fullfile(projectRoot,'Raw data');

batchRoot = fullfile(projectRoot,'Registration_Perturbation_Batch');
resultsRoot = fullfile(batchRoot,'Results');

quantXlsx = fullfile(resultsRoot, ...
    'Registration_AllSubjects_Quantitative_Metrics.xlsx');

bgXlsx = fullfile(resultsRoot, ...
    'Registration_AllSubjects_Background_Metrics.xlsx');

qcXlsx = fullfile(resultsRoot, ...
    'Registration_AllSubjects_QC_Metrics.xlsx');

%% ========================================================================
% 2. Locked batch design
% =========================================================================
subjects = 1:20;
nSubjects = numel(subjects);
nRealizations = 10;

severityNames = ["Moderate","High","Very_High"];
severityMultiplier = [1 2 3];

baseTranslationLimit_mm = 2.0;
baseRotationLimit_deg   = 1.0;

translationLimits_mm = ...
    baseTranslationLimit_mm .* severityMultiplier;   % [2 4 6]

rotationLimits_deg = ...
    baseRotationLimit_deg .* severityMultiplier;     % [1 2 3]

expectedMasks = nSubjects*nRealizations*numel(severityNames);

%% ========================================================================
% 3. FULL READ-ONLY PREFLIGHT BEFORE CREATING BATCH OUTPUTS
% =========================================================================
fprintf('\n============================================================\n');
fprintf(' RIDER REGISTRATION PERTURBATION BATCH â€” PREFLIGHT\n');
fprintf('============================================================\n');
fprintf('Subjects                 : %d\n',nSubjects);
fprintf('Realizations / severity  : %d\n',nRealizations);
fprintf('Severity levels          : %d\n',numel(severityNames));
fprintf('Expected perturbed masks : %d\n',expectedMasks);
fprintf('Native PET resampling    : NONE\n');
fprintf('============================================================\n\n');

petPaths = strings(nSubjects,1);
maskPaths = strings(nSubjects,1);

for idx = 1:nSubjects

    subjectNumber = subjects(idx);

    [petPath,maskPath] = resolveSubjectFiles(rawRoot,subjectNumber);

    petPaths(idx) = string(petPath);
    maskPaths(idx) = string(maskPath);

    pInfo = niftiinfo(petPath);
    mInfo = niftiinfo(maskPath);

    pSize = double(pInfo.ImageSize(1:3));
    mSize = double(mInfo.ImageSize(1:3));

    pSpacing = double(pInfo.PixelDimensions(1:3));
    mSpacing = double(mInfo.PixelDimensions(1:3));

    assert(isequal(pSize,mSize), ...
        'Subject %d PET/mask matrix mismatch.',subjectNumber);

    assert(all(abs(pSpacing-mSpacing)<1e-9), ...
        'Subject %d PET/mask spacing mismatch.',subjectNumber);

    M = uint8(squeeze(niftiread(mInfo)));

    assert(ndims(M)==3, ...
        'Subject %d mask is not 3-D.',subjectNumber);

    labels = double(unique(M(:)))';

    assert(all(ismember(0:8,labels)), ...
        'Subject %d does not contain labels 0-8.',subjectNumber);

    fprintf('Subject %02d PASS\n',subjectNumber);
    fprintf('  PET : %s\n',petPath);
    fprintf('  Mask: %s\n',maskPath);
    fprintf('  Matrix : %d x %d x %d\n', ...
        pSize(1),pSize(2),pSize(3));
    fprintf('  Spacing: %.6f x %.6f x %.6f mm\n\n', ...
        pSpacing(1),pSpacing(2),pSpacing(3));
end

fprintf('============================================================\n');
fprintf(' PREFLIGHT PASSED: %d / %d SUBJECTS\n',nSubjects,nSubjects);
fprintf(' NO SOURCE FILES MODIFIED\n');
fprintf('============================================================\n\n');

%% ========================================================================
% 4. Refuse to mix with an existing completed/partial batch
% =========================================================================
if isfile(quantXlsx) || isfile(bgXlsx) || isfile(qcXlsx)
    error(['One or more final batch result workbooks already exist.\n' ...
        'Move/delete the previous batch outputs deliberately before rerunning.\n' ...
        'No files were overwritten.']);
end

% If any previously generated batch masks exist, stop rather than mix runs.
if isfolder(batchRoot)
    oldMasks = dir(fullfile(batchRoot,'Subject_*','*','*.nii.gz'));
    if ~isempty(oldMasks)
        error(['Existing registration batch masks were found under:\n%s\n' ...
            'Move/delete the previous batch deliberately before rerunning.\n' ...
            'No files were overwritten.'],batchRoot);
    end
end

%% ========================================================================
% 5. Create locked output folder structure
% =========================================================================
if ~isfolder(batchRoot), mkdir(batchRoot); end
if ~isfolder(resultsRoot), mkdir(resultsRoot); end

for subjectNumber = subjects

    subjectOut = fullfile(batchRoot,sprintf('Subject_%02d',subjectNumber));

    if ~isfolder(subjectOut), mkdir(subjectOut); end

    for s = 1:numel(severityNames)

        severityOut = fullfile(subjectOut,char(severityNames(s)));

        if ~isfolder(severityOut)
            mkdir(severityOut);
        end
    end
end

% Preserve exact script used for this batch.
sourceScriptPath = [mfilename('fullpath') '.m'];
savedScriptPath = fullfile( ...
    batchRoot,'17_Registration_Perturbation_Batch.m');

if isfile(sourceScriptPath)
    if ~strcmpi(sourceScriptPath,savedScriptPath)
        copyfile(sourceScriptPath,savedScriptPath,'f');
    end
end

%% ========================================================================
% 6. Initialize combined all-subject result tables
% =========================================================================
AllQuant = table();
CleanQuant = table();

AllBackground = table();
CleanBackground = table();

AllLabelQC = table();
AllWholeMaskQC = table();

%% ========================================================================
% 7. Process all 20 subjects
% =========================================================================
for idx = 1:nSubjects

    subjectNumber = subjects(idx);

    fprintf('\n############################################################\n');
    fprintf(' SUBJECT %02d / %02d\n',subjectNumber,nSubjects);
    fprintf('############################################################\n');

    petPath = char(petPaths(idx));
    maskPath = char(maskPaths(idx));

    pInfo = niftiinfo(petPath);
    mInfo = niftiinfo(maskPath);

    PET = double(squeeze(niftiread(pInfo))) / 1000; % Bq/mL -> kBq/mL
    M0  = uint8(squeeze(niftiread(mInfo)));

    spacing = double(pInfo.PixelDimensions(1:3));
    voxelVolume_mL = prod(spacing)/1000;

    assert(isequal(size(PET),size(M0)), ...
        'Subject %d PET/mask matrix mismatch during batch.',subjectNumber);

    assert(all(isfinite(PET(:))), ...
        'Subject %d PET contains non-finite voxels.',subjectNumber);

    %% Subject-specific decay convention from locked baseline
    if subjectNumber <= 16
        daysSinceAssay = 5;
    else
        daysSinceAssay = 6;
    end

    decayFactor = 2^(-daysSinceAssay/271);

    ExpectedHot = 64.75*decayFactor;
    ExpectedBG  = 16.28*decayFactor;
    TrueTBR = 4.00;

    %% Clean baseline metrics for subject
    [Hclean,Bclean] = quantifyPET( ...
        PET,M0,voxelVolume_mL,ExpectedHot,ExpectedBG,TrueTBR);

    Hclean.Subject = repmat(subjectNumber,height(Hclean),1);
    Hclean.DaysSinceAssay = repmat(daysSinceAssay,height(Hclean),1);
    Hclean.DecayFactor = repmat(decayFactor,height(Hclean),1);
    Hclean.ExpectedHot_kBq_mL = repmat(ExpectedHot,height(Hclean),1);
    Hclean.ExpectedBackground_kBq_mL = repmat(ExpectedBG,height(Hclean),1);

    CleanQuant = [CleanQuant; Hclean]; %#ok<AGROW>

    Bclean.Subject = subjectNumber;
    Bclean.DaysSinceAssay = daysSinceAssay;
    Bclean.DecayFactor = decayFactor;
    Bclean.ExpectedHot_kBq_mL = ExpectedHot;
    Bclean.ExpectedBackground_kBq_mL = ExpectedBG;

    CleanBackground = [CleanBackground; Bclean]; %#ok<AGROW>

    %% Rotation pivot = centroid of all clean labeled ROI voxels
    [r0,c0,z0] = ind2sub(size(M0),find(M0>0));

    pivot = [mean(r0) mean(c0) mean(z0)];

    %% Ten paired realizations per subject
    for r = 1:nRealizations

        % Subject-specific reproducible seed.
        seed = subjectNumber*1000 + r;

        rng(seed,'twister');

        % Draw one base perturbation vector.
        baseT = (2*rand(1,3)-1)*baseTranslationLimit_mm;
        baseA = (2*rand(1,3)-1)*baseRotationLimit_deg;

        fprintf('Subject %02d | R%02d | seed %d\n', ...
            subjectNumber,r,seed);

        %% Apply exact 1x / 2x / 3x severity scaling
        for s = 1:numel(severityNames)

            severity = severityNames(s);
            mult = severityMultiplier(s);

            t = mult*baseT;
            a = mult*baseA;

            tMagnitude = norm(t);
            aMagnitude = norm(a);

            fprintf('  %-9s T[%+.2f %+.2f %+.2f] mm | ', ...
                char(severity),t(1),t(2),t(3));
            fprintf('R[%+.2f %+.2f %+.2f] deg\n', ...
                a(1),a(2),a(3));

            %% -------------------------------------------------------------
            % Perturb PET-space mask only
            % --------------------------------------------------------------
            Mp = rigidMaskNearest(M0,spacing,t,a,pivot);

            labelsNow = double(unique(Mp(:)))';

            assert(all(ismember(1:8,labelsNow)), ...
                ['Subject %d, %s, realization %d lost one or more ' ...
                'labels 1-8.'],subjectNumber,char(severity),r);

            %% -------------------------------------------------------------
            % Save perturbed mask in subject/severity folder
            % --------------------------------------------------------------
            severityOut = fullfile( ...
                batchRoot, ...
                sprintf('Subject_%02d',subjectNumber), ...
                char(severity));

            outBase = fullfile( ...
                severityOut, ...
                sprintf('Subject_%02d_RegPerturb_%s_R%02d_Mask', ...
                subjectNumber,char(severity),r));

            outGz = [outBase '.nii.gz'];

            if isfile(outGz)
                error('Refusing to overwrite existing mask:\n%s',outGz);
            end

            outInfo = mInfo;
            outInfo.Datatype = 'uint8';
            outInfo.BitsPerPixel = 8;

            niftiwrite(uint8(Mp),outBase,outInfo,'Compressed',true);

            assert(isfile(outGz), ...
                'Failed to save perturbed mask:\n%s',outGz);

            %% -------------------------------------------------------------
            % Label-wise QC
            % --------------------------------------------------------------
            Q = maskQC(M0,Mp,spacing,voxelVolume_mL);

            Q.Subject = repmat(subjectNumber,height(Q),1);
            Q.Severity = repmat(severity,height(Q),1);
            Q.SeverityMultiplier = repmat(mult,height(Q),1);
            Q.Realization = repmat(r,height(Q),1);
            Q.Seed = repmat(seed,height(Q),1);

            Q.TranslationLimit_mm = ...
                repmat(translationLimits_mm(s),height(Q),1);

            Q.RotationLimit_deg = ...
                repmat(rotationLimits_deg(s),height(Q),1);

            Q.TranslationX_mm = repmat(t(1),height(Q),1);
            Q.TranslationY_mm = repmat(t(2),height(Q),1);
            Q.TranslationZ_mm = repmat(t(3),height(Q),1);
            Q.TranslationMagnitude_mm = repmat(tMagnitude,height(Q),1);

            Q.RotationX_deg = repmat(a(1),height(Q),1);
            Q.RotationY_deg = repmat(a(2),height(Q),1);
            Q.RotationZ_deg = repmat(a(3),height(Q),1);
            Q.RotationVectorMagnitude_deg = ...
                repmat(aMagnitude,height(Q),1);

            AllLabelQC = [AllLabelQC; Q]; %#ok<AGROW>

            %% -------------------------------------------------------------
            % Whole-mask QC
            % --------------------------------------------------------------
            cleanWhole = M0>0;
            pertWhole  = Mp>0;

            intersectionCount = nnz(cleanWhole & pertWhole);
            unionCount = nnz(cleanWhole | pertWhole);

            wholeDice = ...
                2*intersectionCount/(nnz(cleanWhole)+nnz(pertWhole));

            wholeJaccard = intersectionCount/unionCount;

            cleanCentroid = centroidIdx(cleanWhole);
            pertCentroid  = centroidIdx(pertWhole);

            wholeCentroidDisplacement_mm = ...
                centroidMM(cleanCentroid,pertCentroid,spacing);

            wholeCleanVoxels = nnz(cleanWhole);
            wholePertVoxels = nnz(pertWhole);

            wholeVolumeChange_percent = ...
                100*(wholePertVoxels-wholeCleanVoxels)/wholeCleanVoxels;

            wholeRow = table( ...
                subjectNumber,severity,mult,r,seed, ...
                translationLimits_mm(s),rotationLimits_deg(s), ...
                t(1),t(2),t(3),tMagnitude, ...
                a(1),a(2),a(3),aMagnitude, ...
                wholeCleanVoxels,wholePertVoxels, ...
                wholeVolumeChange_percent, ...
                wholeDice,wholeJaccard, ...
                wholeCentroidDisplacement_mm, ...
                'VariableNames',{ ...
                'Subject','Severity','SeverityMultiplier', ...
                'Realization','Seed', ...
                'TranslationLimit_mm','RotationLimit_deg', ...
                'TranslationX_mm','TranslationY_mm','TranslationZ_mm', ...
                'TranslationMagnitude_mm', ...
                'RotationX_deg','RotationY_deg','RotationZ_deg', ...
                'RotationVectorMagnitude_deg', ...
                'CleanWholeMaskVoxelCount', ...
                'PerturbedWholeMaskVoxelCount', ...
                'WholeMaskVolumeChange_percent', ...
                'WholeMaskDice','WholeMaskJaccard', ...
                'WholeMaskCentroidDisplacement_mm'});

            AllWholeMaskQC = [AllWholeMaskQC; wholeRow]; %#ok<AGROW>

            %% -------------------------------------------------------------
            % Conventional PET quantitative metrics
            % --------------------------------------------------------------
            [H,B] = quantifyPET( ...
                PET,Mp,voxelVolume_mL,ExpectedHot,ExpectedBG,TrueTBR);

            H.Subject = repmat(subjectNumber,height(H),1);
            H.Severity = repmat(severity,height(H),1);
            H.SeverityMultiplier = repmat(mult,height(H),1);
            H.Realization = repmat(r,height(H),1);
            H.Seed = repmat(seed,height(H),1);

            H.TranslationLimit_mm = ...
                repmat(translationLimits_mm(s),height(H),1);

            H.RotationLimit_deg = ...
                repmat(rotationLimits_deg(s),height(H),1);

            H.TranslationX_mm = repmat(t(1),height(H),1);
            H.TranslationY_mm = repmat(t(2),height(H),1);
            H.TranslationZ_mm = repmat(t(3),height(H),1);
            H.TranslationMagnitude_mm = repmat(tMagnitude,height(H),1);

            H.RotationX_deg = repmat(a(1),height(H),1);
            H.RotationY_deg = repmat(a(2),height(H),1);
            H.RotationZ_deg = repmat(a(3),height(H),1);
            H.RotationVectorMagnitude_deg = ...
                repmat(aMagnitude,height(H),1);

            H.DaysSinceAssay = repmat(daysSinceAssay,height(H),1);
            H.DecayFactor = repmat(decayFactor,height(H),1);
            H.ExpectedHot_kBq_mL = repmat(ExpectedHot,height(H),1);
            H.ExpectedBackground_kBq_mL = repmat(ExpectedBG,height(H),1);

            % Change from each subject's own clean baseline.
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
                ci = Hclean.Label==L;

                H.Delta_MeanActivity_percent(hi) = ...
                    pctChange( ...
                    H.Mean_kBq_mL(hi), ...
                    Hclean.Mean_kBq_mL(ci));

                H.Delta_MaxActivity_percent(hi) = ...
                    pctChange( ...
                    H.Maximum_kBq_mL(hi), ...
                    Hclean.Maximum_kBq_mL(ci));

                H.Delta_TBRmean_percent(hi) = ...
                    pctChange(H.TBRmean(hi),Hclean.TBRmean(ci));

                H.Delta_TBRmax_percent(hi) = ...
                    pctChange(H.TBRmax(hi),Hclean.TBRmax(ci));

                H.Delta_RCmean_percent(hi) = ...
                    pctChange(H.RCmean(hi),Hclean.RCmean(ci));

                H.Delta_RCmax_percent(hi) = ...
                    pctChange(H.RCmax(hi),Hclean.RCmax(ci));

                H.Delta_CRCmean_percentagePoints(hi) = ...
                    H.CRCmean_percent(hi)-Hclean.CRCmean_percent(ci);

                H.Delta_CRCmax_percentagePoints(hi) = ...
                    H.CRCmax_percent(hi)-Hclean.CRCmax_percent(ci);

                H.Delta_SNR_percent(hi) = ...
                    pctChange(H.SNR(hi),Hclean.SNR(ci));

                H.Delta_CNR_percent(hi) = ...
                    pctChange(H.CNR(hi),Hclean.CNR(ci));

                H.Delta_BiasMean_percentagePoints(hi) = ...
                    H.BiasMean_percent(hi)-Hclean.BiasMean_percent(ci);

                H.Delta_BiasMax_percentagePoints(hi) = ...
                    H.BiasMax_percent(hi)-Hclean.BiasMax_percent(ci);
            end

            AllQuant = [AllQuant; H]; %#ok<AGROW>

            %% -------------------------------------------------------------
            % Background metrics
            % --------------------------------------------------------------
            B.Subject = subjectNumber;
            B.Severity = severity;
            B.SeverityMultiplier = mult;
            B.Realization = r;
            B.Seed = seed;

            B.TranslationLimit_mm = translationLimits_mm(s);
            B.RotationLimit_deg = rotationLimits_deg(s);

            B.TranslationX_mm = t(1);
            B.TranslationY_mm = t(2);
            B.TranslationZ_mm = t(3);
            B.TranslationMagnitude_mm = tMagnitude;

            B.RotationX_deg = a(1);
            B.RotationY_deg = a(2);
            B.RotationZ_deg = a(3);
            B.RotationVectorMagnitude_deg = aMagnitude;

            B.DaysSinceAssay = daysSinceAssay;
            B.DecayFactor = decayFactor;
            B.ExpectedHot_kBq_mL = ExpectedHot;
            B.ExpectedBackground_kBq_mL = ExpectedBG;

            B.Delta_BackgroundMean_percent = ...
                pctChange( ...
                B.BackgroundMean_kBq_mL, ...
                Bclean.BackgroundMean_kBq_mL);

            B.Delta_BackgroundSD_percent = ...
                pctChange( ...
                B.BackgroundSD_kBq_mL, ...
                Bclean.BackgroundSD_kBq_mL);

            B.Delta_BackgroundCOV_percentagePoints = ...
                B.BackgroundCOV_percent-Bclean.BackgroundCOV_percent;

            AllBackground = [AllBackground; B]; %#ok<AGROW>
        end
    end

    fprintf('SUBJECT %02d COMPLETE\n',subjectNumber);
end

%% ========================================================================
% 8. Final integrity checks before Excel export
% =========================================================================
expectedQuantRows = expectedMasks*6;  % 600 x 6 = 3600
expectedBgRows    = expectedMasks;    % 600
expectedLabelQCRows = expectedMasks*8; % 4800
expectedWholeQCRows = expectedMasks;  % 600

assert(height(AllQuant)==expectedQuantRows, ...
    'Quantitative row-count mismatch: %d vs expected %d.', ...
    height(AllQuant),expectedQuantRows);

assert(height(AllBackground)==expectedBgRows, ...
    'Background row-count mismatch: %d vs expected %d.', ...
    height(AllBackground),expectedBgRows);

assert(height(AllLabelQC)==expectedLabelQCRows, ...
    'Label-QC row-count mismatch: %d vs expected %d.', ...
    height(AllLabelQC),expectedLabelQCRows);

assert(height(AllWholeMaskQC)==expectedWholeQCRows, ...
    'Whole-mask QC row-count mismatch: %d vs expected %d.', ...
    height(AllWholeMaskQC),expectedWholeQCRows);

assert(height(CleanQuant)==nSubjects*6, ...
    'Clean quantitative row-count mismatch.');

assert(height(CleanBackground)==nSubjects, ...
    'Clean background row-count mismatch.');

% Confirm exactly 600 NIfTI masks now exist in the batch tree.
savedMasks = dir(fullfile(batchRoot,'Subject_*','*','*.nii.gz'));

assert(numel(savedMasks)==expectedMasks, ...
    'Saved-mask count mismatch: %d vs expected %d.', ...
    numel(savedMasks),expectedMasks);

%% ========================================================================
% 9. Save THREE combined all-subject Excel workbooks
% =========================================================================
fprintf('\nWriting final combined Excel workbooks...\n');

% Quantitative metrics workbook
writetable(CleanQuant,quantXlsx,'Sheet','Clean_Baseline');
writetable(AllQuant,quantXlsx,'Sheet','All_Perturbed');

% Background metrics workbook
writetable(CleanBackground,bgXlsx,'Sheet','Clean_Baseline');
writetable(AllBackground,bgXlsx,'Sheet','All_Perturbed');

% QC metrics workbook
writetable(AllLabelQC,qcXlsx,'Sheet','Label_QC');
writetable(AllWholeMaskQC,qcXlsx,'Sheet','WholeMask_QC');

%% ========================================================================
% 10. Final console report
% =========================================================================
elapsed = toc(batchTimer);

fprintf('\n============================================================\n');
fprintf(' REGISTRATION PERTURBATION BATCH COMPLETE\n');
fprintf('============================================================\n');
fprintf('Subjects processed                 : %d / %d\n', ...
    nSubjects,nSubjects);
fprintf('Moderate masks                     : %d\n', ...
    nSubjects*nRealizations);
fprintf('High masks                         : %d\n', ...
    nSubjects*nRealizations);
fprintf('Very-high masks                    : %d\n', ...
    nSubjects*nRealizations);
fprintf('TOTAL perturbed masks              : %d\n',numel(savedMasks));
fprintf('\n');
fprintf('Perturbed quantitative rows        : %d\n',height(AllQuant));
fprintf('Perturbed background rows          : %d\n',height(AllBackground));
fprintf('Label-QC rows                      : %d\n',height(AllLabelQC));
fprintf('Whole-mask QC rows                 : %d\n',height(AllWholeMaskQC));
fprintf('\n');
fprintf('Native PET resampled               : NO\n');
fprintf('Clean masks overwritten            : NO\n');
fprintf('Source files modified              : NO\n');
fprintf('\n');
fprintf('Batch root:\n%s\n\n',batchRoot);
fprintf('Quantitative results:\n%s\n\n',quantXlsx);
fprintf('Background results:\n%s\n\n',bgXlsx);
fprintf('QC results:\n%s\n\n',qcXlsx);
fprintf('Saved MATLAB script:\n%s\n\n',savedScriptPath);
fprintf('Runtime: %.2f minutes\n',elapsed/60);
fprintf('============================================================\n');

end


%% =========================================================================
% Resolve each subject's native PET and corrected PET-space mask
% =========================================================================
function [petPath,maskPath] = resolveSubjectFiles(rawRoot,subjectNumber)

petFolder = fullfile( ...
    rawRoot,sprintf('Subject %d',subjectNumber),'PET');

assert(isfolder(petFolder), ...
    'Subject %d PET folder not found:\n%s',subjectNumber,petFolder);

%% Native PET: exact preferred name
preferredPET = fullfile( ...
    petFolder,sprintf('Subject_%d_PET.nii.gz',subjectNumber));

if isfile(preferredPET)
    petPath = preferredPET;
else
    % Fallback: only PET NIfTI candidates that are not masks or CT files.
    candidates = dir(fullfile(petFolder,'*.nii*'));

    keep = false(numel(candidates),1);

    for i = 1:numel(candidates)
        n = lower(candidates(i).name);
        keep(i) = contains(n,'pet') && ...
                  ~contains(n,'mask') && ...
                  ~contains(n,'ct');
    end

    candidates = candidates(keep);

    assert(numel(candidates)==1, ...
        ['Could not uniquely resolve native PET for Subject %d.\n' ...
        'Expected preferred file:\n%s'], ...
        subjectNumber,preferredPET);

    petPath = fullfile(petFolder,candidates(1).name);
end

%% PET-space mask: exact preferred name
preferredMask = fullfile( ...
    petFolder, ...
    sprintf('Subject_%d_ReferenceMask_On_PET.nii.gz',subjectNumber));

if isfile(preferredMask)
    maskPath = preferredMask;
    return;
end

% First fallback: reference-mask pattern
candidates = dir(fullfile(petFolder,'*ReferenceMask*PET*.nii*'));

if numel(candidates)==1
    maskPath = fullfile(petFolder,candidates(1).name);
    return;
end

% Second fallback: any mask on PET, but require exactly one candidate.
candidates = dir(fullfile(petFolder,'*Mask*PET*.nii*'));

assert(numel(candidates)==1, ...
    ['Could not uniquely resolve PET-space ROI mask for Subject %d.\n' ...
    'Expected preferred file:\n%s\n' ...
    'Please inspect this subject before running the batch.'], ...
    subjectNumber,preferredMask);

maskPath = fullfile(petFolder,candidates(1).name);

end


%% =========================================================================
% PET quantification
% =========================================================================
function [H,B] = quantifyPET( ...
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

for L = 1:8

    values = double(PET(M==L));

    assert(~isempty(values),'Label %d contains zero voxels.',L);
    assert(all(isfinite(values)), ...
        'Label %d contains non-finite PET ROI samples.',L);

    VoxelCount(L) = numel(values);
    ROI_Volume_mL(L) = VoxelCount(L)*voxelVolume_mL;

    Mean_kBq_mL(L) = mean(values);
    Median_kBq_mL(L) = median(values);
    SD_kBq_mL(L) = std(values,0);
    Minimum_kBq_mL(L) = min(values);
    Maximum_kBq_mL(L) = max(values);
end

%% Background: equal-weight RMS combination of the two predefined ROI SDs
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

%% Hot spheres
H = table( ...
    Label(1:6),ROI(1:6),Diameter_mm(1:6), ...
    VoxelCount(1:6),ROI_Volume_mL(1:6), ...
    Mean_kBq_mL(1:6),Median_kBq_mL(1:6), ...
    SD_kBq_mL(1:6),Minimum_kBq_mL(1:6), ...
    Maximum_kBq_mL(1:6), ...
    'VariableNames',{ ...
    'Label','ROI','Diameter_mm', ...
    'VoxelCount','ROI_Volume_mL', ...
    'Mean_kBq_mL','Median_kBq_mL','SD_kBq_mL', ...
    'Minimum_kBq_mL','Maximum_kBq_mL'});

H.BackgroundMean_kBq_mL = repmat(BGmean,6,1);
H.BackgroundSD_kBq_mL = repmat(BGsd,6,1);
H.BackgroundCOV_percent = repmat(BGCOV,6,1);

H.TBRmean = H.Mean_kBq_mL/BGmean;
H.TBRmax = H.Maximum_kBq_mL/BGmean;

H.RCmean = H.Mean_kBq_mL/ExpectedHot;
H.RCmax = H.Maximum_kBq_mL/ExpectedHot;

H.CRCmean_percent = ...
    100*(H.TBRmean-1)/(TrueTBR-1);

H.CRCmax_percent = ...
    100*(H.TBRmax-1)/(TrueTBR-1);

H.SNR = H.Mean_kBq_mL/BGsd;

H.CNR = ...
    (H.Mean_kBq_mL-BGmean)/BGsd;

H.BiasMean_percent = ...
    100*(H.Mean_kBq_mL-ExpectedHot)/ExpectedHot;

H.BiasMax_percent = ...
    100*(H.Maximum_kBq_mL-ExpectedHot)/ExpectedHot;

H.AbsoluteBiasMean_percent = abs(H.BiasMean_percent);
H.AbsoluteBiasMax_percent = abs(H.BiasMax_percent);

end


%% =========================================================================
% Label-wise perturbation QC
% =========================================================================
function Q = maskQC(M0,Mp,spacing,voxelVolume_mL)

roiNames = [ ...
    "36 mm sphere"
    "27 mm sphere"
    "21 mm sphere"
    "16 mm sphere"
    "12 mm sphere"
    "9 mm sphere"
    "20 mm background center"
    "20 mm background other"];

Label = (1:8)';
ROI = roiNames;

CleanVoxelCount = zeros(8,1);
PerturbedVoxelCount = zeros(8,1);

CleanVolume_mL = zeros(8,1);
PerturbedVolume_mL = zeros(8,1);

VoxelCountDifference = zeros(8,1);
VolumeDifference_percent = nan(8,1);

Dice = nan(8,1);
Jaccard = nan(8,1);
CentroidDisplacement_mm = nan(8,1);

for L = 1:8

    A = M0==L;
    B = Mp==L;

    CleanVoxelCount(L) = nnz(A);
    PerturbedVoxelCount(L) = nnz(B);

    CleanVolume_mL(L) = ...
        CleanVoxelCount(L)*voxelVolume_mL;

    PerturbedVolume_mL(L) = ...
        PerturbedVoxelCount(L)*voxelVolume_mL;

    VoxelCountDifference(L) = ...
        PerturbedVoxelCount(L)-CleanVoxelCount(L);

    VolumeDifference_percent(L) = ...
        100*VoxelCountDifference(L)/CleanVoxelCount(L);

    intersectionCount = nnz(A&B);
    unionCount = nnz(A|B);

    Dice(L) = ...
        2*intersectionCount/(nnz(A)+nnz(B));

    Jaccard(L) = intersectionCount/unionCount;

    c0 = centroidIdx(A);
    c1 = centroidIdx(B);

    CentroidDisplacement_mm(L) = ...
        centroidMM(c0,c1,spacing);
end

Q = table( ...
    Label,ROI, ...
    CleanVoxelCount,PerturbedVoxelCount,VoxelCountDifference, ...
    CleanVolume_mL,PerturbedVolume_mL,VolumeDifference_percent, ...
    Dice,Jaccard,CentroidDisplacement_mm);

end


%% =========================================================================
% Rigid perturbation by inverse nearest-neighbor sampling
% =========================================================================
function Mout = rigidMaskNearest(M,spacing,t,a,pivot)

[nRows,nCols,nSlices] = size(M);

% Array dimension 1 = row / Y
% Array dimension 2 = column / X
% Array dimension 3 = slice / Z
dy = spacing(1);
dx = spacing(2);
dz = spacing(3);

[r,c,z] = ndgrid(1:nRows,1:nCols,1:nSlices);

xOut = (double(c)-pivot(2))*dx;
yOut = (double(r)-pivot(1))*dy;
zOut = (double(z)-pivot(3))*dz;

Pout = [xOut(:)'; yOut(:)'; zOut(:)'];

rx = deg2rad(a(1));
ry = deg2rad(a(2));
rz = deg2rad(a(3));

Rx = [ ...
    1 0 0
    0 cos(rx) -sin(rx)
    0 sin(rx) cos(rx)];

Ry = [ ...
    cos(ry) 0 sin(ry)
    0 1 0
    -sin(ry) 0 cos(ry)];

Rz = [ ...
    cos(rz) -sin(rz) 0
    sin(rz) cos(rz) 0
    0 0 1];

R = Rz*Ry*Rx;

% Forward convention:
% Pout = R*Pin + t
%
% Therefore inverse sampling is:
% Pin = R'*(Pout - t)
Pin = R'*(Pout-t(:));

cIn = round(Pin(1,:)/dx+pivot(2));
rIn = round(Pin(2,:)/dy+pivot(1));
zIn = round(Pin(3,:)/dz+pivot(3));

valid = ...
    rIn>=1 & rIn<=nRows & ...
    cIn>=1 & cIn<=nCols & ...
    zIn>=1 & zIn<=nSlices;

Mout = zeros(size(M),'uint8');

outIndex = find(valid);

inIndex = sub2ind( ...
    size(M), ...
    rIn(valid), ...
    cIn(valid), ...
    zIn(valid));

Mout(outIndex) = M(inIndex);

end


%% =========================================================================
% Binary mask centroid [row col slice]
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

