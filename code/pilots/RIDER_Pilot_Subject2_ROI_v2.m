function RIDER_Pilot_Subject2_ROI_v2()
% RIDER PILOT — Subject 2 ROI on already rigid-registered CT
%
% Correct project root:
%   I:\1.Rider Project
%
% Reference mask:
%   I:\1.Rider Project\Raw data\Subject 1\CT\Reference Roi.nii.gz
%
% Registered Subject 2 CT:
%   I:\1.Rider Project\Raw data\Subject 2\CT\
%   Subject_2_CT_Rigid_To_Subject1.nii.gz
%
% Output:
%   I:\1.Rider Project\Raw data\Subject 2\CT\
%   Subject_2_ReferenceMask_On_RigidCT.nii.gz
%
% The registered CT is already on the Subject 1 fixed grid.
% Therefore the reference mask is NOT transformed a second time.
% Geometry is verified first; labels are preserved exactly.

clc;
close all;

projectRoot = 'I:\1.Rider Project';
dataRoot = fullfile(projectRoot,'Raw data');

referenceCTPath = fullfile( ...
    dataRoot,'Subject 1','CT','Subject_1_CT.nii.gz');

referenceMaskPath = fullfile( ...
    dataRoot,'Subject 1','CT','Reference Roi.nii.gz');

registeredCTPath = fullfile( ...
    dataRoot,'Subject 2','CT', ...
    'Subject_2_CT_Rigid_To_Subject1.nii.gz');

outputBase = fullfile( ...
    dataRoot,'Subject 2','CT', ...
    'Subject_2_ReferenceMask_On_RigidCT.nii');

outputGz = [outputBase '.gz'];

fprintf('\n============================================================\n');
fprintf(' RIDER PILOT MASK PROPAGATION — SUBJECT 2 — V2\n');
fprintf('============================================================\n');
fprintf('Project root: %s\n\n',projectRoot);

assert(isfolder(projectRoot), ...
    'Project folder not found:\n%s',projectRoot);

assert(isfile(referenceCTPath), ...
    'Reference CT not found:\n%s',referenceCTPath);

assert(isfile(referenceMaskPath), ...
    'Reference mask not found:\n%s',referenceMaskPath);

assert(isfile(registeredCTPath), ...
    'Registered Subject 2 CT not found:\n%s',registeredCTPath);

referenceCTInfo   = niftiinfo(referenceCTPath);
referenceMaskInfo = niftiinfo(referenceMaskPath);
registeredCTInfo = niftiinfo(registeredCTPath);

referenceCT   = squeeze(niftiread(referenceCTInfo));
referenceMask = squeeze(niftiread(referenceMaskInfo));
registeredCT  = squeeze(niftiread(registeredCTInfo));

assert(ndims(referenceCT)==3,'Reference CT must be 3-D.');
assert(ndims(referenceMask)==3,'Reference mask must be 3-D.');
assert(ndims(registeredCT)==3,'Registered Subject 2 CT must be 3-D.');

fprintf('Reference CT matrix   : %s\n',mat2str(size(referenceCT)));
fprintf('Reference mask matrix : %s\n',mat2str(size(referenceMask)));
fprintf('Registered CT matrix  : %s\n\n',mat2str(size(registeredCT)));

assert(isequal(size(referenceMask),size(referenceCT)), ...
    'Reference mask matrix does not match Subject 1 CT.');

assert(isequal(size(referenceMask),size(registeredCT)), ...
    'Reference mask matrix does not match registered Subject 2 CT.');

maskSpacing = double(referenceMaskInfo.PixelDimensions(1:3));
refSpacing  = double(referenceCTInfo.PixelDimensions(1:3));
regSpacing  = double(registeredCTInfo.PixelDimensions(1:3));

spacingTol = 1e-6;

assert(max(abs(maskSpacing-refSpacing)) <= spacingTol, ...
    'Reference mask spacing does not match Subject 1 CT.');

assert(max(abs(maskSpacing-regSpacing)) <= spacingTol, ...
    'Reference mask spacing does not match registered Subject 2 CT.');

fprintf('Matrix check         : PASS\n');
fprintf('Voxel spacing check  : PASS\n');

if isempty(referenceMaskInfo.Transform) || ...
        isempty(referenceCTInfo.Transform) || ...
        isempty(registeredCTInfo.Transform)
    error('Required NIfTI affine information is unavailable.');
end

maskT = double(referenceMaskInfo.Transform.T);
refT  = double(referenceCTInfo.Transform.T);
regT  = double(registeredCTInfo.Transform.T);

affineTol = 1e-4;

assert(max(abs(maskT(:)-refT(:))) <= affineTol, ...
    'Reference mask affine does not match Subject 1 CT.');

assert(max(abs(maskT(:)-regT(:))) <= affineTol, ...
    ['Reference mask affine does not match the registered Subject 2 CT. ' ...
     'Stopped before writing output.']);

fprintf('NIfTI affine check   : PASS\n');

maskValues = double(referenceMask(:));

assert(all(isfinite(maskValues)), ...
    'Reference mask contains non-finite values.');

assert(all(abs(maskValues-round(maskValues)) < 1e-9), ...
    'Reference mask contains non-integer label values.');

referenceLabels = unique(maskValues)';

fprintf('Reference labels     : ');
fprintf('%g ',referenceLabels);
fprintf('\n');
fprintf('Nonzero mask voxels  : %d\n\n',nnz(referenceMask));

if isfile(outputGz)
    fprintf('Existing output found. Verifying it instead of overwriting...\n');
    savedMask = squeeze(niftiread(outputGz));

    assert(isequal(savedMask,referenceMask), ...
        'Existing pilot output differs from the reference labeled mask.');

    fprintf('Existing output is valid and label-identical.\n');
else
    propagatedMask = referenceMask;
    outInfo = referenceMaskInfo;

    niftiwrite( ...
        propagatedMask, ...
        outputBase, ...
        outInfo, ...
        'Compressed',true);

    assert(isfile(outputGz), ...
        'Pilot mask was not saved.');

    savedMask = squeeze(niftiread(outputGz));

    assert(isequal(savedMask,referenceMask), ...
        'Saved mask values changed unexpectedly.');
end

savedLabels = unique(double(savedMask(:)))';

assert(isequal(savedLabels,referenceLabels), ...
    'Saved mask labels do not match reference labels.');

fprintf('\n============================================================\n');
fprintf(' PILOT COMPLETE\n');
fprintf('============================================================\n');
fprintf('Subject 2 registered CT grid matches the reference-mask grid.\n');
fprintf('All labels preserved exactly.\n');
fprintf('No second rigid transform was applied.\n');
fprintf('No PET image was touched.\n');
fprintf('Saved mask:\n%s\n',outputGz);
fprintf('============================================================\n\n');

end
