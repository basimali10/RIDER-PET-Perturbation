function RIDER_Batch_ROIPerturbation_All20_v1()
% RIDER_Batch_ROIPerturbation_All20_v1
%
% FINAL 20-SUBJECT ROI-PERTURBATION BATCH
% =======================================
%
% TWO SEPARATE EXPERIMENTS PER SUBJECT
% ------------------------------------
% 1) Hot_Sphere_ROI
%    - labels 1-6 are perturbed
%    - background labels 7-8 remain voxel-for-voxel fixed
%
% 2) Background_ROI
%    - labels 7-8 are perturbed
%    - hot-sphere labels 1-6 remain voxel-for-voxel fixed
%
% LOCKED SEVERITIES
% -----------------
% Moderate  : +/-10% target ROI volume
% High      : +/-20% target ROI volume
% Very_High : +/-28% target ROI volume
%
% AT EACH SEVERITY, FOR EACH EXPERIMENT, FOR EACH SUBJECT
% -------------------------------------------------------
% 10 shrinkage realizations
% 10 expansion realizations
%
% TOTAL MASKS
% -----------
% 20 subjects x 2 experiments x 3 severities x 2 directions x 10
% = 2400 perturbed masks.
%
% UNIQUE-BOUNDARY RULE
% --------------------
% - Every COMPLETE perturbed mask is required to be unique within the same
%   subject / experiment / severity / direction.
% - Individual target labels are also required to be unique whenever at
%   least 10 distinct voxel configurations are mathematically possible by
%   a simple combinatorial upper bound.
% - For tiny discretized ROIs where 10 individual-label configurations are
%   mathematically impossible (e.g. an 8-voxel ROI with one-voxel removal),
%   repetition of that individual label is allowed only after all available
%   unique configurations have been pursued; the COMPLETE multi-label mask
%   must still remain unique.
% - QC records whether each individual label configuration was new and
%   whether individual-label uniqueness was required.
%
% PAIRED / NESTED SEVERITY DESIGN
% -------------------------------
% For one accepted realization, the same stochastic boundary trajectory is
% used for Moderate -> High -> Very_High. Severity therefore changes the
% extent of the same boundary perturbation, not its underlying random pattern.
%
% ROI GENERATION RULES
% --------------------
% - Native PET is NEVER resampled or modified.
% - Only PET-space label masks are changed.
% - Non-target labels remain voxel-for-voxel fixed.
% - Perturbed ROIs must remain 26-connected.
% - Shrinkage removes stochastic outer-boundary voxels.
% - Expansion adds stochastic neighboring unlabeled voxels.
% - Requested volume changes are implemented using whole native-grid voxels;
%   therefore achieved percentages can differ slightly for very small ROIs.
%
% OUTPUT STRUCTURE
% ----------------
% I:\1.Rider Project\ROI_Perturbation_Batch\
%
%   Subject_01\
%       Hot_Sphere_ROI\
%           Moderate\Shrinkage\
%           Moderate\Expansion\
%           High\Shrinkage\
%           High\Expansion\
%           Very_High\Shrinkage\
%           Very_High\Expansion\
%       Background_ROI\
%           same structure
%   ...
%   Subject_20\
%       ...
%
%   Results\
%       ROI_AllSubjects_Quantitative_Metrics.xlsx
%       ROI_AllSubjects_Background_Metrics.xlsx
%       ROI_AllSubjects_QC_Metrics.xlsx
%
%   RIDER_Batch_ROIPerturbation_All20_v1.m
%
% The Results folder intentionally contains only the three combined
% all-subject workbooks requested for the final batch.

clc;
close all;

batchTimer = tic;

%% ========================================================================
% 1. Project paths
% =========================================================================
projectRoot = 'I:\1.Rider Project';
rawRoot = fullfile(projectRoot,'Raw data');

batchRoot = fullfile(projectRoot,'ROI_Perturbation_Batch');
resultsRoot = fullfile(batchRoot,'Results');

quantXlsx = fullfile( ...
    resultsRoot,'ROI_AllSubjects_Quantitative_Metrics.xlsx');

backgroundXlsx = fullfile( ...
    resultsRoot,'ROI_AllSubjects_Background_Metrics.xlsx');

qcXlsx = fullfile( ...
    resultsRoot,'ROI_AllSubjects_QC_Metrics.xlsx');

%% ========================================================================
% 2. Locked batch design
% =========================================================================
subjects = 1:20;
nSubjects = numel(subjects);

experiments = ["Hot_Sphere_ROI","Background_ROI"];
directions = ["Shrinkage","Expansion"];

severityNames = ["Moderate","High","Very_High"];
severityPct = [10 20 28];

nPerDirection = 10;

expectedMasksPerSubject = ...
    numel(experiments)*numel(severityNames)*numel(directions)*nPerDirection;

expectedTotalMasks = nSubjects*expectedMasksPerSubject; % 2400

% Generation limits.
maxGenerationAttempts = 800;

