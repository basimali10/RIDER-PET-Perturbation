function S05_CT_Rigid_Registration()
% S05_CT_Rigid_Registration
%
% CORRECTED FAST RIGID REGISTRATION BATCH â€” SUBJECTS 2-20
% ============================================================
%
% PURPOSE
% -------
% Re-run Subjects 2-20 using the validated fast sphere-guided rigid
% refinement tested on Subjects 2 and 3.
%
% For each subject:
%   1) Load native CT.
%   2) Reconstruct the original rigid result from the ORIGINAL saved
%      rigid transform in output\Rigid_CT_Registration\Transforms.
%   3) Independently localize the six internal CT spheres.
%   4) Calculate the median residual X/Y/Z shift across all six spheres.
%   5) Apply one additional translation correction.
%   6) Resample the NATIVE moving CT ONCE with the combined rigid transform.
%   7) Recalculate:
%        - internal-sphere QC before/after
%        - NCC / MI / MSE before/after
%        - whole-phantom Dice / Jaccard before/after
%        - checkerboard / fusion / absolute-difference images
%   8) Only after the corrected CT is successfully written:
%        - DELETE the existing canonical registered CT
%        - replace it with the corrected registered CT.
%
% RIGID CONSTRAINT
% ----------------
% Final transform = original rigid rotation+translation
%                 + additional translation refinement
% No scaling.
% No deformable registration.
%
% SPEED
% -----
% No 600-iteration imregtform optimization is run.
% The batch uses the already-computed global rigid transform plus a fast
% local six-sphere refinement.
%
% IMPORTANT TRANSFORM HANDLING
% ----------------------------
% The OLD original transform MAT files are NOT deleted or overwritten.
% The corrected transforms are saved separately in the same existing
% transform folder with suffix:
%
%   _InternalSphereCorrected.mat
%
% This is deliberate because the user asked to delete/replace the old
% REGISTERED CT files, not the old transform files.
%
% QC LOCATION
% -----------
% All QC outputs are saved directly in the EXISTING folder:
%
% I:\1.Rider Project\output\Rigid_CT_Registration\QC
%
% No ROI propagation.
% No PET processing.

clc;
close all;

batchTimer = tic;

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
    'Existing transform folder not found:\n%s',transformFolder);

assert(isfolder(qcFolder), ...
    'Existing QC folder not found:\n%s',qcFolder);

%% ============================================================
% 2. Output files
% =============================================================
internalAllPath = fullfile(qcFolder, ...
    'Corrected_Rigid_InternalSphere_QC_AllSubjects.csv');

subjectSummaryPath = fullfile(qcFolder, ...
    'Corrected_Rigid_Subject_Summary.csv');

globalQCPath = fullfile(qcFolder, ...
    'Corrected_Rigid_Global_QC_AllSubjects.csv');

batchSummaryPath = fullfile(qcFolder, ...
    'Corrected_Rigid_Batch_Summary.txt');

%% ============================================================
% 3. Load fixed CT
% =============================================================
fixedInfo = niftiinfo(fixedPath);
fixedCT = double(squeeze(niftiread(fixedInfo)));

assert(ndims(fixedCT)==3, ...
    'Subject 1 fixed CT must be 3-D.');

fixedSpacing = double(fixedInfo.PixelDimensions(1:3));

Rfixed = imref3d( ...
    size(fixedCT), ...
    fixedSpacing(2), ...
    fixedSpacing(1), ...
    fixedSpacing(3));

%% ============================================================
% 4. Resolve Subject 1 reference mask
% =============================================================
maskCandidates = {
    fullfile(dataRoot,'Subject 1','CT','Reference Roi.gz')
    fullfile(dataRoot,'Subject 1','CT','Reference Roi.nii.gz')
    fullfile(dataRoot,'Subject 1','CT','Reference Roi_Labeled_1-8.nii.gz')
    fullfile(dataRoot,'Subject 1','CT','Reference Roi Labeled 1-8.nii.gz')
    };

[referenceMask,maskSource,tempAlias,maskMode] = ...
    loadReferenceMaskForQC(maskCandidates,fixedCT,fixedInfo);

templates = buildSphereTemplates(fixedCT,referenceMask);

fprintf('\n============================================================\n');
fprintf(' RIDER CORRECTED FAST RIGID REGISTRATION BATCH\n');
fprintf('============================================================\n');
fprintf('Fixed/reference     : Subject 1 CT\n');
fprintf('Moving subjects     : Subjects 2-20\n');
fprintf('Method              : original rigid + six-sphere median translation\n');
fprintf('Scaling             : NO\n');
fprintf('Deformable          : NO\n');
fprintf('Slow optimizer      : NOT rerun\n');
fprintf('ROI propagation     : NO\n');
fprintf('PET processing      : NO\n');
fprintf('Old registered CTs  : DELETE/REPLACE after successful new write\n');
fprintf('Old transform MATs  : PRESERVED\n');
fprintf('Corrected transforms: saved with _InternalSphereCorrected suffix\n');
fprintf('QC folder           : %s\n',qcFolder);
fprintf('Reference mask      : %s\n',maskSource);
fprintf('Reference mask mode : %s\n',maskMode);
fprintf('============================================================\n\n');

%% ============================================================
% 5. Search windows
% =============================================================
% Search windows only; NOT pass/fail thresholds.
xySearchMM = 10;
zSearchMM = 40;

%% ============================================================
% 6. Preflight Subjects 2-20
% =============================================================
fprintf('PREFLIGHT\n');
fprintf('---------\n');

