function RIDER_Subject3_Fast_InternalSphere_Rigid_Pilot_v1()
% RIDER_Subject2_Fast_InternalSphere_Rigid_Pilot_v1
%
% PURPOSE
% -------
% Fast corrected rigid-registration PILOT for Subject 3.
%
% The original whole-volume rigid transform is retained as the global
% alignment. We then measure the residual location of the SIX internal
% CT sphere structures and apply ONE robust rigid translation correction
% (median X/Y/Z residual across all six spheres).
%
% This directly targets the axial/internal-sphere problem found by the
% new QC, while keeping the final transform rigid:
%       original rotation + translation
%       + one additional translation refinement
%       = rigid transform only
%
% SPEED
% -----
% This script DOES NOT run the slow 600-iteration imregtform optimizer.
% It reuses the existing Subject 3 rigid transform and performs a small
% local sphere search. This should be much faster than the prior pilot.
%
% IMPORTANT
% ---------
% - Subject 3 only.
% - No scaling.
% - No deformable registration.
% - No ROI propagation.
% - No PET processing.
% - Existing registered CT and existing transform are NOT overwritten.
% - A new candidate CT/transform and QC files are saved in Subject 3\CT.
%
% INTERNAL-SPHERE LOCALIZATION
% ----------------------------
% For each sphere label 1-6:
%   1) reference mask only LOCATES the sphere on Subject 1 CT;
%   2) coarse Z search uses direct gradient NCC at expected X/Y;
%   3) one local full-overlap normxcorr2 search refines X/Y;
%   4) residual X/Y/Z shift is reported in mm.
%
% Search windows are NOT pass/fail thresholds.
%
% OUTPUTS
% -------
% I:\1.Rider Project\Raw data\Subject 3\CT\
%   Subject_3_CT_Rigid_InternalSpherePilot_v1.nii.gz
%   Subject_3_RigidTransform_InternalSpherePilot_v1.mat
%   Subject_3_InternalSpherePilot_InternalQC.csv
%   Subject_3_InternalSpherePilot_GlobalQC.csv
%   Subject_3_InternalSpherePilot_Summary.txt
%   Subject_3_InternalSpherePilot_Checkerboard.png
%   Subject_3_InternalSpherePilot_Fusion.png
%   Subject_3_InternalSpherePilot_Difference.png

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

movingPath = fullfile( ...
    dataRoot,'Subject 3','CT','Subject_3_CT.nii.gz');

subject2CTFolder = fullfile( ...
    dataRoot,'Subject 3','CT');

% Prefer the most recent Subject-3 pilot transform if present.
latestPilotTransformPath = fullfile( ...
    subject2CTFolder,'Subject_3_RigidTransform_To_Subject1_Pilot.mat');

originalTransformPath = fullfile( ...
    projectRoot,'output','Rigid_CT_Registration','Transforms', ...
    'Subject_03_RigidTransform_To_Subject1.mat');

candidateBase = fullfile( ...
    subject2CTFolder,'Subject_3_CT_Rigid_InternalSpherePilot_v1');

candidatePath = [candidateBase '.nii.gz'];

candidateTransformPath = fullfile( ...
    subject2CTFolder,'Subject_3_RigidTransform_InternalSpherePilot_v1.mat');

internalQCPath = fullfile( ...
    subject2CTFolder,'Subject_3_InternalSpherePilot_InternalQC.csv');

globalQCPath = fullfile( ...
    subject2CTFolder,'Subject_3_InternalSpherePilot_GlobalQC.csv');

summaryPath = fullfile( ...
    subject2CTFolder,'Subject_3_InternalSpherePilot_Summary.txt');

checkerPath = fullfile( ...
    subject2CTFolder,'Subject_3_InternalSpherePilot_Checkerboard.png');

fusionPath = fullfile( ...
    subject2CTFolder,'Subject_3_InternalSpherePilot_Fusion.png');

differencePath = fullfile( ...
    subject2CTFolder,'Subject_3_InternalSpherePilot_Difference.png');

assert(isfile(fixedPath),'Fixed Subject 1 CT not found.');
assert(isfile(movingPath),'Native Subject 3 CT not found.');

if isfile(latestPilotTransformPath)
    baselineTransformPath = latestPilotTransformPath;
    baselineTransformSource = ...
        'latest Subject-3 pilot transform';
