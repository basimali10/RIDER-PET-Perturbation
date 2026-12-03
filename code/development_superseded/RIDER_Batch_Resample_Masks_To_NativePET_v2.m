function RIDER_Batch_Resample_Masks_To_NativePET_v3()
% RIDER_Batch_Resample_Masks_To_NativePET_v3
%
% Resample labeled CT-derived masks into each subject's NATIVE PET grid.
%
% Subject 1:
%   Source = Reference Roi.nii.gz on Subject 1 CT grid
%   No rigid transform is applied because Subject 1 is the fixed/reference CT.
%
% Subjects 2-20:
%   Source = Subject_N_ReferenceMask_On_RigidCT.nii.gz
%   Uses each subject's saved native-CT -> Subject-1 rigid transform to map
%   from native PET physical coordinates into the fixed registered-mask grid.
%
% Interpolation:
%   nearest-neighbor ONLY
%
% PET voxel intensities are NEVER modified.
%
% Correct root:
%   I:\1.Rider Project
%
% Outputs:
%   I:\1.Rider Project\Raw data\Subject N\PET\
%       Subject_N_ReferenceMask_On_PET.nii.gz

clc;
close all;

projectRoot = 'I:\1.Rider Project';
dataRoot = fullfile(projectRoot,'Raw data');
transformRoot = fullfile(projectRoot,'output','Rigid_CT_Registration','Transforms');

fprintf('\n============================================================\n');
fprintf(' RIDER MASK -> NATIVE PET GRID — ALL 20 SUBJECTS\n');
fprintf('============================================================\n');
fprintf('Project root  : %s\n',projectRoot);
fprintf('Subjects      : 1-20\n');
fprintf('Interpolation : nearest-neighbor\n');
fprintf('PET images    : unchanged\n');
fprintf('============================================================\n\n');

assert(isfolder(projectRoot),'Project folder not found:\n%s',projectRoot);

%% Fixed/reference CT geometry
fixedCTPath = fullfile(dataRoot,'Subject 1','CT','Subject_1_CT.nii.gz');
referenceMaskPath = fullfile(dataRoot,'Subject 1','CT','Reference Roi.nii.gz');

assert(isfile(fixedCTPath),'Reference CT not found:\n%s',fixedCTPath);
assert(isfile(referenceMaskPath),'Reference mask not found:\n%s',referenceMaskPath);

fixedInfo = niftiinfo(fixedCTPath);
fixedCT = squeeze(niftiread(fixedInfo));

referenceMaskInfo = niftiinfo(referenceMaskPath);
referenceMask = squeeze(niftiread(referenceMaskInfo));

assert(ndims(fixedCT)==3,'Reference CT must be 3-D.');
assert(ndims(referenceMask)==3,'Reference mask must be 3-D.');
assert(isequal(size(fixedCT),size(referenceMask)), ...
    'Reference mask matrix does not match Subject 1 CT.');

referenceLabels = unique(double(referenceMask(:)))';
assert(all(isfinite(double(referenceMask(:)))),'Reference mask has non-finite values.');
assert(all(abs(double(referenceMask(:))-round(double(referenceMask(:)))) < 1e-9), ...
    'Reference mask contains non-integer labels.');

fixedSpacing = double(fixedInfo.PixelDimensions(1:3));
Rfixed = imref3d(size(fixedCT),fixedSpacing(2),fixedSpacing(1),fixedSpacing(3));

fprintf('Reference labels: ');
fprintf('%g ',referenceLabels);
fprintf('\n\n');

%% Preflight all required inputs
for subjectNumber = 1:20

    petPath = fullfile(dataRoot,sprintf('Subject %d',subjectNumber), ...
        'PET',sprintf('Subject_%d_PET.nii.gz',subjectNumber));

    assert(isfile(petPath),'PET missing for Subject %d:\n%s',subjectNumber,petPath);

    if subjectNumber == 1
        % Subject 1 uses original fixed/reference mask directly.
    else
        nativeCTPath = fullfile(dataRoot,sprintf('Subject %d',subjectNumber), ...
            'CT',sprintf('Subject_%d_CT.nii.gz',subjectNumber));

        rigidMaskPath = fullfile(dataRoot,sprintf('Subject %d',subjectNumber), ...
            'CT',sprintf('Subject_%d_ReferenceMask_On_RigidCT.nii.gz',subjectNumber));

        transformPath = fullfile(transformRoot, ...
            sprintf('Subject_%02d_RigidTransform_To_Subject1.mat',subjectNumber));

        ctOnPETPath = fullfile(dataRoot,sprintf('Subject %d',subjectNumber), ...
            'PET',sprintf('Subject_%d_CT_Rigid_Resampled_To_PET.nii.gz',subjectNumber));

        assert(isfile(nativeCTPath),'Native CT missing for Subject %d.',subjectNumber);
        assert(isfile(rigidMaskPath),'Rigid-grid mask missing for Subject %d:\n%s', ...
            subjectNumber,rigidMaskPath);
        assert(isfile(transformPath),'Rigid transform missing for Subject %d.',subjectNumber);
        assert(isfile(ctOnPETPath), ...
            'CT-on-PET file missing for Subject %d. STEP 1 must be complete.',subjectNumber);
    end