for subjectNumber = 2:20

    nativePath = fullfile( ...
        dataRoot,sprintf('Subject %d',subjectNumber), ...
        'CT',sprintf('Subject_%d_CT.nii.gz',subjectNumber));

    originalTransformPath = fullfile( ...
        transformFolder, ...
        sprintf('Subject_%02d_RigidTransform_To_Subject1.mat', ...
        subjectNumber));

    assert(isfile(nativePath), ...
        'Native CT missing for Subject %d:\n%s', ...
        subjectNumber,nativePath);

    assert(isfile(originalTransformPath), ...
        'Original rigid transform missing for Subject %d:\n%s', ...
        subjectNumber,originalTransformPath);
end

fprintf('PASS: 19/19 native CTs and original transforms found.\n\n');

%% ============================================================
% 7. Preallocate combined output
% =============================================================
nSubjects = 19;
nLabels = 6;
nInternalRows = nSubjects*nLabels;

Subject = zeros(nInternalRows,1);
Label = zeros(nInternalRows,1);
ROI = strings(nInternalRows,1);

Before_X_mm = nan(nInternalRows,1);
Before_Y_mm = nan(nInternalRows,1);
Before_Z_mm = nan(nInternalRows,1);
Before_3D_mm = nan(nInternalRows,1);
Before_LocalNCC = nan(nInternalRows,1);
Before_ZBoundary = false(nInternalRows,1);

After_X_mm = nan(nInternalRows,1);
After_Y_mm = nan(nInternalRows,1);
After_Z_mm = nan(nInternalRows,1);
After_3D_mm = nan(nInternalRows,1);
After_LocalNCC = nan(nInternalRows,1);
After_ZBoundary = false(nInternalRows,1);

internalRow = 0;

SubjectNumber = (2:20)';

Correction_X_mm = nan(nSubjects,1);
Correction_Y_mm = nan(nSubjects,1);
Correction_Z_mm = nan(nSubjects,1);

Before_InternalMean_mm = nan(nSubjects,1);
Before_InternalMedian_mm = nan(nSubjects,1);
Before_InternalMax_mm = nan(nSubjects,1);

After_InternalMean_mm = nan(nSubjects,1);
After_InternalMedian_mm = nan(nSubjects,1);
After_InternalMax_mm = nan(nSubjects,1);

Before_InternalMeanNCC = nan(nSubjects,1);
After_InternalMeanNCC = nan(nSubjects,1);

Before_NCC = nan(nSubjects,1);
After_NCC = nan(nSubjects,1);

Before_MI_bits = nan(nSubjects,1);
After_MI_bits = nan(nSubjects,1);

Before_MSE = nan(nSubjects,1);
After_MSE = nan(nSubjects,1);

Before_Dice = nan(nSubjects,1);
After_Dice = nan(nSubjects,1);

Before_Jaccard = nan(nSubjects,1);
After_Jaccard = nan(nSubjects,1);

Subject_Runtime_seconds = nan(nSubjects,1);

fixedWholeMask = makeWholePhantomMask(fixedCT,-500);

