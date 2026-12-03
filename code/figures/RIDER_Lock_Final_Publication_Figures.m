function RIDER_Lock_Final_Publication_Figures()
% RIDER_Lock_Final_Publication_Figures
% -------------------------------------------------------------------------
% FINAL RIDER FIGURE LOCK SCRIPT
%
% Save this file EXACTLY as:
%   RIDER_Lock_Final_Publication_Figures.m
%
% Run with:
%   RIDER_Lock_Final_Publication_Figures
%
% IMPORTANT:
%   This version does NOT depend on any separate figure-generator script.
%   The independent review did not require changing the plotted scientific
%   data. The required figure changes were caption/traceability clarifications.
%   Therefore this script finds the existing final figure products, writes
%   the reviewed legends, performs production-file QC, hashes the files, and
%   creates an immutable timestamped lock snapshot.
%
%   It will NOT upscale a preview PNG and call it a publication figure.
%   For each figure, at least one production PDF/EPS or a >=590-dpi TIFF is
%   required before the figure is locked.
% -------------------------------------------------------------------------

clc;
close all;

%% SETTINGS
PROJECT_ROOT = 'I:\1.Rider Project';
EXPECTED_NFIG = 6;
MIN_TIFF_DPI = 590;
MAKE_READ_ONLY = true;

fprintf('\n============================================================\n');
fprintf(' RIDER FINAL PUBLICATION FIGURE LOCK\n');
fprintf('============================================================\n\n');

if ~isfolder(PROJECT_ROOT)
    error('Project root does not exist:\n%s', PROJECT_ROOT);
end

%% FIND THE ACTIVE FIGURE FOLDER AUTOMATICALLY
fprintf('Searching project for the current Figure 1-6 outputs...\n');

allPng = dir(fullfile(PROJECT_ROOT, '**', '*.png'));
allPdf = dir(fullfile(PROJECT_ROOT, '**', '*.pdf'));
allEps = dir(fullfile(PROJECT_ROOT, '**', '*.eps'));
allTif = [dir(fullfile(PROJECT_ROOT, '**', '*.tif')); ...
          dir(fullfile(PROJECT_ROOT, '**', '*.tiff'))];

candidateFolders = {};

allCandidates = [allPng; allPdf; allEps; allTif];
for k = 1:numel(allCandidates)
    if allCandidates(k).isdir
        continue;
    end

    fullName = fullfile(allCandidates(k).folder, allCandidates(k).name);
    lowPath = lower(fullName);

    if contains(lowPath, 'locked_final_') || ...
       contains(lowPath, '_prelock_backup_') || ...
       contains(lowPath, [filesep 'archive' filesep])
        continue;
    end

    if ~isempty(regexpi(allCandidates(k).name, 'figure[^0-9]*0*[1-6]([^0-9]|$)', 'once'))
        candidateFolders{end+1,1} = allCandidates(k).folder; %#ok<AGROW>
    end
end

if isempty(candidateFolders)
    error(['No Figure 1-6 files were found anywhere under:\n%s\n' ...
           'Check PROJECT_ROOT and rerun.'], PROJECT_ROOT);
end

candidateFolders = unique(candidateFolders);

% Score folders by how many distinct Figure numbers (1-6) they contain.
bestFolder = '';
bestScore = -inf;

for f = 1:numel(candidateFolders)
    folderNow = candidateFolders{f};
    score = 0;

    filesNow = [dir(fullfile(folderNow, '*.png')); ...
                dir(fullfile(folderNow, '*.pdf')); ...
                dir(fullfile(folderNow, '*.eps')); ...
                dir(fullfile(folderNow, '*.tif')); ...
                dir(fullfile(folderNow, '*.tiff'))];

    foundFig = false(1, EXPECTED_NFIG);

    for k = 1:numel(filesNow)
        for figNum = 1:EXPECTED_NFIG
            pat = sprintf('figure[^0-9]*0*%d([^0-9]|$)', figNum);
            if ~isempty(regexpi(filesNow(k).name, pat, 'once'))
                foundFig(figNum) = true;
            end
        end
    end

    score = sum(foundFig) * 100;

    lowFolder = lower(folderNow);
    if contains(lowFolder, 'publication')
        score = score + 20;
    end
    if contains(lowFolder, 'figure')
        score = score + 10;
    end

    if score > bestScore
        bestScore = score;
        bestFolder = folderNow;
    end
