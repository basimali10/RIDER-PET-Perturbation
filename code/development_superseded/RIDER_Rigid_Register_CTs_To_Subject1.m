function RIDER_Rigid_Register_CTs_To_Subject1()
% RIDER_Rigid_Register_CTs_To_Subject1
%
% RIDER Phantom PET/CT
% Rigidly register Subjects 2-20 CT volumes to the fixed Subject 1 CT.
%
% METHODOLOGY LOCK:
%   Fixed/reference CT:
%       I:\Rider Project\Raw data\Subject 1\CT\Subject_1_CT.nii.gz
%
%   Moving CTs:
%       Subjects 2-20
%
%   Allowed transform:
%       Translation + rotation ONLY
%
%   Not allowed:
%       Scaling
%       Shearing
%       Deformable registration
%
%   ROI masks:
%       NOT registered or propagated in this script.
%
% IMPORTANT IMPLEMENTATION DETAIL:
%   The manuscript specifies the rigid transformation model, but does not
%   prescribe a MATLAB optimizer/registration metric. Because this is
%   CT-to-CT registration, MATLAB's standard monomodal configuration is
%   used without custom tuning. This does not change the methodology's
%   rigid-only constraint.
%
%   CT resampling uses linear interpolation. The original CT files remain
%   untouched.
%
%   Each estimated rigid transform is saved so that the exact same
%   transform can later be applied to the reference ROI mask using
%   nearest-neighbor interpolation, as required by the methodology.
%
% OUTPUT:
%   I:\Rider Project\output\Rigid_CT_Registration\
%       Registered_CTs\
%       Transforms\
%
% RESUMABLE:
%   A subject is skipped only if BOTH its registered CT and transform file
%   already exist. Otherwise that subject is recomputed.

clc;
close all;

%% ============================================================
% 1. Locked project paths
% =============================================================
projectRoot = 'I:\Rider Project';

dataRoot = fullfile(projectRoot, 'Raw data');

fixedPath = fullfile( ...
    dataRoot, ...
    'Subject 1', ...
    'CT', ...
    'Subject_1_CT.nii.gz');

outputRoot = fullfile( ...
    projectRoot, ...
    'output', ...
    'Rigid_CT_Registration');

registeredRoot = fullfile(outputRoot, 'Registered_CTs');
transformRoot  = fullfile(outputRoot, 'Transforms');

if ~isfolder(outputRoot)
    mkdir(outputRoot);
end

if ~isfolder(registeredRoot)
    mkdir(registeredRoot);
end

if ~isfolder(transformRoot)
    mkdir(transformRoot);
end

fprintf('\n============================================================\n');
fprintf(' RIDER RIGID CT REGISTRATION\n');
fprintf('============================================================\n');
fprintf('Fixed/reference : Subject 1 CT\n');
fprintf('Moving subjects : Subjects 2-20\n');
fprintf('Transform       : rigid only\n');
fprintf('Allowed         : translation + rotation\n');
fprintf('Scaling         : NOT allowed\n');
fprintf('Deformation     : NOT allowed\n');
fprintf('ROI propagation : NOT performed\n');
fprintf('============================================================\n\n');

%% ============================================================
% 2. Preflight verification
% =============================================================
assert(isfile(fixedPath), ...
    'Reference CT not found:\n%s', fixedPath);

movingPaths = strings(19,1);

for subjectNumber = 2:20

    movingPath = fullfile( ...
        dataRoot, ...
        sprintf('Subject %d',subjectNumber), ...
        'CT', ...
        sprintf('Subject_%d_CT.nii.gz',subjectNumber));

    assert(isfile(movingPath), ...
        'Moving CT not found for Subject %d:\n%s', ...
        subjectNumber, movingPath);

    movingPaths(subjectNumber-1) = movingPath;
end

fprintf('Preflight check: PASS\n');
fprintf('Reference CT found.\n');
fprintf('19/19 moving CT files found.\n\n');

%% ============================================================
% 3. Load fixed/reference Subject 1 CT
% =============================================================
fixedInfo = niftiinfo(fixedPath);
fixedCT = single(squeeze(niftiread(fixedInfo)));