elseif isfile(originalTransformPath)
    baselineTransformPath = originalTransformPath;
    baselineTransformSource = ...
        'original project rigid transform';
else
    error('No usable existing Subject 3 rigid transform was found.');
end

fprintf('\n============================================================\n');
fprintf(' SUBJECT 3 FAST INTERNAL-SPHERE RIGID PILOT\n');
fprintf('============================================================\n');
fprintf('Fixed CT              : Subject 1\n');
fprintf('Moving CT             : Subject 3 native CT\n');
fprintf('Baseline transform    : %s\n',baselineTransformSource);
fprintf('Sphere labels         : 1-6\n');
fprintf('Refinement            : median residual translation\n');
fprintf('Scaling               : NO\n');
fprintf('Deformable            : NO\n');
fprintf('ROI propagation       : NO\n');
fprintf('Existing CT overwrite : NO\n');
fprintf('Slow imregtform rerun : NO\n');
fprintf('============================================================\n\n');

%% ============================================================
% 2. Load CTs
% =============================================================
fixedInfo = niftiinfo(fixedPath);
movingInfo = niftiinfo(movingPath);

fixedCT = double(squeeze(niftiread(fixedInfo)));
movingCT = double(squeeze(niftiread(movingInfo)));

assert(ndims(fixedCT)==3 && ndims(movingCT)==3, ...
    'CT inputs must be 3-D.');

fixedSpacing = double(fixedInfo.PixelDimensions(1:3));
movingSpacing = double(movingInfo.PixelDimensions(1:3));

% Recreate the exact registration reference model used previously.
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

%% ============================================================
% 3. Load the baseline rigid transform
% =============================================================
baselineData = load(baselineTransformPath);

assert(isfield(baselineData,'tform'), ...
    'Selected transform MAT file does not contain variable tform.');

baselineTform = baselineData.tform;

assert(isprop(baselineTform,'T'), ...
    'Loaded transform does not expose a T transformation matrix.');

baselineMatrix = baselineTform.T;

fprintf('Baseline rigid matrix:\n');
disp(baselineMatrix);

%% ============================================================
% 4. Reconstruct baseline registered CT
% =============================================================
fillValue = min(movingCT(:));

baselineRegistered = imwarp( ...
    movingCT, ...
    Rmoving, ...
    baselineTform, ...
    'OutputView',Rfixed, ...
    'InterpolationMethod','linear', ...
    'FillValues',fillValue);

baselineRegistered = double(baselineRegistered);

assert(isequal(size(baselineRegistered),size(fixedCT)), ...
    'Baseline registered CT does not match fixed grid.');

%% ============================================================
% 5. Load/resolve reference labels 0-8
% =============================================================
maskCandidates = {
    fullfile(dataRoot,'Subject 1','CT','Reference Roi.gz')
    fullfile(dataRoot,'Subject 1','CT','Reference Roi.nii.gz')
    fullfile(dataRoot,'Subject 1','CT','Reference Roi_Labeled_1-8.nii.gz')
    fullfile(dataRoot,'Subject 1','CT','Reference Roi Labeled 1-8.nii.gz')
    };

[referenceMask,maskSource,tempAlias,maskMode] = ...
    loadReferenceMaskForQC(maskCandidates,fixedCT,fixedInfo);

fprintf('Reference mask source : %s\n',maskSource);
fprintf('Reference mask mode   : %s\n\n',maskMode);

%% ============================================================
% 6. Build six fixed-CT sphere templates
% =============================================================
templates = buildSphereTemplates(fixedCT,referenceMask);

%% ============================================================
% 7. BEFORE-refinement internal-sphere QC
% =============================================================
% These are SEARCH WINDOWS only.
xySearchMM = 10;
zSearchMM = 40;

fprintf('Measuring internal-sphere residuals BEFORE refinement...\n');
beforeTimer = tic;

Before = localizeSixSpheresFast( ...
    fixedCT, ...
    baselineRegistered, ...
    fixedInfo, ...
    templates, ...
    xySearchMM, ...
    zSearchMM);

beforeSeconds = toc(beforeTimer);

disp(Before(:,{ ...
    'Label','ROI', ...
    'Residual_X_mm','Residual_Y_mm','Residual_Z_mm', ...
    'Residual_3D_mm','Local_NCC'}));

fprintf('Internal QC before refinement completed in %.2f s.\n\n', ...
    beforeSeconds);

