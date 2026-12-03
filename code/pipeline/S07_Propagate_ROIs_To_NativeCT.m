function S07_Propagate_ROIs_To_NativeCT()
% RIDER_Propagate_ReferenceROIs_To_NativeCT_All20_v1
%
% ROI PROPAGATION AFTER FINAL CORRECTED RIGID REGISTRATION
% v2 FIX: NIfTI Description shortened to satisfy the <80-character limit.
% v3 FIX: visual QC now passes only labels actually present in each 2-D slice.
% ========================================================
%
% PURPOSE
% -------
% Propagate the locked Subject 1 reference ROI labels (1-8) into the
% NATIVE CT space of Subjects 2-20 using the FINAL corrected rigid
% transforms.
%
% METHOD
% ------
% For each Subject 2-20:
%
%   Subject 1 labeled reference mask (fixed CT grid)
%                     |
%                     | inverse(final corrected rigid transform)
%                     v
%            Subject N native CT grid
%
% Nearest-neighbor interpolation is used for ALL label propagation.
%
% FINAL CORRECTED TRANSFORMS
% --------------------------
% Uses:
%
% I:\1.Rider Project\output\Rigid_CT_Registration\Transforms\
% Subject_XX_RigidTransform_To_Subject1_InternalSphereCorrected.mat
%
% These transforms map:
%   native moving CT registration coordinates -> Subject 1 fixed
%   registration coordinates.
%
% Therefore propagation from fixed mask -> native moving CT uses the
% INVERSE corrected transform.
%
% OUTPUT MASK
% -----------
% Each propagated mask is saved in the native CT folder as:
%
% Subject_N_ReferenceMask_On_NativeCT.nii.gz
%
% OLD MASK DELETION
% -----------------
% After the NEW mask has been generated and its QC calculations have
% succeeded, the script deletes/replaces obsolete masks for that subject:
%
% CT folder:
%   Subject_N_ReferenceMask_On_RigidCT.nii.gz
%   Subject_N_ReferenceMask_On_NativeCT.nii.gz   (old version if present)
%
% PET folder:
%   Subject_N_ReferenceMask_On_PET.nii.gz
%
% The PET mask is removed because it was derived from the superseded
% registration and must NOT be reused later. It is NOT regenerated here.
%
% Subject 1 reference mask is NEVER modified or deleted.
%
% QC
% --
% 1. Native-mask matrix/geometry matches native CT.
% 2. Labels 1-8 are preserved.
% 3. Native mask is round-tripped back to Subject 1 using the FINAL
%    corrected forward transform.
% 4. For every label 1-8:
%       Dice
%       Jaccard
%       centroid displacement after round-trip
%       native-vs-reference physical volume difference
% 5. Whole-mask Dice/Jaccard.
% 6. One CT+label overlay PNG per subject.
%
% No arbitrary pass/fail threshold is imposed.
%
% IMPORTANT
% ---------
% This script performs CT ROI propagation only.
% It does NOT resample masks to PET.
% It does NOT calculate PET statistics.

clc;
close all;

totalTimer = tic;

%% ============================================================
% 1. Paths
% =============================================================
projectRoot = 'I:\1.Rider Project';
dataRoot = fullfile(projectRoot,'Raw data');

fixedPath = fullfile( ...
    dataRoot,'Subject 1','CT','Subject_1_CT.nii.gz');

transformFolder = fullfile( ...
    projectRoot,'output','Rigid_CT_Registration','Transforms');

qcFolder = fullfile( ...
    projectRoot,'output','Rigid_CT_Registration','QC');

assert(isfile(fixedPath), ...
    'Subject 1 fixed CT not found:\n%s',fixedPath);

assert(isfolder(transformFolder), ...
    'Transform folder not found:\n%s',transformFolder);

assert(isfolder(qcFolder), ...
    'Existing QC folder not found:\n%s',qcFolder);

%% ============================================================
% 2. QC output files
% =============================================================
subjectQCPath = fullfile(qcFolder, ...
    'ROI_Propagation_Subject_QC.csv');

labelQCPath = fullfile(qcFolder, ...
    'ROI_Propagation_Label_QC_AllSubjects.csv');

summaryPath = fullfile(qcFolder, ...
    'ROI_Propagation_QC_Summary.txt');

%% ============================================================
% 3. Fixed CT/reference geometry
% =============================================================
fixedInfo = niftiinfo(fixedPath);
fixedCT = double(squeeze(niftiread(fixedInfo)));

assert(ndims(fixedCT)==3, ...
    'Subject 1 CT must be 3-D.');

fixedSpacing = double(fixedInfo.PixelDimensions(1:3));

Rfixed = imref3d( ...
    size(fixedCT), ...
    fixedSpacing(2), ...
    fixedSpacing(1), ...
    fixedSpacing(3));

fixedVoxelVolumeMM3 = prod(fixedSpacing);