assert(ndims(fixedCT) == 3, ...
    'Reference CT must be a 3-D volume.');

fixedSpacing = double(fixedInfo.PixelDimensions(1:3));

% imref3d uses:
% X = columns = array dimension 2
% Y = rows    = array dimension 1
% Z = slices  = array dimension 3
Rfixed = imref3d( ...
    size(fixedCT), ...
    fixedSpacing(2), ...
    fixedSpacing(1), ...
    fixedSpacing(3));

fprintf('REFERENCE CT\n');
fprintf('------------\n');
fprintf('Path    : %s\n', fixedPath);
fprintf('Matrix  : %d x %d x %d\n', ...
    size(fixedCT,1), size(fixedCT,2), size(fixedCT,3));
fprintf('Spacing : %.6f x %.6f x %.6f mm\n\n', ...
    fixedSpacing(1), fixedSpacing(2), fixedSpacing(3));

%% ============================================================
% 4. Registration configuration
%
% Methodology fixes the transformation class as rigid.
% It does not prescribe optimizer/metric settings.
%
% CT-to-CT = monomodal configuration.
% No custom tuning is added here.
% =============================================================
[optimizer, metric] = imregconfig('monomodal');

fprintf('MATLAB registration implementation\n');
fprintf('----------------------------------\n');
fprintf('Configuration : monomodal CT-to-CT\n');
fprintf('Transform     : rigid\n');
fprintf('Custom tuning : none\n');
fprintf('Interpolation : linear for registered CT image\n\n');