%% ============================================================
% 8. Batch Subjects 2-20
% =============================================================
for subjectNumber = 2:20

    subjectTimer = tic;
    sIndex = subjectNumber-1;

    fprintf('\n============================================================\n');
    fprintf(' SUBJECT %02d / 20\n',subjectNumber);
    fprintf('============================================================\n');

    subjectCTFolder = fullfile( ...
        dataRoot,sprintf('Subject %d',subjectNumber),'CT');

    nativePath = fullfile( ...
        subjectCTFolder, ...
        sprintf('Subject_%d_CT.nii.gz',subjectNumber));

    canonicalRegisteredPath = fullfile( ...
        subjectCTFolder, ...
        sprintf('Subject_%d_CT_Rigid_To_Subject1.nii.gz', ...
        subjectNumber));

    originalTransformPath = fullfile( ...
        transformFolder, ...
        sprintf('Subject_%02d_RigidTransform_To_Subject1.mat', ...
        subjectNumber));

    correctedTransformPath = fullfile( ...
        transformFolder, ...
        sprintf(['Subject_%02d_RigidTransform_To_Subject1_' ...
        'InternalSphereCorrected.mat'],subjectNumber));

    tempBase = fullfile( ...
        subjectCTFolder, ...
        sprintf('Subject_%d_CT_Rigid_To_Subject1_NEW_TEMP', ...
        subjectNumber));

    tempRegisteredPath = [tempBase '.nii.gz'];

    if isfile(tempRegisteredPath)
        delete(tempRegisteredPath);
    end

    %% Load native CT
    movingInfo = niftiinfo(nativePath);
    movingCT = double(squeeze(niftiread(movingInfo)));

    movingSpacing = double(movingInfo.PixelDimensions(1:3));

    Rmoving = imref3d( ...
        size(movingCT), ...
        movingSpacing(2), ...
        movingSpacing(1), ...
        movingSpacing(3));

    %% Load ORIGINAL rigid transform
    originalData = load(originalTransformPath);

    assert(isfield(originalData,'tform'), ...
        'Subject %d original transform MAT lacks variable tform.', ...
        subjectNumber);

    baselineTform = originalData.tform;
    baselineMatrix = baselineTform.T;

    %% Reconstruct baseline from native CT
    fillValue = min(movingCT(:));

    baselineRegistered = imwarp( ...
        movingCT, ...
        Rmoving, ...
        baselineTform, ...
        'OutputView',Rfixed, ...
        'InterpolationMethod','linear', ...
        'FillValues',fillValue);

    baselineRegistered = double(baselineRegistered);

    %% BEFORE internal-sphere QC
    Before = localizeSixSpheresFast( ...
        baselineRegistered, ...
        fixedInfo, ...
        templates, ...
        xySearchMM, ...
        zSearchMM);

    medianResidualX = median(Before.Residual_X_mm,'omitnan');
    medianResidualY = median(Before.Residual_Y_mm,'omitnan');
    medianResidualZ = median(Before.Residual_Z_mm,'omitnan');

    correctionX = -medianResidualX;
    correctionY = -medianResidualY;
    correctionZ = -medianResidualZ;

    Correction_X_mm(sIndex) = correctionX;
    Correction_Y_mm(sIndex) = correctionY;
    Correction_Z_mm(sIndex) = correctionZ;

    fprintf('Median residual before correction:\n');
    fprintf('  X = %+8.3f mm\n',medianResidualX);
    fprintf('  Y = %+8.3f mm\n',medianResidualY);
    fprintf('  Z = %+8.3f mm\n',medianResidualZ);

    fprintf('Correction:\n');
    fprintf('  X = %+8.3f mm\n',correctionX);
    fprintf('  Y = %+8.3f mm\n',correctionY);
    fprintf('  Z = %+8.3f mm\n',correctionZ);

    %% Combined rigid transform
    correctionMatrix = eye(4);
    correctionMatrix(4,1:3) = [ ...
        correctionX,correctionY,correctionZ];

    combinedMatrix = baselineMatrix*correctionMatrix;
    tform = affine3d(combinedMatrix); %#ok<NASGU>

    %% Resample native CT ONCE
    correctedRegistered = imwarp( ...
        movingCT, ...
        Rmoving, ...
        tform, ...
        'OutputView',Rfixed, ...
        'InterpolationMethod','linear', ...
        'FillValues',fillValue);

    correctedRegistered = double(correctedRegistered);

    assert(isequal(size(correctedRegistered),size(fixedCT)), ...
        'Corrected Subject %d CT does not match Subject 1 grid.', ...
        subjectNumber);

    %% AFTER internal-sphere QC
    After = localizeSixSpheresFast( ...
        correctedRegistered, ...
        fixedInfo, ...
        templates, ...
        xySearchMM, ...
        zSearchMM);

    %% Internal summary
    Before_InternalMean_mm(sIndex) = ...
        mean(Before.Residual_3D_mm,'omitnan');

    Before_InternalMedian_mm(sIndex) = ...
        median(Before.Residual_3D_mm,'omitnan');

    Before_InternalMax_mm(sIndex) = ...
        max(Before.Residual_3D_mm,[],'omitnan');

    After_InternalMean_mm(sIndex) = ...
        mean(After.Residual_3D_mm,'omitnan');

    After_InternalMedian_mm(sIndex) = ...
        median(After.Residual_3D_mm,'omitnan');

    After_InternalMax_mm(sIndex) = ...
        max(After.Residual_3D_mm,[],'omitnan');

    Before_InternalMeanNCC(sIndex) = ...
        mean(Before.Local_NCC,'omitnan');

    After_InternalMeanNCC(sIndex) = ...
        mean(After.Local_NCC,'omitnan');

    %% Global NCC / MI / MSE
    [Before_NCC(sIndex),Before_MSE(sIndex)] = ...
        calculateNCCandMSE(fixedCT,baselineRegistered);

    Before_MI_bits(sIndex) = ...
        calculateMutualInformation( ...
        fixedCT,baselineRegistered,64);

    [After_NCC(sIndex),After_MSE(sIndex)] = ...
        calculateNCCandMSE(fixedCT,correctedRegistered);

    After_MI_bits(sIndex) = ...
        calculateMutualInformation( ...
        fixedCT,correctedRegistered,64);

    %% Whole-phantom Dice / Jaccard
    beforeWholeMask = ...
        makeWholePhantomMask(baselineRegistered,-500);

    afterWholeMask = ...
        makeWholePhantomMask(correctedRegistered,-500);

    [Before_Dice(sIndex),Before_Jaccard(sIndex)] = ...
        diceJaccard(fixedWholeMask,beforeWholeMask);

    [After_Dice(sIndex),After_Jaccard(sIndex)] = ...
        diceJaccard(fixedWholeMask,afterWholeMask);

    %% Store six internal rows
    for L = 1:6

        internalRow = internalRow+1;

        Subject(internalRow) = subjectNumber;
        Label(internalRow) = L;
        ROI(internalRow) = Before.ROI(L);

        Before_X_mm(internalRow) = Before.Residual_X_mm(L);
        Before_Y_mm(internalRow) = Before.Residual_Y_mm(L);
        Before_Z_mm(internalRow) = Before.Residual_Z_mm(L);
        Before_3D_mm(internalRow) = Before.Residual_3D_mm(L);
        Before_LocalNCC(internalRow) = Before.Local_NCC(L);
        Before_ZBoundary(internalRow) = ...
            Before.Z_Search_HitBoundary(L);

        After_X_mm(internalRow) = After.Residual_X_mm(L);
        After_Y_mm(internalRow) = After.Residual_Y_mm(L);
        After_Z_mm(internalRow) = After.Residual_Z_mm(L);
        After_3D_mm(internalRow) = After.Residual_3D_mm(L);
        After_LocalNCC(internalRow) = After.Local_NCC(L);
        After_ZBoundary(internalRow) = ...
            After.Z_Search_HitBoundary(L);
    end

    %% --------------------------------------------------------
    % Save corrected CT to TEMP first
    % ---------------------------------------------------------
    outInfo = fixedInfo;
    outInfo.Datatype = 'single';
    outInfo.BitsPerPixel = 32;

    if isfield(outInfo,'Description')
        outInfo.Description = ...
            sprintf(['Subject %d rigid CT; original rigid + ' ...
            'internal-sphere translation refinement'],subjectNumber);
    end

    niftiwrite( ...
        single(correctedRegistered), ...
        tempBase, ...
        outInfo, ...
        'Compressed',true);

    assert(isfile(tempRegisteredPath), ...
        'Temporary corrected CT was not created for Subject %d.', ...
        subjectNumber);

    %% --------------------------------------------------------
    % Save corrected transform separately
    % ---------------------------------------------------------
    fixedReferencePath = fixedPath; %#ok<NASGU>
    movingSourcePath = nativePath; %#ok<NASGU>
    originalRigidTransformPath = originalTransformPath; %#ok<NASGU>

    internalSphereCorrection_mm = [ ...
        correctionX,correctionY,correctionZ]; %#ok<NASGU>

    originalRigidMatrix = baselineMatrix; %#ok<NASGU>
    correctedRigidMatrix = combinedMatrix; %#ok<NASGU>

    save( ...
        correctedTransformPath, ...
        'tform', ...
        'fixedReferencePath', ...
        'movingSourcePath', ...
        'originalRigidTransformPath', ...
        'internalSphereCorrection_mm', ...
        'originalRigidMatrix', ...
        'correctedRigidMatrix', ...
        'subjectNumber');

    assert(isfile(correctedTransformPath), ...
        'Corrected transform was not saved for Subject %d.', ...
        subjectNumber);

    %% --------------------------------------------------------
    % DELETE old canonical registered CT and replace
    % ---------------------------------------------------------
    if isfile(canonicalRegisteredPath)
        delete(canonicalRegisteredPath);
        fprintf('Deleted old registered CT.\n');
    end

    movefile(tempRegisteredPath,canonicalRegisteredPath);

    assert(isfile(canonicalRegisteredPath), ...
        'Corrected canonical CT replacement failed for Subject %d.', ...
        subjectNumber);

    fprintf('Saved corrected canonical CT:\n%s\n', ...
        canonicalRegisteredPath);

    fprintf('Saved corrected transform:\n%s\n', ...
        correctedTransformPath);

    %% --------------------------------------------------------
    % QC images in EXISTING QC folder
    % ---------------------------------------------------------
    saveQCImages( ...
        fixedCT, ...
        correctedRegistered, ...
        referenceMask, ...
        qcFolder, ...
        subjectNumber);

    %% Runtime
    Subject_Runtime_seconds(sIndex) = toc(subjectTimer);

    fprintf('Internal mean residual: %.3f -> %.3f mm\n', ...
        Before_InternalMean_mm(sIndex), ...
        After_InternalMean_mm(sIndex));

    fprintf('Internal max residual : %.3f -> %.3f mm\n', ...
        Before_InternalMax_mm(sIndex), ...
        After_InternalMax_mm(sIndex));

    fprintf('NCC                   : %.6f -> %.6f\n', ...
        Before_NCC(sIndex),After_NCC(sIndex));

    fprintf('Dice                  : %.6f -> %.6f\n', ...
        Before_Dice(sIndex),After_Dice(sIndex));

    fprintf('Subject runtime       : %.2f s\n', ...
        Subject_Runtime_seconds(sIndex));

    %% --------------------------------------------------------
    % Rolling QC saves after every completed subject
    % ---------------------------------------------------------
    validRows = Subject>0;

    InternalAll = table( ...
        Subject(validRows), ...
        Label(validRows), ...
        ROI(validRows), ...
        Before_X_mm(validRows), ...
        Before_Y_mm(validRows), ...
        Before_Z_mm(validRows), ...
        Before_3D_mm(validRows), ...
        Before_LocalNCC(validRows), ...
        Before_ZBoundary(validRows), ...
        After_X_mm(validRows), ...
        After_Y_mm(validRows), ...
        After_Z_mm(validRows), ...
        After_3D_mm(validRows), ...
        After_LocalNCC(validRows), ...
        After_ZBoundary(validRows), ...
        'VariableNames',{ ...
        'Subject','Label','ROI', ...
        'Before_X_mm','Before_Y_mm','Before_Z_mm', ...
        'Before_3D_mm','Before_LocalNCC','Before_ZBoundary', ...
        'After_X_mm','After_Y_mm','After_Z_mm', ...
        'After_3D_mm','After_LocalNCC','After_ZBoundary'});

    writetable(InternalAll,internalAllPath);

    completedSubjects = 1:sIndex;

    SubjectSummary = table( ...
        SubjectNumber(completedSubjects), ...
        Correction_X_mm(completedSubjects), ...
        Correction_Y_mm(completedSubjects), ...
        Correction_Z_mm(completedSubjects), ...
        Before_InternalMean_mm(completedSubjects), ...
        Before_InternalMedian_mm(completedSubjects), ...
        Before_InternalMax_mm(completedSubjects), ...
        After_InternalMean_mm(completedSubjects), ...
        After_InternalMedian_mm(completedSubjects), ...
        After_InternalMax_mm(completedSubjects), ...
        Before_InternalMeanNCC(completedSubjects), ...
        After_InternalMeanNCC(completedSubjects), ...
        Subject_Runtime_seconds(completedSubjects), ...
        'VariableNames',{ ...
        'Subject', ...
        'Correction_X_mm','Correction_Y_mm','Correction_Z_mm', ...
        'Before_InternalMean_mm','Before_InternalMedian_mm', ...
        'Before_InternalMax_mm', ...
        'After_InternalMean_mm','After_InternalMedian_mm', ...
        'After_InternalMax_mm', ...
        'Before_InternalMeanNCC','After_InternalMeanNCC', ...
        'Runtime_seconds'});

    writetable(SubjectSummary,subjectSummaryPath);

    GlobalQC = table( ...
        SubjectNumber(completedSubjects), ...
        Before_NCC(completedSubjects), ...
        After_NCC(completedSubjects), ...
        Before_MI_bits(completedSubjects), ...
        After_MI_bits(completedSubjects), ...
        Before_MSE(completedSubjects), ...
        After_MSE(completedSubjects), ...
        Before_Dice(completedSubjects), ...
        After_Dice(completedSubjects), ...
        Before_Jaccard(completedSubjects), ...
        After_Jaccard(completedSubjects), ...
        'VariableNames',{ ...
        'Subject', ...
        'Before_NCC','After_NCC', ...
        'Before_MI_bits','After_MI_bits', ...
        'Before_MSE','After_MSE', ...
        'Before_Dice','After_Dice', ...
        'Before_Jaccard','After_Jaccard'});

    writetable(GlobalQC,globalQCPath);
