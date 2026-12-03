function RIDER_Batch_Resample_RigidCTs_To_NativePET_v1()
clc;
close all;

projectRoot = 'I:\1.Rider Project';
dataRoot = fullfile(projectRoot,'Raw data');
transformRoot = fullfile(projectRoot,'output','Rigid_CT_Registration','Transforms');

fprintf('\n============================================================\n');
fprintf(' RIDER STEP 1 — RIGID-REGISTERED CT -> NATIVE PET GRID\n');
fprintf('============================================================\n');
fprintf('Project root : %s\n',projectRoot);
fprintf('Subjects     : 2-20\n');
fprintf('CT sampling  : linear interpolation\n');
fprintf('PET images   : unchanged\n');
fprintf('============================================================\n\n');

assert(isfolder(projectRoot),'Project folder not found:\n%s',projectRoot);
assert(isfolder(transformRoot),'Transform folder not found:\n%s',transformRoot);

fixedCTPath = fullfile(dataRoot,'Subject 1','CT','Subject_1_CT.nii.gz');
assert(isfile(fixedCTPath),'Reference CT not found:\n%s',fixedCTPath);

fixedInfo = niftiinfo(fixedCTPath);
fixedCT = squeeze(niftiread(fixedInfo));
assert(ndims(fixedCT)==3,'Reference CT must be 3-D.');

fixedSpacing = double(fixedInfo.PixelDimensions(1:3));
Rfixed = imref3d(size(fixedCT),fixedSpacing(2),fixedSpacing(1),fixedSpacing(3));

completed = false(19,1);

for subjectNumber = 2:20
    nativeCTPath = fullfile(dataRoot,sprintf('Subject %d',subjectNumber), ...
        'CT',sprintf('Subject_%d_CT.nii.gz',subjectNumber));
    registeredCTPath = fullfile(dataRoot,sprintf('Subject %d',subjectNumber), ...
        'CT',sprintf('Subject_%d_CT_Rigid_To_Subject1.nii.gz',subjectNumber));
    petPath = fullfile(dataRoot,sprintf('Subject %d',subjectNumber), ...
        'PET',sprintf('Subject_%d_PET.nii.gz',subjectNumber));
    transformPath = fullfile(transformRoot, ...
        sprintf('Subject_%02d_RigidTransform_To_Subject1.mat',subjectNumber));

    assert(isfile(nativeCTPath),'Native CT missing for Subject %d:\n%s',subjectNumber,nativeCTPath);
    assert(isfile(registeredCTPath),'Registered CT missing for Subject %d:\n%s',subjectNumber,registeredCTPath);
    assert(isfile(petPath),'PET missing for Subject %d:\n%s',subjectNumber,petPath);
    assert(isfile(transformPath),'Rigid transform missing for Subject %d:\n%s',subjectNumber,transformPath);
end

fprintf('Preflight check: PASS\n\n');