end

if isempty(bestFolder) || bestScore < EXPECTED_NFIG * 100
    fprintf('\nCandidate figure folders found:\n');
    for f = 1:numel(candidateFolders)
        fprintf('  %s\n', candidateFolders{f});
    end
    error(['Could not identify one folder containing all six figure numbers.\n' ...
           'Place/copy the six final figure outputs into one folder and rerun.']);
end

FIG_ROOT = bestFolder;
fprintf('Active figure folder identified as:\n  %s\n\n', FIG_ROOT);

%% CREATE BACKUP AND LOCK FOLDERS
stamp = char(datetime('now', 'Format', 'yyyyMMdd_HHmmss'));
BACKUP_ROOT = fullfile(FIG_ROOT, ['_PreLock_Backup_' stamp]);
LOCK_ROOT = fullfile(FIG_ROOT, ['LOCKED_FINAL_' stamp]);

mkdir(BACKUP_ROOT);
mkdir(LOCK_ROOT);

%% BACK UP EXISTING TOP-LEVEL FIGURE FILES
backupPatterns = {'Figure*.png','Figure*.pdf','Figure*.eps','Figure*.tif','Figure*.tiff', ...
                  'Figure_Legends*.txt','Input_Inventory*.csv','Run_Notes*.txt'};

nBackup = 0;
for p = 1:numel(backupPatterns)
    items = dir(fullfile(FIG_ROOT, backupPatterns{p}));
    for k = 1:numel(items)
        if items(k).isdir
            continue;
        end
        src = fullfile(items(k).folder, items(k).name);
        dst = fullfile(BACKUP_ROOT, items(k).name);
        copyfile(src, dst, 'f');
        nBackup = nBackup + 1;
    end
end

fprintf('Backed up %d current figure/support files to:\n  %s\n\n', ...
    nBackup, BACKUP_ROOT);

%% WRITE FINAL REVIEWED LEGENDS
legendPath = fullfile(FIG_ROOT, 'Figure_Legends_LOCKED.txt');
fid = fopen(legendPath, 'w', 'n', 'UTF-8');
if fid < 0
    error('Could not create:\n%s', legendPath);
end

fprintf(fid, ['Figure 1. Baseline recovery and quantitative repeatability across six hot-sphere analysis diameters in 20 repeated acquisitions of the same phantom. ' ...
    '(A) Arithmetic mean recovery coefficients based on mean and maximum activity (RCmean and RCmax); error bars represent sample standard deviation across the 20 acquisitions (N-1 normalization). ' ...
    'The dotted line marks a recovery coefficient of 1. ' ...
    '(B) Coefficient of variation (COV) of mean and maximum activity across acquisitions. Connecting lines guide the eye.\n\n']);

fprintf(fid, ['Figure 2. Baseline radiomic coefficient of variation (COV) across 20 repeated acquisitions for eight positive features, shown for (A) PET and (B) CT using an identical colour scale. ' ...
    'Cell labels give COV in percent. Intensity SD, within-ROI intensity standard deviation; GLCM, grey-level co-occurrence matrix; GLRLM, grey-level run-length matrix; GLSZM, grey-level size-zone matrix; SRE, short-run emphasis; SAE, small-area emphasis. ' ...
    'Kurtosis is Pearson non-excess kurtosis. Signed skewness and GLCM correlation, and HU-offset-sensitive CT mean and maximum, are excluded from this relative comparison. PET mean and maximum activity repeatability are shown in Figure 1.\n\n']);