end

%% ============================================================
% 9. Final complete tables
% =============================================================
InternalAll = table( ...
    Subject,Label,ROI, ...
    Before_X_mm,Before_Y_mm,Before_Z_mm, ...
    Before_3D_mm,Before_LocalNCC,Before_ZBoundary, ...
    After_X_mm,After_Y_mm,After_Z_mm, ...
    After_3D_mm,After_LocalNCC,After_ZBoundary);

SubjectSummary = table( ...
    SubjectNumber, ...
    Correction_X_mm,Correction_Y_mm,Correction_Z_mm, ...
    Before_InternalMean_mm, ...
    Before_InternalMedian_mm, ...
    Before_InternalMax_mm, ...
    After_InternalMean_mm, ...
    After_InternalMedian_mm, ...
    After_InternalMax_mm, ...
    Before_InternalMeanNCC, ...
    After_InternalMeanNCC, ...
    Subject_Runtime_seconds);

GlobalQC = table( ...
    SubjectNumber, ...
    Before_NCC,After_NCC, ...
    Before_MI_bits,After_MI_bits, ...
    Before_MSE,After_MSE, ...
    Before_Dice,After_Dice, ...
    Before_Jaccard,After_Jaccard);

writetable(InternalAll,internalAllPath);
writetable(SubjectSummary,subjectSummaryPath);
writetable(GlobalQC,globalQCPath);

