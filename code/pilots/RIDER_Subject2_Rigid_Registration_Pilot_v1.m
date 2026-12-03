function RIDER_Subject2_Rigid_Registration_Pilot_v1()
% RIDER_Subject2_Rigid_Registration_Pilot_v1
%
% SUBJECT 2 ONLY — IMPROVED RIGID REGISTRATION PILOT + QC
%
% User-requested operation:
%   - Re-register Subject 2 CT rigidly to Subject 1 CT.
%   - Translation + rotation ONLY.
%   - No scaling, no shearing, no deformable registration.
%   - Save the new registered CT and QC inside Subject 2 CT folder.
%   - Delete the older Subject_2_CT_Rigid_To_Subject1.nii.gz after the new
%     pilot registration and QC are successfully created.
%
% SAFETY DETAIL
% The old registered CT is not deleted until the new temporary registered
% CT and QC have completed successfully. At the end, the old registered CT
% is deleted and the new pilot CT takes the canonical filename:
%
%   Subject_2_CT_Rigid_To_Subject1.nii.gz
%
% The existing old transform in the project transform folder is NOT
% modified in this pilot. The new pilot transform is saved in Subject 2's
% CT folder as:
%
%   Subject_2_RigidTransform_To_Subject1_Pilot.mat
%
% REGISTRATION IMPLEMENTATION
% Same rigid model as before, but the monomodal optimizer is given more
% iterations and a 4-level image pyramid. CT intensities are otherwise
% unchanged; no filtering, clipping, normalization, or scaling is added.
%
% QC
%   - NCC
%   - Mutual information
%   - MSE
%   - Checkerboard
%   - Fusion
%   - Absolute difference maps
%
% No arbitrary pass/fail QC threshold is imposed.

clc;
close all;

%% ============================================================
% 1. Paths
% =============================================================
projectRoot = 'I:\1.Rider Project';

subject2CTFolder = fullfile( ...
    projectRoot,'Raw data','Subject 2','CT');

fixedPath = fullfile( ...
    projectRoot,'Raw data','Subject 1','CT','Subject_1_CT.nii.gz');

movingPath = fullfile( ...
    subject2CTFolder,'Subject_2_CT.nii.gz');

oldRegisteredPath = fullfile( ...
    subject2CTFolder,'Subject_2_CT_Rigid_To_Subject1.nii.gz');

temporaryRegisteredBase = fullfile( ...
    subject2CTFolder,'Subject_2_CT_Rigid_To_Subject1_PILOT_TEMP.nii');

temporaryRegisteredPath = [temporaryRegisteredBase '.gz'];

pilotTransformPath = fullfile( ...
    subject2CTFolder,'Subject_2_RigidTransform_To_Subject1_Pilot.mat');

metricsPath = fullfile( ...
    subject2CTFolder,'Subject_2_Rigid_Pilot_QC_Metrics.csv');

summaryPath = fullfile( ...
    subject2CTFolder,'Subject_2_Rigid_Pilot_QC_Summary.txt');

checkerPath = fullfile( ...
    subject2CTFolder,'Subject_2_Rigid_Pilot_Checkerboard.png');

fusionPath = fullfile( ...
    subject2CTFolder,'Subject_2_Rigid_Pilot_Fusion.png');

differencePath = fullfile( ...
    subject2CTFolder,'Subject_2_Rigid_Pilot_Difference.png');

fprintf('\n============================================================\n');
fprintf(' RIDER SUBJECT 2 — IMPROVED RIGID REGISTRATION PILOT\n');
fprintf('============================================================\n');
fprintf('Fixed CT       : Subject 1\n');
fprintf('Moving CT      : Subject 2\n');
fprintf('Transform      : rigid = translation + rotation ONLY\n');
fprintf('Scaling        : NO\n');
fprintf('Deformation    : NO\n');
fprintf('Optimizer      : monomodal, extended iterations\n');
fprintf('Pyramid levels : 4\n');
fprintf('QC             : NCC, MI, MSE + visual QC\n');
fprintf('Output folder  : %s\n',subject2CTFolder);
fprintf('============================================================\n\n');

assert(isfolder(subject2CTFolder), ...
    'Subject 2 CT folder not found:\n%s',subject2CTFolder);

assert(isfile(fixedPath), ...
    'Subject 1 fixed CT not found:\n%s',fixedPath);

assert(isfile(movingPath), ...
    'Subject 2 native CT not found:\n%s',movingPath);