%% ========================================================================
% 3. FULL READ-ONLY PREFLIGHT
% =========================================================================
fprintf('\n============================================================\n');
fprintf(' RIDER ROI PERTURBATION BATCH — PREFLIGHT\n');
fprintf('============================================================\n');
fprintf('Subjects                    : %d\n',nSubjects);
fprintf('Experiments / subject       : %d\n',numel(experiments));
fprintf('Severity levels             : %d\n',numel(severityNames));
fprintf('Shrinkages / severity       : %d\n',nPerDirection);
fprintf('Expansions / severity       : %d\n',nPerDirection);
fprintf('Masks / subject             : %d\n',expectedMasksPerSubject);
fprintf('TOTAL expected masks        : %d\n',expectedTotalMasks);
fprintf('Native PET resampled        : NO\n');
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

    assert(ndims(M)==3,'Subject %d mask is not 3-D.',subjectNumber);

    labels = double(unique(M(:)))';

    assert(all(ismember(0:8,labels)), ...
        'Subject %d mask does not contain labels 0-8.',subjectNumber);

    fprintf('Subject %02d PASS\n',subjectNumber);
    fprintf('  PET : %s\n',petPath);
    fprintf('  Mask: %s\n',maskPath);
    fprintf('  Matrix : %d x %d x %d\n',pSize(1),pSize(2),pSize(3));
    fprintf('  Spacing: %.6f x %.6f x %.6f mm\n\n', ...
        pSpacing(1),pSpacing(2),pSpacing(3));
end

fprintf('============================================================\n');
fprintf(' PREFLIGHT PASSED: %d / %d SUBJECTS\n',nSubjects,nSubjects);
fprintf(' NO SOURCE FILES MODIFIED\n');
fprintf('============================================================\n\n');

%% ========================================================================
% 4. Refuse to mix with an existing batch
% =========================================================================
if isfile(quantXlsx) || isfile(backgroundXlsx) || isfile(qcXlsx)
    error(['One or more final ROI batch workbooks already exist.\n' ...
        'Move/delete the previous ROI batch before rerunning.\n' ...
        'No files were overwritten.']);
end

if isfolder(batchRoot)

    oldMasks = dir(fullfile(batchRoot,'Subject_*','**','*.nii.gz'));

    if ~isempty(oldMasks)
        error(['Existing ROI batch masks were found under:\n%s\n' ...
            'Move/delete the previous ROI batch before rerunning.\n' ...
            'No files were overwritten.'],batchRoot);
    end
end

%% ========================================================================
% 5. Create IDENTICAL outer subject/result structure to registration batch
% =========================================================================
if ~isfolder(batchRoot), mkdir(batchRoot); end
if ~isfolder(resultsRoot), mkdir(resultsRoot); end

for subjectNumber = subjects

    subjectRoot = fullfile( ...
        batchRoot,sprintf('Subject_%02d',subjectNumber));

    if ~isfolder(subjectRoot), mkdir(subjectRoot); end

    for e = 1:numel(experiments)

        experimentRoot = fullfile(subjectRoot,char(experiments(e)));

        if ~isfolder(experimentRoot), mkdir(experimentRoot); end

        for s = 1:numel(severityNames)

            for d = 1:numel(directions)

                outDir = fullfile( ...
                    experimentRoot, ...
                    char(severityNames(s)), ...
                    char(directions(d)));

                if ~isfolder(outDir)
                    mkdir(outDir);
                end
            end
        end
    end
end

% Preserve exact script used for the batch.
sourceScriptPath = [mfilename('fullpath') '.m'];

savedScriptPath = fullfile( ...
    batchRoot,'RIDER_Batch_ROIPerturbation_All20_v1.m');

if isfile(sourceScriptPath)
    if ~strcmpi(sourceScriptPath,savedScriptPath)
        copyfile(sourceScriptPath,savedScriptPath,'f');
    end
end

%% ========================================================================
% 6. Combined all-subject tables
% =========================================================================
CleanQuant = table();
CleanBackground = table();

AllQuant = table();
AllBackground = table();

AllLabelQC = table();
AllWholeMaskQC = table();

%% ========================================================================
% 7. Process subjects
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
        'Subject %d PET/mask mismatch.',subjectNumber);

    assert(all(isfinite(PET(:))), ...
        'Subject %d PET contains non-finite voxels.',subjectNumber);

    %% Locked whole-day decay convention
    if subjectNumber <= 16
        daysSinceAssay = 5;
    else
        daysSinceAssay = 6;
    end

    decayFactor = 2^(-daysSinceAssay/271);

    ExpectedHot = 64.75*decayFactor;
    ExpectedBG = 16.28*decayFactor;
    TrueTBR = 4.00;

    %% Clean baseline
    [Hclean,Bclean] = quantifyPET( ...
        PET,M0,voxelVolume_mL,ExpectedHot,ExpectedBG,TrueTBR);

    Hclean.Subject = repmat(subjectNumber,height(Hclean),1);
    Hclean.DaysSinceAssay = repmat(daysSinceAssay,height(Hclean),1);
    Hclean.DecayFactor = repmat(decayFactor,height(Hclean),1);
    Hclean.ExpectedHot_kBq_mL = repmat(ExpectedHot,height(Hclean),1);
    Hclean.ExpectedBackground_kBq_mL = ...
        repmat(ExpectedBG,height(Hclean),1);

    CleanQuant = [CleanQuant; Hclean]; %#ok<AGROW>

    Bclean.Subject = subjectNumber;
    Bclean.DaysSinceAssay = daysSinceAssay;
    Bclean.DecayFactor = decayFactor;
    Bclean.ExpectedHot_kBq_mL = ExpectedHot;
    Bclean.ExpectedBackground_kBq_mL = ExpectedBG;

    CleanBackground = [CleanBackground; Bclean]; %#ok<AGROW>

    %% -------------------------------------------------------------
    % Experiment A: Hot sphere labels 1-6
    % --------------------------------------------------------------
    subjectHotRoot = fullfile( ...
        batchRoot,sprintf('Subject_%02d',subjectNumber),'Hot_Sphere_ROI');

    [Q1,BG1,LQ1,WQ1] = runSubjectExperiment( ...
        PET,M0,mInfo,spacing,voxelVolume_mL, ...
        ExpectedHot,ExpectedBG,TrueTBR, ...
        daysSinceAssay,decayFactor, ...
        Hclean,Bclean,subjectNumber, ...
        1:6,"Hot_Sphere_ROI",subjectHotRoot, ...
        severityNames,severityPct,directions,nPerDirection, ...
        maxGenerationAttempts);

    AllQuant = [AllQuant; Q1]; %#ok<AGROW>
    AllBackground = [AllBackground; BG1]; %#ok<AGROW>
    AllLabelQC = [AllLabelQC; LQ1]; %#ok<AGROW>
    AllWholeMaskQC = [AllWholeMaskQC; WQ1]; %#ok<AGROW>

    %% -------------------------------------------------------------
    % Experiment B: Background labels 7-8
    % --------------------------------------------------------------
    subjectBGRoot = fullfile( ...
        batchRoot,sprintf('Subject_%02d',subjectNumber),'Background_ROI');

    [Q2,BG2,LQ2,WQ2] = runSubjectExperiment( ...
        PET,M0,mInfo,spacing,voxelVolume_mL, ...
        ExpectedHot,ExpectedBG,TrueTBR, ...
        daysSinceAssay,decayFactor, ...
        Hclean,Bclean,subjectNumber, ...
        7:8,"Background_ROI",subjectBGRoot, ...
        severityNames,severityPct,directions,nPerDirection, ...
        maxGenerationAttempts);

    AllQuant = [AllQuant; Q2]; %#ok<AGROW>
    AllBackground = [AllBackground; BG2]; %#ok<AGROW>
    AllLabelQC = [AllLabelQC; LQ2]; %#ok<AGROW>
    AllWholeMaskQC = [AllWholeMaskQC; WQ2]; %#ok<AGROW>

    fprintf('\nSUBJECT %02d COMPLETE\n',subjectNumber);