fprintf(fid, ['Figure 3. Registration sensitivity of (A) mean and (B) maximum hot-sphere activity. ' ...
    'Curves show arithmetic mean absolute realization-level relative changes from the matching clean acquisition. ' ...
    'Each point includes 200 technical realizations (20 acquisitions, 10 realizations per acquisition), with equal acquisition contributions and realizations paired across severities. ' ...
    'Translation component limits were +/-2, +/-4 and +/-6 mm; rotation component limits were +/-1, +/-2 and +/-3 degrees for moderate, high and very high severity, respectively. No error bars are shown.\n\n']);

fprintf(fid, ['Figure 4. ROI-volume sensitivity with shrinkage and expansion shown separately. ' ...
    '(A,B) Arithmetic mean signed relative changes in mean activity for hot-sphere-only ROI perturbations, with background ROIs fixed. ' ...
    '(C,D) Mean signed changes in mean contrast recovery coefficient (CRCmean), in percentage points (pp), for background-only perturbations, with hot-sphere ROIs fixed. ' ...
    'ROI, region of interest. Curves correspond to requested volume adaptations of 10%%, 20%% and 28%%; achieved volumes are discretized to voxels. ' ...
    'Each point averages 200 technical configurations per experiment, direction and severity (20 acquisitions, 10 realizations per acquisition), with equal acquisition contributions. ' ...
    'Reference values come from the matching clean acquisition. No error bars are shown.\n\n']);

fprintf(fid, ['Figure 5. Background-noise perturbations. ' ...
    '(A) Arithmetic mean achieved background coefficient of variation (COV), shown by blue circles, compared with target values of 15%%, 20%% and 25%%, shown by open black squares. ' ...
    'Symbols are offset horizontally within each severity category for visibility. ' ...
    'Error bars represent +/-1 sample SD across 200 technical realization-level values and are not confidence intervals or variability across independent phantoms. ' ...
    '(B) Arithmetic mean absolute relative change in mean activity. ' ...
    '(C) Arithmetic mean signed relative change in maximum activity. ' ...
    'Activity changes use the matching clean acquisition as reference. ' ...
    'Panels B and C each include 20 acquisitions and 10 realizations per acquisition per severity, with equal acquisition contributions and noise fields paired across severities. No error bars are shown in B or C.\n\n']);

fprintf(fid, ['Figure 6. Paired Gaussian, bilateral and pilot-tuned modified non-local means (NLM) denoising. ' ...
    '(A) Arithmetic mean background coefficient of variation (COV); the dotted line is the mean clean-background COV across 20 acquisitions. ' ...
    '(B,C) Arithmetic means of absolute realization-level relative residuals from the matching clean acquisition for 9-mm sphere mean and maximum activity. ' ...
    'For each realization, the relative residual was calculated as 100 x (denoised - clean)/|clean|; its absolute value was then averaged across realizations. ' ...
    'Each bar includes 200 technical outputs per filter and input severity (20 acquisitions, 10 realizations per acquisition), with equal acquisition contributions. ' ...
    'All filters used the same noisy realizations. Input noise targeted COVs of 15%%, 20%% and 25%%. ' ...
    'Final NLM bandwidth factors were 0.60, 0.70 and 0.80, respectively, multiplying measured noisy-background RMS SD (root-mean-square standard deviation). ' ...
    'Factors were selected in an acquisition-1 pilot using a qualitative multi-endpoint balance. Acquisition 1 remained included in the final descriptive analysis; the complete analysis therefore does not constitute wholly independent validation. ' ...
    'No error bars are shown.\n']);

fclose(fid);
fprintf('Final reviewed legends written:\n  %s\n\n', legendPath);

%% MANIFEST STORAGE
mFigure = [];
mFormat = {};
mSource = {};
mLocked = {};
mBytes = [];
mSHA256 = {};
mWidth = [];
mHeight = [];
mXDPI = [];
mYDPI = [];
mQC = {};