%% ============================================================
% 10. Final text summary
% =============================================================
batchSeconds = toc(batchTimer);

fid = fopen(batchSummaryPath,'w');
assert(fid~=-1,'Could not create batch summary.');

fprintf(fid,'RIDER CORRECTED FAST RIGID REGISTRATION BATCH\n');
fprintf(fid,'==============================================\n\n');

fprintf(fid,'Fixed/reference: Subject 1 CT\n');
fprintf(fid,'Subjects rerun: 2-20\n');
fprintf(fid,'Final transform: rigid only\n');
fprintf(fid,'Scaling: no\n');
fprintf(fid,'Deformable registration: no\n');
fprintf(fid,'Slow imregtform rerun: no\n');
fprintf(fid,'Internal refinement: median X/Y/Z residual across six CT spheres\n');
fprintf(fid,'XY search window: +/- %.1f mm\n',xySearchMM);
fprintf(fid,'Z search window: +/- %.1f mm\n',zSearchMM);
fprintf(fid,'Search windows are not pass/fail thresholds.\n');
fprintf(fid,'Existing registered CTs: deleted/replaced subject by subject\n');
fprintf(fid,'Original transform MATs: preserved\n');
fprintf(fid,'Corrected transform MATs: _InternalSphereCorrected.mat\n');
fprintf(fid,'ROI propagation: not performed\n');
fprintf(fid,'PET processing: not performed\n\n');

fprintf(fid,'PER-SUBJECT SUMMARY\n');
fprintf(fid,'-------------------\n');

for i = 1:nSubjects

    fprintf(fid, ...
        ['Subject %02d | correction XYZ %+7.3f %+7.3f %+7.3f mm | ' ...
         'internal mean %.3f -> %.3f mm | max %.3f -> %.3f mm | ' ...
         'NCC %.5f -> %.5f | Dice %.5f -> %.5f | runtime %.2f s\n'], ...
        SubjectNumber(i), ...
        Correction_X_mm(i), ...
        Correction_Y_mm(i), ...
        Correction_Z_mm(i), ...
        Before_InternalMean_mm(i), ...
        After_InternalMean_mm(i), ...
        Before_InternalMax_mm(i), ...
        After_InternalMax_mm(i), ...
        Before_NCC(i), ...
        After_NCC(i), ...
        Before_Dice(i), ...
        After_Dice(i), ...
        Subject_Runtime_seconds(i));
end

fprintf(fid,'\nOVERALL\n');
fprintf(fid,'-------\n');
fprintf(fid,'Mean internal residual before : %.4f mm\n', ...
    mean(Before_InternalMean_mm,'omitnan'));

fprintf(fid,'Mean internal residual after  : %.4f mm\n', ...
    mean(After_InternalMean_mm,'omitnan'));

fprintf(fid,'Maximum internal residual after across all subjects: %.4f mm\n', ...
    max(After_InternalMax_mm,[],'omitnan'));