%% Remove stale TEMP file only
if isfile(temporaryRegisteredPath)
    delete(temporaryRegisteredPath);
end

%% ============================================================
% 2. Load fixed and moving CT
% =============================================================
fixedInfo = niftiinfo(fixedPath);
movingInfo = niftiinfo(movingPath);

fixedCT = single(squeeze(niftiread(fixedInfo)));
movingCT = single(squeeze(niftiread(movingInfo)));

assert(ndims(fixedCT)==3 && ndims(movingCT)==3, ...
    'Both CT files must be 3-D.');

fixedSpacing = double(fixedInfo.PixelDimensions(1:3));
movingSpacing = double(movingInfo.PixelDimensions(1:3));

Rfixed = imref3d( ...
    size(fixedCT), ...
    fixedSpacing(2), ...
    fixedSpacing(1), ...
    fixedSpacing(3));

Rmoving = imref3d( ...
    size(movingCT), ...
    movingSpacing(2), ...
    movingSpacing(1), ...
    movingSpacing(3));

fprintf('FIXED CT\n');
fprintf('Matrix  : %s\n',mat2str(size(fixedCT)));
fprintf('Spacing : %.6f x %.6f x %.6f mm\n\n',fixedSpacing);

fprintf('MOVING CT\n');
fprintf('Matrix  : %s\n',mat2str(size(movingCT)));
fprintf('Spacing : %.6f x %.6f x %.6f mm\n\n',movingSpacing);

%% ============================================================
% 3. Pre-registration metrics
% Only possible directly if matrices are equal.
% =============================================================
Pre_NCC = NaN;
Pre_MI = NaN;
Pre_MSE = NaN;

if isequal(size(fixedCT),size(movingCT))
    [Pre_NCC,Pre_MSE] = calculateNCCandMSE( ...
        double(fixedCT),double(movingCT));

    Pre_MI = calculateMutualInformation( ...
        double(fixedCT),double(movingCT),64);

    fprintf('PRE-REGISTRATION METRICS\n');
    fprintf('NCC : %.8f\n',Pre_NCC);
    fprintf('MI  : %.8f bits\n',Pre_MI);
    fprintf('MSE : %.8f\n\n',Pre_MSE);
else
    fprintf(['Pre-registration voxel-wise metrics skipped because the ' ...
        'native CT matrices differ.\n\n']);
end

%% ============================================================
% 4. Improved rigid registration
% =============================================================
[optimizer,metric] = imregconfig('monomodal');

% More robust convergence than the earlier untuned default.
optimizer.MaximumIterations = 600;
optimizer.GradientMagnitudeTolerance = 1e-6;
optimizer.MinimumStepLength = 1e-6;
optimizer.MaximumStepLength = 0.0625;
optimizer.RelaxationFactor = 0.5;

fprintf('Starting improved rigid registration...\n');

tStart = tic;

tform = imregtform( ...
    movingCT, ...
    Rmoving, ...
    fixedCT, ...
    Rfixed, ...
    'rigid', ...
    optimizer, ...
    metric, ...
    'PyramidLevels',4);

elapsedSeconds = toc(tStart);

fprintf('Rigid registration completed in %.2f seconds.\n\n',elapsedSeconds);

fprintf('Pilot rigid transformation matrix:\n');
disp(tform.T);

%% ============================================================
% 5. Resample Subject 2 CT onto Subject 1 grid
% =============================================================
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
    'Pilot registered CT does not match Subject 1 matrix.');

%% ============================================================
% 6. Post-registration QC metrics
% =============================================================
[Post_NCC,Post_MSE] = calculateNCCandMSE( ...
    double(fixedCT),double(registeredCT));

Post_MI = calculateMutualInformation( ...
    double(fixedCT),double(registeredCT),64);

fprintf('POST-REGISTRATION QC\n');
fprintf('NCC : %.8f\n',Post_NCC);
fprintf('MI  : %.8f bits\n',Post_MI);
fprintf('MSE : %.8f\n\n',Post_MSE);

%% ============================================================
% 7. Save new registered CT TEMPORARILY
% =============================================================
outInfo = fixedInfo;
outInfo.Datatype = 'single';
outInfo.BitsPerPixel = 32;

if isfield(outInfo,'Description')
    outInfo.Description = ...
        'S2 rigid pilot to S1; tuned monomodal; rotation+translation';
end

niftiwrite( ...
    registeredCT, ...
    temporaryRegisteredBase, ...
    outInfo, ...
    'Compressed',true);