end

fprintf('Preflight check: PASS\n');
fprintf('All required inputs for Subjects 1-20 found.\n\n');

completed = false(20,1);

%% Process all subjects
for subjectNumber = 1:20

    subjectPETFolder = fullfile(dataRoot,sprintf('Subject %d',subjectNumber),'PET');
    petPath = fullfile(subjectPETFolder,sprintf('Subject_%d_PET.nii.gz',subjectNumber));

    outputBase = fullfile(subjectPETFolder, ...
        sprintf('Subject_%d_ReferenceMask_On_PET.nii',subjectNumber));
    outputGz = [outputBase '.gz'];

    fprintf('============================================================\n');
    fprintf(' SUBJECT %02d / 20\n',subjectNumber);
    fprintf('============================================================\n');

    petInfo = niftiinfo(petPath);
    pet = squeeze(niftiread(petInfo));

    assert(ndims(pet)==3,'Subject %d PET must be 3-D.',subjectNumber);

    if subjectNumber == 1
        %% Subject 1: PET world -> Subject 1 CT intrinsic -> reference mask
        sourceMask = referenceMask;
        sourceLabels = referenceLabels;

        petSize = size(pet);
        [petRow,petCol,petSlice] = ndgrid(1:petSize(1),1:petSize(2),1:petSize(3));

        [worldX,worldY,worldZ] = transformPointsForward( ...
            petInfo.Transform,double(petCol(:)),double(petRow(:)),double(petSlice(:)));

        [fixedX,fixedY,fixedZ] = transformPointsInverse( ...
            fixedInfo.Transform,worldX,worldY,worldZ);

        sampledLabels = interpn(double(sourceMask), ...
            fixedY,fixedX,fixedZ,'nearest',0);

        maskOnPETDouble = reshape(sampledLabels,petSize);

    else
        %% Subjects 2-20
        subjectCTFolder = fullfile(dataRoot,sprintf('Subject %d',subjectNumber),'CT');

        nativeCTPath = fullfile(subjectCTFolder, ...
            sprintf('Subject_%d_CT.nii.gz',subjectNumber));

        rigidMaskPath = fullfile(subjectCTFolder, ...
            sprintf('Subject_%d_ReferenceMask_On_RigidCT.nii.gz',subjectNumber));

        transformPath = fullfile(transformRoot, ...
            sprintf('Subject_%02d_RigidTransform_To_Subject1.mat',subjectNumber));

        nativeCTInfo = niftiinfo(nativeCTPath);
        nativeCT = squeeze(niftiread(nativeCTInfo));

        rigidMaskInfo = niftiinfo(rigidMaskPath);
        sourceMask = squeeze(niftiread(rigidMaskInfo));

        assert(isequal(size(sourceMask),size(fixedCT)), ...
            'Subject %d rigid-grid mask does not match fixed grid.',subjectNumber);

        sourceLabels = unique(double(sourceMask(:)))';
        assert(all(isfinite(double(sourceMask(:)))), ...
            'Subject %d mask contains non-finite values.',subjectNumber);
        assert(all(abs(double(sourceMask(:))-round(double(sourceMask(:)))) < 1e-9), ...
            'Subject %d mask contains non-integer labels.',subjectNumber);

        S = load(transformPath,'tform');
        assert(isfield(S,'tform'),'tform not found in %s',transformPath);
        tform = S.tform;

        movingSpacing = double(nativeCTInfo.PixelDimensions(1:3));
        Rmoving = imref3d(size(nativeCT), ...
            movingSpacing(2),movingSpacing(1),movingSpacing(3));

        petSize = size(pet);
        [petRow,petCol,petSlice] = ndgrid(1:petSize(1),1:petSize(2),1:petSize(3));

        % Native PET intrinsic -> scanner/world coordinates
        [worldX,worldY,worldZ] = transformPointsForward( ...
            petInfo.Transform,double(petCol(:)),double(petRow(:)),double(petSlice(:)));

        % Scanner/world -> native CT intrinsic
        [nativeX,nativeY,nativeZ] = transformPointsInverse( ...
            nativeCTInfo.Transform,worldX,worldY,worldZ);

        % Native CT intrinsic -> moving registration coordinates
        [movingWorldX,movingWorldY,movingWorldZ] = intrinsicToWorld( ...
            Rmoving,nativeX,nativeY,nativeZ);

        % Apply saved native CT -> fixed Subject 1 rigid transform
        [fixedWorldX,fixedWorldY,fixedWorldZ] = transformPointsForward( ...
            tform,movingWorldX,movingWorldY,movingWorldZ);

        % Fixed registration coordinates -> fixed-mask intrinsic
        [fixedX,fixedY,fixedZ] = worldToIntrinsic( ...
            Rfixed,fixedWorldX,fixedWorldY,fixedWorldZ);

        % Nearest-neighbor label sampling
        sampledLabels = interpn(double(sourceMask), ...
            fixedY,fixedX,fixedZ,'nearest',0);

        maskOnPETDouble = reshape(sampledLabels,petSize);
    end

    %% Preserve integer label datatype
    maskClass = class(sourceMask);
    maskOnPET = cast(maskOnPETDouble,maskClass);

    targetLabels = unique(double(maskOnPET(:)))';

    assert(all(ismember(targetLabels,sourceLabels)), ...
        'Subject %d PET-grid mask contains unexpected labels.',subjectNumber);

    %% Existing output: verify, do not overwrite silently
    if isfile(outputGz)
        savedInfo = niftiinfo(outputGz);
        savedMask = squeeze(niftiread(savedInfo));
        savedLabels = unique(double(savedMask(:)))';

        assert(isequal(savedInfo.ImageSize,petInfo.ImageSize), ...
            'Existing Subject %d PET mask matrix differs from PET.',subjectNumber);

        assert(all(ismember(savedLabels,sourceLabels)), ...
            'Existing Subject %d PET mask contains unexpected labels.',subjectNumber);

        fprintf('Existing PET-grid mask verified -> SKIPPED\n\n');
        completed(subjectNumber) = true;
        continue;
    end

    %% Save with exact PET geometry
    outInfo = petInfo;
    [niftiType,bits] = classToNiftiType(maskClass);
    outInfo.Datatype = niftiType;
    outInfo.BitsPerPixel = bits;

    if isfield(outInfo,'Description')
        outInfo.Description = sprintf( ...
            'S%d ROI mask on native PET grid; nearest-neighbor', ...
            subjectNumber);
    end

    niftiwrite(maskOnPET,outputBase,outInfo,'Compressed',true);

    assert(isfile(outputGz), ...
        'Subject %d PET-grid mask was not saved.',subjectNumber);

    %% Final verification
    savedInfo = niftiinfo(outputGz);
    savedMask = squeeze(niftiread(savedInfo));
    savedLabels = unique(double(savedMask(:)))';

    assert(isequal(savedInfo.ImageSize,petInfo.ImageSize), ...
        'Saved Subject %d PET mask matrix differs from PET.',subjectNumber);

    assert(max(abs(double(savedInfo.PixelDimensions(1:3)) - ...
        double(petInfo.PixelDimensions(1:3)))) < 1e-6, ...
        'Saved Subject %d PET mask spacing differs from PET.',subjectNumber);

    if ~isempty(savedInfo.Transform) && ~isempty(petInfo.Transform)
        assert(max(abs(double(savedInfo.Transform.T(:)) - ...
            double(petInfo.Transform.T(:)))) < 1e-4, ...
            'Saved Subject %d PET mask affine differs from PET.',subjectNumber);
    end

    assert(all(ismember(savedLabels,sourceLabels)), ...
        'Saved Subject %d PET mask contains unexpected labels.',subjectNumber);

    completed(subjectNumber) = true;

    fprintf('Source labels : ');
    fprintf('%g ',sourceLabels);
    fprintf('\nPET labels    : ');
    fprintf('%g ',savedLabels);
    fprintf('\nPET matrix    : %s\n',mat2str(petSize));
    fprintf('Grid check    : PASS\n');
    fprintf('Saved:\n%s\n\n',outputGz);