for subjectNumber = 2:20
    rowIndex = subjectNumber - 1;

    subjectCTFolder = fullfile(dataRoot,sprintf('Subject %d',subjectNumber),'CT');
    subjectPETFolder = fullfile(dataRoot,sprintf('Subject %d',subjectNumber),'PET');

    nativeCTPath = fullfile(subjectCTFolder,sprintf('Subject_%d_CT.nii.gz',subjectNumber));
    registeredCTPath = fullfile(subjectCTFolder,sprintf('Subject_%d_CT_Rigid_To_Subject1.nii.gz',subjectNumber));
    petPath = fullfile(subjectPETFolder,sprintf('Subject_%d_PET.nii.gz',subjectNumber));
    transformPath = fullfile(transformRoot,sprintf('Subject_%02d_RigidTransform_To_Subject1.mat',subjectNumber));

    outputBase = fullfile(subjectPETFolder,sprintf('Subject_%d_CT_Rigid_Resampled_To_PET.nii',subjectNumber));
    outputGz = [outputBase '.gz'];

    fprintf('============================================================\n');
    fprintf(' SUBJECT %02d / 20\n',subjectNumber);
    fprintf('============================================================\n');

    petInfo = niftiinfo(petPath);

    if isfile(outputGz)
        existingInfo = niftiinfo(outputGz);
        assert(isequal(existingInfo.ImageSize,petInfo.ImageSize), ...
            'Existing Subject %d CT-on-PET output has wrong matrix.',subjectNumber);
        fprintf('Existing CT-on-PET file verified -> SKIPPED\n\n');
        completed(rowIndex) = true;
        continue;
    end

    nativeCTInfo = niftiinfo(nativeCTPath);
    registeredInfo = niftiinfo(registeredCTPath);

    nativeCT = squeeze(niftiread(nativeCTInfo));
    registeredCT = single(squeeze(niftiread(registeredInfo)));
    pet = squeeze(niftiread(petInfo));

    assert(ndims(nativeCT)==3,'Subject %d native CT must be 3-D.',subjectNumber);
    assert(ndims(registeredCT)==3,'Subject %d registered CT must be 3-D.',subjectNumber);
    assert(ndims(pet)==3,'Subject %d PET must be 3-D.',subjectNumber);
    assert(isequal(size(registeredCT),size(fixedCT)), ...
        'Subject %d registered CT does not match Subject 1 fixed matrix.',subjectNumber);

    S = load(transformPath,'tform');
    assert(isfield(S,'tform'),'tform not found in %s',transformPath);
    tform = S.tform;

    movingSpacing = double(nativeCTInfo.PixelDimensions(1:3));
    Rmoving = imref3d(size(nativeCT),movingSpacing(2),movingSpacing(1),movingSpacing(3));

    petSize = size(pet);
    [petRow,petCol,petSlice] = ndgrid(1:petSize(1),1:petSize(2),1:petSize(3));

    [worldX,worldY,worldZ] = transformPointsForward( ...
        petInfo.Transform,double(petCol(:)),double(petRow(:)),double(petSlice(:)));

    [nativeX,nativeY,nativeZ] = transformPointsInverse( ...
        nativeCTInfo.Transform,worldX,worldY,worldZ);

    [movingWorldX,movingWorldY,movingWorldZ] = intrinsicToWorld( ...
        Rmoving,nativeX,nativeY,nativeZ);

    [fixedWorldX,fixedWorldY,fixedWorldZ] = transformPointsForward( ...
        tform,movingWorldX,movingWorldY,movingWorldZ);

    [fixedX,fixedY,fixedZ] = worldToIntrinsic( ...
        Rfixed,fixedWorldX,fixedWorldY,fixedWorldZ);

    fillValue = double(min(registeredCT(:)));

    sampled = interpn(double(registeredCT),fixedY,fixedX,fixedZ,'linear',fillValue);
    ctOnPET = reshape(single(sampled),petSize);

    outInfo = petInfo;
    outInfo.Datatype = 'single';
    outInfo.BitsPerPixel = 32;

    if isfield(outInfo,'Description')
        outInfo.Description = sprintf( ...
            'Subject %d rigid-registered CT resampled to native PET grid',subjectNumber);
    end

    niftiwrite(ctOnPET,outputBase,outInfo,'Compressed',true);
    assert(isfile(outputGz),'Subject %d CT-on-PET output was not saved.',subjectNumber);

    savedInfo = niftiinfo(outputGz);

    assert(isequal(savedInfo.ImageSize,petInfo.ImageSize), ...
        'Saved Subject %d CT-on-PET matrix differs from PET.',subjectNumber);

    assert(max(abs(double(savedInfo.PixelDimensions(1:3)) - ...
        double(petInfo.PixelDimensions(1:3)))) < 1e-6, ...
        'Saved Subject %d CT-on-PET spacing differs from PET.',subjectNumber);

    if ~isempty(savedInfo.Transform) && ~isempty(petInfo.Transform)
        assert(max(abs(double(savedInfo.Transform.T(:)) - ...
            double(petInfo.Transform.T(:)))) < 1e-4, ...
            'Saved Subject %d CT-on-PET affine differs from PET.',subjectNumber);
    end

    completed(rowIndex) = true;

    fprintf('PET matrix : %s\n',mat2str(petSize));
    fprintf('Grid check : PASS\n');
    fprintf('Saved:\n%s\n\n',outputGz);
end

fprintf('============================================================\n');
fprintf(' FINAL CT -> PET STATUS\n');
fprintf('============================================================\n');
fprintf('Completed CT-on-PET files : %d / 19\n',nnz(completed));

if all(completed)
    fprintf('\nSTEP 1 COMPLETE.\n');
    fprintf('Subjects 2-20 rigid-registered CTs are on native PET grids.\n');
    fprintf('Native PET voxel values were not modified.\n');
else
    fprintf('\nSTEP 1 INCOMPLETE.\n');
end

fprintf('============================================================\n\n');
end