assert(isfile(temporaryRegisteredPath), ...
    'Temporary pilot registered CT was not saved.');

%% Save pilot transform
fixedReferencePath = fixedPath; %#ok<NASGU>
movingSourcePath = movingPath; %#ok<NASGU>
subjectNumber = 2; %#ok<NASGU>
registrationElapsedSeconds = elapsedSeconds; %#ok<NASGU>

save( ...
    pilotTransformPath, ...
    'tform', ...
    'fixedReferencePath', ...
    'movingSourcePath', ...
    'subjectNumber', ...
    'registrationElapsedSeconds');

assert(isfile(pilotTransformPath), ...
    'Pilot transform was not saved.');

%% ============================================================
% 8. QC visualizations — central orthogonal planes
% =============================================================
fixedSize = size(fixedCT);

rowCenter = round(fixedSize(1)/2);
colCenter = round(fixedSize(2)/2);
sliceCenter = round(fixedSize(3)/2);

fixedViews = {
    squeeze(fixedCT(:,:,sliceCenter)), ...
    squeeze(fixedCT(rowCenter,:,:))', ...
    squeeze(fixedCT(:,colCenter,:))'};

registeredViews = {
    squeeze(registeredCT(:,:,sliceCenter)), ...
    squeeze(registeredCT(rowCenter,:,:))', ...
    squeeze(registeredCT(:,colCenter,:))'};

viewNames = {'Axial','Coronal','Sagittal'};

%% Checkerboard
fig = figure( ...
    'Visible','off','Color','w','Position',[100 100 1500 500]);

tiledlayout(fig,1,3,'Padding','compact','TileSpacing','compact');

for i = 1:3
    nexttile;
    imshowpair(fixedViews{i},registeredViews{i},'checkerboard');
    title(sprintf('%s checkerboard',viewNames{i}));
end

sgtitle('Subject 2 improved rigid-registration pilot — checkerboard');
exportgraphics(fig,checkerPath,'Resolution',200);
close(fig);

%% Fusion
fig = figure( ...
    'Visible','off','Color','w','Position',[100 100 1500 500]);

tiledlayout(fig,1,3,'Padding','compact','TileSpacing','compact');

for i = 1:3
    nexttile;
    imshowpair( ...
        fixedViews{i},registeredViews{i}, ...
        'falsecolor','Scaling','joint');
    title(sprintf('%s fusion',viewNames{i}));
end

sgtitle('Subject 2 improved rigid-registration pilot — fusion');
exportgraphics(fig,fusionPath,'Resolution',200);
close(fig);

%% Absolute difference
fig = figure( ...
    'Visible','off','Color','w','Position',[100 100 1500 500]);

tiledlayout(fig,1,3,'Padding','compact','TileSpacing','compact');

for i = 1:3
    nexttile;
    imagesc(abs(double(fixedViews{i})-double(registeredViews{i})));
    axis image off;
    colorbar;
    title(sprintf('%s absolute difference',viewNames{i}));
end

sgtitle('Subject 2 improved rigid-registration pilot — difference');
exportgraphics(fig,differencePath,'Resolution',200);
close(fig);

assert(isfile(checkerPath) && isfile(fusionPath) && isfile(differencePath), ...
    'One or more QC images failed to save.');

%% ============================================================
% 9. Save QC metrics
% =============================================================
Metric = ["NCC";"MutualInformation_bits";"MSE"];
BeforeRegistration = [Pre_NCC;Pre_MI;Pre_MSE];
AfterRegistration = [Post_NCC;Post_MI;Post_MSE];

Metrics = table( ...
    Metric,BeforeRegistration,AfterRegistration);

writetable(Metrics,metricsPath);

%% Summary text
fid = fopen(summaryPath,'w');
assert(fid~=-1,'Could not create QC summary.');

fprintf(fid,'RIDER SUBJECT 2 — IMPROVED RIGID REGISTRATION PILOT\n');
fprintf(fid,'====================================================\n\n');
fprintf(fid,'Transform: rigid only (translation + rotation)\n');
fprintf(fid,'Scaling: no\n');
fprintf(fid,'Deformable registration: no\n');
fprintf(fid,'Pyramid levels: 4\n');
fprintf(fid,'Maximum optimizer iterations: 600\n');
fprintf(fid,'Registration elapsed seconds: %.3f\n\n',elapsedSeconds);

fprintf(fid,'PRE-REGISTRATION\n');
fprintf(fid,'NCC: %.10f\n',Pre_NCC);
fprintf(fid,'MI: %.10f bits\n',Pre_MI);
fprintf(fid,'MSE: %.10f\n\n',Pre_MSE);

fprintf(fid,'POST-REGISTRATION\n');
fprintf(fid,'NCC: %.10f\n',Post_NCC);
fprintf(fid,'MI: %.10f bits\n',Post_MI);
fprintf(fid,'MSE: %.10f\n\n',Post_MSE);

fprintf(fid,'Rigid transformation matrix:\n');
for r = 1:4
    fprintf(fid,'%.12f %.12f %.12f %.12f\n',tform.T(r,:));
end

fprintf(fid,'\nNo arbitrary QC pass/fail threshold was imposed.\n');
fprintf(fid,'Old registered CT is deleted only after all pilot outputs exist.\n');

fclose(fid);

assert(isfile(metricsPath) && isfile(summaryPath), ...
    'QC metric outputs failed to save.');

%% ============================================================
% 10. Final replacement requested by user
% =============================================================
% At this point:
%   - new pilot registered CT exists
%   - new pilot transform exists
%   - QC metrics exist
%   - QC images exist
%
% Now delete old rigid-registered CT and replace it with pilot result.

if isfile(oldRegisteredPath)
    fprintf('Deleting older rigid-registered CT:\n%s\n',oldRegisteredPath);
    delete(oldRegisteredPath);
end

assert(~isfile(oldRegisteredPath), ...
    'Could not delete older registered CT.');

movefile(temporaryRegisteredPath,oldRegisteredPath);

assert(isfile(oldRegisteredPath), ...
    'New pilot registered CT could not be promoted to canonical filename.');

%% Re-read final saved CT
finalInfo = niftiinfo(oldRegisteredPath);
finalCT = single(squeeze(niftiread(finalInfo)));

assert(isequal(size(finalCT),size(fixedCT)), ...
    'Final saved pilot CT has incorrect matrix.');

[Final_NCC,Final_MSE] = calculateNCCandMSE( ...
    double(fixedCT),double(finalCT));

Final_MI = calculateMutualInformation( ...
    double(fixedCT),double(finalCT),64);

assert(abs(Final_NCC-Post_NCC)<1e-8 || ...
       (isnan(Final_NCC) && isnan(Post_NCC)), ...
    'Final saved CT NCC differs from pilot result.');

%% ============================================================
% 11. Final console output
% =============================================================
fprintf('\n============================================================\n');
fprintf(' SUBJECT 2 PILOT COMPLETE\n');
fprintf('============================================================\n');
fprintf('Old registered CT deleted : YES\n');
fprintf('New registered CT saved   :\n%s\n\n',oldRegisteredPath);

fprintf('New pilot transform saved :\n%s\n\n',pilotTransformPath);

fprintf('FINAL QC\n');
fprintf('NCC : %.8f\n',Final_NCC);
fprintf('MI  : %.8f bits\n',Final_MI);
fprintf('MSE : %.8f\n\n',Final_MSE);

fprintf('QC metrics:\n%s\n',metricsPath);
fprintf('QC summary:\n%s\n',summaryPath);
fprintf('Checkerboard:\n%s\n',checkerPath);
fprintf('Fusion:\n%s\n',fusionPath);
fprintf('Difference:\n%s\n',differencePath);

fprintf('\nExisting project transform folder was NOT modified.\n');
fprintf('No PET image or ROI mask was modified.\n');
fprintf('============================================================\n\n');

end


%% ============================================================
% NCC + MSE helper
% =============================================================
function [NCC,MSE] = calculateNCCandMSE(A,B)

valid = isfinite(A) & isfinite(B);

a = A(valid);
b = B(valid);

assert(~isempty(a),'No finite overlap for QC.');

aCentered = a-mean(a);
bCentered = b-mean(b);

denominator = sqrt(sum(aCentered.^2)*sum(bCentered.^2));

if denominator==0
    NCC = NaN;
else
    NCC = sum(aCentered.*bCentered)/denominator;
end

difference = a-b;
MSE = mean(difference.^2);

end


%% ============================================================
% Mutual information helper
% =============================================================
function MI = calculateMutualInformation(A,B,nBins)

valid = isfinite(A) & isfinite(B);

A = A(valid);
B = B(valid);

if isempty(A) || isempty(B)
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

        if pAB>0 && probabilityA(i)>0 && probabilityB(j)>0
            MI = MI + pAB*log2( ...
                pAB/(probabilityA(i)*probabilityB(j)));
        end
    end
end

end
