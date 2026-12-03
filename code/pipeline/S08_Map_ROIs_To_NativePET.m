function S08_Map_ROIs_To_NativePET()
% S08_Map_ROIs_To_NativePET
%
% FINAL CORRECTED CT-DERIVED ROI MASK -> NATIVE PET â€” SUBJECTS 1-20
% =================================================================
%
% PURPOSE
% -------
% Implement the manuscript PET-mask resampling step AFTER the corrected
% rigid-registration and native-CT ROI-propagation stages have been locked.
%
% METHOD
% ------
% PET remains in its native acquisition grid and PET voxel intensities are
% NEVER resampled or rewritten.
%
% For Subject 1:
%   locked Subject 1 reference ROI labels -> Subject 1 native PET
%
% For Subjects 2-20:
%   Subject_N_ReferenceMask_On_NativeCT.nii.gz
%            -> native PET grid
%
% Mapping is performed using NIfTI physical/world coordinates:
%
%   PET intrinsic
%       -> PET world coordinates
%       -> native CT intrinsic coordinates
%       -> nearest-neighbor sample of the CT-derived labeled mask
%
% This is the direct CT-mask -> PET mapping required by the methodology.
% No rigid transform is applied again here because Subjects 2-20 already
% contain the correctly propagated masks in THEIR OWN native CT spaces.
%
% INTERPOLATION
% -------------
% Nearest-neighbor ONLY. Labels remain integers.
%
% LABELS
% ------
% 0 = outside
% 1 = 36 mm sphere
% 2 = 27 mm sphere
% 3 = 21 mm sphere
% 4 = 16 mm sphere
% 5 = 12 mm sphere
% 6 = 9 mm sphere
% 7 = center 20-mm background ROI
% 8 = other 20-mm background ROI
%
% OUTPUT MASK
% -----------
% I:\1.Rider Project\Raw data\Subject N\PET\
%   Subject_N_ReferenceMask_On_PET.nii.gz
%
% FILE REPLACEMENT
% ----------------
% A new mask is first written to a temporary file and QC-checked.
% Only after successful generation/QC is any existing canonical PET mask
% deleted and replaced. This includes Subject 1 if an old mask exists.
%
% QC
% --
% Saved in the EXISTING folder:
%
% I:\1.Rider Project\output\PET_Quantification\Alignment_QC_All20
%
% For every subject:
%   1) PET mask matrix equals native PET matrix.
%   2) PET mask voxel spacing equals native PET spacing.
%   3) PET mask NIfTI affine equals native PET affine.
%   4) Labels 1-8 are all present.
%   5) Per-label CT-mask vs PET-mask physical centroid displacement.
%   6) Per-label CT vs PET physical volume difference.
%   7) PET + propagated-label visual overlay.
%
% There is NO arbitrary numerical pass/fail threshold for centroid or
% volume differences. PET is coarser than CT, so nearest-neighbor
% discretization is expected.
%
% IMPORTANT
% ---------
% PET voxel values are read for the overlay only.
% PET image files are NEVER written, modified, resampled, or replaced.
% No PET quantitative statistics are calculated in this script.

clc;
close all;

totalTimer = tic;

%% ============================================================
% 1. Paths
% =============================================================
projectRoot = 'I:\1.Rider Project';
dataRoot = fullfile(projectRoot,'Raw data');

qcFolder = fullfile( ...
    projectRoot,'output','PET_Quantification','Alignment_QC_All20');

assert(isfolder(projectRoot), ...
    'Project root not found:\n%s',projectRoot);

assert(isfolder(qcFolder), ...
    ['Existing PET QC folder not found:\n%s\n' ...
     'Stopped instead of creating a new project folder.'],qcFolder);

subject1CTPath = fullfile( ...
    dataRoot,'Subject 1','CT','Subject_1_CT.nii.gz');

assert(isfile(subject1CTPath), ...
    'Subject 1 CT not found:\n%s',subject1CTPath);

%% ============================================================
% 2. QC outputs
% =============================================================
subjectQCPath = fullfile(qcFolder, ...
    'Corrected_PETMask_Subject_QC_All20.csv');

labelQCPath = fullfile(qcFolder, ...
    'Corrected_PETMask_Label_QC_All20.csv');

summaryPath = fullfile(qcFolder, ...
    'Corrected_PETMask_QC_Summary.txt');

%% ============================================================
% 3. Load Subject 1 CT and resolve locked labels
% =============================================================
subject1CTInfo = niftiinfo(subject1CTPath);
subject1CT = double(squeeze(niftiread(subject1CTInfo)));

assert(ndims(subject1CT)==3, ...
    'Subject 1 CT must be 3-D.');

