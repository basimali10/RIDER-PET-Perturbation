function RIDER_Batch_Propagate_ROI_v2()
% RIDER_Batch_Propagate_ROI_v2
%
% Batch propagation of the labeled Subject 1 reference mask onto the
% already rigidly registered CTs for Subjects 2-20.
%
% Correct project root:
%   I:\1.Rider Project
%
% Reference mask:
%   I:\1.Rider Project\Raw data\Subject 1\CT\Reference Roi.nii.gz
%
% Registered CTs:
%   I:\1.Rider Project\Raw data\Subject N\CT\
%       Subject_N_CT_Rigid_To_Subject1.nii.gz
%
% Output mask for each subject:
%   I:\1.Rider Project\Raw data\Subject N\CT\
%       Subject_N_ReferenceMask_On_RigidCT.nii.gz
%
% IMPORTANT:
%   Registered CTs are already on the Subject 1 fixed/reference grid.
%   Therefore the reference mask is NOT transformed again.
%   Matrix size, voxel spacing, and NIfTI affine are verified first.
%   Integer labels are preserved exactly.
%   PET is not touched.

clc;
close all;

projectRoot = 'I:\1.Rider Project';
dataRoot = fullfile(projectRoot,'Raw data');

referenceCTPath = fullfile( ...
    dataRoot,'Subject 1','CT','Subject_1_CT.nii.gz');

referenceMaskPath = fullfile( ...
    dataRoot,'Subject 1','CT','Reference Roi.nii.gz');

fprintf('\n============================================================\n');
fprintf(' RIDER BATCH ROI PROPAGATION — V2\n');
fprintf('============================================================\n');
fprintf('Project root : %s\n',projectRoot);
fprintf('Subjects     : 2-20\n');
fprintf('Target       : already rigid-registered CT grid\n');
fprintf('PET          : untouched\n');
fprintf('============================================================\n\n');

assert(isfolder(projectRoot), ...
    'Project folder not found:\n%s',projectRoot);

assert(isfile(referenceCTPath), ...
    'Reference CT not found:\n%s',referenceCTPath);

assert(isfile(referenceMaskPath), ...
    'Reference mask not found:\n%s',referenceMaskPath);

%% Load reference CT and labeled mask
referenceCTInfo   = niftiinfo(referenceCTPath);
referenceMaskInfo = niftiinfo(referenceMaskPath);

referenceCT   = squeeze(niftiread(referenceCTInfo));
referenceMask = squeeze(niftiread(referenceMaskInfo));

assert(ndims(referenceCT)==3,'Reference CT must be 3-D.');
assert(ndims(referenceMask)==3,'Reference mask must be 3-D.');

assert(isequal(size(referenceCT),size(referenceMask)), ...
    'Reference CT and reference mask matrix sizes do not match.');

maskSpacing = double(referenceMaskInfo.PixelDimensions(1:3));
refSpacing  = double(referenceCTInfo.PixelDimensions(1:3));

spacingTol = 1e-6;
affineTol  = 1e-4;

assert(max(abs(maskSpacing-refSpacing)) <= spacingTol, ...
    'Reference mask voxel spacing does not match Subject 1 CT.');

if isempty(referenceMaskInfo.Transform) || isempty(referenceCTInfo.Transform)
    error('Reference NIfTI affine information is unavailable.');
end

maskT = double(referenceMaskInfo.Transform.T);
refT  = double(referenceCTInfo.Transform.T);

assert(max(abs(maskT(:)-refT(:))) <= affineTol, ...
    'Reference mask affine does not match Subject 1 CT.');

maskValues = double(referenceMask(:));

assert(all(isfinite(maskValues)), ...
    'Reference mask contains non-finite values.');

assert(all(abs(maskValues-round(maskValues)) < 1e-9), ...
    'Reference mask contains non-integer label values.');

referenceLabels = unique(maskValues)';

fprintf('Reference matrix  : %s\n',mat2str(size(referenceMask)));
fprintf('Reference spacing : %.6f x %.6f x %.6f mm\n',maskSpacing);
fprintf('Reference labels  : ');
fprintf('%g ',referenceLabels);
fprintf('\n\n');

%% Preflight: verify all 19 registered CTs exist before writing anything
registeredPaths = strings(19,1);

for subjectNumber = 2:20

    registeredPath = fullfile( ...
        dataRoot, ...
        sprintf('Subject %d',subjectNumber), ...
        'CT', ...
        sprintf('Subject_%d_CT_Rigid_To_Subject1.nii.gz',subjectNumber));

    assert(isfile(registeredPath), ...
        'Registered CT missing for Subject %d:\n%s', ...
        subjectNumber,registeredPath);

    registeredPaths(subjectNumber-1) = registeredPath;