%% ============================================================
% 8. Robust internal-sphere translation correction
% =============================================================
% The diagnosed failure is a coherent internal-sphere plane shift,
% predominantly in Z. Use the median of all six independently measured
% residual vectors so no single sphere controls the correction.
medianResidualX = median(Before.Residual_X_mm,'omitnan');
medianResidualY = median(Before.Residual_Y_mm,'omitnan');
medianResidualZ = median(Before.Residual_Z_mm,'omitnan');

correctionX = -medianResidualX;
correctionY = -medianResidualY;
correctionZ = -medianResidualZ;

fprintf('MEDIAN INTERNAL-SPHERE RESIDUAL BEFORE REFINEMENT\n');
fprintf('X : %+8.3f mm\n',medianResidualX);
fprintf('Y : %+8.3f mm\n',medianResidualY);
fprintf('Z : %+8.3f mm\n\n',medianResidualZ);

fprintf('RIGID TRANSLATION CORRECTION TO APPLY\n');
fprintf('X : %+8.3f mm\n',correctionX);
fprintf('Y : %+8.3f mm\n',correctionY);
fprintf('Z : %+8.3f mm\n\n',correctionZ);

correctionMatrix = eye(4);
correctionMatrix(4,1:3) = [ ...
    correctionX,correctionY,correctionZ];

% Row-vector affine3d convention:
% moving -> baseline-fixed -> internal-sphere correction.
combinedMatrix = baselineMatrix * correctionMatrix;

tform = affine3d(combinedMatrix); %#ok<NASGU>

fprintf('Combined corrected rigid matrix:\n');
disp(tform.T);

%% ============================================================
% 9. Resample native Subject 3 ONCE using combined transform
% =============================================================
% This avoids sequential interpolation of the CT.
refinedRegistered = imwarp( ...
    movingCT, ...
    Rmoving, ...
    tform, ...
    'OutputView',Rfixed, ...
    'InterpolationMethod','linear', ...
    'FillValues',fillValue);

refinedRegistered = double(refinedRegistered);

assert(isequal(size(refinedRegistered),size(fixedCT)), ...
    'Refined registered CT does not match fixed grid.');

%% ============================================================
% 10. AFTER-refinement internal-sphere QC
% =============================================================
fprintf('Measuring internal-sphere residuals AFTER refinement...\n');
afterTimer = tic;

After = localizeSixSpheresFast( ...
    fixedCT, ...
    refinedRegistered, ...
    fixedInfo, ...
    templates, ...
    xySearchMM, ...
    zSearchMM);

afterSeconds = toc(afterTimer);

disp(After(:,{ ...
    'Label','ROI', ...
    'Residual_X_mm','Residual_Y_mm','Residual_Z_mm', ...
    'Residual_3D_mm','Local_NCC'}));

fprintf('Internal QC after refinement completed in %.2f s.\n\n', ...
    afterSeconds);

%% ============================================================
% 11. Standard global QC before vs after
% =============================================================
[baselineNCC,baselineMSE] = calculateNCCandMSE( ...
    fixedCT,baselineRegistered);

baselineMI = calculateMutualInformation( ...
    fixedCT,baselineRegistered,64);

[refinedNCC,refinedMSE] = calculateNCCandMSE( ...
    fixedCT,refinedRegistered);

refinedMI = calculateMutualInformation( ...
    fixedCT,refinedRegistered,64);

Metric = [ ...
    "NCC"
    "MutualInformation_bits"
    "MSE"
    ];

Baseline = [ ...
    baselineNCC
    baselineMI
    baselineMSE
    ];

Refined = [ ...
    refinedNCC
    refinedMI
    refinedMSE
    ];

GlobalQC = table(Metric,Baseline,Refined);

fprintf('GLOBAL QC\n');
disp(GlobalQC);

%% ============================================================
% 12. Build internal before/after QC table
% =============================================================
InternalQC = table( ...
    Before.Label, ...
    Before.ROI, ...
    Before.Residual_X_mm, ...
    Before.Residual_Y_mm, ...
    Before.Residual_Z_mm, ...
    Before.Residual_3D_mm, ...
    Before.Local_NCC, ...
    After.Residual_X_mm, ...
    After.Residual_Y_mm, ...
    After.Residual_Z_mm, ...
    After.Residual_3D_mm, ...
    After.Local_NCC, ...
    'VariableNames',{ ...
    'Label', ...
    'ROI', ...
    'Before_X_mm', ...
    'Before_Y_mm', ...
    'Before_Z_mm', ...
    'Before_3D_mm', ...
    'Before_LocalNCC', ...
    'After_X_mm', ...
    'After_Y_mm', ...
    'After_Z_mm', ...
    'After_3D_mm', ...
    'After_LocalNCC'});

