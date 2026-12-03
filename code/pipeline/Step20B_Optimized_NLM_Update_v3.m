function Step20B_Optimized_NLM_Update_v3()
% Step20B_Optimized_NLM_Update_v3
%
% RIDER PHANTOM PET/CT — FINAL OPTIMIZED NLM UPDATE
% =============================================================
%
% PURPOSE
% -------
% Replace ONLY the previously generated NLM denoising outputs with the
% optimized severity-specific NLM parameters established by the dedicated
% Subject-1 optimization pilot:
%
%   Moderate   : h = 0.60 x measured noisy background RMS SD
%   High       : h = 0.70 x measured noisy background RMS SD
%   Very_High  : h = 0.80 x measured noisy background RMS SD
%
% Everything else is kept intact:
%   - the same 600 existing noisy PET inputs are used;
%   - the same fixed PET-space ROI masks are used;
%   - Gaussian outputs are NEVER regenerated or modified;
%   - Bilateral outputs are NEVER regenerated or modified;
%   - PET is never resampled;
%   - negative PET values are not clipped;
%   - no registration or ROI perturbation is mixed into this branch;
%   - the original paired design is retained.
%
% EFFICIENCY
% ----------
% This script DOES NOT rerun the full three-filter batch.
% It:
%   1) preserves the old h=1.00 NLM images in a superseded folder;
%   2) generates/reuses only the 600 optimized NLM images;
%   3) keeps the existing Clean, Noisy, Gaussian and Bilateral CSV rows
%      exactly as they were;
%   4) replaces only NLM rows in the final CSV tables;
%   5) rebuilds the 9-row filter x severity summary.
%
% RESUME SAFETY
% -------------
% On the first run the old NLM folders are MOVED (not copied) into:
%
%   I:\1.Rider Project\Denoising_Perturbation_Batch\
%       Superseded_NLM_h1_00\
%
% Moving is fast and preserves the original NIfTIs without duplicating them.
% A marker file records that the archive step has been completed.
%
% If this script is interrupted after that point, rerun the same function.
% Existing optimized NLM outputs are geometry-checked and reused; only
% missing optimized NLM outputs are generated.
%
% FINAL MAIN RESULTS
% ------------------
% The standard result filenames remain unchanged:
%
%   Denoising_AllSubjects_Quantitative_Metrics.csv
%   Denoising_AllSubjects_Background_Metrics.csv
%   Denoising_AllSubjects_QC_Metrics.csv
%   Denoising_AllSubjects_Percentiles_P0_P100.csv
%   Denoising_AllSubjects_Filter_Severity_Summary.csv
%   Denoising_AllSubjects_Subject_File_Audit.csv   [left unchanged]
%
% The pre-optimization CSV files are backed up once before replacement.
%
% REQUIREMENTS
% ------------
% MATLAB Image Processing Toolbox:
%   niftiinfo, niftiread, niftiwrite, padarray, imboxfilt3
%
% -------------------------------------------------------------------------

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

supersededNLMRoot = fullfile(batchRoot,'Superseded_NLM_h1_00');
supersededResultsRoot = fullfile(resultsRoot,'Superseded_PreOptimized_NLM');
markerPath = fullfile(supersededNLMRoot,'NLM_h1_00_ARCHIVED.txt');
nlmPathMapCsv = fullfile(supersededNLMRoot,'NLM_h1_00_Original_Path_Map.csv');

assert(isfolder(projectRoot),'Project root not found:\n%s',projectRoot);
assert(isfolder(rawRoot),'Raw-data root not found:\n%s',rawRoot);
assert(isfolder(noiseBatchRoot),'Noise perturbation batch not found:\n%s',noiseBatchRoot);
assert(isfolder(batchRoot),'Denoising batch root not found:\n%s',batchRoot);
assert(isfolder(resultsRoot),'Denoising Results folder not found:\n%s',resultsRoot);

%% ========================================================================
% 2. LOCKED design and optimized NLM parameters
% =========================================================================
subjects = 1:20;
severityNames = ["Moderate","High","Very_High"];
targetCOV = [15 20 25];
nRealizations = 10;
seedFor = @(subject,r) subject*1000 + r;

nlmSearchRadius_vox = 1;
nlmPatchRadius_vox = 1;
nlmHFactors = [0.60 0.70 0.80];

parameterDescription = "NLM h factor x noisy BG SD";

fprintf('\n============================================================\n');
fprintf(' RIDER OPTIMIZED NLM-ONLY 20-SUBJECT UPDATE\n');
fprintf('============================================================\n');
fprintf('Noisy PET inputs               : 600\n');
fprintf('NLM outputs to represent       : 600\n');
fprintf('Moderate NLM h factor          : 0.60 x noisy BG SD\n');
fprintf('High NLM h factor              : 0.70 x noisy BG SD\n');
fprintf('Very High NLM h factor         : 0.80 x noisy BG SD\n');
fprintf('Gaussian regenerated           : NO\n');
fprintf('Bilateral regenerated          : NO\n');
fprintf('ROI masks modified             : NO\n');
fprintf('PET resampled                  : NO\n');
fprintf('Negative clipping              : NO\n');
fprintf('============================================================\n\n');

%% ========================================================================
% 3. Discover the existing denoised PET files robustly
% =========================================================================
% Current file locations are discovered recursively rather than assumed.
% Only exact full-batch filenames are accepted; pilot and superseded folders
% are excluded.

fprintf('Discovering existing full-batch denoised PET files...\n');

activeFileMap = discoverActiveDenoisedPETs(projectRoot);

[gaussianCount,gaussianMissing] = countFilterKeys( ...
    activeFileMap,subjects,severityNames,nRealizations,"Gaussian");
[bilateralCount,bilateralMissing] = countFilterKeys( ...
    activeFileMap,subjects,severityNames,nRealizations,"Bilateral");
[currentNLMCount,currentNLMMissing] = countFilterKeys( ...
    activeFileMap,subjects,severityNames,nRealizations,"NLM");

assert(gaussianCount==600, ...
    ['Expected 600 existing Gaussian outputs; found %d after recursive ' ...
     'project-wide discovery. First missing key: %s'], ...
    gaussianCount,firstOrNone(gaussianMissing));
assert(bilateralCount==600, ...
    ['Expected 600 existing Bilateral outputs; found %d after recursive ' ...
     'project-wide discovery. First missing key: %s'], ...
    bilateralCount,firstOrNone(bilateralMissing));

fprintf('Existing Gaussian discovered  : %d\n',gaussianCount);
fprintf('Existing Bilateral discovered : %d\n',bilateralCount);
fprintf('Existing active NLM discovered: %d\n\n',currentNLMCount);