%% ============================================================
% 4. Resolve locked Subject 1 reference labels
% =============================================================
maskCandidates = {
    fullfile(dataRoot,'Subject 1','CT','Reference Roi.gz')
    fullfile(dataRoot,'Subject 1','CT','Reference Roi.nii.gz')
    fullfile(dataRoot,'Subject 1','CT','Reference Roi_Labeled_1-8.nii.gz')
    fullfile(dataRoot,'Subject 1','CT','Reference Roi Labeled 1-8.nii.gz')
    };

[referenceMask,maskSource,tempAlias,maskMode] = ...
    loadReferenceMaskForQC(maskCandidates,fixedCT,fixedInfo);

assert(isequal(size(referenceMask),size(fixedCT)), ...
    'Reference mask does not match Subject 1 CT.');

assert(isequal(unique(referenceMask(:))',0:8), ...
    'Reference mask must resolve to labels 0-8.');

referenceMask = uint8(referenceMask);

fprintf('\n============================================================\n');
fprintf(' RIDER ROI PROPAGATION â€” FINAL CORRECTED RIGID TRANSFORMS\n');
fprintf('============================================================\n');
fprintf('Reference CT       : Subject 1\n');
fprintf('Reference mask     : %s\n',maskSource);
fprintf('Reference mask mode: %s\n',maskMode);
fprintf('Subjects propagated: 2-20\n');
fprintf('Interpolation      : nearest-neighbor\n');
fprintf('Output space       : each subject native CT\n');
fprintf('ROI labels         : 1-8\n');
fprintf('PET propagation    : NOT performed\n');
fprintf('QC folder          : %s\n',qcFolder);
fprintf('============================================================\n\n');

%% ============================================================
% 5. Reference label statistics
% =============================================================
referenceVoxelCount = zeros(8,1);
referenceVolumeMM3 = zeros(8,1);
referenceCentroidRow = zeros(8,1);
referenceCentroidCol = zeros(8,1);
referenceCentroidSlice = zeros(8,1);

for L = 1:8

    idx = find(referenceMask==L);

    assert(~isempty(idx), ...
        'Reference label %d is empty.',L);

    [r,c,s] = ind2sub(size(referenceMask),idx);

    referenceVoxelCount(L) = numel(idx);
    referenceVolumeMM3(L) = ...
        referenceVoxelCount(L)*fixedVoxelVolumeMM3;

    referenceCentroidRow(L) = mean(double(r));
    referenceCentroidCol(L) = mean(double(c));
    referenceCentroidSlice(L) = mean(double(s));
end

%% ============================================================
% 6. Preflight all Subjects 2-20
% =============================================================
fprintf('PREFLIGHT\n');
fprintf('---------\n');

for subjectNumber = 2:20

    nativeCTPath = fullfile( ...
        dataRoot,sprintf('Subject %d',subjectNumber), ...
        'CT',sprintf('Subject_%d_CT.nii.gz',subjectNumber));

    correctedTransformPath = fullfile( ...
        transformFolder, ...
        sprintf(['Subject_%02d_RigidTransform_To_Subject1_' ...
        'InternalSphereCorrected.mat'],subjectNumber));

    assert(isfile(nativeCTPath), ...
        'Native CT missing for Subject %d:\n%s', ...
        subjectNumber,nativeCTPath);

    assert(isfile(correctedTransformPath), ...
        'Final corrected transform missing for Subject %d:\n%s', ...
        subjectNumber,correctedTransformPath);
end

fprintf('PASS: 19/19 native CTs and final corrected transforms found.\n\n');

%% ============================================================
% 7. Preallocate QC
% =============================================================
nSubjects = 19;
nLabels = 8;
nLabelRows = nSubjects*nLabels;

Subject = (2:20)';

GeometryMatch = false(nSubjects,1);
AllLabelsPresent = false(nSubjects,1);
WholeMask_Dice = nan(nSubjects,1);
WholeMask_Jaccard = nan(nSubjects,1);
Mean_Label_Dice = nan(nSubjects,1);
Minimum_Label_Dice = nan(nSubjects,1);
Mean_CentroidDisplacement_mm = nan(nSubjects,1);
Maximum_CentroidDisplacement_mm = nan(nSubjects,1);
Runtime_seconds = nan(nSubjects,1);
Deleted_Old_RigidCT_Mask = false(nSubjects,1);
Deleted_Old_PET_Mask = false(nSubjects,1);

LabelSubject = zeros(nLabelRows,1);
LabelNumber = zeros(nLabelRows,1);
LabelName = strings(nLabelRows,1);
NativeVoxelCount = zeros(nLabelRows,1);
NativeVolume_mm3 = nan(nLabelRows,1);
ReferenceVolume_mm3 = nan(nLabelRows,1);
VolumeDifference_percent = nan(nLabelRows,1);
RoundTrip_Dice = nan(nLabelRows,1);
RoundTrip_Jaccard = nan(nLabelRows,1);
RoundTrip_CentroidDisplacement_mm = nan(nLabelRows,1);

labelNames = {
    '36 mm sphere'
    '27 mm sphere'
    '21 mm sphere'
    '16 mm sphere'
    '12 mm sphere'
    '9 mm sphere'
    '20 mm background center'
    '20 mm background other'
    };

labelRow = 0;

%% ============================================================
% 8. Propagate Subjects 2-20
% =============================================================
for subjectNumber = 2:20

    subjectTimer = tic;
    sIndex = subjectNumber-1;

    fprintf('\n============================================================\n');
    fprintf(' SUBJECT %02d / 20\n',subjectNumber);
    fprintf('============================================================\n');

    subjectCTFolder = fullfile( ...
        dataRoot,sprintf('Subject %d',subjectNumber),'CT');

    subjectPETFolder = fullfile( ...
        dataRoot,sprintf('Subject %d',subjectNumber),'PET');

    nativeCTPath = fullfile( ...
        subjectCTFolder, ...
        sprintf('Subject_%d_CT.nii.gz',subjectNumber));

    correctedTransformPath = fullfile( ...
        transformFolder, ...
        sprintf(['Subject_%02d_RigidTransform_To_Subject1_' ...
        'InternalSphereCorrected.mat'],subjectNumber));

    canonicalMaskPath = fullfile( ...
        subjectCTFolder, ...
        sprintf('Subject_%d_ReferenceMask_On_NativeCT.nii.gz', ...
        subjectNumber));

    canonicalMaskBase = erase(canonicalMaskPath,'.nii.gz');

    tempMaskBase = fullfile( ...
        subjectCTFolder, ...
        sprintf('Subject_%d_ReferenceMask_On_NativeCT_NEW_TEMP', ...
        subjectNumber));

    tempMaskPath = [tempMaskBase '.nii.gz'];

    oldRigidMaskPath = fullfile( ...
        subjectCTFolder, ...
        sprintf('Subject_%d_ReferenceMask_On_RigidCT.nii.gz', ...
        subjectNumber));

    oldPETMaskPath = fullfile( ...
        subjectPETFolder, ...
        sprintf('Subject_%d_ReferenceMask_On_PET.nii.gz', ...
        subjectNumber));

    if isfile(tempMaskPath)
        delete(tempMaskPath);
    end

    %% --------------------------------------------------------
    % Native CT geometry
    % ---------------------------------------------------------
    movingInfo = niftiinfo(nativeCTPath);
    movingCT = double(squeeze(niftiread(movingInfo)));

    movingSpacing = double(movingInfo.PixelDimensions(1:3));

    Rmoving = imref3d( ...
        size(movingCT), ...
        movingSpacing(2), ...
        movingSpacing(1), ...
        movingSpacing(3));

    movingVoxelVolumeMM3 = prod(movingSpacing);

    %% --------------------------------------------------------
    % Final corrected moving -> fixed rigid transform
    % ---------------------------------------------------------
    transformData = load(correctedTransformPath);

    assert(isfield(transformData,'tform'), ...
        'Subject %d corrected transform lacks variable tform.', ...
        subjectNumber);

    tform = transformData.tform;

    inverseTform = invert(tform);

    %% --------------------------------------------------------
    % Propagate fixed reference labels -> native moving CT
    % ---------------------------------------------------------
    propagatedMask = imwarp( ...
        referenceMask, ...
        Rfixed, ...
        inverseTform, ...
        'OutputView',Rmoving, ...
        'InterpolationMethod','nearest', ...
        'FillValues',uint8(0));

    propagatedMask = uint8(propagatedMask);

    assert(isequal(size(propagatedMask),size(movingCT)), ...
        'Subject %d propagated-mask matrix mismatch.', ...
        subjectNumber);

    propagatedLabels = unique(propagatedMask(:))';

    assert(all(ismember(0:8,propagatedLabels)), ...
        'Subject %d lost one or more labels 0-8 during propagation.', ...
        subjectNumber);

    AllLabelsPresent(sIndex) = true;

    %% --------------------------------------------------------
    % ROUND-TRIP QC:
    % native propagated mask -> fixed Subject 1 grid
    % ---------------------------------------------------------
    roundTripMask = imwarp( ...
        propagatedMask, ...
        Rmoving, ...
        tform, ...
        'OutputView',Rfixed, ...
        'InterpolationMethod','nearest', ...
        'FillValues',uint8(0));

    roundTripMask = uint8(roundTripMask);

    %% --------------------------------------------------------
    % Whole-mask round-trip Dice / Jaccard
    % ---------------------------------------------------------
    fixedForeground = referenceMask>0;
    roundTripForeground = roundTripMask>0;

    [WholeMask_Dice(sIndex),WholeMask_Jaccard(sIndex)] = ...
        diceJaccard(fixedForeground,roundTripForeground);

    %% --------------------------------------------------------
    % Per-label QC
    % ---------------------------------------------------------
    thisLabelDice = nan(8,1);
    thisCentroidError = nan(8,1);

    for L = 1:8

        labelRow = labelRow+1;

        nativeLabel = propagatedMask==L;
        fixedLabel = referenceMask==L;
        roundTripLabel = roundTripMask==L;

        [thisDice,thisJaccard] = ...
            diceJaccard(fixedLabel,roundTripLabel);

        thisLabelDice(L) = thisDice;

        nativeCount = nnz(nativeLabel);
        nativeVolume = nativeCount*movingVoxelVolumeMM3;

        volumeDiffPercent = ...
            100*(nativeVolume-referenceVolumeMM3(L)) / ...
            referenceVolumeMM3(L);

        % Fixed-space centroid after round-trip.
        rtIdx = find(roundTripLabel);

        assert(~isempty(rtIdx), ...
            'Subject %d label %d vanished after round-trip.', ...
            subjectNumber,L);

        [rtR,rtC,rtS] = ind2sub(size(roundTripLabel),rtIdx);

        dX = ...
            (mean(double(rtC))-referenceCentroidCol(L)) * ...
            fixedSpacing(2);

        dY = ...
            (mean(double(rtR))-referenceCentroidRow(L)) * ...
            fixedSpacing(1);

        dZ = ...
            (mean(double(rtS))-referenceCentroidSlice(L)) * ...
            fixedSpacing(3);

        centroidError = sqrt(dX^2+dY^2+dZ^2);

        thisCentroidError(L) = centroidError;

        LabelSubject(labelRow) = subjectNumber;
        LabelNumber(labelRow) = L;
        LabelName(labelRow) = labelNames{L};
        NativeVoxelCount(labelRow) = nativeCount;
        NativeVolume_mm3(labelRow) = nativeVolume;
        ReferenceVolume_mm3(labelRow) = referenceVolumeMM3(L);
        VolumeDifference_percent(labelRow) = volumeDiffPercent;
        RoundTrip_Dice(labelRow) = thisDice;
        RoundTrip_Jaccard(labelRow) = thisJaccard;
        RoundTrip_CentroidDisplacement_mm(labelRow) = ...
            centroidError;
    end

    Mean_Label_Dice(sIndex) = ...
        mean(thisLabelDice,'omitnan');

    Minimum_Label_Dice(sIndex) = ...
        min(thisLabelDice,[],'omitnan');

    Mean_CentroidDisplacement_mm(sIndex) = ...
        mean(thisCentroidError,'omitnan');

    Maximum_CentroidDisplacement_mm(sIndex) = ...
        max(thisCentroidError,[],'omitnan');

    %% --------------------------------------------------------
    % Save NEW mask to temporary file first
    % ---------------------------------------------------------
    outInfo = movingInfo;
    outInfo.Datatype = 'uint8';
    outInfo.BitsPerPixel = 8;

    if isfield(outInfo,'Description')
        % NIfTI-1 Description field must be <80 characters.
        outInfo.Description = sprintf( ...
            'S%02d ROI labels 1-8 on native CT; final corrected rigid', ...
            subjectNumber);
    end

    niftiwrite( ...
        propagatedMask, ...
        tempMaskBase, ...
        outInfo, ...
        'Compressed',true);

    assert(isfile(tempMaskPath), ...
        'Subject %d temporary propagated mask failed to save.', ...
        subjectNumber);

    %% --------------------------------------------------------
    % Reload saved mask and verify native CT geometry
    % ---------------------------------------------------------
    savedMaskInfo = niftiinfo(tempMaskPath);
    savedMask = uint8(squeeze(niftiread(savedMaskInfo)));

    matrixMatch = isequal(size(savedMask),size(movingCT));

    spacingMatch = all( ...
        abs(double(savedMaskInfo.PixelDimensions(1:3)) - ...
        movingSpacing) < 1e-6);

    labelsMatch = isequal(unique(savedMask(:))',0:8);

    GeometryMatch(sIndex) = ...
        matrixMatch && spacingMatch && labelsMatch;

    assert(GeometryMatch(sIndex), ...
        'Subject %d saved propagated-mask geometry/labels failed QC.', ...
        subjectNumber);

    %% --------------------------------------------------------
    % Save visual native-CT propagation QC BEFORE replacement
    % ---------------------------------------------------------
    savePropagationQCImage( ...
        movingCT, ...
        propagatedMask, ...
        qcFolder, ...
        subjectNumber);

    %% --------------------------------------------------------
    % DELETE obsolete masks only after new mask + QC succeeded
    % ---------------------------------------------------------
    if isfile(oldRigidMaskPath)
        delete(oldRigidMaskPath);
        Deleted_Old_RigidCT_Mask(sIndex) = true;
        fprintf('Deleted old CT-grid propagated mask:\n%s\n', ...
            oldRigidMaskPath);
    end

    if isfile(canonicalMaskPath)
        delete(canonicalMaskPath);
        fprintf('Deleted previous native-CT propagated mask.\n');
    end

    % PET masks from Subjects 2-20 are downstream products of the
    % superseded registration. Remove them so they cannot be reused.
    if isfile(oldPETMaskPath)
        delete(oldPETMaskPath);
        Deleted_Old_PET_Mask(sIndex) = true;
        fprintf('Deleted stale PET propagated mask:\n%s\n', ...
            oldPETMaskPath);
    end

    %% --------------------------------------------------------
    % Promote new native-CT mask to canonical name
    % ---------------------------------------------------------
    movefile(tempMaskPath,canonicalMaskPath);

    assert(isfile(canonicalMaskPath), ...
        'Subject %d final propagated mask replacement failed.', ...
        subjectNumber);

    Runtime_seconds(sIndex) = toc(subjectTimer);

    fprintf('\nPropagation QC:\n');
    fprintf('  Whole Dice               : %.6f\n', ...
        WholeMask_Dice(sIndex));

    fprintf('  Whole Jaccard            : %.6f\n', ...
        WholeMask_Jaccard(sIndex));

    fprintf('  Mean label Dice          : %.6f\n', ...
        Mean_Label_Dice(sIndex));

    fprintf('  Minimum label Dice       : %.6f\n', ...
        Minimum_Label_Dice(sIndex));

    fprintf('  Mean centroid error      : %.3f mm\n', ...
        Mean_CentroidDisplacement_mm(sIndex));

    fprintf('  Maximum centroid error   : %.3f mm\n', ...
        Maximum_CentroidDisplacement_mm(sIndex));

    fprintf('  Geometry/labels          : PASS\n');
    fprintf('  Runtime                  : %.2f s\n', ...
        Runtime_seconds(sIndex));

    fprintf('Saved:\n%s\n',canonicalMaskPath);

    %% --------------------------------------------------------
    % Rolling QC save after each completed subject
    % ---------------------------------------------------------
    completedSubjects = 1:sIndex;

    SubjectQC = table( ...
        Subject(completedSubjects), ...
        GeometryMatch(completedSubjects), ...
        AllLabelsPresent(completedSubjects), ...
        WholeMask_Dice(completedSubjects), ...
        WholeMask_Jaccard(completedSubjects), ...
        Mean_Label_Dice(completedSubjects), ...
        Minimum_Label_Dice(completedSubjects), ...
        Mean_CentroidDisplacement_mm(completedSubjects), ...
        Maximum_CentroidDisplacement_mm(completedSubjects), ...
        Deleted_Old_RigidCT_Mask(completedSubjects), ...
        Deleted_Old_PET_Mask(completedSubjects), ...
        Runtime_seconds(completedSubjects), ...
        'VariableNames',{ ...
        'Subject', ...
        'GeometryMatch', ...
        'AllLabelsPresent', ...
        'WholeMask_Dice', ...
        'WholeMask_Jaccard', ...
        'Mean_Label_Dice', ...
        'Minimum_Label_Dice', ...
        'Mean_CentroidDisplacement_mm', ...
        'Maximum_CentroidDisplacement_mm', ...
        'Deleted_Old_RigidCT_Mask', ...
        'Deleted_Old_PET_Mask', ...
        'Runtime_seconds'});

    writetable(SubjectQC,subjectQCPath);

    validLabelRows = LabelSubject>0;

    LabelQC = table( ...
        LabelSubject(validLabelRows), ...
        LabelNumber(validLabelRows), ...
        LabelName(validLabelRows), ...
        NativeVoxelCount(validLabelRows), ...
        NativeVolume_mm3(validLabelRows), ...
        ReferenceVolume_mm3(validLabelRows), ...
        VolumeDifference_percent(validLabelRows), ...
        RoundTrip_Dice(validLabelRows), ...
        RoundTrip_Jaccard(validLabelRows), ...
        RoundTrip_CentroidDisplacement_mm(validLabelRows), ...
        'VariableNames',{ ...
        'Subject','Label','ROI', ...
        'NativeVoxelCount', ...
        'NativeVolume_mm3', ...
        'ReferenceVolume_mm3', ...
        'VolumeDifference_percent', ...
        'RoundTrip_Dice', ...
        'RoundTrip_Jaccard', ...
        'RoundTrip_CentroidDisplacement_mm'});

    writetable(LabelQC,labelQCPath);
end

%% ============================================================
% 9. Final tables
% =============================================================
SubjectQC = table( ...
    Subject, ...
    GeometryMatch, ...
    AllLabelsPresent, ...
    WholeMask_Dice, ...
    WholeMask_Jaccard, ...
    Mean_Label_Dice, ...
    Minimum_Label_Dice, ...
    Mean_CentroidDisplacement_mm, ...
    Maximum_CentroidDisplacement_mm, ...
    Deleted_Old_RigidCT_Mask, ...
    Deleted_Old_PET_Mask, ...
    Runtime_seconds);

LabelQC = table( ...
    LabelSubject, ...
    LabelNumber, ...
    LabelName, ...
    NativeVoxelCount, ...
    NativeVolume_mm3, ...
    ReferenceVolume_mm3, ...
    VolumeDifference_percent, ...
    RoundTrip_Dice, ...
    RoundTrip_Jaccard, ...
    RoundTrip_CentroidDisplacement_mm);

writetable(SubjectQC,subjectQCPath);
writetable(LabelQC,labelQCPath);

%% ============================================================
% 10. Text summary
% =============================================================
totalSeconds = toc(totalTimer);

fid = fopen(summaryPath,'w');
assert(fid~=-1,'Could not create ROI propagation QC summary.');

fprintf(fid,'RIDER ROI PROPAGATION QC â€” FINAL CORRECTED REGISTRATION\n');
fprintf(fid,'========================================================\n\n');

fprintf(fid,'Reference CT: Subject 1\n');
fprintf(fid,'Reference mask: %s\n',maskSource);
fprintf(fid,'Subjects propagated: 2-20\n');
fprintf(fid,'Output: Subject_N_ReferenceMask_On_NativeCT.nii.gz\n');
fprintf(fid,'Interpolation: nearest-neighbor\n');
fprintf(fid,'Transform: final corrected rigid inverse, fixed -> native CT\n');
fprintf(fid,'ROI labels: 1-8\n');
fprintf(fid,'No arbitrary pass/fail threshold imposed.\n\n');

fprintf(fid,'OLD MASK HANDLING\n');
fprintf(fid,'-----------------\n');
fprintf(fid,'Old Subject_N_ReferenceMask_On_RigidCT.nii.gz deleted when present.\n');
fprintf(fid,'Old Subject_N_ReferenceMask_On_NativeCT.nii.gz replaced when present.\n');
fprintf(fid,'Old Subject_N_ReferenceMask_On_PET.nii.gz deleted for Subjects 2-20 when present.\n');
fprintf(fid,'Subject 1 reference mask was not modified.\n\n');

fprintf(fid,'PER-SUBJECT QC\n');
fprintf(fid,'--------------\n');

for i = 1:nSubjects

    fprintf(fid, ...
        ['Subject %02d | whole Dice %.6f | Jaccard %.6f | ' ...
        'mean label Dice %.6f | min label Dice %.6f | ' ...
        'mean centroid %.3f mm | max centroid %.3f mm | ' ...
        'geometry %d | labels %d | runtime %.2f s\n'], ...
        Subject(i), ...
        WholeMask_Dice(i), ...
        WholeMask_Jaccard(i), ...
        Mean_Label_Dice(i), ...
        Minimum_Label_Dice(i), ...
        Mean_CentroidDisplacement_mm(i), ...
        Maximum_CentroidDisplacement_mm(i), ...
        GeometryMatch(i), ...
        AllLabelsPresent(i), ...
        Runtime_seconds(i));
end

fprintf(fid,'\nOVERALL QC\n');
fprintf(fid,'----------\n');

fprintf(fid,'Subjects completed: %d\n',nSubjects);
fprintf(fid,'Geometry matches: %d / %d\n', ...
    nnz(GeometryMatch),nSubjects);

fprintf(fid,'All labels 1-8 present: %d / %d\n', ...
    nnz(AllLabelsPresent),nSubjects);

fprintf(fid,'Mean whole-mask Dice: %.6f\n', ...
    mean(WholeMask_Dice,'omitnan'));

fprintf(fid,'Minimum whole-mask Dice: %.6f\n', ...
    min(WholeMask_Dice,[],'omitnan'));

fprintf(fid,'Mean per-label Dice: %.6f\n', ...
    mean(RoundTrip_Dice,'omitnan'));

fprintf(fid,'Minimum per-label Dice: %.6f\n', ...
    min(RoundTrip_Dice,[],'omitnan'));

fprintf(fid,'Mean round-trip centroid displacement: %.4f mm\n', ...
    mean(RoundTrip_CentroidDisplacement_mm,'omitnan'));

fprintf(fid,'Maximum round-trip centroid displacement: %.4f mm\n', ...
    max(RoundTrip_CentroidDisplacement_mm,[],'omitnan'));

fprintf(fid,'Old rigid-CT masks deleted where present: %d\n', ...
    nnz(Deleted_Old_RigidCT_Mask));

fprintf(fid,'Stale PET masks deleted where present: %d\n', ...
    nnz(Deleted_Old_PET_Mask));

fprintf(fid,'Total runtime: %.2f seconds\n',totalSeconds);

fprintf(fid,'\nPET mask propagation was NOT performed.\n');
fprintf(fid,'PET statistics were NOT calculated.\n');

fclose(fid);

%% ============================================================
% 11. Cleanup
% =============================================================
if ~isempty(tempAlias) && isfile(tempAlias)
    delete(tempAlias);
end

%% ============================================================
% 12. Console final
% =============================================================
fprintf('\n============================================================\n');
fprintf(' ROI PROPAGATION COMPLETE â€” SUBJECTS 2-20\n');
fprintf('============================================================\n');

fprintf('Geometry matches            : %d / 19\n', ...
    nnz(GeometryMatch));

fprintf('All labels present          : %d / 19\n', ...
    nnz(AllLabelsPresent));

fprintf('Mean whole Dice             : %.6f\n', ...
    mean(WholeMask_Dice,'omitnan'));

fprintf('Minimum whole Dice          : %.6f\n', ...
    min(WholeMask_Dice,[],'omitnan'));

fprintf('Mean per-label Dice         : %.6f\n', ...
    mean(RoundTrip_Dice,'omitnan'));

fprintf('Minimum per-label Dice      : %.6f\n', ...
    min(RoundTrip_Dice,[],'omitnan'));

fprintf('Mean centroid displacement  : %.4f mm\n', ...
    mean(RoundTrip_CentroidDisplacement_mm,'omitnan'));

fprintf('Maximum centroid displacement: %.4f mm\n', ...
    max(RoundTrip_CentroidDisplacement_mm,[],'omitnan'));

fprintf('Total runtime               : %.2f s\n\n', ...
    totalSeconds);

fprintf('QC summary:\n%s\n\n',summaryPath);
fprintf('Subject QC:\n%s\n\n',subjectQCPath);
fprintf('Label QC:\n%s\n\n',labelQCPath);

fprintf('Old CT propagated masks were removed/replaced.\n');
fprintf('Stale PET masks for Subjects 2-20 were removed.\n');
fprintf('No PET propagation or PET statistics were performed.\n');
fprintf('============================================================\n\n');

end


%% ============================================================
% Visual propagation QC
% =============================================================
function savePropagationQCImage( ...
    CT,mask,qcFolder,subjectNumber)

hotMask = mask>=1 & mask<=6;

assert(any(hotMask(:)), ...
    'No hot-sphere labels available for QC image.');

% Choose planes through maximum hot-sphere label occupancy.
axialCounts = squeeze(sum(sum(hotMask,1),2));
[~,axialSlice] = max(axialCounts);

coronalCounts = squeeze(sum(sum(hotMask,1),3));
[~,coronalRow] = max(coronalCounts);

sagittalCounts = squeeze(sum(sum(hotMask,2),3));
[~,sagittalCol] = max(sagittalCounts);

ctViews = {
    squeeze(CT(:,:,axialSlice))
    squeeze(CT(coronalRow,:,:))'
    squeeze(CT(:,sagittalCol,:))'
    };

maskViews = {
    squeeze(mask(:,:,axialSlice))
    squeeze(mask(coronalRow,:,:))'
    squeeze(mask(:,sagittalCol,:))'
    };

titles = {
    sprintf('Axial slice %d',axialSlice)
    sprintf('Coronal row %d',coronalRow)
    sprintf('Sagittal col %d',sagittalCol)
    };

fig = figure( ...
    'Visible','off','Color','w','Position',[100 100 1500 500]);

tiledlayout(fig,1,3, ...
    'Padding','compact','TileSpacing','compact');

for i = 1:3

    nexttile;

    base = mat2gray(ctViews{i},[-400 400]);

    sliceLabels = unique(uint8(maskViews{i}(:)));
    sliceLabels = sliceLabels(sliceLabels>0);

    if isempty(sliceLabels)
        imshow(base);
    else
        rgb = labeloverlay( ...
            base, ...
            uint8(maskViews{i}), ...
            'Transparency',0.60, ...
            'IncludedLabels',sliceLabels);

        imshow(rgb);
    end
    title(titles{i});
end

sgtitle(sprintf( ...
    'Subject %d propagated reference ROI labels on native CT', ...
    subjectNumber));

pngPath = fullfile( ...
    qcFolder, ...
    sprintf('Subject_%02d_ROI_Propagation_QC.png', ...
    subjectNumber));

exportgraphics(fig,pngPath,'Resolution',160);
close(fig);

end


%% ============================================================
% Dice/Jaccard helper
% =============================================================
function [Dice,Jaccard] = diceJaccard(A,B)

A = logical(A);
B = logical(B);

intersectionCount = nnz(A&B);
unionCount = nnz(A|B);

denominator = nnz(A)+nnz(B);

if denominator==0
    Dice = NaN;
else
    Dice = 2*intersectionCount/denominator;
end

if unionCount==0
    Jaccard = NaN;
else
    Jaccard = intersectionCount/unionCount;
end

end


%% ============================================================
% Reference mask loader with locked binary fallback
% =============================================================
function [referenceMask,sourcePath,tempAlias,modeText] = ...
    loadReferenceMaskForQC(maskCandidates,fixedCT,fixedInfo)

referenceMask = [];
sourcePath = '';
tempAlias = '';
modeText = '';

binaryMask = [];
binarySource = '';
binaryTemp = '';

for k = 1:numel(maskCandidates)

    candidate = maskCandidates{k};

    if ~isfile(candidate)
        continue;
    end

    readPath = candidate;
    thisTemp = '';

    [~,~,ext] = fileparts(candidate);

    if strcmpi(ext,'.gz') && ...
            ~endsWith(lower(candidate),'.nii.gz')

        thisTemp = fullfile( ...
            tempdir, ...
            sprintf('RIDER_ROIPropagation_Reference_%d.nii.gz',k));

        if isfile(thisTemp)
            delete(thisTemp);
        end

        copyfile(candidate,thisTemp);
        readPath = thisTemp;
    end

    try
        info = niftiinfo(readPath);
        M = double(squeeze(niftiread(info)));
    catch
        if ~isempty(thisTemp) && isfile(thisTemp)
            delete(thisTemp);
        end
        continue;
    end

    if ~isequal(size(M),size(fixedCT))
        if ~isempty(thisTemp) && isfile(thisTemp)
            delete(thisTemp);
        end
        continue;
    end

    labels = unique(M(:))';

    if isequal(labels,0:8)

        referenceMask = M;
        sourcePath = candidate;
        tempAlias = thisTemp;
        modeText = 'existing labeled 0-8 mask';

        if ~isempty(binaryTemp) && isfile(binaryTemp)
            delete(binaryTemp);
        end

        return;
    end

    if isequal(labels,[0 1]) && isempty(binaryMask)

        binaryMask = M;
        binarySource = candidate;
        binaryTemp = thisTemp;

    else

        if ~isempty(thisTemp) && isfile(thisTemp)
            delete(thisTemp);
        end
    end
end

if isempty(binaryMask)
    error(['No usable Subject 1 reference mask found. ' ...
        'Expected labeled 0-8 or older binary 0/1 mask.']);
end

CC = bwconncomp(binaryMask>0,26);

assert(CC.NumObjects==8, ...
    ['Binary reference mask contains %d connected components; ' ...
    'expected exactly 8.'],CC.NumObjects);

componentSizes = cellfun(@numel,CC.PixelIdxList);
[~,order] = sort(componentSizes,'descend');

referenceMask = zeros(size(binaryMask));

% Locked mapping:
% 1=36 mm, 2=27 mm, 3=21 mm,
% 4=16 mm, 5=12 mm, 6=9 mm.
referenceMask(CC.PixelIdxList{order(1)}) = 1;
referenceMask(CC.PixelIdxList{order(2)}) = 2;
referenceMask(CC.PixelIdxList{order(3)}) = 3;
referenceMask(CC.PixelIdxList{order(6)}) = 4;
referenceMask(CC.PixelIdxList{order(7)}) = 5;
referenceMask(CC.PixelIdxList{order(8)}) = 6;

% order(4:5) are the two ~20-mm background ROIs.
bgCandidates = order(4:5);

imageCenterRow = (size(binaryMask,1)+1)/2;
imageCenterCol = (size(binaryMask,2)+1)/2;

bgDistance = zeros(2,1);

for i = 1:2

    idx = CC.PixelIdxList{bgCandidates(i)};
    [r,c,~] = ind2sub(size(binaryMask),idx);

    bgDistance(i) = hypot( ...
        mean(double(r))-imageCenterRow, ...
        mean(double(c))-imageCenterCol);
end

[~,centerIndex] = min(bgDistance);
otherIndex = 3-centerIndex;

referenceMask(CC.PixelIdxList{ ...
    bgCandidates(centerIndex)}) = 7;

referenceMask(CC.PixelIdxList{ ...
    bgCandidates(otherIndex)}) = 8;

assert(isequal(unique(referenceMask(:))',0:8), ...
    'In-memory locked relabeling failed.');

voxelVolumeMM3 = prod( ...
    double(fixedInfo.PixelDimensions(1:3)));

fprintf('Binary reference mask detected; reconstructing locked labels in memory.\n');

for L = 1:8

    n = nnz(referenceMask==L);
    volumeMM3 = n*voxelVolumeMM3;
    equivDiameter = (6*volumeMM3/pi)^(1/3);

    fprintf('  Label %d : %d voxels | equivalent diameter %.2f mm\n', ...
        L,n,equivDiameter);
end

fprintf('Subject 1 reference-mask source file was NOT modified.\n\n');

sourcePath = binarySource;
tempAlias = binaryTemp;
modeText = ...
    'binary 0/1 mask relabeled in memory to locked labels 0-8';

end