fprintf(fid,'Mean NCC before : %.6f\n', ...
    mean(Before_NCC,'omitnan'));

fprintf(fid,'Mean NCC after  : %.6f\n', ...
    mean(After_NCC,'omitnan'));

fprintf(fid,'Mean Dice before: %.6f\n', ...
    mean(Before_Dice,'omitnan'));

fprintf(fid,'Mean Dice after : %.6f\n', ...
    mean(After_Dice,'omitnan'));

fprintf(fid,'Mean Jaccard before: %.6f\n', ...
    mean(Before_Jaccard,'omitnan'));

fprintf(fid,'Mean Jaccard after : %.6f\n', ...
    mean(After_Jaccard,'omitnan'));

fprintf(fid,'Total batch runtime: %.2f seconds\n',batchSeconds);

fclose(fid);

%% Cleanup temporary mask alias
if ~isempty(tempAlias) && isfile(tempAlias)
    delete(tempAlias);
end

%% ============================================================
% 11. Console final
% =============================================================
fprintf('\n============================================================\n');
fprintf(' BATCH COMPLETE â€” SUBJECTS 2-20\n');
fprintf('============================================================\n');
fprintf('Total runtime: %.2f seconds\n\n',batchSeconds);

fprintf('Mean internal residual: %.3f -> %.3f mm\n', ...
    mean(Before_InternalMean_mm,'omitnan'), ...
    mean(After_InternalMean_mm,'omitnan'));

fprintf('Max final internal residual across subjects: %.3f mm\n', ...
    max(After_InternalMax_mm,[],'omitnan'));

fprintf('Mean NCC : %.5f -> %.5f\n', ...
    mean(Before_NCC,'omitnan'), ...
    mean(After_NCC,'omitnan'));

fprintf('Mean Dice: %.5f -> %.5f\n', ...
    mean(Before_Dice,'omitnan'), ...
    mean(After_Dice,'omitnan'));

fprintf('\nQC outputs:\n');
fprintf('%s\n',internalAllPath);
fprintf('%s\n',subjectSummaryPath);
fprintf('%s\n',globalQCPath);
fprintf('%s\n',batchSummaryPath);

fprintf('\nOld registered CT files were replaced with corrected CTs.\n');
fprintf('Original transform MAT files were preserved.\n');
fprintf('Corrected transforms were saved separately.\n');
fprintf('No ROI propagation or PET processing was performed.\n');
fprintf('============================================================\n\n');

end


%% ============================================================
% Build fixed six-sphere templates
% =============================================================
function templates = buildSphereTemplates(fixedCT,referenceMask)

roiNames = {
    '36 mm sphere'
    '27 mm sphere'
    '21 mm sphere'
    '16 mm sphere'
    '12 mm sphere'
    '9 mm sphere'
    };

templates = cell(6,1);

for L = 1:6

    idx = find(referenceMask==L);

    assert(~isempty(idx), ...
        'Reference sphere label %d is empty.',L);

    [r,c,s] = ind2sub(size(referenceMask),idx);

    rMin = min(r);
    rMax = max(r);
    cMin = min(c);
    cMax = max(c);

    centerSlice = round(mean(double(s)));

    rowMargin = max(3,ceil((rMax-rMin+1)/3));
    colMargin = max(3,ceil((cMax-cMin+1)/3));

    r1 = max(1,rMin-rowMargin);
    r2 = min(size(fixedCT,1),rMax+rowMargin);

    c1 = max(1,cMin-colMargin);
    c2 = min(size(fixedCT,2),cMax+colMargin);

    rawTemplate = fixedCT(r1:r2,c1:c2,centerSlice);
    gradTemplate = gradientMagnitude2D(rawTemplate);

    templates{L}.Label = L;
    templates{L}.Name = roiNames{L};
    templates{L}.CenterSlice = centerSlice;
    templates{L}.R1 = r1;
    templates{L}.R2 = r2;
    templates{L}.C1 = c1;
    templates{L}.C2 = c2;
    templates{L}.Gradient = gradTemplate;
end

end


%% ============================================================
% Fast six-sphere localization
% =============================================================
function Results = localizeSixSpheresFast( ...
    registeredCT,fixedInfo,templates,xySearchMM,zSearchMM)

spacing = double(fixedInfo.PixelDimensions(1:3));

rowSpacingMM = spacing(1);
colSpacingMM = spacing(2);
sliceSpacingMM = spacing(3);

searchRows = ceil(xySearchMM/rowSpacingMM);
searchCols = ceil(xySearchMM/colSpacingMM);
searchSlices = ceil(zSearchMM/sliceSpacingMM);

Label = (1:6)';
ROI = strings(6,1);

Residual_X_mm = nan(6,1);
Residual_Y_mm = nan(6,1);
Residual_Z_mm = nan(6,1);
Residual_3D_mm = nan(6,1);
Local_NCC = nan(6,1);
Best_Slice = nan(6,1);
Z_Search_HitBoundary = false(6,1);