% Standard CSV paths.
quantCsv = fullfile(resultsRoot,'Denoising_AllSubjects_Quantitative_Metrics.csv');
bgCsv = fullfile(resultsRoot,'Denoising_AllSubjects_Background_Metrics.csv');
qcCsv = fullfile(resultsRoot,'Denoising_AllSubjects_QC_Metrics.csv');
pctCsv = fullfile(resultsRoot,'Denoising_AllSubjects_Percentiles_P0_P100.csv');
summaryCsv = fullfile(resultsRoot,'Denoising_AllSubjects_Filter_Severity_Summary.csv');
auditCsv = fullfile(resultsRoot,'Denoising_AllSubjects_Subject_File_Audit.csv');

requiredCsv = {quantCsv,bgCsv,qcCsv,pctCsv,summaryCsv,auditCsv};
for k = 1:numel(requiredCsv)
    assert(isfile(requiredCsv{k}),'Required existing result CSV not found:\n%s',requiredCsv{k});
end

%% ========================================================================
% 4. Load original result tables and verify expected completed-batch counts
% =========================================================================
% These tables are the authoritative completed three-filter results before
% optimized NLM replacement. TextType=string keeps table concatenation with
% newly generated rows consistent.
oldQuant = readtable(quantCsv,'TextType','string');
oldBG = readtable(bgCsv,'TextType','string');
oldQC = readtable(qcCsv,'TextType','string');
oldPct = readtable(pctCsv,'TextType','string');
oldAudit = readtable(auditCsv,'TextType','string');

assert(height(oldQuant)==14520,'Existing quantitative table is not the expected completed batch.');
assert(height(oldBG)==2420,'Existing background table is not the expected completed batch.');
assert(height(oldQC)==1800,'Existing QC table is not the expected completed batch.');
assert(height(oldPct)==19360,'Existing percentile table is not the expected completed batch.');
assert(height(oldAudit)==20,'Existing subject-file audit does not contain 20 subjects.');

% Every completed noisy realization must have exactly three filters.
[G0,~,~] = findgroups(oldQC.Subject,oldQC.Severity,oldQC.Realization);
oldPairCounts = splitapply(@numel,oldQC.Filter,G0);
assert(numel(oldPairCounts)==600 && all(oldPairCounts==3), ...
    'Existing three-filter paired-design audit failed. Nothing was changed.');

%% ========================================================================
% 5. Back up the pre-optimization result CSV files ONCE
% =========================================================================
if ~isfolder(supersededResultsRoot)
    mkdir(supersededResultsRoot);
end

backupNames = { ...
    'Denoising_AllSubjects_Quantitative_Metrics.csv', ...
    'Denoising_AllSubjects_Background_Metrics.csv', ...
    'Denoising_AllSubjects_QC_Metrics.csv', ...
    'Denoising_AllSubjects_Percentiles_P0_P100.csv', ...
    'Denoising_AllSubjects_Filter_Severity_Summary.csv', ...
    'Denoising_AllSubjects_Subject_File_Audit.csv'};

for k = 1:numel(backupNames)
    src = fullfile(resultsRoot,backupNames{k});
    dst = fullfile(supersededResultsRoot,backupNames{k});
    if ~isfile(dst)
        copyfile(src,dst,'f');
    end
end

%% ========================================================================
% 6. Archive the old h=1.00 NLM NIfTIs ONCE
% =========================================================================
% The current physical location of every old NLM image is captured before
% movement. Optimized NLM images are later written back to those same
% locations, so the user's existing folder organization is preserved.

if ~isfolder(supersededNLMRoot)
    mkdir(supersededNLMRoot);
end

if ~isfile(nlmPathMapCsv)
    assert(~isfile(markerPath), ...
        'Archive marker exists but original NLM path map is missing.');

    assert(currentNLMCount==600, ...
        ['The first optimized-NLM archive pass requires 600 active old NLM ' ...
         'files. Discovered %d. Nothing was moved by this v3 run.'], ...
        currentNLMCount);

    Subject = zeros(600,1);
    Severity = strings(600,1);
    Realization = zeros(600,1);
    OriginalPath = strings(600,1);
    ArchivePath = strings(600,1);

    row = 0;
    for subject = subjects
        for s = 1:numel(severityNames)
            severity = severityNames(s);
            for r = 1:nRealizations
                row = row + 1;
                key = denoisedKey(subject,severity,r,"NLM");
                assert(isKey(activeFileMap,key),'Missing active old-NLM key: %s',key);

                originalPath = string(activeFileMap(key));
                archivePath = string(fullfile( ...
                    supersededNLMRoot, ...
                    sprintf('Subject_%02d',subject), ...
                    char(severity), ...
                    'NLM', ...
                    sprintf('Subject_%02d_NLM_%s_R%02d_PET.nii.gz', ...
                        subject,char(severity),r)));

                Subject(row) = subject;
                Severity(row) = severity;
                Realization(row) = r;
                OriginalPath(row) = originalPath;
                ArchivePath(row) = archivePath;
            end
        end
    end

    NLMPathMap = table(Subject,Severity,Realization,OriginalPath,ArchivePath);
    writetable(NLMPathMap,nlmPathMapCsv);
else
    NLMPathMap = readtable(nlmPathMapCsv,'TextType','string');
end

assert(height(NLMPathMap)==600,'NLM original-path map must contain 600 rows.');

if ~isfile(markerPath)
    fprintf('Archiving old h=1.00 NLM PETs...\n');

    for k = 1:height(NLMPathMap)
        srcPath = char(NLMPathMap.OriginalPath(k));
        dstPath = char(NLMPathMap.ArchivePath(k));

        srcExists = isfile(srcPath);
        dstExists = isfile(dstPath);

        assert(~(srcExists && dstExists), ...
            'Both original and archived old-NLM files exist:\n%s\n%s', ...
            srcPath,dstPath);

        if dstExists
            continue;
        end

        assert(srcExists, ...
            ['Old NLM file is absent from both its discovered original location ' ...
             'and archive location:\n%s\n%s'],srcPath,dstPath);

        dstDir = fileparts(dstPath);
        if ~isfolder(dstDir)
            mkdir(dstDir);
        end

        [ok,msg] = movefile(srcPath,dstPath);
        assert(ok,'Could not archive old NLM file:\n%s\n%s',srcPath,msg);
    end

    archiveCount = 0;
    for k = 1:height(NLMPathMap)
        archiveCount = archiveCount + isfile(char(NLMPathMap.ArchivePath(k)));
    end
    assert(archiveCount==600, ...
        'Old-NLM archive verification failed: expected 600, found %d.',archiveCount);

    fid = fopen(markerPath,'w');
    assert(fid~=-1,'Could not create archive marker:\n%s',markerPath);
    fprintf(fid,'Old NLM configuration archived before optimized update.\n');
    fprintf(fid,'Old factors: Moderate=1.00, High=1.00, Very_High=1.00 x noisy BG SD.\n');
    fprintf(fid,'New factors: Moderate=0.60, High=0.70, Very_High=0.80 x noisy BG SD.\n');
    fprintf(fid,'Old NLM file count: 600.\n');
    fprintf(fid,'Gaussian and Bilateral outputs were not moved or modified.\n');
    fclose(fid);

    fprintf('Old NLM archive PASS: 600 PETs preserved.\n\n');