%% FIND AND LOCK FIGURES 1-6
for figNum = 1:EXPECTED_NFIG

    fprintf('Processing Figure %d...\n', figNum);
    pat = sprintf('figure[^0-9]*0*%d([^0-9]|$)', figNum);

    %% PDF
    pdfFiles = dir(fullfile(FIG_ROOT, '*.pdf'));
    pdfSource = '';
    pdfScore = -inf;

    for k = 1:numel(pdfFiles)
        lowName = lower(pdfFiles(k).name);
        if isempty(regexpi(pdfFiles(k).name, pat, 'once'))
            continue;
        end
        if contains(lowName, 'preview')
            continue;
        end

        s = 10;
        if contains(lowName, 'final'), s = s + 20; end
        if contains(lowName, 'publication'), s = s + 15; end

        if s > pdfScore
            pdfScore = s;
            pdfSource = fullfile(pdfFiles(k).folder, pdfFiles(k).name);
        end
    end

    %% EPS
    epsFiles = dir(fullfile(FIG_ROOT, '*.eps'));
    epsSource = '';
    epsScore = -inf;

    for k = 1:numel(epsFiles)
        lowName = lower(epsFiles(k).name);
        if isempty(regexpi(epsFiles(k).name, pat, 'once'))
            continue;
        end
        if contains(lowName, 'preview')
            continue;
        end

        s = 10;
        if contains(lowName, 'final'), s = s + 20; end
        if contains(lowName, 'publication'), s = s + 15; end

        if s > epsScore
            epsScore = s;
            epsSource = fullfile(epsFiles(k).folder, epsFiles(k).name);
        end
    end

    %% TIFF
    tifFiles = [dir(fullfile(FIG_ROOT, '*.tif')); ...
                dir(fullfile(FIG_ROOT, '*.tiff'))];
    tifSource = '';
    tifScore = -inf;
    tifWidth = NaN;
    tifHeight = NaN;
    tifXDPI = NaN;
    tifYDPI = NaN;
    tifPass = false;

    for k = 1:numel(tifFiles)
        lowName = lower(tifFiles(k).name);
        if isempty(regexpi(tifFiles(k).name, pat, 'once'))
            continue;
        end
        if contains(lowName, 'preview')
            continue;
        end

        candidate = fullfile(tifFiles(k).folder, tifFiles(k).name);
        info = imfinfo(candidate);
        info = info(1);

        xdpi = NaN;
        ydpi = NaN;

        if isfield(info, 'XResolution') && isfield(info, 'YResolution')
            xdpi = double(info.XResolution);
            ydpi = double(info.YResolution);

            if isfield(info, 'ResolutionUnit')
                unitText = lower(char(info.ResolutionUnit));
                if contains(unitText, 'centimeter')
                    xdpi = xdpi * 2.54;
                    ydpi = ydpi * 2.54;
                end
            end
        end

        thisPass = ~isnan(xdpi) && ~isnan(ydpi) && ...
                   xdpi >= MIN_TIFF_DPI && ydpi >= MIN_TIFF_DPI;

        s = 0;
        if thisPass, s = s + 100; end
        if contains(lowName, '600'), s = s + 30; end
        if contains(lowName, 'final'), s = s + 20; end
        if contains(lowName, 'publication'), s = s + 15; end

        if s > tifScore
            tifScore = s;
            tifSource = candidate;
            tifWidth = info.Width;
            tifHeight = info.Height;
            tifXDPI = xdpi;
            tifYDPI = ydpi;
            tifPass = thisPass;
        end
    end

    %% PNG PREVIEW
    pngFiles = dir(fullfile(FIG_ROOT, '*.png'));
    pngSource = '';
    pngScore = -inf;

    for k = 1:numel(pngFiles)
        lowName = lower(pngFiles(k).name);
        if isempty(regexpi(pngFiles(k).name, pat, 'once'))
            continue;
        end

        s = 0;
        if contains(lowName, 'preview'), s = s + 30; end
        if contains(lowName, 'final'), s = s + 10; end

        if s > pngScore
            pngScore = s;
            pngSource = fullfile(pngFiles(k).folder, pngFiles(k).name);
        end
    end

    %% REQUIRE AT LEAST ONE GENUINE PRODUCTION SOURCE
    hasPdfEps = ~isempty(pdfSource) || ~isempty(epsSource);
    hasHiResTiff = ~isempty(tifSource) && tifPass;

    if ~hasPdfEps && ~hasHiResTiff
        fprintf('\nFigure %d production-source check FAILED.\n', figNum);
        if ~isempty(tifSource)
            fprintf('TIFF found: %s\n', tifSource);
            fprintf('TIFF metadata: %.1f x %.1f dpi\n', tifXDPI, tifYDPI);
        end
        if ~isempty(pngSource)
            fprintf('PNG found: %s\n', pngSource);
            fprintf('PNG is treated as PREVIEW ONLY.\n');
        end
        error(['Figure %d has no acceptable production PDF/EPS and no >=%d-dpi TIFF.\n' ...
               'The script will not upscale a preview image.'], figNum, MIN_TIFF_DPI);
    end

    %% COPY PDF IF PRESENT
    if ~isempty(pdfSource)
        lockedFile = fullfile(LOCK_ROOT, sprintf('Figure_%02d_FINAL.pdf', figNum));
        copyfile(pdfSource, lockedFile, 'f');

        d = dir(lockedFile);
        hash = localSHA256(lockedFile);

        mFigure(end+1,1) = figNum; %#ok<AGROW>
        mFormat{end+1,1} = 'PDF'; %#ok<AGROW>
        mSource{end+1,1} = pdfSource; %#ok<AGROW>
        mLocked{end+1,1} = lockedFile; %#ok<AGROW>
        mBytes(end+1,1) = d.bytes; %#ok<AGROW>
        mSHA256{end+1,1} = hash; %#ok<AGROW>
        mWidth(end+1,1) = NaN; %#ok<AGROW>
        mHeight(end+1,1) = NaN; %#ok<AGROW>
        mXDPI(end+1,1) = NaN; %#ok<AGROW>
        mYDPI(end+1,1) = NaN; %#ok<AGROW>
        mQC{end+1,1} = 'PASS_PDF_EPS'; %#ok<AGROW>
    end

    %% COPY EPS IF PRESENT
    if ~isempty(epsSource)
        lockedFile = fullfile(LOCK_ROOT, sprintf('Figure_%02d_FINAL.eps', figNum));
        copyfile(epsSource, lockedFile, 'f');

        d = dir(lockedFile);
        hash = localSHA256(lockedFile);

        mFigure(end+1,1) = figNum; %#ok<AGROW>
        mFormat{end+1,1} = 'EPS'; %#ok<AGROW>
        mSource{end+1,1} = epsSource; %#ok<AGROW>
        mLocked{end+1,1} = lockedFile; %#ok<AGROW>
        mBytes(end+1,1) = d.bytes; %#ok<AGROW>
        mSHA256{end+1,1} = hash; %#ok<AGROW>
        mWidth(end+1,1) = NaN; %#ok<AGROW>
        mHeight(end+1,1) = NaN; %#ok<AGROW>
        mXDPI(end+1,1) = NaN; %#ok<AGROW>
        mYDPI(end+1,1) = NaN; %#ok<AGROW>
        mQC{end+1,1} = 'PASS_PDF_EPS'; %#ok<AGROW>
    end

    %% COPY TIFF IF IT PASSES
    if ~isempty(tifSource) && tifPass
        lockedFile = fullfile(LOCK_ROOT, sprintf('Figure_%02d_FINAL.tif', figNum));
        copyfile(tifSource, lockedFile, 'f');

        d = dir(lockedFile);
        hash = localSHA256(lockedFile);

        mFigure(end+1,1) = figNum; %#ok<AGROW>
        mFormat{end+1,1} = 'TIFF'; %#ok<AGROW>
        mSource{end+1,1} = tifSource; %#ok<AGROW>
        mLocked{end+1,1} = lockedFile; %#ok<AGROW>
        mBytes(end+1,1) = d.bytes; %#ok<AGROW>
        mSHA256{end+1,1} = hash; %#ok<AGROW>
        mWidth(end+1,1) = tifWidth; %#ok<AGROW>
        mHeight(end+1,1) = tifHeight; %#ok<AGROW>
        mXDPI(end+1,1) = tifXDPI; %#ok<AGROW>
        mYDPI(end+1,1) = tifYDPI; %#ok<AGROW>
        mQC{end+1,1} = 'PASS_HIRES'; %#ok<AGROW>
    end

    %% COPY PNG AS PREVIEW ONLY
    if ~isempty(pngSource)
        lockedFile = fullfile(LOCK_ROOT, sprintf('Figure_%02d_PREVIEW.png', figNum));
        copyfile(pngSource, lockedFile, 'f');

        pinfo = imfinfo(pngSource);
        pinfo = pinfo(1);
        d = dir(lockedFile);
        hash = localSHA256(lockedFile);

        mFigure(end+1,1) = figNum; %#ok<AGROW>
        mFormat{end+1,1} = 'PNG_PREVIEW'; %#ok<AGROW>
        mSource{end+1,1} = pngSource; %#ok<AGROW>
        mLocked{end+1,1} = lockedFile; %#ok<AGROW>
        mBytes(end+1,1) = d.bytes; %#ok<AGROW>
        mSHA256{end+1,1} = hash; %#ok<AGROW>
        mWidth(end+1,1) = pinfo.Width; %#ok<AGROW>
        mHeight(end+1,1) = pinfo.Height; %#ok<AGROW>
        mXDPI(end+1,1) = NaN; %#ok<AGROW>
        mYDPI(end+1,1) = NaN; %#ok<AGROW>
        mQC{end+1,1} = 'PREVIEW_ONLY'; %#ok<AGROW>
    end

    if hasPdfEps && hasHiResTiff
        fprintf('  Figure %d PASS: PDF/EPS + high-resolution TIFF available.\n', figNum);
    elseif hasPdfEps
        fprintf('  Figure %d PASS: PDF/EPS production file available.\n', figNum);
    else
        fprintf('  Figure %d PASS: high-resolution TIFF %.1f x %.1f dpi.\n', ...
            figNum, tifXDPI, tifYDPI);
    end
