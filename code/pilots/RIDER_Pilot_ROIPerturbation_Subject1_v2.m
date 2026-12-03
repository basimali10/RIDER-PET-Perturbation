function RIDER_Pilot_ROIPerturbation_Subject1_v2()
% RIDER_Pilot_ROIPerturbation_Subject1_v2
%
% SUBJECT 1 ROI-PERTURBATION PILOT — UNIQUE BOUNDARY VERSION
% ==========================================================
%
% TWO SEPARATE EXPERIMENTS
% ------------------------
% A) Hot-sphere ROI perturbation
%    - Perturb labels 1-6 only.
%    - Keep labels 7-8 fixed.
%
% B) Background ROI perturbation
%    - Perturb labels 7-8 only.
%    - Keep labels 1-6 fixed.
%
% LOCKED SEVERITIES
% -----------------
% Moderate  = 10% target volume change
% High      = 20% target volume change
% Very_High = 28% target volume change
%
% AT EACH SEVERITY, FOR EACH EXPERIMENT
% -------------------------------------
% 10 genuine SHRINKAGE realizations
% 10 genuine EXPANSION realizations
%
% Therefore:
%   3 severities x 20 masks = 60 masks per experiment
%   120 perturbed masks total for Subject 1.
%
% UNIQUE-BOUNDARY REQUIREMENT
% ---------------------------
% The script explicitly verifies that, for every perturbed label, all
% 10 realizations at a given severity and direction have different voxel
% configurations. Duplicate configurations are rejected and regenerated.
%
% PAIRED / NESTED SEVERITY DESIGN
% -------------------------------
% For one accepted realization, the same stochastic boundary ranking is
% used for Moderate, High, and Very_High. Therefore the severity masks are
% nested extensions of the same boundary perturbation trajectory.
%
% ROI SHAPE GENERATION
% --------------------
% Shrinkage:
%   - only voxels from the outer ROI boundary layers are eligible;
%   - stochastic ranking creates different boundary configurations;
%   - the requested number of voxels is removed;
%   - 26-connectivity is required after shrinkage.
%
% Expansion:
%   - only unlabeled voxels surrounding the clean ROI are eligible;
%   - stochastic ranking creates different boundary configurations;
%   - the requested number of voxels is added;
%   - existing non-target labels are never overwritten;
%   - 26-connectivity is required.
%
% PET RULE
% --------
% Native PET is read-only and NEVER resampled or modified.
%
% OUTPUT ROOT
% -----------
% I:\1.Rider Project\Pilot_Perturbation\02_ROI\
%
% Results are Excel workbooks. A copy of this .m file is saved in 02_ROI.

clc;
close all;

timerAll = tic;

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
% 2. Locked pilot design
% =========================================================================
severityNames = ["Moderate","High","Very_High"];
severityPct = [10 20 28];

directions = ["Shrinkage","Expansion"];
nPerDirection = 10;

% Reproducible base seeds.
hotShrinkSeeds = (3101:3110)';
hotExpandSeeds = (3201:3210)';

bgShrinkSeeds  = (4101:4110)';
bgExpandSeeds  = (4201:4210)';

maxGenerationAttempts = 500;