end

%% ========================================================================
% 8. Final integrity checks
% =========================================================================
% Per experiment:
% 20 subjects * 3 severity * 2 direction * 10 = 1200 masks.
% Both experiments = 2400 masks.
expectedQuantRows = expectedTotalMasks*6; % 14,400
expectedBGRows = expectedTotalMasks;      % 2,400

% Label QC:
% Hot experiment = 1200*6 = 7200
% Background     = 1200*2 = 2400
% Total          = 9600
expectedLabelQCRows = ...
    (nSubjects*3*2*nPerDirection*6) + ...
    (nSubjects*3*2*nPerDirection*2);

expectedWholeQCRows = expectedTotalMasks; % 2400

assert(height(AllQuant)==expectedQuantRows, ...
    'Quantitative row mismatch: %d vs %d.', ...
    height(AllQuant),expectedQuantRows);

assert(height(AllBackground)==expectedBGRows, ...
    'Background row mismatch: %d vs %d.', ...
    height(AllBackground),expectedBGRows);

assert(height(AllLabelQC)==expectedLabelQCRows, ...
    'Label-QC row mismatch: %d vs %d.', ...
    height(AllLabelQC),expectedLabelQCRows);

assert(height(AllWholeMaskQC)==expectedWholeQCRows, ...
    'Whole-mask QC row mismatch: %d vs %d.', ...
    height(AllWholeMaskQC),expectedWholeQCRows);

assert(height(CleanQuant)==nSubjects*6, ...
    'Clean quantitative row mismatch.');

assert(height(CleanBackground)==nSubjects, ...
    'Clean background row mismatch.');

savedMasks = dir(fullfile(batchRoot,'Subject_*','**','*.nii.gz'));

assert(numel(savedMasks)==expectedTotalMasks, ...
    'Saved mask count mismatch: %d vs %d.', ...
    numel(savedMasks),expectedTotalMasks);

% Every complete perturbation mask must be marked unique.
assert(all(AllWholeMaskQC.CompleteMaskIsUnique), ...
    'At least one complete perturbation mask failed uniqueness.');

% All perturbed target ROIs must remain connected.
assert(all(AllLabelQC.Is26Connected), ...
    'At least one perturbed ROI failed 26-connectivity.');

% No row for which individual-label uniqueness was required may be a repeat.
badRequired = ...
    AllLabelQC.IndividualLabelUniquenessRequired & ...
    ~AllLabelQC.IndividualLabelConfigurationIsNew;

assert(~any(badRequired), ...
    ['At least one individual label repeated despite uniqueness being ' ...
    'required.']);

%% ========================================================================
% 9. Create QC uniqueness summary
% =========================================================================
UniquenessSummary = createUniquenessSummary(AllLabelQC);

%% ========================================================================
% 10. Write the THREE combined all-subject Excel workbooks
% =========================================================================
fprintf('\nWriting combined Excel workbooks...\n');

% Quantitative results
writetable(CleanQuant,quantXlsx,'Sheet','Clean_Baseline');
writetable(AllQuant,quantXlsx,'Sheet','All_Perturbed');

% Background results
writetable(CleanBackground,backgroundXlsx,'Sheet','Clean_Baseline');
writetable(AllBackground,backgroundXlsx,'Sheet','All_Perturbed');

% QC results
writetable(AllLabelQC,qcXlsx,'Sheet','Label_QC');
writetable(AllWholeMaskQC,qcXlsx,'Sheet','WholeMask_QC');
writetable(UniquenessSummary,qcXlsx,'Sheet','Uniqueness_Summary');

%% ========================================================================
% 11. Completion report
% =========================================================================
elapsed = toc(batchTimer);