end

%% COPY LOCKED LEGENDS
lockedLegend = fullfile(LOCK_ROOT, 'Figure_Legends_LOCKED.txt');
copyfile(legendPath, lockedLegend, 'f');

%% WRITE MANIFEST
manifestTable = table( ...
    mFigure, mFormat, mSource, mLocked, mBytes, mSHA256, ...
    mWidth, mHeight, mXDPI, mYDPI, mQC, ...
    'VariableNames', {'Figure','Format','SourceFile','LockedFile','Bytes', ...
    'SHA256','WidthPx','HeightPx','XDPI','YDPI','QC'});

manifestPath = fullfile(LOCK_ROOT, 'FIGURE_LOCK_MANIFEST.csv');
writetable(manifestTable, manifestPath);

%% WRITE LOCK NOTES
notesPath = fullfile(LOCK_ROOT, 'FIGURE_LOCK_NOTES.txt');
fid = fopen(notesPath, 'w', 'n', 'UTF-8');
if fid < 0
    error('Could not create lock notes:\n%s', notesPath);
end

fprintf(fid, 'RIDER PHANTOM PET/CT - FINAL FIGURE LOCK\n');
fprintf(fid, '========================================\n\n');
fprintf(fid, 'Lock created: %s\n', char(datetime('now', 'Format', 'yyyy-MM-dd HH:mm:ss')));
fprintf(fid, 'Source figure folder: %s\n', FIG_ROOT);
fprintf(fid, 'Lock script: RIDER_Lock_Final_Publication_Figures.m\n\n');