meanBefore3D = mean(Before.Residual_3D_mm,'omitnan');
medianBefore3D = median(Before.Residual_3D_mm,'omitnan');
maxBefore3D = max(Before.Residual_3D_mm,[],'omitnan');

meanAfter3D = mean(After.Residual_3D_mm,'omitnan');
medianAfter3D = median(After.Residual_3D_mm,'omitnan');
maxAfter3D = max(After.Residual_3D_mm,[],'omitnan');

%% ============================================================
% 13. Save candidate CT — DO NOT replace current CT
% =============================================================
if isfile(candidatePath)
    delete(candidatePath);
end

outInfo = fixedInfo;
outInfo.Datatype = 'single';
outInfo.BitsPerPixel = 32;

if isfield(outInfo,'Description')
    outInfo.Description = ...
        'S3 rigid internal-sphere pilot; global rigid + sphere-guided translation';
end

niftiwrite( ...
    single(refinedRegistered), ...
    candidateBase, ...
    outInfo, ...
    'Compressed',true);

assert(isfile(candidatePath), ...
    'Candidate corrected CT failed to save.');

%% ============================================================
% 14. Save candidate transform
% =============================================================
fixedReferencePath = fixedPath; %#ok<NASGU>
movingSourcePath = movingPath; %#ok<NASGU>
subjectNumber = 3; %#ok<NASGU>
baselineTransformUsed = baselineTransformPath; %#ok<NASGU>
internalSphereCorrection_mm = [ ...
    correctionX,correctionY,correctionZ]; %#ok<NASGU>
baselineRigidMatrix = baselineMatrix; %#ok<NASGU>
combinedRigidMatrix = combinedMatrix; %#ok<NASGU>
internalQCBeforeSeconds = beforeSeconds; %#ok<NASGU>
internalQCAfterSeconds = afterSeconds; %#ok<NASGU>

save( ...
    candidateTransformPath, ...
    'tform', ...
    'fixedReferencePath', ...
    'movingSourcePath', ...
    'subjectNumber', ...
    'baselineTransformUsed', ...
    'internalSphereCorrection_mm', ...
    'baselineRigidMatrix', ...
    'combinedRigidMatrix', ...
    'internalQCBeforeSeconds', ...
    'internalQCAfterSeconds');

%% ============================================================
% 15. Save tables
% =============================================================
writetable(InternalQC,internalQCPath);
writetable(GlobalQC,globalQCPath);

%% ============================================================
% 16. QC images centered on sphere plane
% =============================================================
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

refinedViews = {
    squeeze(refinedRegistered(:,:,sliceCenter))
    squeeze(refinedRegistered(rowCenter,:,:))'
    squeeze(refinedRegistered(:,colCenter,:))'
    };

viewNames = {'Axial sphere plane','Coronal','Sagittal'};

fig = figure( ...
    'Visible','off','Color','w','Position',[100 100 1500 500]);

tiledlayout(fig,1,3,'Padding','compact','TileSpacing','compact');

for i = 1:3
    nexttile;
    imshowpair(fixedViews{i},refinedViews{i},'checkerboard');
    title(viewNames{i});
end

sgtitle('Subject 3 internal-sphere rigid pilot — checkerboard');
exportgraphics(fig,checkerPath,'Resolution',180);
close(fig);

fig = figure( ...
    'Visible','off','Color','w','Position',[100 100 1500 500]);

tiledlayout(fig,1,3,'Padding','compact','TileSpacing','compact');

for i = 1:3
    nexttile;
    imshowpair( ...
        fixedViews{i},refinedViews{i}, ...
        'falsecolor','Scaling','joint');
    title(viewNames{i});
end

sgtitle('Subject 3 internal-sphere rigid pilot — fusion');
exportgraphics(fig,fusionPath,'Resolution',180);
close(fig);

fig = figure( ...
    'Visible','off','Color','w','Position',[100 100 1500 500]);

