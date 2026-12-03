function RIDER_Resample_LabeledReferenceMask_To_NativePET_All20_v1()
% RIDER_Resample_LabeledReferenceMask_To_NativePET_All20_v1
%
% PURPOSE
% Resample the corrected 8-label reference ROI mask into the NATIVE PET
% grid for Subjects 1-20 using nearest-neighbor interpolation.
%
% IMPORTANT
% - PET voxel values are never modified.
% - The old binary propagated masks are NOT used.
% - The corrected labeled reference mask is the source mask for all subjects.
% - For Subjects 2-20, the saved native-CT -> Subject-1 rigid transform is
%   used to map each native PET grid into the fixed/reference mask grid.
%
% EXPECTED REFERENCE LABELS
%   0 = outside
%   1 = 36 mm sphere
%   2 = 27 mm sphere
%   3 = 21 mm sphere
%   4 = 16 mm sphere
%   5 = 12 mm sphere
%   6 = 9 mm sphere
%   7 = center 20-mm background ROI
%   8 = other 20-mm background ROI
%
% PROJECT ROOT
%   I:\1.Rider Project
%
% REFERENCE MASK
%   Exact current filename supplied by user:
%   I:\1.Rider Project\Raw data\Subject 1\CT\Reference Roi.gz
%
%   The script also accepts Reference Roi.nii.gz as a fallback.
%
% OUTPUT
%   I:\1.Rider Project\Raw data\Subject N\PET\
%       Subject_N_ReferenceMask_On_PET.nii.gz

clc;
close all;

projectRoot = 'I:\1.Rider Project';
dataRoot = fullfile(projectRoot,'Raw data');
transformRoot = fullfile(projectRoot,'output', ...
    'Rigid_CT_Registration','Transforms');

fprintf('\n============================================================\n');
fprintf(' RIDER LABELED REFERENCE MASK -> NATIVE PET — ALL 20\n');
fprintf('============================================================\n');
fprintf('Project root  : %s\n',projectRoot);
fprintf('Subjects      : 1-20\n');
fprintf('Interpolation : nearest-neighbor ONLY\n');
fprintf('PET images    : unchanged\n');
fprintf('============================================================\n\n');

assert(isfolder(projectRoot), ...
    'Project folder not found:\n%s',projectRoot);

%% Fixed/reference CT
fixedCTPath = fullfile(dataRoot,'Subject 1','CT','Subject_1_CT.nii.gz');
assert(isfile(fixedCTPath), ...
    'Reference CT not found:\n%s',fixedCTPath);

%% Resolve exact current reference-mask filename
maskPathA = fullfile(dataRoot,'Subject 1','CT','Reference Roi.gz');
maskPathB = fullfile(dataRoot,'Subject 1','CT','Reference Roi.nii.gz');

temporaryMaskAlias = '';

if isfile(maskPathA)
    referenceMaskPath = maskPathA;

    % MATLAB niftiinfo normally expects .nii or .nii.gz.  If the current
    % file is named only ".gz", create a temporary .nii.gz alias solely
    % for reading.  The project file itself is NOT renamed or modified.
    temporaryMaskAlias = fullfile(tempdir, ...
        'RIDER_Reference_Roi_Temporary.nii.gz');

    if isfile(temporaryMaskAlias)
        delete(temporaryMaskAlias);
    end

    copyfile(referenceMaskPath,temporaryMaskAlias);
    maskReadPath = temporaryMaskAlias;

elseif isfile(maskPathB)
    referenceMaskPath = maskPathB;
    maskReadPath = referenceMaskPath;

else
    error(['Reference mask not found.\nChecked:\n%s\n%s'], ...
        maskPathA,maskPathB);
end

fprintf('Reference mask file:\n%s\n\n',referenceMaskPath);

%% Load fixed CT and labeled reference mask
fixedInfo = niftiinfo(fixedCTPath);
fixedCT = squeeze(niftiread(fixedInfo));

referenceMaskInfo = niftiinfo(maskReadPath);
referenceMask = squeeze(niftiread(referenceMaskInfo));

assert(ndims(fixedCT)==3,'Reference CT must be 3-D.');
assert(ndims(referenceMask)==3,'Reference mask must be 3-D.');

assert(isequal(size(referenceMask),size(fixedCT)), ...
    'Reference mask matrix does not match Subject 1 CT.');

referenceLabels = unique(double(referenceMask(:)))';

expectedLabels = 0:8;

assert(isequal(referenceLabels,expectedLabels), ...
    ['STOPPED: Reference mask is not the corrected 0-8 labeled mask.\n' ...
     'Found labels: %s\nExpected labels: 0 1 2 3 4 5 6 7 8'], ...
    mat2str(referenceLabels));

assert(all(isfinite(double(referenceMask(:)))), ...
    'Reference mask contains non-finite values.');