fprintf('\n============================================================\n');
fprintf(' ROI PERTURBATION BATCH COMPLETE\n');
fprintf('============================================================\n');
fprintf('Subjects processed                 : %d / %d\n', ...
    nSubjects,nSubjects);
fprintf('Hot-sphere masks                   : %d\n',expectedTotalMasks/2);
fprintf('Background masks                   : %d\n',expectedTotalMasks/2);
fprintf('TOTAL masks                        : %d\n',numel(savedMasks));
fprintf('\n');
fprintf('Quantitative rows                  : %d\n',height(AllQuant));
fprintf('Background rows                    : %d\n',height(AllBackground));
fprintf('Label-QC rows                      : %d\n',height(AllLabelQC));
fprintf('Whole-mask QC rows                 : %d\n',height(AllWholeMaskQC));
fprintf('\n');
fprintf('Complete-mask uniqueness           : VERIFIED\n');
fprintf('Required individual uniqueness     : VERIFIED\n');
fprintf('26-connectivity                    : VERIFIED\n');
fprintf('Native PET resampled               : NO\n');
fprintf('Clean source masks overwritten     : NO\n');
fprintf('\n');
fprintf('Batch root:\n%s\n\n',batchRoot);
fprintf('Quantitative results:\n%s\n\n',quantXlsx);
fprintf('Background results:\n%s\n\n',backgroundXlsx);
fprintf('QC results:\n%s\n\n',qcXlsx);
fprintf('Saved MATLAB script:\n%s\n\n',savedScriptPath);
fprintf('Runtime: %.2f minutes\n',elapsed/60);
fprintf('============================================================\n');

end


%% =========================================================================
% Run one experiment for one subject
% =========================================================================
function [AllQuant,AllBG,AllLabelQC,AllWholeQC] = runSubjectExperiment( ...
    PET,M0,mInfo,spacing,voxelVolume_mL, ...
    ExpectedHot,ExpectedBG,TrueTBR, ...
    daysSinceAssay,decayFactor, ...
    Hclean,Bclean,subjectNumber, ...
    targetLabels,experimentName,experimentRoot, ...
    severityNames,severityPct,directions,nPerDirection,maxAttempts)

AllQuant = table();
AllBG = table();
AllLabelQC = table();
AllWholeQC = table();

nSeverity = numel(severityNames);
nLabels = numel(targetLabels);

% Store previously accepted individual-label configurations:
% priorLabelConfigs{direction,severity,labelPosition}
priorLabelConfigs = cell(numel(directions),nSeverity,nLabels);

% Store complete target-label configurations by accepted realization:
% priorWholeConfigs{direction,severity}{realization} = cell of label vectors.
priorWholeConfigs = cell(numel(directions),nSeverity);