tiledlayout(fig,1,3,'Padding','compact','TileSpacing','compact');

for i = 1:3
    nexttile;
    imagesc(abs( ...
        double(fixedViews{i})-double(refinedViews{i})));
    axis image off;
    colorbar;
    title(viewNames{i});
end

sgtitle('Subject 3 internal-sphere rigid pilot — absolute difference');
exportgraphics(fig,differencePath,'Resolution',180);
close(fig);

%% ============================================================
% 17. Summary
% =============================================================
totalSeconds = toc(totalTimer);

fid = fopen(summaryPath,'w');
assert(fid~=-1,'Could not create summary file.');

fprintf(fid,'RIDER SUBJECT 3 FAST INTERNAL-SPHERE RIGID PILOT\n');
fprintf(fid,'=================================================\n\n');

fprintf(fid,'METHOD\n');
fprintf(fid,'------\n');
fprintf(fid,'Baseline: existing rigid Subject 3 -> Subject 1 transform\n');
fprintf(fid,'Refinement: median X/Y/Z residual across six CT sphere structures\n');
fprintf(fid,'Final transform: rigid only\n');
fprintf(fid,'Scaling: no\n');
fprintf(fid,'Deformable registration: no\n');
fprintf(fid,'ROI propagation: not performed\n');
fprintf(fid,'PET processing: not performed\n');
fprintf(fid,'Existing registered CT overwritten: no\n');
fprintf(fid,'Slow imregtform optimizer rerun: no\n\n');

fprintf(fid,'BASELINE TRANSFORM USED\n');
fprintf(fid,'%s\n\n',baselineTransformPath);

fprintf(fid,'INTERNAL-SPHERE SEARCH WINDOWS\n');
fprintf(fid,'XY: +/- %.1f mm\n',xySearchMM);
fprintf(fid,'Z : +/- %.1f mm\n',zSearchMM);
fprintf(fid,'These are search windows, not pass/fail thresholds.\n\n');

fprintf(fid,'MEDIAN RESIDUAL BEFORE REFINEMENT\n');
fprintf(fid,'X: %+0.4f mm\n',medianResidualX);
fprintf(fid,'Y: %+0.4f mm\n',medianResidualY);
fprintf(fid,'Z: %+0.4f mm\n\n',medianResidualZ);

fprintf(fid,'CORRECTION APPLIED\n');
fprintf(fid,'X: %+0.4f mm\n',correctionX);
fprintf(fid,'Y: %+0.4f mm\n',correctionY);
fprintf(fid,'Z: %+0.4f mm\n\n',correctionZ);

fprintf(fid,'INTERNAL-SPHERE QC\n');
fprintf(fid,'------------------\n');
fprintf(fid,'Before mean 3D residual   : %.4f mm\n',meanBefore3D);
fprintf(fid,'Before median 3D residual : %.4f mm\n',medianBefore3D);
fprintf(fid,'Before max 3D residual    : %.4f mm\n',maxBefore3D);
fprintf(fid,'After mean 3D residual    : %.4f mm\n',meanAfter3D);
fprintf(fid,'After median 3D residual  : %.4f mm\n',medianAfter3D);
fprintf(fid,'After max 3D residual     : %.4f mm\n\n',maxAfter3D);

fprintf(fid,'GLOBAL QC\n');
fprintf(fid,'---------\n');
fprintf(fid,'Baseline NCC : %.10f\n',baselineNCC);
fprintf(fid,'Refined NCC  : %.10f\n',refinedNCC);
fprintf(fid,'Baseline MI  : %.10f bits\n',baselineMI);
fprintf(fid,'Refined MI   : %.10f bits\n',refinedMI);
fprintf(fid,'Baseline MSE : %.10f\n',baselineMSE);
fprintf(fid,'Refined MSE  : %.10f\n\n',refinedMSE);

fprintf(fid,'RUNTIME\n');
fprintf(fid,'-------\n');
fprintf(fid,'Internal QC before : %.3f s\n',beforeSeconds);
fprintf(fid,'Internal QC after  : %.3f s\n',afterSeconds);
fprintf(fid,'Total script       : %.3f s\n\n',totalSeconds);

fprintf(fid,'CANDIDATE OUTPUT\n');
fprintf(fid,'%s\n\n',candidatePath);

fprintf(fid,'No arbitrary QC pass/fail threshold was imposed.\n');
fprintf(fid,'Current canonical registered CT was NOT replaced.\n');