maskCandidates = {
    fullfile(dataRoot,'Subject 1','CT','Reference Roi.gz')
    fullfile(dataRoot,'Subject 1','CT','Reference Roi.nii.gz')
    fullfile(dataRoot,'Subject 1','CT','Reference Roi_Labeled_1-8.nii.gz')
    fullfile(dataRoot,'Subject 1','CT','Reference Roi Labeled 1-8.nii.gz')
    };

[subject1ReferenceMask,referenceMaskSource,tempAlias,maskMode] = ...
    loadReferenceMaskLocked(maskCandidates,subject1CT,subject1CTInfo);

subject1ReferenceMask = uint8(subject1ReferenceMask);

assert(isequal(unique(subject1ReferenceMask(:))',0:8), ...
    'Subject 1 reference mask did not resolve to labels 0-8.');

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

fprintf('\n============================================================\n');
fprintf(' CORRECTED CT-DERIVED ROI MASK -> NATIVE PET â€” ALL 20\n');
fprintf('============================================================\n');
fprintf('Subjects        : 1-20\n');
fprintf('PET images      : native and unchanged\n');
fprintf('Interpolation   : nearest-neighbor ONLY\n');
fprintf('Coordinate map  : PET intrinsic -> world -> native CT intrinsic\n');
fprintf('Labels          : 1-8\n');
fprintf('Subject 1 source: locked reference mask\n');
fprintf('Subjects 2-20   : corrected masks on native CT\n');
fprintf('QC folder       : %s\n',qcFolder);
fprintf('Reference source: %s\n',referenceMaskSource);
fprintf('Reference mode  : %s\n',maskMode);
fprintf('============================================================\n\n');

%% ============================================================
% 4. Preflight all 20 subjects
% =============================================================
fprintf('PREFLIGHT\n');
fprintf('---------\n');

for subjectNumber = 1:20

    petPath = fullfile( ...
        dataRoot,sprintf('Subject %d',subjectNumber), ...
        'PET',sprintf('Subject_%d_PET.nii.gz',subjectNumber));

    nativeCTPath = fullfile( ...
        dataRoot,sprintf('Subject %d',subjectNumber), ...
        'CT',sprintf('Subject_%d_CT.nii.gz',subjectNumber));

    assert(isfile(petPath), ...
        'Native PET missing for Subject %d:\n%s', ...
        subjectNumber,petPath);

    assert(isfile(nativeCTPath), ...
        'Native CT missing for Subject %d:\n%s', ...
        subjectNumber,nativeCTPath);

    if subjectNumber>=2

        nativeCTMaskPath = fullfile( ...
            dataRoot,sprintf('Subject %d',subjectNumber), ...
            'CT',sprintf( ...
            'Subject_%d_ReferenceMask_On_NativeCT.nii.gz', ...
            subjectNumber));

        assert(isfile(nativeCTMaskPath), ...
            ['Corrected native-CT propagated mask missing for Subject %d:\n' ...
             '%s'],subjectNumber,nativeCTMaskPath);
    end
end

fprintf('PASS: all 20 native CT/PET pairs and required CT masks found.\n\n');

%% ============================================================
% 5. Preallocate subject QC
% =============================================================
nSubjects = 20;
nLabels = 8;
nLabelRows = nSubjects*nLabels;

Subject = (1:20)';

Geometry_MatrixMatch = false(nSubjects,1);
Geometry_SpacingMatch = false(nSubjects,1);
Geometry_AffineMatch = false(nSubjects,1);
AllLabels_1to8_Present = false(nSubjects,1);

PET_LabelVoxelCount_Total = zeros(nSubjects,1);
Mean_CentroidDisplacement_mm = nan(nSubjects,1);
Maximum_CentroidDisplacement_mm = nan(nSubjects,1);
Mean_AbsVolumeDifference_percent = nan(nSubjects,1);
Maximum_AbsVolumeDifference_percent = nan(nSubjects,1);
ExistingPETMask_Replaced = false(nSubjects,1);
Runtime_seconds = nan(nSubjects,1);

%% ============================================================
% 6. Preallocate per-label QC
% =============================================================
LabelSubject = zeros(nLabelRows,1);
LabelNumber = zeros(nLabelRows,1);
LabelName = strings(nLabelRows,1);

CT_VoxelCount = zeros(nLabelRows,1);
PET_VoxelCount = zeros(nLabelRows,1);

CT_Volume_mm3 = nan(nLabelRows,1);
PET_Volume_mm3 = nan(nLabelRows,1);
VolumeDifference_percent = nan(nLabelRows,1);

CT_Centroid_X_world = nan(nLabelRows,1);
CT_Centroid_Y_world = nan(nLabelRows,1);
CT_Centroid_Z_world = nan(nLabelRows,1);

PET_Centroid_X_world = nan(nLabelRows,1);
PET_Centroid_Y_world = nan(nLabelRows,1);
PET_Centroid_Z_world = nan(nLabelRows,1);

CentroidDisplacement_mm = nan(nLabelRows,1);

labelRow = 0;

%% ============================================================
% 7. Process Subjects 1-20
% =============================================================
for subjectNumber = 1:20

    subjectTimer = tic;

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

    petPath = fullfile( ...
        subjectPETFolder, ...
        sprintf('Subject_%d_PET.nii.gz',subjectNumber));

    outputBase = fullfile( ...
        subjectPETFolder, ...
        sprintf('Subject_%d_ReferenceMask_On_PET',subjectNumber));

    outputGz = [outputBase '.nii.gz'];

    tempBase = fullfile( ...
        subjectPETFolder, ...
        sprintf('Subject_%d_ReferenceMask_On_PET_NEW_TEMP', ...
        subjectNumber));

    tempGz = [tempBase '.nii.gz'];

    if isfile(tempGz)
        delete(tempGz);
    end

    %% --------------------------------------------------------
    % Native CT geometry and corrected CT-derived mask
    % ---------------------------------------------------------
    ctInfo = niftiinfo(nativeCTPath);
    ct = squeeze(niftiread(ctInfo));

    assert(ndims(ct)==3, ...
        'Subject %d native CT must be 3-D.',subjectNumber);

    assert(~isempty(ctInfo.Transform), ...
        'Subject %d native CT has no NIfTI affine transform.', ...
        subjectNumber);

    if subjectNumber==1

        ctMask = subject1ReferenceMask;
        ctMaskInfo = subject1CTInfo;

    else

        nativeCTMaskPath = fullfile( ...
            subjectCTFolder, ...
            sprintf('Subject_%d_ReferenceMask_On_NativeCT.nii.gz', ...
            subjectNumber));

        ctMaskInfo = niftiinfo(nativeCTMaskPath);
        ctMask = uint8(squeeze(niftiread(ctMaskInfo)));

        assert(isequal(size(ctMask),size(ct)), ...
            'Subject %d native CT mask matrix differs from native CT.', ...
            subjectNumber);

        assert(max(abs( ...
            double(ctMaskInfo.PixelDimensions(1:3)) - ...
            double(ctInfo.PixelDimensions(1:3)))) < 1e-6, ...
            'Subject %d native CT mask spacing differs from native CT.', ...
            subjectNumber);

        assert(~isempty(ctMaskInfo.Transform), ...
            'Subject %d native CT mask has no affine transform.', ...
            subjectNumber);

        assert(max(abs( ...
            double(ctMaskInfo.Transform.T(:)) - ...
            double(ctInfo.Transform.T(:)))) < 1e-4, ...
            'Subject %d native CT mask affine differs from native CT.', ...
            subjectNumber);
    end

    ctLabels = unique(double(ctMask(:)))';

    assert(isequal(ctLabels,0:8), ...
        'Subject %d native CT mask does not contain exact labels 0-8.', ...
        subjectNumber);

    ctVoxelVolumeMM3 = prod( ...
        double(ctInfo.PixelDimensions(1:3)));

    %% --------------------------------------------------------
    % Native PET â€” READ ONLY
    % ---------------------------------------------------------
    petInfo = niftiinfo(petPath);
    pet = double(squeeze(niftiread(petInfo)));

    assert(ndims(pet)==3, ...
        'Subject %d PET must be 3-D.',subjectNumber);

    assert(~isempty(petInfo.Transform), ...
        'Subject %d PET has no NIfTI affine transform.',subjectNumber);

    petSize = size(pet);

    petVoxelVolumeMM3 = prod( ...
        double(petInfo.PixelDimensions(1:3)));

    %% --------------------------------------------------------
    % PET intrinsic -> physical/world -> native CT intrinsic
    % ---------------------------------------------------------
    [petRow,petCol,petSlice] = ndgrid( ...
        1:petSize(1), ...
        1:petSize(2), ...
        1:petSize(3));

    petX = double(petCol(:));
    petY = double(petRow(:));
    petZ = double(petSlice(:));

    [worldX,worldY,worldZ] = transformPointsForward( ...
        petInfo.Transform,petX,petY,petZ);

    [ctX,ctY,ctZ] = transformPointsInverse( ...
        ctInfo.Transform,worldX,worldY,worldZ);

    %% --------------------------------------------------------
    % Nearest-neighbor label resampling ONLY
    % ---------------------------------------------------------
    sampledLabels = interpn( ...
        double(ctMask), ...
        ctY,ctX,ctZ, ...
        'nearest',0);

    maskOnPET = uint8( ...
        reshape(sampledLabels,petSize));

    outputLabels = unique(double(maskOnPET(:)))';

    assert(all(ismember(outputLabels,0:8)), ...
        'Subject %d PET mask contains unexpected labels.', ...
        subjectNumber);

    allLabelsPresent = all(ismember(1:8,outputLabels));

    AllLabels_1to8_Present(subjectNumber) = ...
        allLabelsPresent;

    if ~allLabelsPresent
        error(['Subject %d PET mask lost one or more required labels 1-8.\n' ...
               'Found labels: %s'], ...
              subjectNumber,mat2str(outputLabels));
    end

    PET_LabelVoxelCount_Total(subjectNumber) = ...
        nnz(maskOnPET>0);

    %% --------------------------------------------------------
    % Per-label physical-coordinate QC
    % ---------------------------------------------------------
    thisCentroidDisplacement = nan(8,1);
    thisAbsVolumeDiff = nan(8,1);

    for L = 1:8

        labelRow = labelRow+1;

        ctLabelIdx = find(ctMask==L);
        petLabelIdx = find(maskOnPET==L);

        assert(~isempty(ctLabelIdx), ...
            'Subject %d CT label %d is empty.',subjectNumber,L);

        assert(~isempty(petLabelIdx), ...
            'Subject %d PET label %d is empty.',subjectNumber,L);

        [ctR,ctC,ctS] = ind2sub(size(ctMask),ctLabelIdx);
        [petR,petC,petS] = ind2sub(size(maskOnPET),petLabelIdx);

        % CT label centroid in physical/world coordinates.
        ctCentroidXIntrinsic = mean(double(ctC));
        ctCentroidYIntrinsic = mean(double(ctR));
        ctCentroidZIntrinsic = mean(double(ctS));

        [ctWorldX,ctWorldY,ctWorldZ] = transformPointsForward( ...
            ctInfo.Transform, ...
            ctCentroidXIntrinsic, ...
            ctCentroidYIntrinsic, ...
            ctCentroidZIntrinsic);

        % PET label centroid in physical/world coordinates.
        petCentroidXIntrinsic = mean(double(petC));
        petCentroidYIntrinsic = mean(double(petR));
        petCentroidZIntrinsic = mean(double(petS));

        [petWorldX,petWorldY,petWorldZ] = transformPointsForward( ...
            petInfo.Transform, ...
            petCentroidXIntrinsic, ...
            petCentroidYIntrinsic, ...
            petCentroidZIntrinsic);

        displacement = sqrt( ...
            (petWorldX-ctWorldX)^2 + ...
            (petWorldY-ctWorldY)^2 + ...
            (petWorldZ-ctWorldZ)^2);

        ctCount = numel(ctLabelIdx);
        petCount = numel(petLabelIdx);

        ctVolume = ctCount*ctVoxelVolumeMM3;
        petVolume = petCount*petVoxelVolumeMM3;

        volumeDiff = ...
            100*(petVolume-ctVolume)/ctVolume;

        thisCentroidDisplacement(L) = displacement;
        thisAbsVolumeDiff(L) = abs(volumeDiff);

        LabelSubject(labelRow) = subjectNumber;
        LabelNumber(labelRow) = L;
        LabelName(labelRow) = labelNames{L};

        CT_VoxelCount(labelRow) = ctCount;
        PET_VoxelCount(labelRow) = petCount;

        CT_Volume_mm3(labelRow) = ctVolume;
        PET_Volume_mm3(labelRow) = petVolume;
        VolumeDifference_percent(labelRow) = volumeDiff;

        CT_Centroid_X_world(labelRow) = ctWorldX;
        CT_Centroid_Y_world(labelRow) = ctWorldY;
        CT_Centroid_Z_world(labelRow) = ctWorldZ;

        PET_Centroid_X_world(labelRow) = petWorldX;
        PET_Centroid_Y_world(labelRow) = petWorldY;
        PET_Centroid_Z_world(labelRow) = petWorldZ;

        CentroidDisplacement_mm(labelRow) = displacement;
    end

    Mean_CentroidDisplacement_mm(subjectNumber) = ...
        mean(thisCentroidDisplacement,'omitnan');

    Maximum_CentroidDisplacement_mm(subjectNumber) = ...
        max(thisCentroidDisplacement,[],'omitnan');

    Mean_AbsVolumeDifference_percent(subjectNumber) = ...
        mean(thisAbsVolumeDiff,'omitnan');

    Maximum_AbsVolumeDifference_percent(subjectNumber) = ...
        max(thisAbsVolumeDiff,[],'omitnan');

    %% --------------------------------------------------------
    % Save to TEMP using EXACT PET geometry
    % ---------------------------------------------------------
    outInfo = petInfo;
    outInfo.Datatype = 'uint8';
    outInfo.BitsPerPixel = 8;

    if isfield(outInfo,'Description')
        % Keep safely below NIfTI-1 80-character Description limit.
        outInfo.Description = sprintf( ...
            'S%02d ROI labels 1-8 on native PET; NN from native CT', ...
            subjectNumber);
    end

    niftiwrite( ...
        maskOnPET, ...
        tempBase, ...
        outInfo, ...
        'Compressed',true);

    assert(isfile(tempGz), ...
        'Subject %d temporary PET mask failed to save.', ...
        subjectNumber);

    %% --------------------------------------------------------
    % Reload TEMP and perform exact PET-grid geometry QC
    % ---------------------------------------------------------
    savedInfo = niftiinfo(tempGz);
    savedMask = uint8(squeeze(niftiread(savedInfo)));

    matrixMatch = ...
        isequal(savedInfo.ImageSize,petInfo.ImageSize) && ...
        isequal(size(savedMask),size(pet));

    spacingMatch = ...
        max(abs( ...
        double(savedInfo.PixelDimensions(1:3)) - ...
        double(petInfo.PixelDimensions(1:3)))) < 1e-6;

    affineMatch = false;

    if ~isempty(savedInfo.Transform) && ~isempty(petInfo.Transform)

        affineMatch = ...
            max(abs( ...
            double(savedInfo.Transform.T(:)) - ...
            double(petInfo.Transform.T(:)))) < 1e-4;
    end

    labelsAfterSave = unique(double(savedMask(:)))';

    labelsMatch = all(ismember(1:8,labelsAfterSave)) && ...
        all(ismember(labelsAfterSave,0:8));

    identicalData = isequal(savedMask,maskOnPET);

    Geometry_MatrixMatch(subjectNumber) = matrixMatch;
    Geometry_SpacingMatch(subjectNumber) = spacingMatch;
    Geometry_AffineMatch(subjectNumber) = affineMatch;

    assert(matrixMatch, ...
        'Subject %d saved PET mask matrix QC failed.',subjectNumber);

    assert(spacingMatch, ...
        'Subject %d saved PET mask spacing QC failed.',subjectNumber);

    assert(affineMatch, ...
        'Subject %d saved PET mask affine QC failed.',subjectNumber);

    assert(labelsMatch, ...
        'Subject %d saved PET mask label QC failed.',subjectNumber);

    assert(identicalData, ...
        'Subject %d saved PET mask changed after writing.',subjectNumber);

    %% --------------------------------------------------------
    % Visual PET + label QC before canonical replacement
    % ---------------------------------------------------------
    savePETMaskQCImage( ...
        pet, ...
        savedMask, ...
        qcFolder, ...
        subjectNumber);

    %% --------------------------------------------------------
    % Replace any existing canonical PET mask only NOW
    % ---------------------------------------------------------
    if isfile(outputGz)
        delete(outputGz);
        ExistingPETMask_Replaced(subjectNumber) = true;
        fprintf('Deleted existing/stale canonical PET mask.\n');
    end

    movefile(tempGz,outputGz);

    assert(isfile(outputGz), ...
        'Subject %d canonical PET mask replacement failed.', ...
        subjectNumber);

    Runtime_seconds(subjectNumber) = ...
        toc(subjectTimer);

    fprintf('PET matrix              : %s\n', ...
        mat2str(petSize));

    fprintf('PET labels              : ');
    fprintf('%g ',unique(double(savedMask(:)))');
    fprintf('\n');

    fprintf('Matrix match            : PASS\n');
    fprintf('Spacing match           : PASS\n');
    fprintf('Affine match            : PASS\n');
    fprintf('Labels 1-8 present      : PASS\n');

    fprintf('Mean centroid difference: %.3f mm\n', ...
        Mean_CentroidDisplacement_mm(subjectNumber));

    fprintf('Max centroid difference : %.3f mm\n', ...
        Maximum_CentroidDisplacement_mm(subjectNumber));

    fprintf('Mean |volume diff|      : %.2f %%\n', ...
        Mean_AbsVolumeDifference_percent(subjectNumber));

    fprintf('Max |volume diff|       : %.2f %%\n', ...
        Maximum_AbsVolumeDifference_percent(subjectNumber));

    fprintf('Runtime                 : %.2f s\n', ...
        Runtime_seconds(subjectNumber));

    fprintf('Saved:\n%s\n',outputGz);

    %% --------------------------------------------------------
    % Rolling QC saves
    % ---------------------------------------------------------
    completedSubjects = 1:subjectNumber;

    SubjectQC = table( ...
        Subject(completedSubjects), ...
        Geometry_MatrixMatch(completedSubjects), ...
        Geometry_SpacingMatch(completedSubjects), ...
        Geometry_AffineMatch(completedSubjects), ...
        AllLabels_1to8_Present(completedSubjects), ...
        PET_LabelVoxelCount_Total(completedSubjects), ...
        Mean_CentroidDisplacement_mm(completedSubjects), ...
        Maximum_CentroidDisplacement_mm(completedSubjects), ...
        Mean_AbsVolumeDifference_percent(completedSubjects), ...
        Maximum_AbsVolumeDifference_percent(completedSubjects), ...
        ExistingPETMask_Replaced(completedSubjects), ...
        Runtime_seconds(completedSubjects), ...
        'VariableNames',{ ...
        'Subject', ...
        'MatrixMatch', ...
        'SpacingMatch', ...
        'AffineMatch', ...
        'AllLabels_1to8_Present', ...
        'Total_ROI_Voxels_On_PET', ...
        'Mean_CentroidDisplacement_mm', ...
        'Maximum_CentroidDisplacement_mm', ...
        'Mean_AbsVolumeDifference_percent', ...
        'Maximum_AbsVolumeDifference_percent', ...
        'ExistingPETMask_Replaced', ...
        'Runtime_seconds'});

    writetable(SubjectQC,subjectQCPath);

    validLabelRows = LabelSubject>0;

    LabelQC = table( ...
        LabelSubject(validLabelRows), ...
        LabelNumber(validLabelRows), ...
        LabelName(validLabelRows), ...
        CT_VoxelCount(validLabelRows), ...
        PET_VoxelCount(validLabelRows), ...
        CT_Volume_mm3(validLabelRows), ...
        PET_Volume_mm3(validLabelRows), ...
        VolumeDifference_percent(validLabelRows), ...
        CT_Centroid_X_world(validLabelRows), ...
        CT_Centroid_Y_world(validLabelRows), ...
        CT_Centroid_Z_world(validLabelRows), ...
        PET_Centroid_X_world(validLabelRows), ...
        PET_Centroid_Y_world(validLabelRows), ...
        PET_Centroid_Z_world(validLabelRows), ...
        CentroidDisplacement_mm(validLabelRows), ...
        'VariableNames',{ ...
        'Subject','Label','ROI', ...
        'CT_VoxelCount','PET_VoxelCount', ...
        'CT_Volume_mm3','PET_Volume_mm3', ...
        'VolumeDifference_percent', ...
        'CT_Centroid_X_world','CT_Centroid_Y_world', ...
        'CT_Centroid_Z_world', ...
        'PET_Centroid_X_world','PET_Centroid_Y_world', ...
        'PET_Centroid_Z_world', ...
        'CentroidDisplacement_mm'});

    writetable(LabelQC,labelQCPath);
end

%% ============================================================
% 8. Final QC tables
% =============================================================
SubjectQC = table( ...
    Subject, ...
    Geometry_MatrixMatch, ...
    Geometry_SpacingMatch, ...
    Geometry_AffineMatch, ...
    AllLabels_1to8_Present, ...
    PET_LabelVoxelCount_Total, ...
    Mean_CentroidDisplacement_mm, ...
    Maximum_CentroidDisplacement_mm, ...
    Mean_AbsVolumeDifference_percent, ...
    Maximum_AbsVolumeDifference_percent, ...
    ExistingPETMask_Replaced, ...
    Runtime_seconds);

LabelQC = table( ...
    LabelSubject, ...
    LabelNumber, ...
    LabelName, ...
    CT_VoxelCount, ...
    PET_VoxelCount, ...
    CT_Volume_mm3, ...
    PET_Volume_mm3, ...
    VolumeDifference_percent, ...
    CT_Centroid_X_world, ...
    CT_Centroid_Y_world, ...
    CT_Centroid_Z_world, ...
    PET_Centroid_X_world, ...
    PET_Centroid_Y_world, ...
    PET_Centroid_Z_world, ...
    CentroidDisplacement_mm);

writetable(SubjectQC,subjectQCPath);
writetable(LabelQC,labelQCPath);

%% ============================================================
% 9. Summary TXT
% =============================================================
totalSeconds = toc(totalTimer);

fid = fopen(summaryPath,'w');
assert(fid~=-1, ...
    'Could not create PET mask QC summary.');

fprintf(fid,'RIDER CORRECTED CT-DERIVED ROI MASK -> NATIVE PET QC\n');
fprintf(fid,'=====================================================\n\n');

fprintf(fid,'Subjects: 1-20\n');
fprintf(fid,'PET images retained in native acquisition space.\n');
fprintf(fid,'PET voxel intensities were not modified or resampled.\n');
fprintf(fid,'Mask interpolation: nearest-neighbor only.\n');
fprintf(fid,'Mapping: PET intrinsic -> world -> native CT intrinsic.\n');
fprintf(fid,'Subjects 2-20 source: corrected native-CT propagated masks.\n');
fprintf(fid,'Subject 1 source: locked labeled reference mask.\n');
fprintf(fid,'Required labels: 1-8.\n');
fprintf(fid,'No arbitrary numerical centroid/volume pass threshold imposed.\n\n');

fprintf(fid,'PER-SUBJECT QC\n');
fprintf(fid,'--------------\n');

for s = 1:20

    fprintf(fid, ...
        ['Subject %02d | matrix %d | spacing %d | affine %d | ' ...
         'labels %d | mean centroid %.3f mm | max centroid %.3f mm | ' ...
         'mean abs volume diff %.2f%% | max abs volume diff %.2f%% | ' ...
         'runtime %.2f s\n'], ...
        s, ...
        Geometry_MatrixMatch(s), ...
        Geometry_SpacingMatch(s), ...
        Geometry_AffineMatch(s), ...
        AllLabels_1to8_Present(s), ...
        Mean_CentroidDisplacement_mm(s), ...
        Maximum_CentroidDisplacement_mm(s), ...
        Mean_AbsVolumeDifference_percent(s), ...
        Maximum_AbsVolumeDifference_percent(s), ...
        Runtime_seconds(s));
end

fprintf(fid,'\nOVERALL QC\n');
fprintf(fid,'----------\n');

fprintf(fid,'Matrix matches: %d / 20\n', ...
    nnz(Geometry_MatrixMatch));

fprintf(fid,'Spacing matches: %d / 20\n', ...
    nnz(Geometry_SpacingMatch));

fprintf(fid,'Affine matches: %d / 20\n', ...
    nnz(Geometry_AffineMatch));

fprintf(fid,'All labels 1-8 present: %d / 20\n', ...
    nnz(AllLabels_1to8_Present));

fprintf(fid,'Mean centroid displacement across all labels: %.4f mm\n', ...
    mean(CentroidDisplacement_mm,'omitnan'));

fprintf(fid,'Maximum centroid displacement across all labels: %.4f mm\n', ...
    max(CentroidDisplacement_mm,[],'omitnan'));

fprintf(fid,'Mean absolute CT-to-PET ROI volume difference: %.3f %%\n', ...
    mean(abs(VolumeDifference_percent),'omitnan'));

fprintf(fid,'Maximum absolute CT-to-PET ROI volume difference: %.3f %%\n', ...
    max(abs(VolumeDifference_percent),[],'omitnan'));

fprintf(fid,'Existing canonical PET masks replaced: %d / 20\n', ...
    nnz(ExistingPETMask_Replaced));

fprintf(fid,'Total runtime: %.2f seconds\n',totalSeconds);

fprintf(fid,'\nPET quantitative statistics were NOT calculated.\n');

fclose(fid);

%% ============================================================
% 10. Cleanup
% =============================================================
if ~isempty(tempAlias) && isfile(tempAlias)
    delete(tempAlias);
end

%% ============================================================
% 11. Final console status
% =============================================================
fprintf('\n============================================================\n');
fprintf(' PET MASK RESAMPLING COMPLETE â€” SUBJECTS 1-20\n');
fprintf('============================================================\n');

fprintf('Matrix matches            : %d / 20\n', ...
    nnz(Geometry_MatrixMatch));

fprintf('Spacing matches           : %d / 20\n', ...
    nnz(Geometry_SpacingMatch));

fprintf('Affine matches            : %d / 20\n', ...
    nnz(Geometry_AffineMatch));

fprintf('All labels 1-8 present    : %d / 20\n', ...
    nnz(AllLabels_1to8_Present));

fprintf('Mean centroid displacement: %.4f mm\n', ...
    mean(CentroidDisplacement_mm,'omitnan'));

fprintf('Maximum centroid displacement: %.4f mm\n', ...
    max(CentroidDisplacement_mm,[],'omitnan'));

fprintf('Mean absolute volume difference: %.3f %%\n', ...
    mean(abs(VolumeDifference_percent),'omitnan'));

fprintf('Maximum absolute volume difference: %.3f %%\n', ...
    max(abs(VolumeDifference_percent),[],'omitnan'));

fprintf('Total runtime             : %.2f s\n\n',totalSeconds);

fprintf('Subject QC:\n%s\n\n',subjectQCPath);
fprintf('Label QC:\n%s\n\n',labelQCPath);
fprintf('Summary:\n%s\n\n',summaryPath);

fprintf('Native PET image files were NOT modified.\n');
fprintf('PET quantitative statistics were NOT calculated.\n');
fprintf('============================================================\n\n');

end


%% ============================================================
% PET + label visual QC
% =============================================================
function savePETMaskQCImage( ...
    pet,mask,qcFolder,subjectNumber)

foreground = mask>0;

assert(any(foreground(:)), ...
    'Subject %d PET mask contains no ROI voxels.',subjectNumber);

% Select three planes with maximum ROI occupancy.
axialCounts = squeeze(sum(sum(foreground,1),2));
[~,axialSlice] = max(axialCounts);

coronalCounts = squeeze(sum(sum(foreground,1),3));
[~,coronalRow] = max(coronalCounts);

sagittalCounts = squeeze(sum(sum(foreground,2),3));
[~,sagittalCol] = max(sagittalCounts);

petViews = {
    squeeze(pet(:,:,axialSlice))
    squeeze(pet(coronalRow,:,:))'
    squeeze(pet(:,sagittalCol,:))'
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
    'Visible','off', ...
    'Color','w', ...
    'Position',[100 100 1500 500]);

tiledlayout(fig,1,3, ...
    'Padding','compact', ...
    'TileSpacing','compact');

for i = 1:3

    nexttile;

    petView = double(petViews{i});
    finiteValues = petView(isfinite(petView));

    if isempty(finiteValues) || max(finiteValues)==min(finiteValues)
        base = zeros(size(petView));
    else
        base = mat2gray(petView, ...
            [min(finiteValues),max(finiteValues)]);
    end

    currentMask = uint8(maskViews{i});

    sliceLabels = unique(currentMask(:));
    sliceLabels = sliceLabels(sliceLabels>0);

    if isempty(sliceLabels)
        imshow(base);
    else
        rgb = labeloverlay( ...
            base, ...
            currentMask, ...
            'Transparency',0.60, ...
            'IncludedLabels',sliceLabels);

        imshow(rgb);
    end

    title(titles{i});
end

sgtitle(sprintf( ...
    'Subject %d corrected ROI labels on native PET', ...
    subjectNumber));

pngPath = fullfile( ...
    qcFolder, ...
    sprintf('Subject_%02d_Corrected_PETMask_QC.png', ...
    subjectNumber));

exportgraphics(fig,pngPath,'Resolution',160);
close(fig);

end


%% ============================================================
% Locked Subject 1 reference-mask loader
% =============================================================
function [referenceMask,sourcePath,tempAlias,modeText] = ...
    loadReferenceMaskLocked(maskCandidates,fixedCT,fixedInfo)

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
            sprintf('RIDER_PETMask_Reference_%d.nii.gz',k));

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
        'Expected labeled 0-8 or binary 0/1 mask.']);