for L = 1:6

    T = templates{L};
    ROI(L) = string(T.Name);

    templateGrad = T.Gradient;

    %% Coarse fast Z search
    z1 = max(1,T.CenterSlice-searchSlices);
    z2 = min(size(registeredCT,3),T.CenterSlice+searchSlices);

    bestZScore = -Inf;
    bestSlice = NaN;

    for z = z1:z2

        candidateRaw = registeredCT( ...
            T.R1:T.R2, ...
            T.C1:T.C2, ...
            z);

        candidateGrad = gradientMagnitude2D(candidateRaw);

        score = fastNCC(templateGrad,candidateGrad);

        if score > bestZScore
            bestZScore = score;
            bestSlice = z;
        end
    end

    assert(isfinite(bestSlice), ...
        'Could not localize Z for sphere label %d.',L);

    Z_Search_HitBoundary(L) = ...
        (bestSlice==z1 || bestSlice==z2);

    %% Local X/Y refinement at best Z
    searchR1 = max(1,T.R1-searchRows);
    searchR2 = min(size(registeredCT,1),T.R2+searchRows);

    searchC1 = max(1,T.C1-searchCols);
    searchC2 = min(size(registeredCT,2),T.C2+searchCols);

    searchRaw = registeredCT( ...
        searchR1:searchR2, ...
        searchC1:searchC2, ...
        bestSlice);

    searchGrad = gradientMagnitude2D(searchRaw);

    C = normxcorr2(templateGrad,searchGrad);

    templateH = size(templateGrad,1);
    templateW = size(templateGrad,2);

    searchH = size(searchGrad,1);
    searchW = size(searchGrad,2);

    % FULL-template-overlap positions only.
    validC = C(templateH:searchH,templateW:searchW);

    [peakValue,peakIndex] = max(validC(:));
    [validY,validX] = ind2sub(size(validC),peakIndex);

    yOffset = validY-1;
    xOffset = validX-1;

    matchedTopRow = searchR1+yOffset;
    matchedTopCol = searchC1+xOffset;

    matchedCenterRow = ...
        matchedTopRow+(templateH-1)/2;

    matchedCenterCol = ...
        matchedTopCol+(templateW-1)/2;

    referenceCenterRow = (T.R1+T.R2)/2;
    referenceCenterCol = (T.C1+T.C2)/2;

    dRow = matchedCenterRow-referenceCenterRow;
    dCol = matchedCenterCol-referenceCenterCol;
    dSlice = bestSlice-T.CenterSlice;

    Residual_X_mm(L) = dCol*colSpacingMM;
    Residual_Y_mm(L) = dRow*rowSpacingMM;
    Residual_Z_mm(L) = dSlice*sliceSpacingMM;

    Residual_3D_mm(L) = sqrt( ...
        Residual_X_mm(L)^2 + ...
        Residual_Y_mm(L)^2 + ...
        Residual_Z_mm(L)^2);

    Local_NCC(L) = peakValue;
    Best_Slice(L) = bestSlice;
end

Results = table( ...
    Label,ROI, ...
    Residual_X_mm,Residual_Y_mm,Residual_Z_mm, ...
    Residual_3D_mm,Local_NCC,Best_Slice, ...
    Z_Search_HitBoundary);

end


%% ============================================================
% Save subject QC images
% =============================================================
function saveQCImages( ...
    fixedCT,correctedCT,referenceMask,qcFolder,subjectNumber)

sphereIdx = find(referenceMask>=1 & referenceMask<=6);
[rSphere,cSphere,sSphere] = ind2sub(size(referenceMask),sphereIdx);

rowCenter = round(mean(double(rSphere)));
colCenter = round(mean(double(cSphere)));
sliceCenter = round(mean(double(sSphere)));

fixedViews = {
    squeeze(fixedCT(:,:,sliceCenter))
    squeeze(fixedCT(rowCenter,:,:))'
    squeeze(fixedCT(:,colCenter,:))'
    };

correctedViews = {
    squeeze(correctedCT(:,:,sliceCenter))
    squeeze(correctedCT(rowCenter,:,:))'
    squeeze(correctedCT(:,colCenter,:))'
    };

viewNames = {'Axial sphere plane','Coronal','Sagittal'};

checkerPath = fullfile( ...
    qcFolder, ...
    sprintf('Subject_%02d_Corrected_Rigid_Checkerboard.png', ...
    subjectNumber));

fusionPath = fullfile( ...
    qcFolder, ...
    sprintf('Subject_%02d_Corrected_Rigid_Fusion.png', ...
    subjectNumber));

differencePath = fullfile( ...
    qcFolder, ...
    sprintf('Subject_%02d_Corrected_Rigid_Difference.png', ...
    subjectNumber));

fig = figure( ...
    'Visible','off','Color','w','Position',[100 100 1500 500]);

tiledlayout(fig,1,3, ...
    'Padding','compact','TileSpacing','compact');

for i = 1:3
    nexttile;
    imshowpair( ...
        fixedViews{i},correctedViews{i},'checkerboard');
    title(viewNames{i});
end

sgtitle(sprintf( ...
    'Subject %d corrected rigid registration â€” checkerboard', ...
    subjectNumber));

exportgraphics(fig,checkerPath,'Resolution',150);
close(fig);

fig = figure( ...
    'Visible','off','Color','w','Position',[100 100 1500 500]);

tiledlayout(fig,1,3, ...
    'Padding','compact','TileSpacing','compact');

for i = 1:3
    nexttile;
    imshowpair( ...
        fixedViews{i},correctedViews{i}, ...
        'falsecolor','Scaling','joint');
    title(viewNames{i});
end

sgtitle(sprintf( ...
    'Subject %d corrected rigid registration â€” fusion', ...
    subjectNumber));

exportgraphics(fig,fusionPath,'Resolution',150);
close(fig);

fig = figure( ...
    'Visible','off','Color','w','Position',[100 100 1500 500]);

tiledlayout(fig,1,3, ...
    'Padding','compact','TileSpacing','compact');

for i = 1:3
    nexttile;
    imagesc(abs( ...
        double(fixedViews{i})- ...
        double(correctedViews{i})));
    axis image off;
    colorbar;
    title(viewNames{i});
