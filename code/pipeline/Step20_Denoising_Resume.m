function Step20_Denoising_Resume()
% Step20_Denoising_Resume
%
% FULL 20-SUBJECT PET DENOISING BATCH
% =============================================================
%
% ORIGINAL DENOISING DESIGN PRESERVED
% -----------------------------------
% Every already-generated noisy PET sample is processed by ALL THREE
% denoising filters so that the filters are compared on the exact same
% subject / severity / realization.
%
% Subjects               : 20
% Noise severities       : Moderate / High / Very_High
% Target background COV  : 15% / 20% / 25%
% Realizations           : 10 per severity per subject
% Noisy PET inputs       : 20 x 3 x 10 = 600
% Filters / noisy PET    : Gaussian + Bilateral + NLM
% Denoised PET outputs   : 600 x 3 = 1800
%
% FILTER SETTINGS USED
% --------------------
% Gaussian:
%   4.0-mm FWHM physical-space 3-D Gaussian smoothing.
%
% Bilateral:
%   radius = 1 voxel (3x3x3 neighborhood)
%   spatial sigma = 1.0 voxel
%   range sigma = factor x measured noisy BG RMS SD
%       Moderate  = 1.05
%       High      = 1.45
%       Very_High = 1.75
%   These are the middle levels from the final Subject 1 bilateral pilot.
%
% NLM:
%   compact 3-D NLM, search radius = 1 voxel, patch radius = 1 voxel
%   h = 1.00 x measured noisy BG RMS SD at ALL severities.
%   This preserves the ORIGINAL NLM setting from the first denoising pilot;
%   no new unapproved NLM parameter was invented for the full batch.
%
% IMPORTANT RULES
% ---------------
% - Denoising is applied ONLY to the existing synthetic-noise PET images.
% - Clean native PET is used only as the quantitative reference.
% - PET-space ROI mask is unchanged for all filters.
% - PET is never spatially resampled in this branch.
% - Negative PET voxels are NOT clipped.
% - No registration or ROI perturbation is mixed into this branch.
% - The same noisy realization is passed through all three filters.
%
% INPUT NOISE BATCH
% -----------------
% I:\1.Rider Project\Noise_Perturbation_Batch\
%   Subject_01\Moderate\Subject_01_Noise_Moderate_R01_PET.nii.gz
%   ...
%   Subject_20\Very_High\Subject_20_Noise_Very_High_R10_PET.nii.gz
%
% OUTPUT STRUCTURE
% ----------------
% I:\1.Rider Project\Denoising_Perturbation_Batch\
%
%   Subject_01\
%       Moderate\
%           Gaussian\    10 PET images
%           Bilateral\   10 PET images
%           NLM\         10 PET images
%       High\
%           Gaussian\
%           Bilateral\
%           NLM\
%       Very_High\
%           Gaussian\
%           Bilateral\
%           NLM\
%   ...
%   Subject_20\
%       Moderate\...
%       High\...
%       Very_High\...
%
%   Results\
%       Denoising_AllSubjects_Quantitative_Metrics.csv
%       Denoising_AllSubjects_Background_Metrics.csv
%       Denoising_AllSubjects_QC_Metrics.csv
%       Denoising_AllSubjects_Percentiles_P0_P100.csv
%       Denoising_AllSubjects_Filter_Severity_Summary.csv
%       Denoising_AllSubjects_Subject_File_Audit.csv
%
% RESULT TABLE STATES
% -------------------
% Quantitative / background / percentile CSVs contain:
%   Clean      = clean native PET baseline
%   Noisy      = existing noise-perturbed PET before filtering
%   Denoised   = Gaussian / Bilateral / NLM result
%
% EXPECTED ROW COUNTS
% -------------------
% Quantitative:
%   Clean      : 20 x 6              = 120
%   Noisy      : 20 x 3 x 10 x 6     = 3600
%   Denoised   : 20 x 3 x 10 x 3 x 6 = 10800
%   Total      : 14520
%
% Background:
%   Clean      : 20                  = 20
%   Noisy      : 600                 = 600
%   Denoised   : 1800                = 1800
%   Total      : 2420
%
% Percentiles:
%   Clean      : 20 x 8              = 160
%   Noisy      : 20 x 3 x 10 x 8     = 4800
%   Denoised   : 20 x 3 x 10 x 3 x 8 = 14400
%   Total      : 19360
%
% QC rows      : 1800
% Summary rows : 9 (3 filters x 3 severities)
%
% RESUME SAFETY
% -------------
% This version is resume-safe. Existing denoised PET outputs are validated,
% loaded and re-quantified; they are NOT filtered again and NOT overwritten.
% Only missing denoised PET outputs are generated. Final CSV tables are then
% rebuilt across all 20 subjects from Clean + Noisy + existing/new Denoised
% images. This is intended for recovery from an interrupted batch run.

clc;
close all;
batchTimer = tic;