for d = 1:numel(directions)

    direction = directions(d);

    for r = 1:nPerDirection

        baseSeed = makeBaseSeed( ...
            subjectNumber,experimentName,direction,r);

        accepted = false;

        for attempt = 1:maxAttempts

            actualSeed = mod( ...
                double(baseSeed) + double(attempt-1)*104729, ...
                4294967294);

            if actualSeed < 1
                actualSeed = actualSeed + 1;
            end

            [maskSets,qcSets,valid] = generateNestedBoundarySets( ...
                M0,targetLabels,direction,severityPct, ...
                spacing,actualSeed,nPerDirection);

            if ~valid
                continue;
            end

            %% -------------------------------------------------------------
            % Candidate uniqueness evaluation
            % --------------------------------------------------------------
            completeUnique = true(nSeverity,1);
            labelIsNew = true(nSeverity,nLabels);
            labelUniqueRequired = false(nSeverity,nLabels);

            for s = 1:nSeverity

                candidateByLabel = cell(1,nLabels);

                for k = 1:nLabels

                    L = targetLabels(k);

                    candidateByLabel{k} = find(maskSets{s}==L);

                    previous = priorLabelConfigs{d,s,k};

                    isNew = true;

                    if ~isempty(previous)
                        for p = 1:numel(previous)
                            if isequal(candidateByLabel{k},previous{p})
                                isNew = false;
                                break;
                            end
                        end
                    end

                    labelIsNew(s,k) = isNew;

                    maxUniqueTarget = ...
                        qcSets{s}.MaxIndividualUniqueTarget(k);

                    numberPreviouslyAccepted = r-1;

                    % Require a new individual-label configuration while
                    % the combinatorial target says a new one should still
                    % be possible among the requested 10 realizations.
                    labelUniqueRequired(s,k) = ...
                        numberPreviouslyAccepted < maxUniqueTarget;
                end

                % Complete-mask uniqueness: no previous accepted realization
                % may have ALL target labels identical simultaneously.
                previousWhole = priorWholeConfigs{d,s};

                if ~isempty(previousWhole)

                    for p = 1:numel(previousWhole)

                        oldByLabel = previousWhole{p};

                        allSame = true;

                        for k = 1:nLabels
                            if ~isequal(candidateByLabel{k},oldByLabel{k})
                                allSame = false;
                                break;
                            end
                        end

                        if allSame
                            completeUnique(s) = false;
                            break;
                        end
                    end
                end
            end

            % Hard acceptance requirements:
            % 1) all complete masks unique
            % 2) any individual label whose uniqueness is required must be new
            if ~all(completeUnique)
                continue;
            end

            if any(labelUniqueRequired(:) & ~labelIsNew(:))
                continue;
            end

            accepted = true;
            break;
        end

        assert(accepted, ...
            ['Subject %02d | %s | %s R%02d: could not generate an ' ...
            'acceptable unique configuration after %d attempts.'], ...
            subjectNumber,experimentName,direction,r,maxAttempts);

        fprintf('\nSubject %02d | %s | %s R%02d\n', ...
            subjectNumber,experimentName,direction,r);
        fprintf('  Base seed %d | accepted attempt %d | actual seed %.0f\n', ...
            baseSeed,attempt,actualSeed);

        %% Register accepted configurations before saving
        for s = 1:nSeverity

            candidateByLabel = cell(1,nLabels);

            for k = 1:nLabels

                L = targetLabels(k);
                idxVec = find(maskSets{s}==L);

                candidateByLabel{k} = idxVec;

                previous = priorLabelConfigs{d,s,k};

                if isempty(previous)
                    previous = {};
                end

                previous{end+1} = idxVec; %#ok<AGROW>
                priorLabelConfigs{d,s,k} = previous;
            end

            previousWhole = priorWholeConfigs{d,s};

            if isempty(previousWhole)
                previousWhole = {};
            end

            previousWhole{end+1} = candidateByLabel; %#ok<AGROW>
            priorWholeConfigs{d,s} = previousWhole;
        end

        %% Save all three paired severity masks and quantify
        for s = 1:nSeverity

            severity = severityNames(s);
            requestedMagnitude = severityPct(s);

            if direction=="Shrinkage"
                signedPct = -requestedMagnitude;
                shortCode = 'S';
            else
                signedPct = requestedMagnitude;
                shortCode = 'E';
            end

            Mp = maskSets{s};
            Q = qcSets{s};

            %% Save mask
            outDir = fullfile( ...
                experimentRoot,char(severity),char(direction));

            outBase = fullfile(outDir, ...
                sprintf('Subject_%02d_ROIPerturb_%s%02d_Mask', ...
                subjectNumber,shortCode,r));

            outGz = [outBase '.nii.gz'];

            if isfile(outGz)
                error('Refusing to overwrite existing mask:\n%s',outGz);
            end

            outInfo = mInfo;
            outInfo.Datatype = 'uint8';
            outInfo.BitsPerPixel = 8;

            niftiwrite(uint8(Mp),outBase,outInfo,'Compressed',true);

            assert(isfile(outGz),'Failed to save:\n%s',outGz);

            %% Label QC metadata
            Q.Subject = repmat(subjectNumber,height(Q),1);
            Q.Experiment = repmat(experimentName,height(Q),1);
            Q.Severity = repmat(severity,height(Q),1);
            Q.PerturbationType = repmat(direction,height(Q),1);
            Q.Realization = repmat(r,height(Q),1);
            Q.BaseSeed = repmat(baseSeed,height(Q),1);
            Q.ActualSeed = repmat(actualSeed,height(Q),1);
            Q.GenerationAttempt = repmat(attempt,height(Q),1);
            Q.RequestedMagnitude_percent = ...
                repmat(requestedMagnitude,height(Q),1);
            Q.RequestedSignedVolumeChange_percent = ...
                repmat(signedPct,height(Q),1);

            Q.IndividualLabelUniquenessRequired = ...
                labelUniqueRequired(s,:)';

            Q.IndividualLabelConfigurationIsNew = ...
                labelIsNew(s,:)';

            AllLabelQC = [AllLabelQC; Q]; %#ok<AGROW>

            %% Whole-mask QC
            A = M0>0;
            B = Mp>0;

            inter = nnz(A&B);
            uni = nnz(A|B);

            wholeDice = 2*inter/(nnz(A)+nnz(B));
            wholeJaccard = inter/uni;

            c0 = centroidIdx(A);
            c1 = centroidIdx(B);

            wholeCentroid = centroidMM(c0,c1,spacing);

            wholeVolumeChange = ...
                100*(nnz(B)-nnz(A))/nnz(A);

            wholeRow = table( ...
                subjectNumber,experimentName,severity,direction, ...
                requestedMagnitude,signedPct,r, ...
                baseSeed,actualSeed,attempt, ...
                nnz(A),nnz(B),wholeVolumeChange, ...
                wholeDice,wholeJaccard,wholeCentroid,true, ...
                'VariableNames',{ ...
                'Subject','Experiment','Severity','PerturbationType', ...
                'RequestedMagnitude_percent', ...
                'RequestedSignedVolumeChange_percent', ...
                'Realization','BaseSeed','ActualSeed','GenerationAttempt', ...
                'CleanWholeMaskVoxelCount', ...
                'PerturbedWholeMaskVoxelCount', ...
                'WholeMaskVolumeChange_percent', ...
                'WholeMaskDice','WholeMaskJaccard', ...
                'WholeMaskCentroidDisplacement_mm', ...
                'CompleteMaskIsUnique'});

            AllWholeQC = [AllWholeQC; wholeRow]; %#ok<AGROW>

            %% PET metrics
            [H,BG] = quantifyPET( ...
                PET,Mp,voxelVolume_mL, ...
                ExpectedHot,ExpectedBG,TrueTBR);

            H.Subject = repmat(subjectNumber,height(H),1);
            H.Experiment = repmat(experimentName,height(H),1);
            H.Severity = repmat(severity,height(H),1);
            H.PerturbationType = repmat(direction,height(H),1);
            H.RequestedMagnitude_percent = ...
                repmat(requestedMagnitude,height(H),1);
            H.RequestedSignedVolumeChange_percent = ...
                repmat(signedPct,height(H),1);
            H.Realization = repmat(r,height(H),1);
            H.BaseSeed = repmat(baseSeed,height(H),1);
            H.ActualSeed = repmat(actualSeed,height(H),1);
            H.GenerationAttempt = repmat(attempt,height(H),1);
            H.DaysSinceAssay = repmat(daysSinceAssay,height(H),1);
            H.DecayFactor = repmat(decayFactor,height(H),1);

            H = addCleanDeltas(H,Hclean);

            AllQuant = [AllQuant; H]; %#ok<AGROW>

            %% Background metrics
            BG.Subject = subjectNumber;
            BG.Experiment = experimentName;
            BG.Severity = severity;
            BG.PerturbationType = direction;
            BG.RequestedMagnitude_percent = requestedMagnitude;
            BG.RequestedSignedVolumeChange_percent = signedPct;
            BG.Realization = r;
            BG.BaseSeed = baseSeed;
            BG.ActualSeed = actualSeed;
            BG.GenerationAttempt = attempt;
            BG.DaysSinceAssay = daysSinceAssay;
            BG.DecayFactor = decayFactor;
            BG.ExpectedHot_kBq_mL = ExpectedHot;
            BG.ExpectedBackground_kBq_mL = ExpectedBG;

            BG.Delta_BackgroundMean_percent = ...
                pctChange( ...
                BG.BackgroundMean_kBq_mL, ...
                Bclean.BackgroundMean_kBq_mL);

            BG.Delta_BackgroundSD_percent = ...
                pctChange( ...
                BG.BackgroundSD_kBq_mL, ...
                Bclean.BackgroundSD_kBq_mL);

            BG.Delta_BackgroundCOV_percentagePoints = ...
                BG.BackgroundCOV_percent-Bclean.BackgroundCOV_percent;

            AllBG = [AllBG; BG]; %#ok<AGROW>

            fprintf('  %-9s %+6.1f%% | mask saved\n', ...
                severity,signedPct);
        end
    end