fprintf(fid, 'The independent Results review required no change to the plotted scientific data.\n');
fprintf(fid, 'Final reviewer-driven figure actions were caption/traceability clarifications only.\n\n');

fprintf(fid, 'FROZEN FIGURE SEQUENCE\n');
fprintf(fid, '1. Baseline recovery and quantitative repeatability\n');
fprintf(fid, '2. Baseline PET/CT radiomic repeatability\n');
fprintf(fid, '3. Registration sensitivity\n');
fprintf(fid, '4. ROI-volume sensitivity\n');
fprintf(fid, '5. Background-noise perturbations\n');
fprintf(fid, '6. Paired denoising outcomes\n\n');

fprintf(fid, 'REVIEWED CLARIFICATIONS\n');
fprintf(fid, '- Figure 4: manuscript Results explicitly cites Fig. 4D for the stated CRCmean values.\n');
fprintf(fid, '- Figure 5: error bars explicitly identified as technical-realization SD, not confidence intervals.\n');
fprintf(fid, '- Figure 6: caption retains acquisition-1 NLM pilot-tuning / non-independent-validation disclosure.\n\n');

fprintf(fid, 'LOCK RULE\n');
fprintf(fid, 'Do not edit files inside this LOCKED_FINAL folder.\n');
fprintf(fid, 'Any later scientifically necessary revision requires a NEW lock snapshot and manifest.\n');
fclose(fid);