else
    archiveCount = 0;
    for k = 1:height(NLMPathMap)
        archiveCount = archiveCount + isfile(char(NLMPathMap.ArchivePath(k)));
    end
    assert(archiveCount==600, ...
        'Archive marker exists but only %d/600 archived old-NLM files are present.', ...
        archiveCount);
    fprintf('Archive marker found: all 600 old NLM PETs are preserved.\n\n');
end

%% ========================================================================
% 7. Discover and pre-audit all 600 original noisy PET inputs
% =========================================================================
noisyInputMap = containers.Map('KeyType','char','ValueType','char');
noiseCandidates = dir(fullfile(noiseBatchRoot,'**','*.nii*'));

for k = 1:numel(noiseCandidates)
    if noiseCandidates(k).isdir
        continue;
    end

    tok = regexp(noiseCandidates(k).name, ...
        '^Subject_(\d+)_Noise_(Moderate|High|Very_High)_R(\d+)_PET\.nii(?:\.gz)?$', ...
        'tokens','once');

    if isempty(tok)
        continue;
    end

    subjFound = str2double(tok{1});
    sevFound = tok{2};
    realFound = str2double(tok{3});

    if subjFound < 1 || subjFound > 20 || realFound < 1 || realFound > 10
        continue;
    end

    key = sprintf('S%02d|%s|R%02d',subjFound,sevFound,realFound);
    candidatePath = fullfile(noiseCandidates(k).folder,noiseCandidates(k).name);

    if isKey(noisyInputMap,key)
        error('Duplicate noisy PET experimental key %s:\n%s\n%s', ...
            key,noisyInputMap(key),candidatePath);
    end

    noisyInputMap(key) = candidatePath;
end

assert(noisyInputMap.Count==600, ...
    'Expected exactly 600 validated noisy PET inputs; resolved %d.',noisyInputMap.Count);

for subject = subjects
    for s = 1:numel(severityNames)
        for r = 1:nRealizations
            key = sprintf('S%02d|%s|R%02d',subject,char(severityNames(s)),r);
            assert(isKey(noisyInputMap,key),'Missing noisy input key: %s',key);
        end
    end
end

fprintf('Noisy-input pre-audit PASS: all 600 inputs uniquely resolved.\n\n');

%% ========================================================================
% 8. Preserve the completed tables as row-order templates
% =========================================================================
% The final tables begin as exact copies of the existing completed batch.
% Later, ONLY the old Denoised/NLM rows are replaced in place. This preserves
% the original row order and every Clean/Noisy/Gaussian/Bilateral value.
oldQuantNLM = oldQuant.State=="Denoised" & oldQuant.Filter=="NLM";
oldBGNLM = oldBG.State=="Denoised" & oldBG.Filter=="NLM";
oldQCNLM = oldQC.Filter=="NLM";
oldPctNLM = oldPct.State=="Denoised" & oldPct.Filter=="NLM";

assert(nnz(oldQuantNLM)==3600,'Expected 3600 old NLM quantitative rows.');
assert(nnz(oldBGNLM)==600,'Expected 600 old NLM background rows.');
assert(nnz(oldQCNLM)==600,'Expected 600 old NLM QC rows.');
assert(nnz(oldPctNLM)==4800,'Expected 4800 old NLM percentile rows.');

QuantAll = oldQuant;
BackgroundAll = oldBG;
QC = oldQC;
PctAll = oldPct;

fprintf('Existing completed tables loaded as fixed templates.\n');
fprintf('Only the 3600/600/600/4800 old NLM rows will be replaced.\n\n');

%% ========================================================================
% 9. Generate/reuse ONLY optimized NLM outputs and quantify them
% =========================================================================
NewNLMQuant = table();
NewNLMBG = table();
NewNLMQC = table();
NewNLMPct = table();

nGenerated = 0;
nReused = 0;