%% ========================================================================
% 3. Read-only preflight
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
assert(all(ismember(0:8,double(unique(M0(:)))')),'Labels 0-8 missing.');
assert(all(isfinite(PET(:))),'Native PET contains non-finite values.');

voxelVolume_mL = prod(spacing)/1000;

fprintf('\n============================================================\n');
fprintf(' RIDER SUBJECT 1 ROI PERTURBATION PILOT v2\n');
fprintf('============================================================\n');
fprintf('Matrix                    : %d x %d x %d\n', ...
    size(PET,1),size(PET,2),size(PET,3));
fprintf('Spacing                   : %.6f x %.6f x %.6f mm\n', ...
    spacing(1),spacing(2),spacing(3));
fprintf('Hot labels                : 1-6\n');
fprintf('Background labels         : 7-8\n');
fprintf('Severity                  : 10%% / 20%% / 28%%\n');
fprintf('Shrinkages / severity     : 10\n');
fprintf('Expansions / severity     : 10\n');
fprintf('Masks / experiment        : 60\n');
fprintf('Total masks               : 120\n');
fprintf('Unique boundary enforced  : YES\n');
fprintf('26-connectivity enforced  : YES\n');
fprintf('Native PET resampled      : NO\n');
fprintf('============================================================\n\n');

%% ========================================================================
% 4. Refuse to mix with an older ROI pilot
% =========================================================================
if isfolder(roiRoot)
    oldMasks = dir(fullfile(roiRoot,'**','*.nii.gz'));
    oldXlsx = dir(fullfile(roiRoot,'**','*.xlsx'));

    if ~isempty(oldMasks) || ~isempty(oldXlsx)
        error(['Existing ROI pilot outputs were found under:\n%s\n' ...
            'Delete/move the previous ROI pilot before running v2.\n' ...
            'No files were overwritten.'],roiRoot);
    end
end

%% ========================================================================
% 5. Create folders
% =========================================================================
if ~isfolder(roiRoot), mkdir(roiRoot); end
if ~isfolder(hotRoot), mkdir(hotRoot); end
if ~isfolder(bgRoot), mkdir(bgRoot); end
if ~isfolder(hotResults), mkdir(hotResults); end
if ~isfolder(bgResults), mkdir(bgResults); end

for s = 1:numel(severityNames)
    for d = 1:numel(directions)

        p1 = fullfile(hotRoot,char(severityNames(s)),char(directions(d)));
        p2 = fullfile(bgRoot,char(severityNames(s)),char(directions(d)));

        if ~isfolder(p1), mkdir(p1); end
        if ~isfolder(p2), mkdir(p2); end
    end
end

sourceScriptPath = [mfilename('fullpath') '.m'];
savedScriptPath = fullfile( ...
    roiRoot,'RIDER_Pilot_ROIPerturbation_Subject1_v2.m');

if isfile(sourceScriptPath)
    if ~strcmpi(sourceScriptPath,savedScriptPath)
        copyfile(sourceScriptPath,savedScriptPath,'f');
    end
end

%% ========================================================================
% 6. Subject 1 activity truth
% =========================================================================
daysSinceAssay = 5;
decayFactor = 2^(-daysSinceAssay/271);

ExpectedHot = 64.75*decayFactor;
ExpectedBG  = 16.28*decayFactor;
TrueTBR = 4.00;

[cleanHot,cleanBG,cleanPct] = quantifyPET( ...
    PET,M0,voxelVolume_mL,ExpectedHot,ExpectedBG,TrueTBR);

%% ========================================================================
% 7. Hot-sphere experiment
% =========================================================================
fprintf('\n============================================================\n');
fprintf(' EXPERIMENT A: HOT-SPHERE ROI PERTURBATION\n');
fprintf('============================================================\n');

hotSeedSets = struct( ...
    'Shrinkage',hotShrinkSeeds, ...
    'Expansion',hotExpandSeeds);

[hotQuant,hotBG,hotQC,hotWholeQC,hotPct] = runExperiment( ...
    PET,M0,mInfo,spacing,voxelVolume_mL, ...
    ExpectedHot,ExpectedBG,TrueTBR, ...
    cleanHot,cleanBG, ...
    1:6,"Hot_Sphere_ROI",hotRoot, ...
    severityNames,severityPct,directions,nPerDirection, ...
    hotSeedSets,maxGenerationAttempts);

%% ========================================================================
% 8. Background experiment
% =========================================================================
fprintf('\n============================================================\n');
fprintf(' EXPERIMENT B: BACKGROUND ROI PERTURBATION\n');
fprintf('============================================================\n');

bgSeedSets = struct( ...
    'Shrinkage',bgShrinkSeeds, ...
    'Expansion',bgExpandSeeds);

[bgQuant,bgBG,bgQC,bgWholeQC,bgPct] = runExperiment( ...
    PET,M0,mInfo,spacing,voxelVolume_mL, ...
    ExpectedHot,ExpectedBG,TrueTBR, ...
    cleanHot,cleanBG, ...
    7:8,"Background_ROI",bgRoot, ...
    severityNames,severityPct,directions,nPerDirection, ...
    bgSeedSets,maxGenerationAttempts);

%% ========================================================================
% 9. Integrity checks
% =========================================================================
% 60 masks per experiment.
assert(height(hotQuant)==60*6,'Hot quantitative row count mismatch.');
assert(height(hotBG)==60,'Hot background row count mismatch.');
assert(height(hotQC)==60*6,'Hot label-QC row count mismatch.');
assert(height(hotWholeQC)==60,'Hot whole-mask QC row count mismatch.');
assert(height(hotPct)==60*8,'Hot percentile row count mismatch.');

assert(height(bgQuant)==60*6,'Background quantitative row count mismatch.');
assert(height(bgBG)==60,'Background background row count mismatch.');
assert(height(bgQC)==60*2,'Background label-QC row count mismatch.');
assert(height(bgWholeQC)==60,'Background whole-mask QC row count mismatch.');
assert(height(bgPct)==60*8,'Background percentile row count mismatch.');

hotMasks = dir(fullfile(hotRoot,'**','*.nii.gz'));
bgMasks  = dir(fullfile(bgRoot,'**','*.nii.gz'));

assert(numel(hotMasks)==60,'Expected 60 hot masks, found %d.',numel(hotMasks));
assert(numel(bgMasks)==60,'Expected 60 background masks, found %d.',numel(bgMasks));

% Final explicit uniqueness audit from QC configuration IDs.
auditUniqueness(hotQC,1:6,severityNames,directions,nPerDirection);
auditUniqueness(bgQC,7:8,severityNames,directions,nPerDirection);

%% ========================================================================
% 10. Save Excel results
% =========================================================================
hotQuantXlsx = fullfile( ...
    hotResults,'ROI_Pilot_HotSphere_Quantitative_Metrics_v2.xlsx');

hotBGXlsx = fullfile( ...
    hotResults,'ROI_Pilot_HotSphere_Background_Metrics_v2.xlsx');

hotQCXlsx = fullfile( ...
    hotResults,'ROI_Pilot_HotSphere_QC_Metrics_v2.xlsx');

hotPctXlsx = fullfile( ...
    hotResults,'ROI_Pilot_HotSphere_Percentiles_P0_P100_v2.xlsx');

writetable(cleanHot,hotQuantXlsx,'Sheet','Clean_Baseline');
writetable(hotQuant,hotQuantXlsx,'Sheet','All_Perturbed');

writetable(cleanBG,hotBGXlsx,'Sheet','Clean_Baseline');
writetable(hotBG,hotBGXlsx,'Sheet','All_Perturbed');

writetable(hotQC,hotQCXlsx,'Sheet','Label_QC');
writetable(hotWholeQC,hotQCXlsx,'Sheet','WholeMask_QC');

writetable(cleanPct,hotPctXlsx,'Sheet','Clean_Baseline');
writetable(hotPct,hotPctXlsx,'Sheet','All_Perturbed');

bgQuantXlsx = fullfile( ...
    bgResults,'ROI_Pilot_Background_Quantitative_Metrics_v2.xlsx');

bgBGXlsx = fullfile( ...
    bgResults,'ROI_Pilot_Background_Background_Metrics_v2.xlsx');

bgQCXlsx = fullfile( ...
    bgResults,'ROI_Pilot_Background_QC_Metrics_v2.xlsx');

bgPctXlsx = fullfile( ...
    bgResults,'ROI_Pilot_Background_Percentiles_P0_P100_v2.xlsx');

writetable(cleanHot,bgQuantXlsx,'Sheet','Clean_Baseline');
writetable(bgQuant,bgQuantXlsx,'Sheet','All_Perturbed');

writetable(cleanBG,bgBGXlsx,'Sheet','Clean_Baseline');
writetable(bgBG,bgBGXlsx,'Sheet','All_Perturbed');

writetable(bgQC,bgQCXlsx,'Sheet','Label_QC');
writetable(bgWholeQC,bgQCXlsx,'Sheet','WholeMask_QC');

writetable(cleanPct,bgPctXlsx,'Sheet','Clean_Baseline');
writetable(bgPct,bgPctXlsx,'Sheet','All_Perturbed');

%% ========================================================================
% 11. Completion
% =========================================================================
elapsed = toc(timerAll);

fprintf('\n============================================================\n');
fprintf(' ROI PERTURBATION PILOT v2 COMPLETE\n');
fprintf('============================================================\n');
fprintf('Hot-sphere masks          : %d\n',numel(hotMasks));
fprintf('Background masks          : %d\n',numel(bgMasks));
fprintf('TOTAL masks               : %d\n',numel(hotMasks)+numel(bgMasks));
fprintf('10 unique shrinkages      : VERIFIED\n');
fprintf('10 unique expansions      : VERIFIED\n');
fprintf('Native PET resampled      : NO\n');
fprintf('Clean mask overwritten    : NO\n');
fprintf('\nHot results:\n%s\n',hotResults);
fprintf('\nBackground results:\n%s\n',bgResults);
fprintf('\nSaved MATLAB script:\n%s\n',savedScriptPath);
fprintf('\nRuntime: %.2f minutes\n',elapsed/60);
fprintf('============================================================\n');

end


%% =========================================================================
% Run one experiment with uniqueness enforcement
% =========================================================================
function [AllQuant,AllBG,AllQC,AllWholeQC,AllPct] = runExperiment( ...
    PET,M0,mInfo,spacing,voxelVolume_mL, ...
    ExpectedHot,ExpectedBG,TrueTBR, ...
    cleanHot,cleanBG, ...
    targetLabels,experimentName,experimentRoot, ...
    severityNames,severityPct,directions,nPerDirection, ...
    seedSets,maxAttempts)

AllQuant = table();
AllBG = table();
AllQC = table();
AllWholeQC = table();
AllPct = table();

nSev = numel(severityNames);
nLabels = numel(targetLabels);

% priorConfigs{direction,severity,label} is a cell array containing the
% accepted linear-index vectors for previous realizations.
priorConfigs = cell(numel(directions),nSev,nLabels);

for d = 1:numel(directions)

    direction = directions(d);

    if direction=="Shrinkage"
        baseSeeds = seedSets.Shrinkage;
    else
        baseSeeds = seedSets.Expansion;
    end

    for r = 1:nPerDirection

        accepted = false;

        for attempt = 1:maxAttempts

            actualSeed = baseSeeds(r) + (attempt-1)*100000;

            [maskSets,qcSets,valid] = generateNestedBoundarySets( ...
                M0,targetLabels,direction,severityPct,spacing,actualSeed);

            if ~valid
                continue;
            end

            % Enforce per-label uniqueness at every severity.
            isUnique = true;

            for s = 1:nSev
                for k = 1:nLabels

                    L = targetLabels(k);
                    idxVec = find(maskSets{s}==L);

                    previous = priorConfigs{d,s,k};

                    if ~isempty(previous)
                        for p = 1:numel(previous)
                            if isequal(idxVec,previous{p})
                                isUnique = false;
                                break;
                            end
                        end
                    end

                    if ~isUnique, break; end
                end
                if ~isUnique, break; end
            end

            if ~isUnique
                continue;
            end

            accepted = true;
            break;
        end

        assert(accepted, ...
            ['Could not generate a fully unique %s realization %d ' ...
             'after %d attempts.'],direction,r,maxAttempts);

        % Register accepted configurations.
        for s = 1:nSev
            for k = 1:nLabels

                L = targetLabels(k);
                idxVec = find(maskSets{s}==L);

                previous = priorConfigs{d,s,k};

                if isempty(previous)
                    previous = {};
                end

                previous{end+1} = idxVec; %#ok<AGROW>
                priorConfigs{d,s,k} = previous;
            end
        end

        fprintf('\n%s | %s %02d | base seed %d | accepted attempt %d | seed %d\n', ...
            experimentName,direction,r,baseSeeds(r),attempt,actualSeed);

        %% Save and quantify all three paired severity masks
        for s = 1:nSev

            severity = severityNames(s);
            requestedMagnitude = severityPct(s);

            if direction=="Shrinkage"
                requestedSignedPct = -requestedMagnitude;
                code = 'S';
            else
                requestedSignedPct = requestedMagnitude;
                code = 'E';
            end

            Mp = maskSets{s};
            Q = qcSets{s};

            outDir = fullfile( ...
                experimentRoot,char(severity),char(direction));

            outBase = fullfile(outDir, ...
                sprintf('Subject_01_ROIPerturb_%s_%s%02d_Mask', ...
                char(severity),code,r));

            outGz = [outBase '.nii.gz'];

            if isfile(outGz)
                error('Refusing to overwrite:\n%s',outGz);
            end

            outInfo = mInfo;
            outInfo.Datatype = 'uint8';
            outInfo.BitsPerPixel = 8;

            niftiwrite(uint8(Mp),outBase,outInfo,'Compressed',true);

            %% Label QC metadata
            Q.Experiment = repmat(experimentName,height(Q),1);
            Q.Severity = repmat(severity,height(Q),1);
            Q.PerturbationType = repmat(direction,height(Q),1);
            Q.Realization = repmat(r,height(Q),1);
            Q.BaseSeed = repmat(baseSeeds(r),height(Q),1);
            Q.ActualSeed = repmat(actualSeed,height(Q),1);
            Q.GenerationAttempt = repmat(attempt,height(Q),1);
            Q.UniqueBoundaryConfiguration = true(height(Q),1);

            AllQC = [AllQC; Q]; %#ok<AGROW>

            %% Whole mask QC
            A = M0>0;
            B = Mp>0;

            inter = nnz(A&B);
            uni = nnz(A|B);

            wholeDice = 2*inter/(nnz(A)+nnz(B));
            wholeJaccard = inter/uni;

            c0 = centroidIdx(A);
            c1 = centroidIdx(B);

            wholeCentroid = centroidMM(c0,c1,spacing);

            wholeVolChange = 100*(nnz(B)-nnz(A))/nnz(A);

            wholeRow = table( ...
                experimentName,severity,direction,r, ...
                baseSeeds(r),actualSeed,attempt, ...
                requestedMagnitude,requestedSignedPct, ...
                nnz(A),nnz(B),wholeVolChange, ...
                wholeDice,wholeJaccard,wholeCentroid, ...
                'VariableNames',{ ...
                'Experiment','Severity','PerturbationType','Realization', ...
                'BaseSeed','ActualSeed','GenerationAttempt', ...
                'RequestedMagnitude_percent', ...
                'RequestedSignedVolumeChange_percent', ...
                'CleanWholeMaskVoxelCount','PerturbedWholeMaskVoxelCount', ...
                'WholeMaskVolumeChange_percent', ...
                'WholeMaskDice','WholeMaskJaccard', ...
                'WholeMaskCentroidDisplacement_mm'});

            AllWholeQC = [AllWholeQC; wholeRow]; %#ok<AGROW>

            %% PET metrics
            [H,BG,Pct] = quantifyPET( ...
                PET,Mp,voxelVolume_mL, ...
                ExpectedHot,ExpectedBG,TrueTBR);

            H.Experiment = repmat(experimentName,height(H),1);
            H.Severity = repmat(severity,height(H),1);
            H.PerturbationType = repmat(direction,height(H),1);
            H.Realization = repmat(r,height(H),1);
            H.BaseSeed = repmat(baseSeeds(r),height(H),1);
            H.ActualSeed = repmat(actualSeed,height(H),1);
            H.GenerationAttempt = repmat(attempt,height(H),1);
            H.RequestedMagnitude_percent = ...
                repmat(requestedMagnitude,height(H),1);
            H.RequestedSignedVolumeChange_percent = ...
                repmat(requestedSignedPct,height(H),1);

            H = addCleanDeltas(H,cleanHot);

            AllQuant = [AllQuant; H]; %#ok<AGROW>

            BG.Experiment = experimentName;
            BG.Severity = severity;
            BG.PerturbationType = direction;
            BG.Realization = r;
            BG.BaseSeed = baseSeeds(r);
            BG.ActualSeed = actualSeed;
            BG.GenerationAttempt = attempt;
            BG.RequestedMagnitude_percent = requestedMagnitude;
            BG.RequestedSignedVolumeChange_percent = requestedSignedPct;

            BG.Delta_BackgroundMean_percent = ...
                pctChange(BG.BackgroundMean_kBq_mL, ...
                cleanBG.BackgroundMean_kBq_mL);

            BG.Delta_BackgroundSD_percent = ...
                pctChange(BG.BackgroundSD_kBq_mL, ...
                cleanBG.BackgroundSD_kBq_mL);

            BG.Delta_BackgroundCOV_percentagePoints = ...
                BG.BackgroundCOV_percent-cleanBG.BackgroundCOV_percent;

            AllBG = [AllBG; BG]; %#ok<AGROW>

            Pct.Experiment = repmat(experimentName,height(Pct),1);
            Pct.Severity = repmat(severity,height(Pct),1);
            Pct.PerturbationType = repmat(direction,height(Pct),1);
            Pct.Realization = repmat(r,height(Pct),1);
            Pct.BaseSeed = repmat(baseSeeds(r),height(Pct),1);
            Pct.ActualSeed = repmat(actualSeed,height(Pct),1);
            Pct.GenerationAttempt = repmat(attempt,height(Pct),1);
            Pct.RequestedMagnitude_percent = ...
                repmat(requestedMagnitude,height(Pct),1);
            Pct.RequestedSignedVolumeChange_percent = ...
                repmat(requestedSignedPct,height(Pct),1);

            AllPct = [AllPct; Pct]; %#ok<AGROW>

            fprintf('  %-9s %+6.1f%% | saved\n', ...
                severity,requestedSignedPct);
        end
    end
end

end


%% =========================================================================
% Generate paired nested boundary configurations for one realization
% =========================================================================
function [maskSets,qcSets,valid] = generateNestedBoundarySets( ...
    M0,targetLabels,direction,severityPct,spacing,seed)

rng(seed,'twister');

nSev = numel(severityPct);
nLabels = numel(targetLabels);

maskSets = cell(nSev,1);
qcSets = cell(nSev,1);

for s = 1:nSev
    maskSets{s} = M0;
end

% For expansion, reserve added voxels from earlier target labels so that
% target ROIs cannot overlap each other.
reservedAdded = false(size(M0));

valid = true;

for k = 1:nLabels

    L = targetLabels(k);
    cleanROI = M0==L;

    n0 = nnz(cleanROI);
    assert(n0>0,'Label %d is empty.',L);

    centroid0 = centroidIdx(cleanROI);

    randomField = rand(size(M0));

    if direction=="Shrinkage"

        maxRemove = n0 - max(1,round(n0*(1-max(severityPct)/100)));

        candidateMask = outerLayersForRemoval(cleanROI,maxRemove);

        candidateIdx = find(candidateMask);

        if numel(candidateIdx) < maxRemove
            valid = false;
            return;
        end

        d = physicalDistanceAtIndices( ...
            size(M0),candidateIdx,centroid0,spacing);

        dNorm = normalize01(d);
        rVals = randomField(candidateIdx);

        % Geometry matters, but stochasticity is deliberately substantial
        % to create genuinely different boundary configurations.
        score = 0.45*dNorm + 0.55*rVals;

        [~,ord] = sort(score,'descend');
        rankedCandidates = candidateIdx(ord);

        for s = 1:nSev

            targetN = max(1,round(n0*(1-severityPct(s)/100)));
            nRemove = n0-targetN;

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
        maxAdd = round(n0*(1+max(severityPct)/100)) - n0;

        forbidden = (M0~=0) | reservedAdded;

        candidateMask = surroundingLayersForAddition( ...
            cleanROI,forbidden,maxAdd);

        candidateIdx = find(candidateMask);

        if numel(candidateIdx) < maxAdd
            valid = false;
            return;
        end

        d = physicalDistanceAtIndices( ...
            size(M0),candidateIdx,centroid0,spacing);

        dNorm = normalize01(d);
        rVals = randomField(candidateIdx);

        score = 0.45*dNorm + 0.55*rVals;

        [~,ord] = sort(score,'ascend');
        rankedCandidates = candidateIdx(ord);

        maxChosen = rankedCandidates(1:maxAdd);

        % Reserve the maximum-severity additions from this label so later
        % target labels cannot overlap it.
        reservedAdded(maxChosen) = true;

        for s = 1:nSev

            targetN = round(n0*(1+severityPct(s)/100));
            nAdd = targetN-n0;

            addIdx = rankedCandidates(1:nAdd);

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

% Verify all non-target labels remained voxel-for-voxel identical.
fixedLabels = setdiff(1:8,targetLabels);

for s = 1:nSev
    for L = fixedLabels
        if ~isequal(M0==L,maskSets{s}==L)
            valid = false;
            return;
        end
    end
end

% Build QC for each severity.
for s = 1:nSev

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
    end

    qcSets{s} = table( ...
        Label,CleanVoxelCount,TargetVoxelCount,PerturbedVoxelCount, ...
        RequestedVolumeChange_percent,AchievedVolumeChange_percent, ...
        Dice,Jaccard,CentroidDisplacement_mm,Is26Connected);
end

end


%% =========================================================================
% Candidate outer layers for shrinkage
% =========================================================================
function candidateMask = outerLayersForRemoval(cleanROI,nNeeded)

candidateMask = false(size(cleanROI));
remaining = cleanROI;

se = ones(3,3,3);

while nnz(candidateMask) < nNeeded && any(remaining(:))

    eroded = imerode(remaining,se);
    layer = remaining & ~eroded;

    candidateMask = candidateMask | layer;
    remaining = eroded;
end

end


%% =========================================================================
% Candidate surrounding layers for expansion
% =========================================================================
function candidateMask = surroundingLayersForAddition( ...
    cleanROI,forbidden,nNeeded)

candidateMask = false(size(cleanROI));
grown = cleanROI;

se = ones(3,3,3);

while nnz(candidateMask) < nNeeded

    dilated = imdilate(grown,se);

    newLayer = dilated & ~grown & ~forbidden;

    candidateMask = candidateMask | newLayer;
    grown = dilated;

    if ~any(newLayer(:)) && nnz(candidateMask)<nNeeded
        break;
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
% Physical distance for selected linear indices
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
% Normalize vector to [0,1]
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
% Add deltas from clean hot-sphere metrics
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

end


%% =========================================================================
% PET quantification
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

pNames = arrayfun( ...
    @(q)sprintf('P%d',q),0:100,'UniformOutput',false);

Pct = [ ...
    table(Label,ROI,Diameter_mm,VoxelCount,ROI_Volume_mL), ...
    array2table(P,'VariableNames',pNames)];

end


%% =========================================================================
% Final uniqueness audit
% =========================================================================
function auditUniqueness(Q,targetLabels,severityNames,directions,nExpected)

for d = 1:numel(directions)
    for s = 1:numel(severityNames)
        for L = targetLabels

            rows = Q( ...
                Q.PerturbationType==directions(d) & ...
                Q.Severity==severityNames(s) & ...
                Q.Label==L,:);

            assert(height(rows)==nExpected, ...
                'Uniqueness audit row-count failure.');

            assert(all(rows.UniqueBoundaryConfiguration), ...
                'Uniqueness flag failure.');
        end
    end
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

function p = pctChange(newValue,referenceValue)

p = 100*(newValue-referenceValue)/abs(referenceValue);

end