assert(all(abs(double(referenceMask(:)) - ...
    round(double(referenceMask(:)))) < 1e-9), ...
    'Reference mask contains non-integer values.');

fprintf('Reference labels verified: ');
fprintf('%g ',referenceLabels);
fprintf('\nLABEL CHECK: PASS\n\n');

%% Fixed registration reference
fixedSpacing = double(fixedInfo.PixelDimensions(1:3));
Rfixed = imref3d(size(fixedCT), ...
    fixedSpacing(2),fixedSpacing(1),fixedSpacing(3));

%% Preflight Subjects 1-20
for subjectNumber = 1:20

    petPath = fullfile(dataRoot, ...
        sprintf('Subject %d',subjectNumber), ...
        'PET',sprintf('Subject_%d_PET.nii.gz',subjectNumber));

    assert(isfile(petPath), ...
        'Native PET missing for Subject %d:\n%s', ...
        subjectNumber,petPath);

    if subjectNumber >= 2
        nativeCTPath = fullfile(dataRoot, ...
            sprintf('Subject %d',subjectNumber), ...
            'CT',sprintf('Subject_%d_CT.nii.gz',subjectNumber));

        transformPath = fullfile(transformRoot, ...
            sprintf('Subject_%02d_RigidTransform_To_Subject1.mat', ...
            subjectNumber));

        assert(isfile(nativeCTPath), ...
            'Native CT missing for Subject %d:\n%s', ...
            subjectNumber,nativeCTPath);

        assert(isfile(transformPath), ...
            'Rigid transform missing for Subject %d:\n%s', ...
            subjectNumber,transformPath);
    end
end

fprintf('Preflight check: PASS\n');
fprintf('All required PET, native CT and transform files found.\n\n');

completed = false(20,1);