%% ============================================================
% 5. Register Subjects 2-20
% =============================================================
for subjectNumber = 2:20

    movingPath = char(movingPaths(subjectNumber-1));

    registeredPath = fullfile( ...
        registeredRoot, ...
        sprintf('Subject_%02d_CT_Rigid_To_Subject1.nii',subjectNumber));

    registeredGzPath = [registeredPath '.gz'];

    transformPath = fullfile( ...
        transformRoot, ...
        sprintf('Subject_%02d_RigidTransform_To_Subject1.mat',subjectNumber));

    fprintf('============================================================\n');
    fprintf(' SUBJECT %02d / 20\n',subjectNumber);
    fprintf('============================================================\n');

    % --------------------------------------------------------
    % Resume safely only if BOTH outputs exist
    % ---------------------------------------------------------
    if isfile(registeredGzPath) && isfile(transformPath)
        fprintf('Already complete -> SKIPPED\n');
        fprintf('Registered CT : %s\n',registeredGzPath);
        fprintf('Transform     : %s\n\n',transformPath);
        continue;
    end

    % Remove a lone partial output from an interrupted run.
    if isfile(registeredGzPath) && ~isfile(transformPath)
        delete(registeredGzPath);
    end

    if isfile(transformPath) && ~isfile(registeredGzPath)
        delete(transformPath);
    end

    %% --------------------------------------------------------
    % Load moving CT
    % ---------------------------------------------------------
    movingInfo = niftiinfo(movingPath);
    movingCT = single(squeeze(niftiread(movingInfo)));

    assert(ndims(movingCT) == 3, ...
        'Subject %d CT must be a 3-D volume.',subjectNumber);

    movingSpacing = double(movingInfo.PixelDimensions(1:3));

    Rmoving = imref3d( ...
        size(movingCT), ...
        movingSpacing(2), ...
        movingSpacing(1), ...
        movingSpacing(3));

    fprintf('Moving path    : %s\n',movingPath);
    fprintf('Moving matrix  : %d x %d x %d\n', ...
        size(movingCT,1),size(movingCT,2),size(movingCT,3));
    fprintf('Moving spacing : %.6f x %.6f x %.6f mm\n', ...
        movingSpacing(1),movingSpacing(2),movingSpacing(3));

    %% --------------------------------------------------------
    % Estimate rigid transform
    %
    % STRICT constraint:
    %   'rigid' = translation + rotation only.
    %   No scaling or deformable model is requested or permitted.
    % ---------------------------------------------------------
    fprintf('Starting rigid registration...\n');

    tform = imregtform( ...
        movingCT, ...
        Rmoving, ...
        fixedCT, ...
        Rfixed, ...
        'rigid', ...
        optimizer, ...
        metric);

    fprintf('Rigid registration completed.\n');

    %% --------------------------------------------------------
    % Resample ORIGINAL moving CT onto fixed/reference grid
    % ---------------------------------------------------------
    fillValue = min(movingCT(:));

    registeredCT = imwarp( ...
        movingCT, ...
        Rmoving, ...
        tform, ...
        'OutputView',Rfixed, ...
        'InterpolationMethod','linear', ...
        'FillValues',fillValue);

    registeredCT = single(registeredCT);

    assert(isequal(size(registeredCT),size(fixedCT)), ...
        ['Registered Subject %d CT does not match the ' ...
         'Subject 1 reference matrix.'], ...
        subjectNumber);

    %% --------------------------------------------------------
    % Save registered CT on Subject 1 reference grid
    % ---------------------------------------------------------
    outInfo = fixedInfo;

    if isfield(outInfo,'Datatype')
        outInfo.Datatype = 'single';
    end

    if isfield(outInfo,'BitsPerPixel')
        outInfo.BitsPerPixel = 32;
    end

    if isfield(outInfo,'Description')
        outInfo.Description = sprintf( ...
            ['RIDER Subject %d CT rigidly registered to Subject 1; ' ...
             'translation+rotation only'], ...
            subjectNumber);
    end

    niftiwrite( ...
        registeredCT, ...
        registeredPath, ...
        outInfo, ...
        'Compressed',true);

    assert(isfile(registeredGzPath), ...
        'Registered CT was not saved for Subject %d.',subjectNumber);

    %% --------------------------------------------------------
    % Save exact rigid transform for later ROI propagation.
    %
    % IMPORTANT:
    % The reference ROI is NOT loaded or transformed here.
    % ---------------------------------------------------------
    fixedReferencePath = fixedPath; %#ok<NASGU>
    movingSourcePath = movingPath; %#ok<NASGU>

    save( ...
        transformPath, ...
        'tform', ...
        'fixedReferencePath', ...
        'movingSourcePath', ...
        'subjectNumber');

    assert(isfile(transformPath), ...
        'Rigid transform was not saved for Subject %d.',subjectNumber);

    %% --------------------------------------------------------
    % Console confirmation
    % ---------------------------------------------------------
    fprintf('Saved registered CT:\n%s\n',registeredGzPath);
    fprintf('Saved rigid transform:\n%s\n',transformPath);

    fprintf('Rigid transformation matrix:\n');
    disp(tform.T);

    fprintf('Subject %02d complete.\n\n',subjectNumber);

    clear movingInfo movingCT movingSpacing Rmoving ...
          tform registeredCT outInfo fillValue
end

%% ============================================================
% 6. Final verification
% =============================================================
registeredComplete = false(19,1);
transformComplete  = false(19,1);

for subjectNumber = 2:20

    registeredGzPath = fullfile( ...
        registeredRoot, ...
        sprintf('Subject_%02d_CT_Rigid_To_Subject1.nii.gz',subjectNumber));

    transformPath = fullfile( ...
        transformRoot, ...
        sprintf('Subject_%02d_RigidTransform_To_Subject1.mat',subjectNumber));

    registeredComplete(subjectNumber-1) = isfile(registeredGzPath);
    transformComplete(subjectNumber-1)  = isfile(transformPath);
end

fprintf('============================================================\n');
fprintf(' FINAL REGISTRATION STATUS\n');
fprintf('============================================================\n');
fprintf('Registered CT files : %d / 19\n',nnz(registeredComplete));
fprintf('Rigid transforms    : %d / 19\n',nnz(transformComplete));

if all(registeredComplete) && all(transformComplete)

    fprintf('\nRIGID CT REGISTRATION COMPLETE.\n');
    fprintf('Subjects 2-20 are registered to fixed Subject 1 CT.\n');
    fprintf('No ROI mask was registered or propagated.\n');
    fprintf('No PET image was touched.\n');

else

    fprintf('\nREGISTRATION INCOMPLETE.\n');
    fprintf('Run this function again to resume missing subjects.\n');

end

fprintf('============================================================\n\n');

end