%% ========================================================================
% 1. Project paths
% =========================================================================
projectRoot = 'I:\1.Rider Project';
rawRoot = fullfile(projectRoot,'1.Raw data');
noiseBatchRoot = fullfile(projectRoot,'Noise_Perturbation_Batch');
batchRoot = fullfile(projectRoot,'Denoising_Perturbation_Batch');
resultsRoot = fullfile(batchRoot,'Results');

assert(isfolder(projectRoot),'Project root not found:\n%s',projectRoot);
assert(isfolder(rawRoot),'Raw-data root not found:\n%s',rawRoot);
assert(isfolder(noiseBatchRoot),'Noise perturbation batch not found:\n%s',noiseBatchRoot);

%% ========================================================================
% 2. Preserved full-batch design
% =========================================================================
subjects = 1:20;
severityNames = ["Moderate","High","Very_High"];
targetCOV = [15 20 25];
filterNames = ["Gaussian","Bilateral","NLM"];
nRealizations = 10;
seedFor = @(subject,r) subject*1000 + r;

% Gaussian benchmark
GaussianFWHM_mm = 4.0;

% Bilateral final Subject 1 middle-level settings
bilateralRadius_vox = 1;
bilateralSpatialSigma_vox = 1.0;
bilateralRangeSigmaFactors = [1.05 1.45 1.75];

% ORIGINAL NLM setting retained; no new parameter tuning introduced here.
nlmSearchRadius_vox = 1;
nlmPatchRadius_vox = 1;
nlmHFactors = [1.00 1.00 1.00];

%% ========================================================================
% 3. Resume-safe output setup
% =========================================================================
% Existing denoised PET NIfTIs are preserved. If a required output already
% exists, it is loaded, geometry-checked and quantified. Only missing outputs
% are generated. Final CSVs are rebuilt at the end from all 20 subjects.

if ~isfolder(batchRoot), mkdir(batchRoot); end
if ~isfolder(resultsRoot), mkdir(resultsRoot); end

existingAtStart = dir(fullfile(batchRoot,'Subject_*','**','*.nii.gz'));
fprintf('Resume mode: found %d existing denoised PET output(s) before processing.\n', ...
    numel(existingAtStart));

sourceScriptPath = [mfilename('fullpath') '.m'];
savedScriptPath = fullfile(batchRoot,'Step20_Denoising_Resume.m');
if isfile(sourceScriptPath) && ~strcmpi(sourceScriptPath,savedScriptPath)
    copyfile(sourceScriptPath,savedScriptPath,'f');
end

nReusedOutputs = 0;
nGeneratedOutputs = 0;

%% ========================================================================
% 4. Pre-audit all 600 noisy inputs before processing
% =========================================================================
% IMPORTANT: discover the already-generated noisy PETs recursively rather
% than assuming a particular intermediate folder nesting. The experimental
% design is unchanged: exactly one PET must exist for every
% subject/severity/realization key.

noisyInputMap = containers.Map('KeyType','char','ValueType','char');

% Accept either .nii.gz or .nii while requiring the validated RIDER noise
% filename itself. This makes the batch robust to files being moved within
% Noise_Perturbation_Batch without changing which inputs are analyzed.
noiseCandidates = dir(fullfile(noiseBatchRoot,'**','*.nii*'));

for k = 1:numel(noiseCandidates)
    if noiseCandidates(k).isdir
        continue;
    end

    candidateName = noiseCandidates(k).name;
    tok = regexp(candidateName, ...
        '^Subject_(\d+)_Noise_(Moderate|High|Very_High)_R(\d+)_PET\.nii(?:\.gz)?$', ...
        'tokens','once');

    if isempty(tok)
        continue;
    end

    subjFound = str2double(tok{1});
    sevFound = tok{2};
    realFound = str2double(tok{3});

    if subjFound < 1 || subjFound > 20 || realFound < 1 || realFound > nRealizations
        continue;
    end

    key = sprintf('S%02d|%s|R%02d',subjFound,sevFound,realFound);
    candidatePath = fullfile(noiseCandidates(k).folder,candidateName);

    if isKey(noisyInputMap,key)
        error(['Duplicate noisy PETs found for the same experimental key:\n%s\n\n' ...
            'First : %s\nSecond: %s'], ...
            key,noisyInputMap(key),candidatePath);
    end

    noisyInputMap(key) = candidatePath;
end

missingInputs = strings(0,1);
for subject = subjects
    for s = 1:numel(severityNames)
        severity = severityNames(s);
        for r = 1:nRealizations
            key = sprintf('S%02d|%s|R%02d',subject,char(severity),r);
            if ~isKey(noisyInputMap,key)
                missingInputs(end+1,1) = string(key); %#ok<AGROW>
            end
        end
    end
end