%% MAKE LOCKED FILES READ-ONLY
if MAKE_READ_ONLY && ispc
    lockItems = dir(LOCK_ROOT);
    for k = 1:numel(lockItems)
        if lockItems(k).isdir
            continue;
        end
        fullItem = fullfile(lockItems(k).folder, lockItems(k).name);
        system(sprintf('attrib +R "%s"', fullItem));
    end
end

%% FINAL REPORT
fprintf('\n============================================================\n');
fprintf(' FINAL FIGURE LOCK COMPLETE\n');
fprintf('============================================================\n\n');
fprintf('Source folder:\n  %s\n\n', FIG_ROOT);
fprintf('Locked snapshot:\n  %s\n\n', LOCK_ROOT);
fprintf('Manifest:\n  %s\n\n', manifestPath);
fprintf('Legends:\n  %s\n\n', lockedLegend);
fprintf('Notes:\n  %s\n\n', notesPath);

fprintf('FINAL QC\n');
fprintf('--------\n');

for figNum = 1:EXPECTED_NFIG
    idxVector = find(mFigure == figNum & ...
        (strcmp(mFormat, 'PDF') | strcmp(mFormat, 'EPS')), 1, 'first');
    idxTiff = find(mFigure == figNum & strcmp(mFormat, 'TIFF'), 1, 'first');

    if ~isempty(idxVector) && ~isempty(idxTiff)
        fprintf('Figure %d: PASS | PDF/EPS + TIFF %.1f x %.1f dpi\n', ...
            figNum, mXDPI(idxTiff), mYDPI(idxTiff));
    elseif ~isempty(idxVector)
        fprintf('Figure %d: PASS | PDF/EPS production file\n', figNum);
    elseif ~isempty(idxTiff)
        fprintf('Figure %d: PASS | TIFF %.1f x %.1f dpi\n', ...
            figNum, mXDPI(idxTiff), mYDPI(idxTiff));
    else
        fprintf('Figure %d: FAIL\n', figNum);
    end
end

fprintf('\nIf Figures 1-6 all show PASS above, the figure set is formally frozen.\n\n');

end

%% LOCAL SHA-256 FUNCTION
function hash = localSHA256(filePath)

hash = 'HASH_NOT_AVAILABLE';

if ispc
    [status, output] = system(sprintf('certutil -hashfile "%s" SHA256', filePath));

    if status == 0
        lines = regexp(output, '\r\n|\n|\r', 'split');

        for k = 1:numel(lines)
            candidate = regexprep(strtrim(lines{k}), '\s', '');

            if ~isempty(regexp(candidate, '^[A-Fa-f0-9]{64}$', 'once'))
                hash = lower(candidate);
                return;
            end
        end
    end
end

end