end

sgtitle(sprintf( ...
    'Subject %d corrected rigid registration â€” absolute difference', ...
    subjectNumber));

exportgraphics(fig,differencePath,'Resolution',150);
close(fig);

end


%% ============================================================
% Whole-phantom binary mask
% =============================================================
function mask = makeWholePhantomMask(CT,thresholdHU)

candidate = CT>thresholdHU;
candidate(~isfinite(CT)) = false;

CC = bwconncomp(candidate,26);

assert(CC.NumObjects>0, ...
    'No connected component found for whole-phantom Dice/Jaccard.');

componentSizes = cellfun(@numel,CC.PixelIdxList);
[~,largestIndex] = max(componentSizes);

mask = false(size(candidate));
mask(CC.PixelIdxList{largestIndex}) = true;

end


%% ============================================================
% Dice and Jaccard
% =============================================================
function [Dice,Jaccard] = diceJaccard(A,B)

intersectionCount = nnz(A&B);
unionCount = nnz(A|B);

Dice = 2*intersectionCount/(nnz(A)+nnz(B));
Jaccard = intersectionCount/unionCount;

end


%% ============================================================
% Fast NCC
% =============================================================
function score = fastNCC(A,B)

a = double(A(:));
b = double(B(:));

valid = isfinite(a)&isfinite(b);

a = a(valid);
b = b(valid);

if isempty(a)
    score = -Inf;
    return;
end

a = a-mean(a);
b = b-mean(b);

denominator = sqrt(sum(a.^2)*sum(b.^2));

if denominator==0
    score = -Inf;
else
    score = sum(a.*b)/denominator;
end

end


%% ============================================================
% Gradient magnitude
% =============================================================
function G = gradientMagnitude2D(I)

I = double(I);
[Gx,Gy] = gradient(I);
G = hypot(Gx,Gy);

end


%% ============================================================
% Reference mask loader / binary fallback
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
            sprintf('RIDER_BatchCorrected_Reference_%d.nii.gz',k));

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
    error(['No usable reference mask found. Expected labeled 0-8 ' ...
        'or older binary 0/1 mask.']);
end

CC = bwconncomp(binaryMask>0,26);

assert(CC.NumObjects==8, ...
    ['Binary reference mask contains %d connected components; ' ...
    'expected exactly 8.'],CC.NumObjects);

componentSizes = cellfun(@numel,CC.PixelIdxList);
[~,order] = sort(componentSizes,'descend');

referenceMask = zeros(size(binaryMask));

referenceMask(CC.PixelIdxList{order(1)}) = 1;
referenceMask(CC.PixelIdxList{order(2)}) = 2;
referenceMask(CC.PixelIdxList{order(3)}) = 3;
referenceMask(CC.PixelIdxList{order(6)}) = 4;
referenceMask(CC.PixelIdxList{order(7)}) = 5;
referenceMask(CC.PixelIdxList{order(8)}) = 6;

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
    'In-memory reference relabeling failed.');

% Audit reconstructed labels
voxelVolumeMM3 = prod( ...
    double(fixedInfo.PixelDimensions(1:3)));

fprintf('Binary reference mask detected; reconstructing labels in memory.\n');

for L = 1:8

    n = nnz(referenceMask==L);
    volumeMM3 = n*voxelVolumeMM3;
    equivDiameter = (6*volumeMM3/pi)^(1/3);

    fprintf('  Label %d : %d voxels | equivalent diameter %.2f mm\n', ...
        L,n,equivDiameter);
end

fprintf('Source mask file was NOT modified.\n\n');

sourcePath = binarySource;
tempAlias = binaryTemp;
modeText = ...
    'binary 0/1 mask relabeled in memory to locked labels 0-8';

end


%% ============================================================
% NCC + MSE
% =============================================================
function [NCC,MSE] = calculateNCCandMSE(A,B)

valid = isfinite(A)&isfinite(B);

a = A(valid);
b = B(valid);

assert(~isempty(a),'No finite overlap for global QC.');

aCentered = a-mean(a);
bCentered = b-mean(b);

denominator = sqrt( ...
    sum(aCentered.^2)*sum(bCentered.^2));

if denominator==0
    NCC = NaN;
else
    NCC = sum(aCentered.*bCentered)/denominator;
end

difference = a-b;
MSE = mean(difference.^2);

end


%% ============================================================
% Mutual information
% =============================================================
function MI = calculateMutualInformation(A,B,nBins)

valid = isfinite(A)&isfinite(B);

A = A(valid);
B = B(valid);

if isempty(A)||isempty(B)
    MI = NaN;
    return;
end

minA = min(A);
maxA = max(A);
minB = min(B);
maxB = max(B);

if maxA<=minA || maxB<=minB
    MI = 0;
    return;
end

edgesA = linspace(minA,maxA,nBins+1);
edgesB = linspace(minB,maxB,nBins+1);

jointCounts = histcounts2(A,B,edgesA,edgesB);
totalCount = sum(jointCounts(:));

if totalCount==0
    MI = NaN;
    return;
end

jointProbability = jointCounts./totalCount;

probabilityA = sum(jointProbability,2);
probabilityB = sum(jointProbability,1);

MI = 0;

for i = 1:nBins
    for j = 1:nBins

        pAB = jointProbability(i,j);

        if pAB>0 && ...
                probabilityA(i)>0 && ...
                probabilityB(j)>0

            MI = MI+pAB*log2( ...
                pAB/(probabilityA(i)*probabilityB(j)));
        end
    end
end

end