if ~isempty(missingInputs)
    fprintf('\nRecursive noisy-PET discovery found %d matching input file(s).\n',noisyInputMap.Count);
    if ~isempty(noiseCandidates)
        fprintf('Total *.nii* files found anywhere under noise root: %d\n',numel(noiseCandidates));
        fprintf('Example discovered NIfTI path:\n%s\n', ...
            fullfile(noiseCandidates(1).folder,noiseCandidates(1).name));
    else
        fprintf('No *.nii* files were found anywhere under:\n%s\n',noiseBatchRoot);
    end
    error(['Missing %d of the 600 required noisy PET experimental keys.\n' ...
        'First missing key: %s\n\n' ...
        'The denoising methodology has NOT been changed. This is an input-location check.'], ...
        numel(missingInputs),missingInputs(1));
end

fprintf('Pre-audit PASS: recursively resolved all %d required noisy PET inputs.\n',noisyInputMap.Count);

%% ========================================================================
% 5. Initialize combined result tables
% =========================================================================
QuantAll = table();
BackgroundAll = table();
PctAll = table();
QC = table();
Summary = table();
SubjectFileAudit = table();

fprintf('\n============================================================\n');
fprintf(' RIDER FULL 20-SUBJECT DENOISING BATCH\n');
fprintf('============================================================\n');
fprintf('Subjects                  : 20\n');
fprintf('Noisy input PETs          : 600\n');
fprintf('Filters per noisy PET     : 3 (Gaussian/Bilateral/NLM)\n');
fprintf('Expected denoised PETs    : 1800\n');
fprintf('Gaussian                  : 4.0-mm FWHM\n');
fprintf('Bilateral M/H/VH factors  : 1.05 / 1.45 / 1.75 x noisy BG SD\n');
fprintf('NLM M/H/VH h factors      : 1.00 / 1.00 / 1.00 x noisy BG SD\n');
fprintf('ROI masks modified        : NO\n');
fprintf('PET resampled             : NO\n');
fprintf('Negative clipping         : NO\n');
fprintf('Result format             : CSV only\n');
fprintf('============================================================\n\n');