%% Process Subjects 1-20
for subjectNumber = 1:20

    subjectPETFolder = fullfile(dataRoot, ...
        sprintf('Subject %d',subjectNumber),'PET');

    petPath = fullfile(subjectPETFolder, ...
        sprintf('Subject_%d_PET.nii.gz',subjectNumber));

    outputBase = fullfile(subjectPETFolder, ...
        sprintf('Subject_%d_ReferenceMask_On_PET.nii',subjectNumber));

    outputGz = [outputBase '.gz'];

    fprintf('============================================================\n');
    fprintf(' SUBJECT %02d / 20\n',subjectNumber);
    fprintf('============================================================\n');

    petInfo = niftiinfo(petPath);
    pet = squeeze(niftiread(petInfo));

    assert(ndims(pet)==3, ...
        'Subject %d PET must be 3-D.',subjectNumber);

    petSize = size(pet);

    [petRow,petCol,petSlice] = ndgrid( ...
        1:petSize(1),1:petSize(2),1:petSize(3));

    petX = double(petCol(:));
    petY = double(petRow(:));
    petZ = double(petSlice(:));

    %% Native PET intrinsic -> scanner/world coordinates
    [worldX,worldY,worldZ] = transformPointsForward( ...
        petInfo.Transform,petX,petY,petZ);

    if subjectNumber == 1

        % Subject 1 is the fixed/reference CT.
        % Scanner/world -> Subject 1 CT intrinsic coordinates.
        [fixedX,fixedY,fixedZ] = transformPointsInverse( ...
            fixedInfo.Transform,worldX,worldY,worldZ);

    else

        %% Subject-specific native CT geometry
        nativeCTPath = fullfile(dataRoot, ...
            sprintf('Subject %d',subjectNumber), ...
            'CT',sprintf('Subject_%d_CT.nii.gz',subjectNumber));

        nativeCTInfo = niftiinfo(nativeCTPath);
        nativeCT = squeeze(niftiread(nativeCTInfo));

        assert(ndims(nativeCT)==3, ...
            'Subject %d native CT must be 3-D.',subjectNumber);

        %% PET scanner/world -> native CT intrinsic
        [nativeX,nativeY,nativeZ] = transformPointsInverse( ...
            nativeCTInfo.Transform,worldX,worldY,worldZ);

        %% Recreate the moving image reference used during rigid registration
        movingSpacing = double(nativeCTInfo.PixelDimensions(1:3));

        Rmoving = imref3d(size(nativeCT), ...
            movingSpacing(2),movingSpacing(1),movingSpacing(3));

        [movingWorldX,movingWorldY,movingWorldZ] = intrinsicToWorld( ...
            Rmoving,nativeX,nativeY,nativeZ);

        %% Load exact rigid transformation
        transformPath = fullfile(transformRoot, ...
            sprintf('Subject_%02d_RigidTransform_To_Subject1.mat', ...
            subjectNumber));

        S = load(transformPath,'tform');

        assert(isfield(S,'tform'), ...
            'tform not found in:\n%s',transformPath);

        tform = S.tform;

        %% Native CT registration coordinates -> Subject 1 fixed coordinates
        [fixedWorldX,fixedWorldY,fixedWorldZ] = transformPointsForward( ...
            tform,movingWorldX,movingWorldY,movingWorldZ);

        %% Fixed registration coordinates -> reference-mask intrinsic
        [fixedX,fixedY,fixedZ] = worldToIntrinsic( ...
            Rfixed,fixedWorldX,fixedWorldY,fixedWorldZ);
    end

    %% Nearest-neighbor interpolation ONLY
    sampledLabels = interpn( ...
        double(referenceMask), ...
        fixedY,fixedX,fixedZ, ...
        'nearest',0);

    maskOnPETDouble = reshape(sampledLabels,petSize);

    maskOnPET = uint8(maskOnPETDouble);

    outputLabels = unique(double(maskOnPET(:)))';

    assert(all(ismember(outputLabels,expectedLabels)), ...
        'Subject %d output contains unexpected labels.',subjectNumber);

    %% Do not silently overwrite a previous output
    if isfile(outputGz)
        existingInfo = niftiinfo(outputGz);
        existingMask = squeeze(niftiread(existingInfo));
        existingLabels = unique(double(existingMask(:)))';

        if isequal(existingInfo.ImageSize,petInfo.ImageSize) && ...
                isequal(existingMask,maskOnPET)
            fprintf('Existing output is identical -> SKIPPED\n');
            fprintf('PET labels: ');
            fprintf('%g ',existingLabels);
            fprintf('\n\n');

            completed(subjectNumber) = true;
            continue;
        else
            error(['Existing PET mask for Subject %d is not identical to ' ...
                'the newly calculated labeled mask.\n' ...
                'Stopped instead of overwriting:\n%s'], ...
                subjectNumber,outputGz);
        end
    end

    %% Save using exact PET geometry
    outInfo = petInfo;
    outInfo.Datatype = 'uint8';
    outInfo.BitsPerPixel = 8;

    if isfield(outInfo,'Description')
        outInfo.Description = sprintf( ...
            'S%d ROI mask on native PET grid; NN labels 0-8', ...
            subjectNumber);
    end

    niftiwrite(maskOnPET,outputBase,outInfo,'Compressed',true);

    assert(isfile(outputGz), ...
        'Subject %d PET-grid mask was not saved.',subjectNumber);

    %% Verify saved geometry and labels
    savedInfo = niftiinfo(outputGz);
    savedMask = squeeze(niftiread(savedInfo));
    savedLabels = unique(double(savedMask(:)))';

    assert(isequal(savedInfo.ImageSize,petInfo.ImageSize), ...
        'Saved Subject %d mask matrix differs from native PET.', ...
        subjectNumber);

    assert(max(abs(double(savedInfo.PixelDimensions(1:3)) - ...
        double(petInfo.PixelDimensions(1:3)))) < 1e-6, ...
        'Saved Subject %d mask spacing differs from native PET.', ...
        subjectNumber);

    if ~isempty(savedInfo.Transform) && ~isempty(petInfo.Transform)
        assert(max(abs(double(savedInfo.Transform.T(:)) - ...
            double(petInfo.Transform.T(:)))) < 1e-4, ...
            'Saved Subject %d mask affine differs from native PET.', ...
            subjectNumber);
    end

    assert(isequal(savedMask,maskOnPET), ...
        'Saved Subject %d mask changed after writing.',subjectNumber);

    assert(all(ismember(savedLabels,expectedLabels)), ...
        'Saved Subject %d mask contains unexpected labels.',subjectNumber);

    completed(subjectNumber) = true;

    fprintf('PET matrix : %s\n',mat2str(petSize));
    fprintf('PET labels : ');
    fprintf('%g ',savedLabels);
    fprintf('\nGrid check : PASS\n');
    fprintf('Saved:\n%s\n\n',outputGz);
end

%% Clean temporary alias if one was created
if ~isempty(temporaryMaskAlias) && isfile(temporaryMaskAlias)
    delete(temporaryMaskAlias);
end

%% Final status
fprintf('============================================================\n');
fprintf(' FINAL LABELED MASK -> PET STATUS\n');
fprintf('============================================================\n');
fprintf('Completed PET-grid masks : %d / 20\n',nnz(completed));

if all(completed)
    fprintf('\nMASK RESAMPLING COMPLETE.\n');
    fprintf('Subjects 1-20 now have labeled ROI masks on native PET grids.\n');
    fprintf('Nearest-neighbor interpolation was used.\n');
    fprintf('Native PET voxel values were not modified.\n');
else
    fprintf('\nMASK RESAMPLING INCOMPLETE.\n');
end

fprintf('============================================================\n\n');

end