end

end


%% =========================================================================
% Generate one nested Moderate/High/Very_High candidate
% =========================================================================
function [maskSets,qcSets,valid] = generateNestedBoundarySets( ...
    M0,targetLabels,direction,severityPct,spacing,seed,nRequested)

rng(seed,'twister');

nSeverity = numel(severityPct);
nLabels = numel(targetLabels);

maskSets = cell(nSeverity,1);
qcSets = cell(nSeverity,1);

for s = 1:nSeverity
    maskSets{s} = M0;
end

% Prevent target-label expansions from overlapping one another.
reservedAdded = false(size(M0));

valid = true;

% Store per-label combinatorial uniqueness targets.
maxUniqueTargets = zeros(nSeverity,nLabels);

for k = 1:nLabels

    L = targetLabels(k);
    cleanROI = M0==L;

    n0 = nnz(cleanROI);

    assert(n0>0,'Label %d is empty.',L);

    centroid0 = centroidIdx(cleanROI);
    randomField = rand(size(M0));

    if direction=="Shrinkage"

        maxTargetN = max(1,round(n0*(1-max(severityPct)/100)));
        maxRemove = n0-maxTargetN;

        candidateMask = outerLayersForRemoval(cleanROI,maxRemove);
        candidateIdx = find(candidateMask);

        if numel(candidateIdx)<maxRemove
            valid = false;
            return;
        end

        distances = physicalDistanceAtIndices( ...
            size(M0),candidateIdx,centroid0,spacing);

        dNorm = normalize01(distances);
        randomValues = randomField(candidateIdx);

        % Outer geometry and stochasticity both materially influence which
        % boundary voxels are removed.
        score = 0.45*dNorm + 0.55*randomValues;

        [~,order] = sort(score,'descend');
        rankedCandidates = candidateIdx(order);

        for s = 1:nSeverity

            targetN = max(1,round(n0*(1-severityPct(s)/100)));
            nRemove = n0-targetN;

            maxUniqueTargets(s,k) = ...
                maxUniqueConfigurationsForShrinkage( ...
                n0,nRemove,nRequested);

            removeIdx = rankedCandidates(1:nRemove);

            newROI = cleanROI;
            newROI(removeIdx) = false;

            if ~isSingleComponent(newROI)
                valid = false;
                return;
            end

            M = maskSets{s};
            M(M==L) = 0;
            M(newROI) = uint8(L);
            maskSets{s} = M;
        end

    else
        maxTargetN = round(n0*(1+max(severityPct)/100));
        maxAdd = maxTargetN-n0;

        forbidden = (M0~=0) | reservedAdded;

        candidateMask = surroundingLayersForAddition( ...
            cleanROI,forbidden,maxAdd);

        candidateIdx = find(candidateMask);

        if numel(candidateIdx)<maxAdd
            valid = false;
            return;
        end

        distances = physicalDistanceAtIndices( ...
            size(M0),candidateIdx,centroid0,spacing);

        dNorm = normalize01(distances);
        randomValues = randomField(candidateIdx);

        score = 0.45*dNorm + 0.55*randomValues;

        [~,order] = sort(score,'ascend');
        rankedCandidates = candidateIdx(order);

        maxChosen = rankedCandidates(1:maxAdd);
        reservedAdded(maxChosen) = true;

        for s = 1:nSeverity

            targetN = round(n0*(1+severityPct(s)/100));
            nAdd = targetN-n0;

            maxUniqueTargets(s,k) = nRequested;

            addIdx = rankedCandidates(1:nAdd);

            % All added voxels must be empty in the CLEAN mask.
            if any(M0(addIdx)~=0)
                valid = false;
                return;
            end

            newROI = cleanROI;
            newROI(addIdx) = true;

            if ~isSingleComponent(newROI)
                valid = false;
                return;
            end

            M = maskSets{s};

            if any(M(addIdx)~=0)
                valid = false;
                return;
            end

            M(addIdx) = uint8(L);
            maskSets{s} = M;
        end
    end