%% ========================================================================
% 6. Main subject loop
% =========================================================================
for subject = subjects
    subjectTimer = tic;
    fprintf('\n------------------------------------------------------------\n');
    fprintf(' SUBJECT %02d / 20\n',subject);
    fprintf('------------------------------------------------------------\n');

    subjectFolder = fullfile(rawRoot,sprintf('Subject %d',subject),'PET');
    assert(isfolder(subjectFolder),'Subject %02d PET folder not found:\n%s',subject,subjectFolder);

    [petPath,maskPath] = findSubjectFiles(subjectFolder,subject);
    pInfo = niftiinfo(petPath);
    mInfo = niftiinfo(maskPath);
    cleanPET = double(squeeze(niftiread(pInfo)))/1000; % kBq/mL
    M = uint8(squeeze(niftiread(mInfo)));

    assert(ndims(cleanPET)==3 && ndims(M)==3,'Subject %02d PET/mask must be 3-D.',subject);
    assert(isequal(size(cleanPET),size(M)),'Subject %02d PET/mask matrix mismatch.',subject);
    assert(all(isfinite(cleanPET(:))),'Subject %02d clean PET contains non-finite voxels.',subject);

    spacing = double(pInfo.PixelDimensions(1:3));
    maskSpacing = double(mInfo.PixelDimensions(1:3));
    assert(all(abs(spacing-maskSpacing)<1e-9),'Subject %02d PET/mask spacing mismatch.',subject);
    assert(all(ismember(0:8,double(unique(M(:)))')),'Subject %02d mask does not contain labels 0-8.',subject);
    voxelVolume_mL = prod(spacing)/1000;

    if subject <= 16
        daysSinceAssay = 5;
    else
        daysSinceAssay = 6;
    end
    decayFactor = 2^(-daysSinceAssay/271);
    ExpectedHot = 64.75*decayFactor;
    ExpectedBG = 16.28*decayFactor;
    TrueTBR = 4.00;

    [cleanHot,cleanBG,cleanPct] = quantifyPET(cleanPET,M,voxelVolume_mL,ExpectedHot,ExpectedBG,TrueTBR);

    fileAuditRow = table(subject,string(petPath),string(maskPath), ...
        size(cleanPET,1),size(cleanPET,2),size(cleanPET,3), ...
        spacing(1),spacing(2),spacing(3),cleanBG.BackgroundCOV_percent, ...
        'VariableNames',{'Subject','PET_Path','Mask_Path','Matrix_X','Matrix_Y','Matrix_Z', ...
        'Spacing_X_mm','Spacing_Y_mm','Spacing_Z_mm','Clean_BGCOV_percent'});
    SubjectFileAudit = [SubjectFileAudit; fileAuditRow]; %#ok<AGROW>

    % Add clean state once for this subject.
    Hc = cleanHot;
    Hc.Subject = repmat(subject,height(Hc),1);
    Hc.State = repmat("Clean",height(Hc),1);
    Hc.Filter = repmat("None",height(Hc),1);
    Hc.Severity = repmat("Clean",height(Hc),1);
    Hc.TargetBackgroundCOV_percent = nan(height(Hc),1);
    Hc.Realization = zeros(height(Hc),1);
    Hc.Seed = zeros(height(Hc),1);
    Hc.DaysSinceAssay = repmat(daysSinceAssay,height(Hc),1);
    Hc.FilterParameterFactor = nan(height(Hc),1);
    Hc.FilterParameterDescription = repmat("None",height(Hc),1);
    Hc = addEmptyComparisonColumns(Hc);
    QuantAll = [QuantAll; Hc]; %#ok<AGROW>

    Bc = cleanBG;
    Bc.Subject = subject;
    Bc.State = "Clean";
    Bc.Filter = "None";
    Bc.Severity = "Clean";
    Bc.TargetBackgroundCOV_percent = NaN;
    Bc.Realization = 0;
    Bc.Seed = 0;
    Bc.DaysSinceAssay = daysSinceAssay;
    Bc.FilterParameterFactor = NaN;
    Bc.FilterParameterDescription = "None";
    Bc = addEmptyBackgroundComparisonColumns(Bc);
    BackgroundAll = [BackgroundAll; Bc]; %#ok<AGROW>

    Pc = cleanPct;
    Pc.Subject = repmat(subject,height(Pc),1);
    Pc.State = repmat("Clean",height(Pc),1);
    Pc.Filter = repmat("None",height(Pc),1);
    Pc.Severity = repmat("Clean",height(Pc),1);
    Pc.TargetBackgroundCOV_percent = nan(height(Pc),1);
    Pc.Realization = zeros(height(Pc),1);
    Pc.Seed = zeros(height(Pc),1);
    Pc.DaysSinceAssay = repmat(daysSinceAssay,height(Pc),1);
    Pc.FilterParameterFactor = nan(height(Pc),1);
    Pc.FilterParameterDescription = repmat("None",height(Pc),1);
    PctAll = [PctAll; Pc]; %#ok<AGROW>

    subjectOut = fullfile(batchRoot,sprintf('Subject_%02d',subject));
    if ~isfolder(subjectOut), mkdir(subjectOut); end
    for s = 1:numel(severityNames)
        for f = 1:numel(filterNames)
            outDir = fullfile(subjectOut,char(severityNames(s)),char(filterNames(f)));
            if ~isfolder(outDir), mkdir(outDir); end
        end
    end

    %% --------------------------------------------------------------------
    % Process the same 30 noisy PETs through all 3 filters
    % ---------------------------------------------------------------------
    for s = 1:numel(severityNames)
        severity = severityNames(s);
        bilateralFactor = bilateralRangeSigmaFactors(s);
        nlmFactor = nlmHFactors(s);

        for r = 1:nRealizations
            seed = seedFor(subject,r);
            noisyKey = sprintf('S%02d|%s|R%02d',subject,char(severity),r);
            noisyPath = noisyInputMap(noisyKey);

            nInfo = niftiinfo(noisyPath);
            noisyPET = double(squeeze(niftiread(nInfo)))/1000;
            assert(isequal(size(noisyPET),size(cleanPET)), ...
                'Subject %02d %s R%02d noisy PET matrix mismatch.',subject,severity,r);
            assert(all(isfinite(noisyPET(:))), ...
                'Subject %02d %s R%02d noisy PET contains non-finite voxels.',subject,severity,r);
            noisySpacing = double(nInfo.PixelDimensions(1:3));
            assert(all(abs(noisySpacing-spacing)<1e-9), ...
                'Subject %02d %s R%02d noisy PET spacing mismatch.',subject,severity,r);

            [noisyHot,noisyBG,noisyPct] = quantifyPET(noisyPET,M,voxelVolume_mL,ExpectedHot,ExpectedBG,TrueTBR);

            % Noisy state saved once, not once per filter.
            Hn = noisyHot;
            Hn.Subject = repmat(subject,height(Hn),1);
            Hn.State = repmat("Noisy",height(Hn),1);
            Hn.Filter = repmat("None",height(Hn),1);
            Hn.Severity = repmat(severity,height(Hn),1);
            Hn.TargetBackgroundCOV_percent = repmat(targetCOV(s),height(Hn),1);
            Hn.Realization = repmat(r,height(Hn),1);
            Hn.Seed = repmat(seed,height(Hn),1);
            Hn.DaysSinceAssay = repmat(daysSinceAssay,height(Hn),1);
            Hn.FilterParameterFactor = nan(height(Hn),1);
            Hn.FilterParameterDescription = repmat("None",height(Hn),1);
            Hn = addEmptyComparisonColumns(Hn);
            Hn = addNoisyVsCleanColumns(Hn,cleanHot);
            QuantAll = [QuantAll; Hn]; %#ok<AGROW>

            Bn = noisyBG;
            Bn.Subject = subject;
            Bn.State = "Noisy";
            Bn.Filter = "None";
            Bn.Severity = severity;
            Bn.TargetBackgroundCOV_percent = targetCOV(s);
            Bn.Realization = r;
            Bn.Seed = seed;
            Bn.DaysSinceAssay = daysSinceAssay;
            Bn.FilterParameterFactor = NaN;
            Bn.FilterParameterDescription = "None";
            Bn = addEmptyBackgroundComparisonColumns(Bn);
            Bn.ResidualFromClean_BGMean_percent = pctChange(Bn.BackgroundMean_kBq_mL,cleanBG.BackgroundMean_kBq_mL);
            Bn.ResidualFromClean_BGSD_percent = pctChange(Bn.BackgroundSD_kBq_mL,cleanBG.BackgroundSD_kBq_mL);
            Bn.ResidualFromClean_BGCOV_percent = pctChange(Bn.BackgroundCOV_percent,cleanBG.BackgroundCOV_percent);
            BackgroundAll = [BackgroundAll; Bn]; %#ok<AGROW>

            Pn = noisyPct;
            Pn.Subject = repmat(subject,height(Pn),1);
            Pn.State = repmat("Noisy",height(Pn),1);
            Pn.Filter = repmat("None",height(Pn),1);
            Pn.Severity = repmat(severity,height(Pn),1);
            Pn.TargetBackgroundCOV_percent = repmat(targetCOV(s),height(Pn),1);
            Pn.Realization = repmat(r,height(Pn),1);
            Pn.Seed = repmat(seed,height(Pn),1);
            Pn.DaysSinceAssay = repmat(daysSinceAssay,height(Pn),1);
            Pn.FilterParameterFactor = nan(height(Pn),1);
            Pn.FilterParameterDescription = repmat("None",height(Pn),1);
            PctAll = [PctAll; Pn]; %#ok<AGROW>

            noisyBGsd = noisyBG.BackgroundSD_kBq_mL;
            assert(noisyBGsd>0,'Subject %02d %s R%02d noisy BG SD must be positive.',subject,severity,r);

            % ALL THREE FILTERS receive this exact same noisy PET.
            % In resume mode, however, an already-generated output is loaded
            % and reused rather than filtering the noisy PET a second time.
            bilateralRangeSigma = bilateralFactor * noisyBGsd;
            nlmH = nlmFactor * noisyBGsd;

            parameterFactors = [GaussianFWHM_mm,bilateralFactor,nlmFactor];
            parameterDescriptions = ["Gaussian FWHM mm", ...
                "Bilateral range sigma factor x noisy BG SD", ...
                "NLM h factor x noisy BG SD"];

            for f = 1:numel(filterNames)
                filterName = filterNames(f);
                parameterFactor = parameterFactors(f);
                parameterDescription = parameterDescriptions(f);

                outDir = fullfile(subjectOut,char(severity),char(filterName));
                outBase = fullfile(outDir,sprintf('Subject_%02d_%s_%s_R%02d_PET', ...
                    subject,char(filterName),char(severity),r));
                outGz = [outBase '.nii.gz'];

                if isfile(outGz)
                    % Resume path: preserve and reuse the previously generated
                    % denoised PET. Validate geometry before accepting it.
                    dInfo = niftiinfo(outGz);
                    denPET = double(squeeze(niftiread(dInfo)))/1000;
                    assert(isequal(size(denPET),size(cleanPET)), ...
                        'Existing denoised PET matrix mismatch:\n%s',outGz);
                    denSpacing = double(dInfo.PixelDimensions(1:3));
                    assert(all(abs(denSpacing-spacing)<1e-9), ...
                        'Existing denoised PET spacing mismatch:\n%s',outGz);
                    assert(all(isfinite(denPET(:))), ...
                        'Existing denoised PET contains non-finite voxels:\n%s',outGz);
                    nReusedOutputs = nReusedOutputs + 1;
                    outputStatus = "REUSED";
                else
                    % Missing output: generate only this filter result.
                    if filterName=="Gaussian"
                        denPET = gaussianFilterPhysical3D(noisyPET,spacing,GaussianFWHM_mm);
                    elseif filterName=="Bilateral"
                        denPET = bilateralFilter3D(noisyPET,bilateralRadius_vox, ...
                            bilateralSpatialSigma_vox,bilateralRangeSigma);
                    elseif filterName=="NLM"
                        denPET = nlmFilter3D(noisyPET,nlmSearchRadius_vox, ...
                            nlmPatchRadius_vox,nlmH);
                    else
                        error('Unknown filter: %s',filterName);
                    end

                    assert(all(isfinite(denPET(:))), ...
                        'Subject %02d %s %s R%02d produced non-finite voxels.', ...
                        subject,severity,filterName,r);

                    outInfo = nInfo;
                    outInfo.Datatype = 'single';
                    outInfo.BitsPerPixel = 32;
                    if isfield(outInfo,'MultiplicativeScaling'), outInfo.MultiplicativeScaling = 1; end
                    if isfield(outInfo,'AdditiveOffset'), outInfo.AdditiveOffset = 0; end
                    niftiwrite(single(denPET*1000),outBase,outInfo,'Compressed',true);
                    assert(isfile(outGz),'Failed to save denoised PET:\n%s',outGz);
                    nGeneratedOutputs = nGeneratedOutputs + 1;
                    outputStatus = "NEW";
                end

                [Hd,Bd,Pd] = quantifyPET(denPET,M,voxelVolume_mL,ExpectedHot,ExpectedBG,TrueTBR);

                Hd.Subject = repmat(subject,height(Hd),1);
                Hd.State = repmat("Denoised",height(Hd),1);
                Hd.Filter = repmat(filterName,height(Hd),1);
                Hd.Severity = repmat(severity,height(Hd),1);
                Hd.TargetBackgroundCOV_percent = repmat(targetCOV(s),height(Hd),1);
                Hd.Realization = repmat(r,height(Hd),1);
                Hd.Seed = repmat(seed,height(Hd),1);
                Hd.DaysSinceAssay = repmat(daysSinceAssay,height(Hd),1);
                Hd.FilterParameterFactor = repmat(parameterFactor,height(Hd),1);
                Hd.FilterParameterDescription = repmat(parameterDescription,height(Hd),1);
                Hd = addEmptyComparisonColumns(Hd);
                Hd = addDenoisedComparisonColumns(Hd,noisyHot,cleanHot);
                QuantAll = [QuantAll; Hd]; %#ok<AGROW>

                Bd.Subject = subject;
                Bd.State = "Denoised";
                Bd.Filter = filterName;
                Bd.Severity = severity;
                Bd.TargetBackgroundCOV_percent = targetCOV(s);
                Bd.Realization = r;
                Bd.Seed = seed;
                Bd.DaysSinceAssay = daysSinceAssay;
                Bd.FilterParameterFactor = parameterFactor;
                Bd.FilterParameterDescription = parameterDescription;
                Bd = addEmptyBackgroundComparisonColumns(Bd);
                Bd.DeltaFromNoisy_BGMean_percent = pctChange(Bd.BackgroundMean_kBq_mL,noisyBG.BackgroundMean_kBq_mL);
                Bd.DeltaFromNoisy_BGSD_percent = pctChange(Bd.BackgroundSD_kBq_mL,noisyBG.BackgroundSD_kBq_mL);
                Bd.DeltaFromNoisy_BGCOV_percent = pctChange(Bd.BackgroundCOV_percent,noisyBG.BackgroundCOV_percent);
                Bd.ResidualFromClean_BGMean_percent = pctChange(Bd.BackgroundMean_kBq_mL,cleanBG.BackgroundMean_kBq_mL);
                Bd.ResidualFromClean_BGSD_percent = pctChange(Bd.BackgroundSD_kBq_mL,cleanBG.BackgroundSD_kBq_mL);
                Bd.ResidualFromClean_BGCOV_percent = pctChange(Bd.BackgroundCOV_percent,cleanBG.BackgroundCOV_percent);
                BackgroundAll = [BackgroundAll; Bd]; %#ok<AGROW>

                Pd.Subject = repmat(subject,height(Pd),1);
                Pd.State = repmat("Denoised",height(Pd),1);
                Pd.Filter = repmat(filterName,height(Pd),1);
                Pd.Severity = repmat(severity,height(Pd),1);
                Pd.TargetBackgroundCOV_percent = repmat(targetCOV(s),height(Pd),1);
                Pd.Realization = repmat(r,height(Pd),1);
                Pd.Seed = repmat(seed,height(Pd),1);
                Pd.DaysSinceAssay = repmat(daysSinceAssay,height(Pd),1);
                Pd.FilterParameterFactor = repmat(parameterFactor,height(Pd),1);
                Pd.FilterParameterDescription = repmat(parameterDescription,height(Pd),1);
                PctAll = [PctAll; Pd]; %#ok<AGROW>

                effectiveBilateralRangeSigma = NaN;
                effectiveNLMh = NaN;
                if filterName=="Bilateral", effectiveBilateralRangeSigma = bilateralRangeSigma; end
                if filterName=="NLM", effectiveNLMh = nlmH; end

                qcRow = table(subject,severity,targetCOV(s),r,seed,filterName, ...
                    parameterFactor,parameterDescription, ...
                    noisyBG.BackgroundMean_kBq_mL,noisyBG.BackgroundSD_kBq_mL,noisyBG.BackgroundCOV_percent, ...
                    Bd.BackgroundMean_kBq_mL,Bd.BackgroundSD_kBq_mL,Bd.BackgroundCOV_percent, ...
                    cleanBG.BackgroundCOV_percent,Bd.BackgroundCOV_percent-cleanBG.BackgroundCOV_percent, ...
                    nnz(noisyPET<0),nnz(denPET<0),100*nnz(denPET<0)/numel(denPET), ...
                    effectiveBilateralRangeSigma,effectiveNLMh,string(noisyPath),string(outGz), ...
                    'VariableNames',{'Subject','Severity','TargetBackgroundCOV_percent','Realization','Seed','Filter', ...
                    'FilterParameterFactor','FilterParameterDescription', ...
                    'Noisy_BGMean_kBq_mL','Noisy_BGSD_kBq_mL','Noisy_BGCOV_percent', ...
                    'Denoised_BGMean_kBq_mL','Denoised_BGSD_kBq_mL','Denoised_BGCOV_percent', ...
                    'Clean_BGCOV_percent','DenoisedMinusClean_COV_percentagePoints', ...
                    'NoisyNegativeVoxelCount','DenoisedNegativeVoxelCount','DenoisedNegativeVoxelFraction_percent', ...
                    'BilateralRangeSigma_kBq_mL','NLM_h_kBq_mL','NoisyPET_Path','DenoisedPET_Path'});
                QC = [QC; qcRow]; %#ok<AGROW>

                fprintf('S%02d R%02d %-9s %-9s [%s] : BG COV %.2f%% -> %.2f%%\n', ...
                    subject,r,severity,filterName,outputStatus, ...
                    noisyBG.BackgroundCOV_percent,Bd.BackgroundCOV_percent);
            end
        end
    end

    fprintf('Subject %02d complete in %.2f minutes.\n',subject,toc(subjectTimer)/60);
end

%% ========================================================================
% 7. Integrity checks
% =========================================================================
expectedQuantRows = 20*6 + 20*3*10*6 + 20*3*10*3*6;  % 14520
expectedBGRows = 20 + 20*3*10 + 20*3*10*3;             % 2420
expectedPctRows = 20*8 + 20*3*10*8 + 20*3*10*3*8;    % 19360
expectedQCRows = 20*3*10*3;                            % 1800

assert(height(QuantAll)==expectedQuantRows,'Quantitative row-count mismatch: %d vs %d.',height(QuantAll),expectedQuantRows);
assert(height(BackgroundAll)==expectedBGRows,'Background row-count mismatch: %d vs %d.',height(BackgroundAll),expectedBGRows);
assert(height(PctAll)==expectedPctRows,'Percentile row-count mismatch: %d vs %d.',height(PctAll),expectedPctRows);
assert(height(QC)==expectedQCRows,'QC row-count mismatch: %d vs %d.',height(QC),expectedQCRows);
assert(height(SubjectFileAudit)==20,'Subject file audit row-count mismatch.');

savedPET = dir(fullfile(batchRoot,'Subject_*','**','*.nii.gz'));
assert(numel(savedPET)==1800,'Expected 1800 denoised PET files, found %d.',numel(savedPET));

% Exact paired design check: each subject/severity/realization must have 3 filters.
[G,~,~] = findgroups(QC.Subject,QC.Severity,QC.Realization);
counts = splitapply(@numel,QC.Filter,G);
assert(all(counts==3),'Paired filter design check failed: not every noisy sample has exactly 3 denoised outputs.');

%% ========================================================================
% 8. Filter x severity summary across all 20 subjects
% =========================================================================
for f = 1:numel(filterNames)
    for s = 1:numel(severityNames)
        filterName = filterNames(f);
        severity = severityNames(s);
        qIdx = QuantAll.State=="Denoised" & QuantAll.Filter==filterName & QuantAll.Severity==severity;
        bgIdx = BackgroundAll.State=="Denoised" & BackgroundAll.Filter==filterName & BackgroundAll.Severity==severity;
        qcIdx = QC.Filter==filterName & QC.Severity==severity;

        parameterFactor = unique(QuantAll.FilterParameterFactor(qIdx));
        assert(numel(parameterFactor)==1);
        parameterDescription = unique(QuantAll.FilterParameterDescription(qIdx));
        assert(numel(parameterDescription)==1);

        q12 = qIdx & QuantAll.Label==5;
        q9 = qIdx & QuantAll.Label==6;

        row = table(filterName,severity,targetCOV(s),parameterFactor,parameterDescription, ...
            mean(BackgroundAll.BackgroundCOV_percent(bgIdx)), ...
            mean(abs(QC.DenoisedMinusClean_COV_percentagePoints(qcIdx))), ...
            mean(QuantAll.ResidualFromClean_MeanActivity_percent(qIdx)), ...
            mean(abs(QuantAll.ResidualFromClean_MeanActivity_percent(qIdx))), ...
            mean(QuantAll.ResidualFromClean_MaxActivity_percent(qIdx)), ...
            mean(abs(QuantAll.ResidualFromClean_MaxActivity_percent(qIdx))), ...
            mean(QuantAll.ResidualFromClean_RCmean_percent(qIdx)), ...
            mean(QuantAll.ResidualFromClean_RCmax_percent(qIdx)), ...
            mean(QuantAll.ResidualFromClean_SNR_percent(qIdx)), ...
            mean(QuantAll.ResidualFromClean_CNR_percent(qIdx)), ...
            mean(QuantAll.ResidualFromClean_MeanActivity_percent(q12)), ...
            mean(abs(QuantAll.ResidualFromClean_MeanActivity_percent(q12))), ...
            max(abs(QuantAll.ResidualFromClean_MeanActivity_percent(q12))), ...
            mean(QuantAll.ResidualFromClean_MeanActivity_percent(q9)), ...
            mean(abs(QuantAll.ResidualFromClean_MeanActivity_percent(q9))), ...
            max(abs(QuantAll.ResidualFromClean_MeanActivity_percent(q9))), ...
            mean(QuantAll.ResidualFromClean_MaxActivity_percent(q9)), ...
            mean(abs(QuantAll.ResidualFromClean_MaxActivity_percent(q9))), ...
            max(abs(QuantAll.ResidualFromClean_MaxActivity_percent(q9))), ...
            'VariableNames',{'Filter','Severity','InputTargetCOV_percent','FilterParameterFactor', ...
            'FilterParameterDescription','MeanDenoisedBGCOV_percent', ...
            'MeanAbsoluteBGCOVErrorFromSubjectClean_percentagePoints', ...
            'MeanResidual_MeanActivity_AllSpheres_percent', ...
            'MeanAbsoluteResidual_MeanActivity_AllSpheres_percent', ...
            'MeanResidual_MaxActivity_AllSpheres_percent', ...
            'MeanAbsoluteResidual_MaxActivity_AllSpheres_percent', ...
            'MeanResidual_RCmean_AllSpheres_percent','MeanResidual_RCmax_AllSpheres_percent', ...
            'MeanResidual_SNR_AllSpheres_percent','MeanResidual_CNR_AllSpheres_percent', ...
            'MeanResidual_12mm_MeanActivity_percent','MeanAbsoluteResidual_12mm_MeanActivity_percent', ...
            'MaxAbsoluteResidual_12mm_MeanActivity_percent', ...
            'MeanResidual_9mm_MeanActivity_percent','MeanAbsoluteResidual_9mm_MeanActivity_percent', ...
            'MaxAbsoluteResidual_9mm_MeanActivity_percent','MeanResidual_9mm_MaxActivity_percent', ...
            'MeanAbsoluteResidual_9mm_MaxActivity_percent','MaxAbsoluteResidual_9mm_MaxActivity_percent'});
        Summary = [Summary; row]; %#ok<AGROW>
    end
end

%% ========================================================================
% 9. Write CSV results
% =========================================================================
quantCsv = fullfile(resultsRoot,'Denoising_AllSubjects_Quantitative_Metrics.csv');
bgCsv = fullfile(resultsRoot,'Denoising_AllSubjects_Background_Metrics.csv');
qcCsv = fullfile(resultsRoot,'Denoising_AllSubjects_QC_Metrics.csv');
pctCsv = fullfile(resultsRoot,'Denoising_AllSubjects_Percentiles_P0_P100.csv');
summaryCsv = fullfile(resultsRoot,'Denoising_AllSubjects_Filter_Severity_Summary.csv');
auditCsv = fullfile(resultsRoot,'Denoising_AllSubjects_Subject_File_Audit.csv');

writetable(QuantAll,quantCsv);
writetable(BackgroundAll,bgCsv);
writetable(QC,qcCsv);
writetable(PctAll,pctCsv);
writetable(Summary,summaryCsv);
writetable(SubjectFileAudit,auditCsv);

assert(isfile(quantCsv) && isfile(bgCsv) && isfile(qcCsv) && isfile(pctCsv) && isfile(summaryCsv) && isfile(auditCsv), ...
    'One or more denoising batch CSV files were not created.');

%% ========================================================================
% 10. Completion
% =========================================================================
elapsed = toc(batchTimer);
fprintf('\n============================================================\n');
fprintf(' FULL DENOISING BATCH COMPLETE\n');
fprintf('============================================================\n');
fprintf('Subjects                     : 20 / 20\n');
fprintf('Noisy PET inputs             : 600\n');
fprintf('Denoised PET outputs         : %d\n',numel(savedPET));
fprintf('Existing outputs reused      : %d\n',nReusedOutputs);
fprintf('New outputs generated        : %d\n',nGeneratedOutputs);
fprintf('Quantitative rows            : %d\n',height(QuantAll));
fprintf('Background rows              : %d\n',height(BackgroundAll));
fprintf('QC rows                      : %d\n',height(QC));
fprintf('Percentile rows              : %d\n',height(PctAll));
fprintf('Filter/severity summary rows : %d\n',height(Summary));
fprintf('Paired 3-filter design       : PASSED\n');
fprintf('ROI masks modified           : NO\n');
fprintf('PET resampled                : NO\n');
fprintf('Negative values clipped      : NO\n');
fprintf('Total runtime                : %.2f minutes\n',elapsed/60);
fprintf('\nResults folder:\n%s\n',resultsRoot);
fprintf('\nSaved MATLAB script:\n%s\n',savedScriptPath);
fprintf('============================================================\n\n');
disp(Summary);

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