end

fprintf('Preflight registered CT check: PASS (19/19 found)\n\n');

%% Batch
completed = false(19,1);

for subjectNumber = 2:20

    rowIndex = subjectNumber - 1;
    registeredPath = char(registeredPaths(rowIndex));

    subjectCTFolder = fullfile( ...
        dataRoot, ...
        sprintf('Subject %d',subjectNumber), ...
        'CT');

    outputBase = fullfile( ...
        subjectCTFolder, ...
        sprintf('Subject_%d_ReferenceMask_On_RigidCT.nii',subjectNumber));

    outputGz = [outputBase '.gz'];

    fprintf('============================================================\n');
    fprintf(' SUBJECT %02d / 20\n',subjectNumber);
    fprintf('============================================================\n');

    %% If mask already exists, verify it and skip
    if isfile(outputGz)

        existingInfo = niftiinfo(outputGz);
        existingMask = squeeze(niftiread(existingInfo));

        assert(isequal(size(existingMask),size(referenceMask)), ...
            'Existing Subject %d mask matrix is incorrect.',subjectNumber);

        assert(isequal(existingMask,referenceMask), ...
            ['Existing Subject %d mask differs from the reference ' ...
             'labeled mask. Batch stopped.'],subjectNumber);

        existingLabels = unique(double(existingMask(:)))';

        assert(isequal(existingLabels,referenceLabels), ...
            'Existing Subject %d mask labels differ from reference.', ...
            subjectNumber);

        fprintf('Existing mask verified -> SKIPPED\n');
        completed(rowIndex) = true;
        continue;
    end

    %% Verify registered CT grid
    registeredInfo = niftiinfo(registeredPath);
    registeredCT   = squeeze(niftiread(registeredInfo));

    assert(ndims(registeredCT)==3, ...
        'Registered Subject %d CT must be 3-D.',subjectNumber);

    assert(isequal(size(registeredCT),size(referenceMask)), ...
        'Registered Subject %d CT matrix differs from reference grid.', ...
        subjectNumber);

    regSpacing = double(registeredInfo.PixelDimensions(1:3));

    assert(max(abs(regSpacing-maskSpacing)) <= spacingTol, ...
        'Registered Subject %d CT spacing differs from reference mask.', ...
        subjectNumber);

    if isempty(registeredInfo.Transform)
        error('Registered Subject %d CT has no NIfTI affine.',subjectNumber);
    end

    regT = double(registeredInfo.Transform.T);

    assert(max(abs(regT(:)-maskT(:))) <= affineTol, ...
        ['Registered Subject %d CT affine differs from reference mask. ' ...
         'Stopped before saving this subject.'],subjectNumber);

    fprintf('Matrix check  : PASS\n');
    fprintf('Spacing check : PASS\n');
    fprintf('Affine check  : PASS\n');

    %% Propagation on registered grid
    % Registered CT is already in Subject 1 fixed space, so the exact
    % labeled reference mask is placed on the verified same grid.
    propagatedMask = referenceMask;

    outInfo = referenceMaskInfo;

    niftiwrite( ...
        propagatedMask, ...
        outputBase, ...
        outInfo, ...
        'Compressed',true);

    assert(isfile(outputGz), ...
        'Failed to save Subject %d propagated mask.',subjectNumber);

    %% Re-read and verify exact preservation
    savedInfo = niftiinfo(outputGz);
    savedMask = squeeze(niftiread(savedInfo));

    assert(isequal(savedMask,referenceMask), ...
        'Saved Subject %d mask values changed unexpectedly.',subjectNumber);

    savedLabels = unique(double(savedMask(:)))';

    assert(isequal(savedLabels,referenceLabels), ...
        'Saved Subject %d labels changed unexpectedly.',subjectNumber);

    completed(rowIndex) = true;

    fprintf('Labels preserved exactly.\n');
    fprintf('Saved mask:\n%s\n\n',outputGz);

    clear registeredInfo registeredCT regSpacing regT ...
          propagatedMask outInfo savedInfo savedMask savedLabels
end

%% Final verification
fprintf('============================================================\n');
fprintf(' FINAL BATCH STATUS\n');
fprintf('============================================================\n');
fprintf('Completed masks : %d / 19\n',nnz(completed));

if all(completed)
    fprintf('\nBATCH ROI PROPAGATION COMPLETE.\n');
    fprintf('Subjects 2-20 now have labeled masks on their registered CT grids.\n');
    fprintf('All integer labels were preserved exactly.\n');
    fprintf('No PET image was touched.\n');
else
    fprintf('\nBATCH INCOMPLETE.\n');
end

fprintf('============================================================\n\n');

end