for subject = subjects
    subjectTimer = tic;

    subjectFolder = fullfile(rawRoot,sprintf('Subject %d',subject),'PET');
    assert(isfolder(subjectFolder),'Subject %02d PET folder not found:\n%s',subject,subjectFolder);

    [petPath,maskPath] = findSubjectFiles(subjectFolder,subject);

    pInfo = niftiinfo(petPath);
    mInfo = niftiinfo(maskPath);

    cleanPET = double(squeeze(niftiread(pInfo)))/1000; % kBq/mL
    M = uint8(squeeze(niftiread(mInfo)));

    assert(ndims(cleanPET)==3 && ndims(M)==3, ...
        'Subject %02d PET/mask must be 3-D.',subject);
    assert(isequal(size(cleanPET),size(M)), ...
        'Subject %02d PET/mask matrix mismatch.',subject);
    assert(all(isfinite(cleanPET(:))), ...
        'Subject %02d clean PET contains non-finite voxels.',subject);

    spacing = double(pInfo.PixelDimensions(1:3));
    maskSpacing = double(mInfo.PixelDimensions(1:3));
    assert(all(abs(spacing-maskSpacing)<1e-9), ...
        'Subject %02d PET/mask spacing mismatch.',subject);
    assert(all(ismember(0:8,double(unique(M(:)))')), ...
        'Subject %02d mask does not contain labels 0-8.',subject);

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

    [cleanHot,cleanBG,~] = quantifyPET( ...
        cleanPET,M,voxelVolume_mL,ExpectedHot,ExpectedBG,TrueTBR);

    fprintf('Subject %02d / 20\n',subject);

    for s = 1:numel(severityNames)
        severity = severityNames(s);
        nlmFactor = nlmHFactors(s);

        for r = 1:nRealizations
            seed = seedFor(subject,r);
            noisyKey = sprintf('S%02d|%s|R%02d',subject,char(severity),r);
            noisyPath = noisyInputMap(noisyKey);

            nInfo = niftiinfo(noisyPath);
            noisyPET = double(squeeze(niftiread(nInfo)))/1000;

            assert(isequal(size(noisyPET),size(cleanPET)), ...
                'Subject %02d %s R%02d noisy PET matrix mismatch.', ...
                subject,severity,r);
            assert(all(isfinite(noisyPET(:))), ...
                'Subject %02d %s R%02d noisy PET contains non-finite voxels.', ...
                subject,severity,r);

            noisySpacing = double(nInfo.PixelDimensions(1:3));
            assert(all(abs(noisySpacing-spacing)<1e-9), ...
                'Subject %02d %s R%02d noisy PET spacing mismatch.', ...
                subject,severity,r);

            [noisyHot,noisyBG,~] = quantifyPET( ...
                noisyPET,M,voxelVolume_mL,ExpectedHot,ExpectedBG,TrueTBR);

            noisyBGsd = noisyBG.BackgroundSD_kBq_mL;
            assert(noisyBGsd>0, ...
                'Subject %02d %s R%02d noisy BG SD must be positive.', ...
                subject,severity,r);

            nlmH = nlmFactor * noisyBGsd;
            mapIdx = NLMPathMap.Subject==subject & ...
                NLMPathMap.Severity==severity & ...
                NLMPathMap.Realization==r;
            assert(nnz(mapIdx)==1, ...
                'NLM original-path map lookup failed for S%02d %s R%02d.', ...
                subject,severity,r);

            outGz = char(NLMPathMap.OriginalPath(mapIdx));
            outDir = fileparts(outGz);
            if ~isfolder(outDir)
                mkdir(outDir);
            end

            if endsWith(outGz,'.nii.gz','IgnoreCase',true)
                outBase = outGz(1:end-7);
            elseif endsWith(outGz,'.nii','IgnoreCase',true)
                outBase = outGz(1:end-4);
            else
                error('Unexpected optimized NLM output extension:')
%s',outGz);
            end

            if isfile(outGz)
                % Resume-safe reuse: after the archive marker exists, any
                % NLM file in the active NLM folder belongs to this optimized
                % update.
                dInfo = niftiinfo(outGz);
                denPET = double(squeeze(niftiread(dInfo)))/1000;

                assert(isequal(size(denPET),size(cleanPET)), ...
                    'Existing optimized NLM PET matrix mismatch:\n%s',outGz);
                denSpacing = double(dInfo.PixelDimensions(1:3));
                assert(all(abs(denSpacing-spacing)<1e-9), ...
                    'Existing optimized NLM PET spacing mismatch:\n%s',outGz);
                assert(all(isfinite(denPET(:))), ...
                    'Existing optimized NLM PET contains non-finite voxels:\n%s',outGz);

                nReused = nReused + 1;
                status = "REUSED";
            else
                denPET = nlmFilter3D( ...
                    noisyPET,nlmSearchRadius_vox,nlmPatchRadius_vox,nlmH);

                assert(all(isfinite(denPET(:))), ...
                    'Optimized NLM produced non-finite voxels for S%02d %s R%02d.', ...
                    subject,severity,r);

                outInfo = nInfo;
                outInfo.Datatype = 'single';
                outInfo.BitsPerPixel = 32;
                if isfield(outInfo,'MultiplicativeScaling')
                    outInfo.MultiplicativeScaling = 1;
                end
                if isfield(outInfo,'AdditiveOffset')
                    outInfo.AdditiveOffset = 0;
                end

                niftiwrite(single(denPET*1000),outBase,outInfo,'Compressed',true);
                assert(isfile(outGz),'Failed to save optimized NLM PET:\n%s',outGz);

                nGenerated = nGenerated + 1;
                status = "NEW";
            end

            [Hd,Bd,Pd] = quantifyPET( ...
                denPET,M,voxelVolume_mL,ExpectedHot,ExpectedBG,TrueTBR);

            % -------------------------------------------------------------
            % Quantitative table — same schema as completed full batch
            % -------------------------------------------------------------
            Hd.Subject = repmat(subject,height(Hd),1);
            Hd.State = repmat("Denoised",height(Hd),1);
            Hd.Filter = repmat("NLM",height(Hd),1);
            Hd.Severity = repmat(severity,height(Hd),1);
            Hd.TargetBackgroundCOV_percent = repmat(targetCOV(s),height(Hd),1);
            Hd.Realization = repmat(r,height(Hd),1);
            Hd.Seed = repmat(seed,height(Hd),1);
            Hd.DaysSinceAssay = repmat(daysSinceAssay,height(Hd),1);
            Hd.FilterParameterFactor = repmat(nlmFactor,height(Hd),1);
            Hd.FilterParameterDescription = repmat(parameterDescription,height(Hd),1);
            Hd = addEmptyComparisonColumns(Hd);
            Hd = addDenoisedComparisonColumns(Hd,noisyHot,cleanHot);
            NewNLMQuant = [NewNLMQuant; Hd]; %#ok<AGROW>

            % -------------------------------------------------------------
            % Background table — same schema as completed full batch
            % -------------------------------------------------------------
            Bd.Subject = subject;
            Bd.State = "Denoised";
            Bd.Filter = "NLM";
            Bd.Severity = severity;
            Bd.TargetBackgroundCOV_percent = targetCOV(s);
            Bd.Realization = r;
            Bd.Seed = seed;
            Bd.DaysSinceAssay = daysSinceAssay;
            Bd.FilterParameterFactor = nlmFactor;
            Bd.FilterParameterDescription = parameterDescription;
            Bd = addEmptyBackgroundComparisonColumns(Bd);
            Bd.DeltaFromNoisy_BGMean_percent = pctChange( ...
                Bd.BackgroundMean_kBq_mL,noisyBG.BackgroundMean_kBq_mL);
            Bd.DeltaFromNoisy_BGSD_percent = pctChange( ...
                Bd.BackgroundSD_kBq_mL,noisyBG.BackgroundSD_kBq_mL);
            Bd.DeltaFromNoisy_BGCOV_percent = pctChange( ...
                Bd.BackgroundCOV_percent,noisyBG.BackgroundCOV_percent);
            Bd.ResidualFromClean_BGMean_percent = pctChange( ...
                Bd.BackgroundMean_kBq_mL,cleanBG.BackgroundMean_kBq_mL);
            Bd.ResidualFromClean_BGSD_percent = pctChange( ...
                Bd.BackgroundSD_kBq_mL,cleanBG.BackgroundSD_kBq_mL);
            Bd.ResidualFromClean_BGCOV_percent = pctChange( ...
                Bd.BackgroundCOV_percent,cleanBG.BackgroundCOV_percent);
            NewNLMBG = [NewNLMBG; Bd]; %#ok<AGROW>

            % -------------------------------------------------------------
            % Percentiles — same schema as completed full batch
            % -------------------------------------------------------------
            Pd.Subject = repmat(subject,height(Pd),1);
            Pd.State = repmat("Denoised",height(Pd),1);
            Pd.Filter = repmat("NLM",height(Pd),1);
            Pd.Severity = repmat(severity,height(Pd),1);
            Pd.TargetBackgroundCOV_percent = repmat(targetCOV(s),height(Pd),1);
            Pd.Realization = repmat(r,height(Pd),1);
            Pd.Seed = repmat(seed,height(Pd),1);
            Pd.DaysSinceAssay = repmat(daysSinceAssay,height(Pd),1);
            Pd.FilterParameterFactor = repmat(nlmFactor,height(Pd),1);
            Pd.FilterParameterDescription = repmat(parameterDescription,height(Pd),1);
            NewNLMPct = [NewNLMPct; Pd]; %#ok<AGROW>

            % -------------------------------------------------------------
            % QC — same schema as completed full batch
            % -------------------------------------------------------------
            qcRow = table(subject,severity,targetCOV(s),r,seed,"NLM", ...
                nlmFactor,parameterDescription, ...
                noisyBG.BackgroundMean_kBq_mL, ...
                noisyBG.BackgroundSD_kBq_mL, ...
                noisyBG.BackgroundCOV_percent, ...
                Bd.BackgroundMean_kBq_mL, ...
                Bd.BackgroundSD_kBq_mL, ...
                Bd.BackgroundCOV_percent, ...
                cleanBG.BackgroundCOV_percent, ...
                Bd.BackgroundCOV_percent-cleanBG.BackgroundCOV_percent, ...
                nnz(noisyPET<0), ...
                nnz(denPET<0), ...
                100*nnz(denPET<0)/numel(denPET), ...
                NaN,nlmH,string(noisyPath),string(outGz), ...
                'VariableNames',{ ...
                'Subject','Severity','TargetBackgroundCOV_percent', ...
                'Realization','Seed','Filter', ...
                'FilterParameterFactor','FilterParameterDescription', ...
                'Noisy_BGMean_kBq_mL','Noisy_BGSD_kBq_mL', ...
                'Noisy_BGCOV_percent','Denoised_BGMean_kBq_mL', ...
                'Denoised_BGSD_kBq_mL','Denoised_BGCOV_percent', ...
                'Clean_BGCOV_percent', ...
                'DenoisedMinusClean_COV_percentagePoints', ...
                'NoisyNegativeVoxelCount','DenoisedNegativeVoxelCount', ...
                'DenoisedNegativeVoxelFraction_percent', ...
                'BilateralRangeSigma_kBq_mL','NLM_h_kBq_mL', ...
                'NoisyPET_Path','DenoisedPET_Path'});

            NewNLMQC = [NewNLMQC; qcRow]; %#ok<AGROW>

            fprintf('  %-9s R%02d  h-factor %.2f  [%s]  BG COV %.2f%% -> %.2f%%\n', ...
                severity,r,nlmFactor,status, ...
                noisyBG.BackgroundCOV_percent,Bd.BackgroundCOV_percent);
        end
    end

    fprintf('Subject %02d complete in %.2f min.\n\n', ...
        subject,toc(subjectTimer)/60);
end

%% ========================================================================
% 10. NLM-only integrity checks
% =========================================================================
assert(height(NewNLMQuant)==3600, ...
    'Expected 3600 optimized NLM quantitative rows; found %d.',height(NewNLMQuant));
assert(height(NewNLMBG)==600, ...
    'Expected 600 optimized NLM background rows; found %d.',height(NewNLMBG));
assert(height(NewNLMQC)==600, ...
    'Expected 600 optimized NLM QC rows; found %d.',height(NewNLMQC));
assert(height(NewNLMPct)==4800, ...
    'Expected 4800 optimized NLM percentile rows; found %d.',height(NewNLMPct));

activeNLMCount = 0;
for k = 1:height(NLMPathMap)
    activeNLMCount = activeNLMCount + isfile(char(NLMPathMap.OriginalPath(k)));
end
assert(activeNLMCount==600, ...
    'Expected 600 active optimized NLM PETs at preserved locations; found %d.', ...
    activeNLMCount);

[G1,~,~] = findgroups(NewNLMQC.Subject,NewNLMQC.Severity,NewNLMQC.Realization);
newNLMCounts = splitapply(@numel,NewNLMQC.Filter,G1);
assert(numel(newNLMCounts)==600 && all(newNLMCounts==1), ...
    'Optimized NLM paired-key audit failed.');

% Verify exact parameter assignment.
assert(all(NewNLMQC.FilterParameterFactor(NewNLMQC.Severity=="Moderate")==0.60), ...
    'Moderate NLM factor audit failed.');
assert(all(NewNLMQC.FilterParameterFactor(NewNLMQC.Severity=="High")==0.70), ...
    'High NLM factor audit failed.');
assert(all(NewNLMQC.FilterParameterFactor(NewNLMQC.Severity=="Very_High")==0.80), ...
    'Very_High NLM factor audit failed.');

%% ========================================================================
% 11. Replace ONLY the old NLM rows IN PLACE
% =========================================================================
% Confirm schemas before replacement.
assert(isequal(QuantAll.Properties.VariableNames,NewNLMQuant.Properties.VariableNames), ...
    'Quantitative schema mismatch between existing and optimized NLM rows.');
assert(isequal(BackgroundAll.Properties.VariableNames,NewNLMBG.Properties.VariableNames), ...
    'Background schema mismatch between existing and optimized NLM rows.');
assert(isequal(QC.Properties.VariableNames,NewNLMQC.Properties.VariableNames), ...
    'QC schema mismatch between existing and optimized NLM rows.');
assert(isequal(PctAll.Properties.VariableNames,NewNLMPct.Properties.VariableNames), ...
    'Percentile schema mismatch between existing and optimized NLM rows.');

% Quantitative alignment by Subject/Severity/Realization/Label.
oldIdx = find(oldQuantNLM);
[oldQKeys,oldOrd] = sortrows(oldQuant(oldQuantNLM, ...
    {'Subject','Severity','Realization','Label'}), ...
    {'Subject','Severity','Realization','Label'});
[newQKeys,newOrd] = sortrows(NewNLMQuant(:, ...
    {'Subject','Severity','Realization','Label'}), ...
    {'Subject','Severity','Realization','Label'});
assert(isequal(oldQKeys,newQKeys),'Optimized NLM quantitative key alignment failed.');
oldIdx = oldIdx(oldOrd);
QuantAll(oldIdx,:) = NewNLMQuant(newOrd,:);

% Background alignment by Subject/Severity/Realization.
oldIdx = find(oldBGNLM);
[oldBKeys,oldOrd] = sortrows(oldBG(oldBGNLM, ...
    {'Subject','Severity','Realization'}), ...
    {'Subject','Severity','Realization'});
[newBKeys,newOrd] = sortrows(NewNLMBG(:, ...
    {'Subject','Severity','Realization'}), ...
    {'Subject','Severity','Realization'});
assert(isequal(oldBKeys,newBKeys),'Optimized NLM background key alignment failed.');
oldIdx = oldIdx(oldOrd);
BackgroundAll(oldIdx,:) = NewNLMBG(newOrd,:);

% QC alignment by Subject/Severity/Realization.
oldIdx = find(oldQCNLM);
[oldQCKeys,oldOrd] = sortrows(oldQC(oldQCNLM, ...
    {'Subject','Severity','Realization'}), ...
    {'Subject','Severity','Realization'});
[newQCKeys,newOrd] = sortrows(NewNLMQC(:, ...
    {'Subject','Severity','Realization'}), ...
    {'Subject','Severity','Realization'});
assert(isequal(oldQCKeys,newQCKeys),'Optimized NLM QC key alignment failed.');
oldIdx = oldIdx(oldOrd);
QC(oldIdx,:) = NewNLMQC(newOrd,:);

% Percentile alignment by Subject/Severity/Realization/Label.
oldIdx = find(oldPctNLM);
[oldPKeys,oldOrd] = sortrows(oldPct(oldPctNLM, ...
    {'Subject','Severity','Realization','Label'}), ...
    {'Subject','Severity','Realization','Label'});
[newPKeys,newOrd] = sortrows(NewNLMPct(:, ...
    {'Subject','Severity','Realization','Label'}), ...
    {'Subject','Severity','Realization','Label'});
assert(isequal(oldPKeys,newPKeys),'Optimized NLM percentile key alignment failed.');
oldIdx = oldIdx(oldOrd);
PctAll(oldIdx,:) = NewNLMPct(newOrd,:);

% Prove that every non-NLM row remained byte-for-byte equivalent at the
% MATLAB table-value level.
assert(isequaln(QuantAll(~oldQuantNLM,:),oldQuant(~oldQuantNLM,:)), ...
    'A non-NLM quantitative row changed unexpectedly.');
assert(isequaln(BackgroundAll(~oldBGNLM,:),oldBG(~oldBGNLM,:)), ...
    'A non-NLM background row changed unexpectedly.');
assert(isequaln(QC(~oldQCNLM,:),oldQC(~oldQCNLM,:)), ...
    'A Gaussian/Bilateral QC row changed unexpectedly.');
assert(isequaln(PctAll(~oldPctNLM,:),oldPct(~oldPctNLM,:)), ...
    'A non-NLM percentile row changed unexpectedly.');

assert(height(QuantAll)==14520,'Final quantitative row count mismatch.');
assert(height(BackgroundAll)==2420,'Final background row count mismatch.');
assert(height(QC)==1800,'Final QC row count mismatch.');
assert(height(PctAll)==19360,'Final percentile row count mismatch.');

% Revalidate final paired design: every noisy input has Gaussian+Bilateral+NLM.
[G2,~,~] = findgroups(QC.Subject,QC.Severity,QC.Realization);
finalPairCounts = splitapply(@numel,QC.Filter,G2);
assert(numel(finalPairCounts)==600 && all(finalPairCounts==3), ...
    'Final three-filter paired-design audit failed.');

% Verify the three filter identities are present for every key.
keys = unique(QC(:,{'Subject','Severity','Realization'}),'rows');
for k = 1:height(keys)
    idx = QC.Subject==keys.Subject(k) & ...
          QC.Severity==keys.Severity(k) & ...
          QC.Realization==keys.Realization(k);
    fset = sort(QC.Filter(idx));
    assert(isequal(fset,sort(["Gaussian";"Bilateral";"NLM"])), ...
        'Filter-set audit failed for S%02d %s R%02d.', ...
        keys.Subject(k),keys.Severity(k),keys.Realization(k));
end

%% ========================================================================
% 12. Rebuild the standard 9-row filter x severity summary
% =========================================================================
filterNames = ["Gaussian","Bilateral","NLM"];
Summary = table();

for f = 1:numel(filterNames)
    for s = 1:numel(severityNames)
        filterName = filterNames(f);
        severity = severityNames(s);

        qIdx = QuantAll.State=="Denoised" & ...
            QuantAll.Filter==filterName & QuantAll.Severity==severity;
        bgIdx = BackgroundAll.State=="Denoised" & ...
            BackgroundAll.Filter==filterName & BackgroundAll.Severity==severity;
        qcIdx = QC.Filter==filterName & QC.Severity==severity;

        parameterFactor = unique(QuantAll.FilterParameterFactor(qIdx));
        assert(numel(parameterFactor)==1);

        parameterDesc = unique(QuantAll.FilterParameterDescription(qIdx));
        assert(numel(parameterDesc)==1);

        q12 = qIdx & QuantAll.Label==5;
        q9 = qIdx & QuantAll.Label==6;

        row = table(filterName,severity,targetCOV(s), ...
            parameterFactor,parameterDesc, ...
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
            'VariableNames',{ ...
            'Filter','Severity','InputTargetCOV_percent', ...
            'FilterParameterFactor','FilterParameterDescription', ...
            'MeanDenoisedBGCOV_percent', ...
            'MeanAbsoluteBGCOVErrorFromSubjectClean_percentagePoints', ...
            'MeanResidual_MeanActivity_AllSpheres_percent', ...
            'MeanAbsoluteResidual_MeanActivity_AllSpheres_percent', ...
            'MeanResidual_MaxActivity_AllSpheres_percent', ...
            'MeanAbsoluteResidual_MaxActivity_AllSpheres_percent', ...
            'MeanResidual_RCmean_AllSpheres_percent', ...
            'MeanResidual_RCmax_AllSpheres_percent', ...
            'MeanResidual_SNR_AllSpheres_percent', ...
            'MeanResidual_CNR_AllSpheres_percent', ...
            'MeanResidual_12mm_MeanActivity_percent', ...
            'MeanAbsoluteResidual_12mm_MeanActivity_percent', ...
            'MaxAbsoluteResidual_12mm_MeanActivity_percent', ...
            'MeanResidual_9mm_MeanActivity_percent', ...
            'MeanAbsoluteResidual_9mm_MeanActivity_percent', ...
            'MaxAbsoluteResidual_9mm_MeanActivity_percent', ...
            'MeanResidual_9mm_MaxActivity_percent', ...
            'MeanAbsoluteResidual_9mm_MaxActivity_percent', ...
            'MaxAbsoluteResidual_9mm_MaxActivity_percent'});

        Summary = [Summary; row]; %#ok<AGROW>
    end
end

assert(height(Summary)==9,'Expected 9 filter/severity summary rows.');

%% ========================================================================
% 13. Final safety checks BEFORE overwriting the standard CSVs
% =========================================================================
% Confirm Gaussian/Bilateral source files are still exactly 600 each.
finalFileMap = discoverActiveDenoisedPETs(projectRoot);
[finalGaussianCount,finalGaussianMissing] = countFilterKeys( ...
    finalFileMap,subjects,severityNames,nRealizations,"Gaussian");
[finalBilateralCount,finalBilateralMissing] = countFilterKeys( ...
    finalFileMap,subjects,severityNames,nRealizations,"Bilateral");

assert(finalGaussianCount==600, ...
    'Gaussian file count changed unexpectedly. First missing key: %s', ...
    firstOrNone(finalGaussianMissing));
assert(finalBilateralCount==600, ...
    'Bilateral file count changed unexpectedly. First missing key: %s', ...
    firstOrNone(finalBilateralMissing));

% Confirm all final quantitative/filter parameter assignments.
assert(all(QuantAll.FilterParameterFactor( ...
    QuantAll.State=="Denoised" & QuantAll.Filter=="NLM" & QuantAll.Severity=="Moderate")==0.60));
assert(all(QuantAll.FilterParameterFactor( ...
    QuantAll.State=="Denoised" & QuantAll.Filter=="NLM" & QuantAll.Severity=="High")==0.70));
assert(all(QuantAll.FilterParameterFactor( ...
    QuantAll.State=="Denoised" & QuantAll.Filter=="NLM" & QuantAll.Severity=="Very_High")==0.80));

%% ========================================================================
% 14. Write final standard result CSVs
% =========================================================================
% The subject-file audit is deliberately left unchanged because the input
% PET/mask files and geometry have not changed.
writetable(QuantAll,quantCsv);
writetable(BackgroundAll,bgCsv);
writetable(QC,qcCsv);
writetable(PctAll,pctCsv);
writetable(Summary,summaryCsv);

assert(isfile(quantCsv) && isfile(bgCsv) && isfile(qcCsv) && ...
    isfile(pctCsv) && isfile(summaryCsv) && isfile(auditCsv), ...
    'One or more final denoising CSV files are missing after write.');

%% ========================================================================
% 15. Save an explicit optimized-NLM update audit
% =========================================================================
updateAudit = table( ...
    ["Moderate";"High";"Very_High"], ...
    [15;20;25], ...
    [1.00;1.00;1.00], ...
    [0.60;0.70;0.80], ...
    repmat(10,3,1), ...
    repmat(20,3,1), ...
    repmat(200,3,1), ...
    'VariableNames',{ ...
    'Severity','TargetBackgroundCOV_percent', ...
    'SupersededNLMFactor','OptimizedNLMFactor', ...
    'RealizationsPerSubject','Subjects','OptimizedNLMImages'});

updateAuditCsv = fullfile(resultsRoot,'Denoising_Optimized_NLM_Update_Audit.csv');
writetable(updateAudit,updateAuditCsv);

sourceScriptPath = [mfilename('fullpath') '.m'];
savedScriptPath = fullfile(batchRoot,'Step20B_Optimized_NLM_Update_v3.m');
if isfile(sourceScriptPath) && ~strcmpi(sourceScriptPath,savedScriptPath)
    copyfile(sourceScriptPath,savedScriptPath,'f');
end

%% ========================================================================
% 16. Completion
% =========================================================================
elapsed = toc(batchTimer);

fprintf('\n============================================================\n');
fprintf(' OPTIMIZED NLM UPDATE COMPLETE\n');
fprintf('============================================================\n');
fprintf('Superseded NLM PETs archived : 600\n');
fprintf('Optimized NLM PETs active    : %d\n',activeNLMCount);
fprintf('Optimized NLM newly generated: %d\n',nGenerated);
fprintf('Optimized NLM reused         : %d\n',nReused);
fprintf('Gaussian outputs unchanged   : %d\n',finalGaussianCount);
fprintf('Bilateral outputs unchanged  : %d\n',finalBilateralCount);
fprintf('Final quantitative rows      : %d\n',height(QuantAll));
fprintf('Final background rows        : %d\n',height(BackgroundAll));
fprintf('Final QC rows                : %d\n',height(QC));
fprintf('Final percentile rows        : %d\n',height(PctAll));
fprintf('Final summary rows           : %d\n',height(Summary));
fprintf('Paired 3-filter design       : PASSED\n');
fprintf('ROI masks modified           : NO\n');
fprintf('PET resampled                : NO\n');
fprintf('Negative values clipped      : NO\n');
fprintf('Runtime                      : %.2f minutes\n',elapsed/60);
fprintf('\nFinal Results folder:\n%s\n',resultsRoot);
fprintf('\nOld NLM archive:\n%s\n',supersededNLMRoot);
fprintf('\nPre-optimization result backup:\n%s\n',supersededResultsRoot);
fprintf('============================================================\n\n');

disp(Summary);

end


%% =========================================================================
% Robust recursive discovery of active full-batch denoised PET files
% =========================================================================
function fileMap = discoverActiveDenoisedPETs(projectRoot)

fileMap = containers.Map('KeyType','char','ValueType','char');
scanFolder(projectRoot);

    function scanFolder(folderPath)
        L = dir(folderPath);

        for i = 1:numel(L)
            nm = L(i).name;

            if L(i).isdir
                if strcmp(nm,'.') || strcmp(nm,'..')
                    continue;
                end

                child = fullfile(folderPath,nm);
                lowChild = lower(child);

                if contains(lowChild,'pilot_perturbation') || ...
                        contains(lowChild,'denoising_nlm_optimization_pilot') || ...
                        contains(lowChild,'superseded_nlm_h1_00') || ...
                        contains(lowChild,'superseded_preoptimized_nlm')
                    continue;
                end

                scanFolder(child);
                continue;
            end

            tok = regexp(nm, ...
                '^Subject_(\d+)_(Gaussian|Bilateral|NLM)_(Moderate|High|Very_High)_R(\d+)_PET\.nii(?:\.gz)?$', ...
                'tokens','once');

            if isempty(tok)
                continue;
            end

            subject = str2double(tok{1});
            filterName = string(tok{2});
            severity = string(tok{3});
            realization = str2double(tok{4});

            if subject<1 || subject>20 || realization<1 || realization>10
                continue;
            end

            key = denoisedKey(subject,severity,realization,filterName);
            fullPath = fullfile(folderPath,nm);

            if isKey(fileMap,key)
                error(['Duplicate full-batch denoising key discovered:\n%s\n%s\n' ...
                    'Key: %s'],fileMap(key),fullPath,key);
            end

            fileMap(key) = fullPath;
        end
    end

end


%% =========================================================================
% Count required experimental keys for one filter
% =========================================================================
function [nFound,missingKeys] = countFilterKeys( ...
    fileMap,subjects,severityNames,nRealizations,filterName)

nFound = 0;
missingKeys = strings(0,1);

for subject = subjects
    for s = 1:numel(severityNames)
        severity = severityNames(s);

        for r = 1:nRealizations
            key = denoisedKey(subject,severity,r,filterName);

            if isKey(fileMap,key)
                nFound = nFound + 1;
            else
                missingKeys(end+1,1) = string(key); %#ok<AGROW>
            end
        end
    end
end

end


%% =========================================================================
% Stable key for one denoised output
% =========================================================================
function key = denoisedKey(subject,severity,realization,filterName)

key = sprintf('S%02d|%s|R%02d|%s', ...
    subject,char(severity),realization,char(filterName));

end


%% =========================================================================
% Return first missing item for concise errors
% =========================================================================
function s = firstOrNone(items)

if isempty(items)
    s = '<none>';
else
    s = char(items(1));
end

end


%% =========================================================================
% Find subject native PET and PET-space label mask
% =========================================================================
function [petPath,maskPath] = findSubjectFiles(subjectFolder,subject)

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

    if isfile(testPath) && isValidLabelMask(testPath,petPath)
        maskPath = testPath;
        break;
    end
end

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
% Compact 3-D NLM filter — unchanged implementation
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

            patchMSE = imboxfilt3( ...
                D2,[patchSize patchSize patchSize], ...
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
% PET quantification + P0-P100 — unchanged definitions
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
H.BiasMean_percent = 100*(H.Mean_kBq_mL-ExpectedHot)/ExpectedHot;
H.BiasMax_percent = 100*(H.Maximum_kBq_mL-ExpectedHot)/ExpectedHot;
H.AbsoluteBiasMean_percent = abs(H.BiasMean_percent);
H.AbsoluteBiasMax_percent = abs(H.BiasMax_percent);

pNames = arrayfun(@(q)sprintf('P%d',q),0:100,'UniformOutput',false);

Pct = [ ...
    table(Label,ROI,Diameter_mm,VoxelCount,ROI_Volume_mL), ...
    array2table(P,'VariableNames',pNames)];

end


%% =========================================================================
% Standardized quantitative comparison columns — unchanged
% =========================================================================
function H = addEmptyComparisonColumns(H)

names = { ...
    'ResidualFromClean_MeanActivity_percent', ...
    'ResidualFromClean_MaxActivity_percent', ...
    'ResidualFromClean_TBRmean_percent', ...
    'ResidualFromClean_TBRmax_percent', ...
    'ResidualFromClean_RCmean_percent', ...
    'ResidualFromClean_RCmax_percent', ...
    'ResidualFromClean_SNR_percent', ...
    'ResidualFromClean_CNR_percent', ...
    'DeltaFromNoisy_MeanActivity_percent', ...
    'DeltaFromNoisy_MaxActivity_percent', ...
    'DeltaFromNoisy_TBRmean_percent', ...
    'DeltaFromNoisy_TBRmax_percent', ...
    'DeltaFromNoisy_RCmean_percent', ...
    'DeltaFromNoisy_RCmax_percent', ...
    'DeltaFromNoisy_SNR_percent', ...
    'DeltaFromNoisy_CNR_percent', ...
    'ResidualFromClean_CRCmean_percentagePoints', ...
    'ResidualFromClean_CRCmax_percentagePoints', ...
    'ResidualFromClean_BiasMean_percentagePoints', ...
    'ResidualFromClean_BiasMax_percentagePoints', ...
    'DeltaFromNoisy_CRCmean_percentagePoints', ...
    'DeltaFromNoisy_CRCmax_percentagePoints', ...
    'DeltaFromNoisy_BiasMean_percentagePoints', ...
    'DeltaFromNoisy_BiasMax_percentagePoints'};

for k = 1:numel(names)
    H.(names{k}) = nan(height(H),1);
end

end


function H = addDenoisedComparisonColumns(H,noisyHot,cleanHot)

metricPairs = { ...
    'MeanActivity','Mean_kBq_mL'; ...
    'MaxActivity','Maximum_kBq_mL'; ...
    'TBRmean','TBRmean'; ...
    'TBRmax','TBRmax'; ...
    'RCmean','RCmean'; ...
    'RCmax','RCmax'; ...
    'SNR','SNR'; ...
    'CNR','CNR'};

for m = 1:size(metricPairs,1)
    short = metricPairs{m,1};
    var = metricPairs{m,2};

    cleanNm = ['ResidualFromClean_' short '_percent'];
    noisyNm = ['DeltaFromNoisy_' short '_percent'];

    for L = 1:6
        hi = H.Label==L;
        ni = noisyHot.Label==L;
        ci = cleanHot.Label==L;

        H.(cleanNm)(hi) = pctChange(H.(var)(hi),cleanHot.(var)(ci));
        H.(noisyNm)(hi) = pctChange(H.(var)(hi),noisyHot.(var)(ni));
    end
end

pointPairs = { ...
    'CRCmean','CRCmean_percent'; ...
    'CRCmax','CRCmax_percent'; ...
    'BiasMean','BiasMean_percent'; ...
    'BiasMax','BiasMax_percent'};

for m = 1:size(pointPairs,1)
    short = pointPairs{m,1};
    var = pointPairs{m,2};

    cleanNm = ['ResidualFromClean_' short '_percentagePoints'];
    noisyNm = ['DeltaFromNoisy_' short '_percentagePoints'];

    for L = 1:6
        hi = H.Label==L;
        ni = noisyHot.Label==L;
        ci = cleanHot.Label==L;

        H.(cleanNm)(hi) = H.(var)(hi)-cleanHot.(var)(ci);
        H.(noisyNm)(hi) = H.(var)(hi)-noisyHot.(var)(ni);
    end
end

end


%% =========================================================================
% Standardized background comparison columns — unchanged
% =========================================================================
function B = addEmptyBackgroundComparisonColumns(B)

names = { ...
    'DeltaFromNoisy_BGMean_percent', ...
    'DeltaFromNoisy_BGSD_percent', ...
    'DeltaFromNoisy_BGCOV_percent', ...
    'ResidualFromClean_BGMean_percent', ...
    'ResidualFromClean_BGSD_percent', ...
    'ResidualFromClean_BGCOV_percent'};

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