end

CC = bwconncomp(binaryMask>0,26);

assert(CC.NumObjects==8, ...
    ['Binary reference mask contains %d connected components; ' ...
    'expected exactly 8.'],CC.NumObjects);

componentSizes = cellfun(@numel,CC.PixelIdxList);
[~,order] = sort(componentSizes,'descend');

referenceMask = zeros(size(binaryMask));

% Locked hot-sphere mapping.
referenceMask(CC.PixelIdxList{order(1)}) = 1;
referenceMask(CC.PixelIdxList{order(2)}) = 2;
referenceMask(CC.PixelIdxList{order(3)}) = 3;
referenceMask(CC.PixelIdxList{order(6)}) = 4;
referenceMask(CC.PixelIdxList{order(7)}) = 5;
referenceMask(CC.PixelIdxList{order(8)}) = 6;

% Two ~20-mm background ROIs.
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
    'Locked in-memory label reconstruction failed.');

voxelVolumeMM3 = prod( ...
    double(fixedInfo.PixelDimensions(1:3)));

fprintf('Binary reference mask detected; reconstructing locked labels in memory.\n');

for L = 1:8

    n = nnz(referenceMask==L);
    volumeMM3 = n*voxelVolumeMM3;
    equivalentDiameter = ...
        (6*volumeMM3/pi)^(1/3);

    fprintf('  Label %d : %d voxels | equivalent diameter %.2f mm\n', ...
        L,n,equivalentDiameter);
end

fprintf('Subject 1 reference-mask source file was NOT modified.\n\n');

sourcePath = binarySource;
tempAlias = binaryTemp;
modeText = ...
    'binary 0/1 mask relabeled in memory to locked labels 0-8';

end