end

%% Fixed-label verification
fixedLabels = setdiff(1:8,targetLabels);

for s = 1:nSeverity

    for L = fixedLabels

        if ~isequal(M0==L,maskSets{s}==L)
            valid = false;
            return;
        end
    end
end

%% Build label-wise QC
for s = 1:nSeverity

    M = maskSets{s};

    Label = targetLabels(:);

    CleanVoxelCount = zeros(nLabels,1);
    TargetVoxelCount = zeros(nLabels,1);
    PerturbedVoxelCount = zeros(nLabels,1);

    RequestedVolumeChange_percent = zeros(nLabels,1);
    AchievedVolumeChange_percent = zeros(nLabels,1);

    Dice = zeros(nLabels,1);
    Jaccard = zeros(nLabels,1);
    CentroidDisplacement_mm = zeros(nLabels,1);
    Is26Connected = true(nLabels,1);

    MaxIndividualUniqueTarget = zeros(nLabels,1);

    for k = 1:nLabels

        L = targetLabels(k);

        A = M0==L;
        B = M==L;

        n0 = nnz(A);
        n1 = nnz(B);

        if direction=="Shrinkage"
            signedPct = -severityPct(s);
            targetN = max(1,round(n0*(1-severityPct(s)/100)));
        else
            signedPct = severityPct(s);
            targetN = round(n0*(1+severityPct(s)/100));
        end

        CleanVoxelCount(k) = n0;
        TargetVoxelCount(k) = targetN;
        PerturbedVoxelCount(k) = n1;

        RequestedVolumeChange_percent(k) = signedPct;
        AchievedVolumeChange_percent(k) = 100*(n1-n0)/n0;

        inter = nnz(A&B);
        uni = nnz(A|B);

        Dice(k) = 2*inter/(nnz(A)+nnz(B));
        Jaccard(k) = inter/uni;

        CentroidDisplacement_mm(k) = ...
            centroidMM(centroidIdx(A),centroidIdx(B),spacing);

        Is26Connected(k) = isSingleComponent(B);

        MaxIndividualUniqueTarget(k) = maxUniqueTargets(s,k);
    end

    qcSets{s} = table( ...
        Label,CleanVoxelCount,TargetVoxelCount,PerturbedVoxelCount, ...
        RequestedVolumeChange_percent,AchievedVolumeChange_percent, ...
        Dice,Jaccard,CentroidDisplacement_mm, ...
        Is26Connected,MaxIndividualUniqueTarget);
end

end


%% =========================================================================
% Mathematical uniqueness target for shrinkage
% =========================================================================
function maxUniqueTarget = maxUniqueConfigurationsForShrinkage( ...
    nVoxels,nRemove,nRequested)

if nRemove<0 || nRemove>nVoxels
    maxUniqueTarget = 0;
    return;
end

if nRemove==0
    maxUniqueTarget = 1;
    return;
end

% We only need to know whether there are at least nRequested theoretical
% combinations; use gammaln to avoid numerical overflow.
logComb = ...
    gammaln(nVoxels+1) - ...
    gammaln(nRemove+1) - ...
    gammaln(nVoxels-nRemove+1);

if logComb >= log(nRequested)
    maxUniqueTarget = nRequested;
else
    maxUniqueTarget = max(1,floor(exp(logComb)+1e-9));
end

end


%% =========================================================================
% Candidate outer layers for shrinkage
% =========================================================================
function candidateMask = outerLayersForRemoval(cleanROI,nNeeded)

candidateMask = false(size(cleanROI));

if nNeeded<=0
    return;
end

remaining = cleanROI;
se = ones(3,3,3);

while nnz(candidateMask)<nNeeded && any(remaining(:))

    eroded = imerode(remaining,se);
    layer = remaining & ~eroded;

    candidateMask = candidateMask | layer;
    remaining = eroded;
end

end


%% =========================================================================
% Candidate neighboring layers for expansion
% =========================================================================
function candidateMask = surroundingLayersForAddition( ...
    cleanROI,forbidden,nNeeded)

candidateMask = false(size(cleanROI));

if nNeeded<=0
    return;
end

grown = cleanROI;
se = ones(3,3,3);

while nnz(candidateMask)<nNeeded

    dilated = imdilate(grown,se);

    newLayer = dilated & ~grown & ~forbidden;

    if ~any(newLayer(:))
        break;
    end

    candidateMask = candidateMask | newLayer;

    % Grow only through valid newly available voxels; do not traverse
    % forbidden labels.
    grown = grown | newLayer;
end

end


%% =========================================================================
% Create reproducible base seed
% =========================================================================
function seed = makeBaseSeed( ...
    subjectNumber,experimentName,direction,realization)

if experimentName=="Hot_Sphere_ROI"
    experimentCode = 1;
else
    experimentCode = 2;
end

if direction=="Shrinkage"
    directionCode = 1;
else
    directionCode = 2;
end

seed = ...
    subjectNumber*100000 + ...
    experimentCode*10000 + ...
    directionCode*1000 + ...
    realization;

end


%% =========================================================================
% Quantitative PET metrics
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
        'Label %d contains non-finite PET samples.',L);

    VoxelCount(L) = numel(values);
    ROI_Volume_mL(L) = numel(values)*voxelVolume_mL;

    Mean_kBq_mL(L) = mean(values);
    Median_kBq_mL(L) = median(values);
    SD_kBq_mL(L) = std(values,0);
    Minimum_kBq_mL(L) = min(values);
    Maximum_kBq_mL(L) = max(values);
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

%% Six hot spheres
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

end