fclose(fid);

%% Cleanup temporary mask alias
if ~isempty(tempAlias) && isfile(tempAlias)
    delete(tempAlias);
end

%% ============================================================
% 18. Final console
% =============================================================
fprintf('\n============================================================\n');
fprintf(' SUBJECT 2 FAST PILOT COMPLETE\n');
fprintf('============================================================\n');
fprintf('Total runtime : %.2f seconds\n\n',totalSeconds);

fprintf('INTERNAL-SPHERE QC\n');
fprintf('Before mean / max : %.3f / %.3f mm\n', ...
    meanBefore3D,maxBefore3D);
fprintf('After  mean / max : %.3f / %.3f mm\n\n', ...
    meanAfter3D,maxAfter3D);

fprintf('GLOBAL QC\n');
fprintf('NCC : %.8f -> %.8f\n',baselineNCC,refinedNCC);
fprintf('MI  : %.8f -> %.8f bits\n',baselineMI,refinedMI);
fprintf('MSE : %.3f -> %.3f\n\n',baselineMSE,refinedMSE);

fprintf('Candidate CT:\n%s\n\n',candidatePath);
fprintf('Candidate transform:\n%s\n\n',candidateTransformPath);
fprintf('Internal QC:\n%s\n\n',internalQCPath);
fprintf('Global QC:\n%s\n\n',globalQCPath);
fprintf('Summary:\n%s\n\n',summaryPath);

fprintf('Existing canonical registered CT was NOT overwritten.\n');
fprintf('No ROI propagation or PET processing was performed.\n');
fprintf('============================================================\n\n');

end


%% ============================================================
% Build six sphere templates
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

    centerRow = mean(double(r));
    centerCol = mean(double(c));
    centerSlice = round(mean(double(s)));

    % Moderate context margin around the sphere.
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
    templates{L}.CenterRow = centerRow;
    templates{L}.CenterCol = centerCol;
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
    fixedCT,registeredCT,fixedInfo,templates, ...
    xySearchMM,zSearchMM)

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

    %% ----------------------------
    % Coarse FAST Z search
    % -----------------------------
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

    %% ----------------------------
    % One local X/Y refinement on best slice
    % -----------------------------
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
% Fast direct NCC for same-size patches
% =============================================================
function score = fastNCC(A,B)

a = double(A(:));
b = double(B(:));

valid = isfinite(a) & isfinite(b);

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
% Reference-mask loader with binary fallback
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
            sprintf('RIDER_S3FastPilot_Reference_%d.nii.gz',k));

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
    error(['No usable reference mask found. Expected either an ' ...
        'existing 0-8 mask or the older binary 0/1 mask.']);
end

CC = bwconncomp(binaryMask>0,26);

assert(CC.NumObjects==8, ...
    ['Binary reference mask contains %d connected components; ' ...
     'expected exactly 8.'], ...
    CC.NumObjects);

componentSizes = cellfun(@numel,CC.PixelIdxList);
[~,order] = sort(componentSizes,'descend');

referenceMask = zeros(size(binaryMask));

% Locked mapping by component size.
referenceMask(CC.PixelIdxList{order(1)}) = 1; % 36 mm
referenceMask(CC.PixelIdxList{order(2)}) = 2; % 27 mm
referenceMask(CC.PixelIdxList{order(3)}) = 3; % 21 mm
referenceMask(CC.PixelIdxList{order(6)}) = 4; % 16 mm
referenceMask(CC.PixelIdxList{order(7)}) = 5; % 12 mm
referenceMask(CC.PixelIdxList{order(8)}) = 6; % 9 mm

% Two ~20-mm backgrounds occupy order positions 4 and 5.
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
    'In-memory relabeling failed to produce labels 0-8.');

% Print equivalent diameters only as an audit of reconstructed labels.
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
% NCC + MSE helper
% =============================================================
function [NCC,MSE] = calculateNCCandMSE(A,B)

valid = isfinite(A) & isfinite(B);

a = A(valid);
b = B(valid);

assert(~isempty(a),'No finite overlap for QC.');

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

        if pAB>0 && ...
                probabilityA(i)>0 && ...
                probabilityB(j)>0

            MI = MI + pAB*log2( ...
                pAB/(probabilityA(i)*probabilityB(j)));
        end
    end
end

end