end

fprintf('============================================================\n');
fprintf(' FINAL MASK -> PET STATUS\n');
fprintf('============================================================\n');
fprintf('Completed PET-grid masks : %d / 20\n',nnz(completed));

if all(completed)
    fprintf('\nSTEP 2 COMPLETE.\n');
    fprintf('Subjects 1-20 now have labeled masks on their native PET grids.\n');
    fprintf('Nearest-neighbor interpolation was used.\n');
    fprintf('Native PET voxel values were not modified.\n');
else
    fprintf('\nSTEP 2 INCOMPLETE.\n');
end

fprintf('============================================================\n\n');
end

function [niftiType,bits] = classToNiftiType(className)
switch className
    case 'uint8'
        niftiType = 'uint8'; bits = 8;
    case 'int8'
        niftiType = 'int8'; bits = 8;
    case 'uint16'
        niftiType = 'uint16'; bits = 16;
    case 'int16'
        niftiType = 'int16'; bits = 16;
    case 'uint32'
        niftiType = 'uint32'; bits = 32;
    case 'int32'
        niftiType = 'int32'; bits = 32;
    case 'single'
        niftiType = 'single'; bits = 32;
    case 'double'
        niftiType = 'double'; bits = 64;
    otherwise
        error('Unsupported mask datatype: %s',className);
end
end