%% =========================================================================
% Add change from subject-specific clean baseline
% =========================================================================
function H = addCleanDeltas(H,Hclean)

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
        pctChange(H.Mean_kBq_mL(hi),Hclean.Mean_kBq_mL(ci));

    H.Delta_MaxActivity_percent(hi) = ...
        pctChange(H.Maximum_kBq_mL(hi),Hclean.Maximum_kBq_mL(ci));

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

end


%% =========================================================================
% Create QC uniqueness summary
% =========================================================================
function S = createUniquenessSummary(Q)

subjects = unique(Q.Subject);
experiments = unique(Q.Experiment,'stable');
severities = unique(Q.Severity,'stable');
directions = unique(Q.PerturbationType,'stable');
labels = unique(Q.Label);

S = table();

for iSub = 1:numel(subjects)
    for iExp = 1:numel(experiments)
        for iSev = 1:numel(severities)
            for iDir = 1:numel(directions)
                for iL = 1:numel(labels)

                    rows = Q( ...
                        Q.Subject==subjects(iSub) & ...
                        Q.Experiment==experiments(iExp) & ...
                        Q.Severity==severities(iSev) & ...
                        Q.PerturbationType==directions(iDir) & ...
                        Q.Label==labels(iL),:);

                    if isempty(rows)
                        continue;
                    end

                    nRows = height(rows);
                    nNew = nnz(rows.IndividualLabelConfigurationIsNew);
                    nRepeated = nRows-nNew;
                    nRequired = ...
                        nnz(rows.IndividualLabelUniquenessRequired);

                    row = table( ...
                        subjects(iSub),experiments(iExp), ...
                        severities(iSev),directions(iDir),labels(iL), ...
                        nRows,nNew,nRepeated,nRequired, ...
                        max(rows.MaxIndividualUniqueTarget), ...
                        'VariableNames',{ ...
                        'Subject','Experiment','Severity', ...
                        'PerturbationType','Label', ...
                        'NRealizations','NNewIndividualConfigurations', ...
                        'NRepeatedIndividualConfigurations', ...
                        'NUniquenessRequired', ...
                        'MaxIndividualUniqueTarget'});

                    S = [S; row]; %#ok<AGROW>
                end
            end
        end
    end
end

end


%% =========================================================================
% 26-connectivity
% =========================================================================
function tf = isSingleComponent(BW)

if ~any(BW(:))
    tf = false;
    return;
end

CC = bwconncomp(BW,26);
tf = CC.NumObjects==1;

end


%% =========================================================================
% Physical distance at selected indices
% =========================================================================
function d = physicalDistanceAtIndices( ...
    matrixSize,idx,centroid,spacing)

[r,c,z] = ind2sub(matrixSize,idx);

d = sqrt( ...
    ((double(r)-centroid(1))*spacing(1)).^2 + ...
    ((double(c)-centroid(2))*spacing(2)).^2 + ...
    ((double(z)-centroid(3))*spacing(3)).^2 );

end


%% =========================================================================
% Normalize to [0,1]
% =========================================================================
function y = normalize01(x)

xmin = min(x);
xmax = max(x);

if xmax==xmin
    y = zeros(size(x));
else
    y = (x-xmin)/(xmax-xmin);
end

end


%% =========================================================================
% Centroid utilities
% =========================================================================
function c = centroidIdx(BW)

[r,c,z] = ind2sub(size(BW),find(BW));

assert(~isempty(r),'Centroid requested for empty mask.');

c = [mean(r) mean(c) mean(z)];

end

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


%% =========================================================================
% Resolve subject PET and PET-space mask
% =========================================================================
function [petPath,maskPath] = resolveSubjectFiles(rawRoot,subjectNumber)

petFolder = fullfile( ...
    rawRoot,sprintf('Subject %d',subjectNumber),'PET');

assert(isfolder(petFolder), ...
    'Subject %d PET folder not found:\n%s',subjectNumber,petFolder);

%% Native PET preferred exact name
preferredPET = fullfile( ...
    petFolder,sprintf('Subject_%d_PET.nii.gz',subjectNumber));

if isfile(preferredPET)

    petPath = preferredPET;

else

    candidates = dir(fullfile(petFolder,'*.nii*'));

    keep = false(numel(candidates),1);

    for i = 1:numel(candidates)

        nameLower = lower(candidates(i).name);

        keep(i) = ...
            contains(nameLower,'pet') && ...
            ~contains(nameLower,'mask') && ...
            ~contains(nameLower,'ct');
    end

    candidates = candidates(keep);

    assert(numel(candidates)==1, ...
        ['Could not uniquely resolve native PET for Subject %d.\n' ...
        'Expected preferred file:\n%s'], ...
        subjectNumber,preferredPET);

    petPath = fullfile(petFolder,candidates(1).name);
end

%% PET-space mask preferred exact name
preferredMask = fullfile( ...
    petFolder, ...
    sprintf('Subject_%d_ReferenceMask_On_PET.nii.gz',subjectNumber));

if isfile(preferredMask)

    maskPath = preferredMask;
    return;
end

candidates = dir(fullfile(petFolder,'*ReferenceMask*PET*.nii*'));

if numel(candidates)==1

    maskPath = fullfile(petFolder,candidates(1).name);
    return;
end

candidates = dir(fullfile(petFolder,'*Mask*PET*.nii*'));

assert(numel(candidates)==1, ...
    ['Could not uniquely resolve PET-space mask for Subject %d.\n' ...
    'Expected preferred file:\n%s'], ...
    subjectNumber,preferredMask);

maskPath = fullfile(petFolder,candidates(1).name);

end
