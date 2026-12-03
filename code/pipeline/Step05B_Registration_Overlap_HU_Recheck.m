function Step05B_Registration_Overlap_HU_Recheck()
% Step05B_Registration_Overlap_HU_Recheck
%
% PURPOSE
% -------
% QC-only recheck of the whole-phantom Dice/Jaccard overlap reported by
% 05_CT_Rigid_Registration.m and 06_CT_Targeted_Corrections.m.
%
% Those scripts read CT with niftiread, which does NOT apply the NIfTI
% header intercept (scl_inter = -1024). Stored CT values are therefore
% HU + 1024, and the mask threshold "-500" was applied to stored values,
% i.e. about -1524 HU. That threshold includes air inside the
% reconstruction field of view, so the "whole-phantom" mask was the
% reconstruction field of view rather than the phantom.
%
% This script recomputes the overlap with the threshold converted to the
% stored scale (-500 HU -> stored value), using exactly the same rigid
% transforms, imwarp settings, fill value and mask construction as the
% original scripts.
%
% WHAT IT DOES NOT DO
% -------------------
% - Does not re-run or change any registration.
% - Does not read, overwrite or delete any existing output, CT or
%   transform file. It only reads native CTs and saved transform MATs.
% - Writes ONE new CSV and ONE new TXT summary in the existing QC folder.
%
% CONDITIONS COMPARED (per acquisition 2-20)
% ------------------------------------------
%   Baseline : original rigid transform  (..._To_Subject1.mat)
%   Final    : final corrected transform (..._InternalSphereCorrected.mat;
%              for acquisitions 8, 16 and 20 this file holds the targeted
%              second-pass transform written by 06_CT_Targeted_Corrections)
% Each is evaluated at:
%   Old threshold : -500 on stored values (reproduces the reported values)
%   HU threshold  : -500 HU converted to stored values (corrected)

clc;
close all;

%% ============================================================
% 1. Paths (current project folder names)
% =============================================================
projectRoot = 'I:\1.Rider Project';
dataRoot = fullfile(projectRoot,'1.Raw data');
transformFolder = fullfile(projectRoot,'3.Output', ...
    'Rigid_CT_Registration','Transforms');
qcFolder = fullfile(projectRoot,'3.Output', ...
    'Rigid_CT_Registration','QC');

fixedPath = fullfile(dataRoot,'Subject 1','CT','Subject_1_CT.nii.gz');

assert(isfile(fixedPath),'Fixed CT not found:\n%s',fixedPath);
assert(isfolder(transformFolder),'Transform folder not found:\n%s', ...
    transformFolder);
assert(isfolder(qcFolder),'QC folder not found:\n%s',qcFolder);

stamp = char(datetime('now','Format','yyyyMMdd_HHmmss'));
outCSV = fullfile(qcFolder, ...
    ['WholePhantom_Overlap_HU_Recheck_' stamp '.csv']);
outTXT = fullfile(qcFolder, ...
    ['WholePhantom_Overlap_HU_Recheck_' stamp '.txt']);

%% ============================================================
% 2. Fixed CT and thresholds
% =============================================================
fixedInfo = niftiinfo(fixedPath);
fixedCT = double(squeeze(niftiread(fixedInfo)));

fixedSpacing = double(fixedInfo.PixelDimensions(1:3));
Rfixed = imref3d(size(fixedCT), ...
    fixedSpacing(2),fixedSpacing(1),fixedSpacing(3));

[slopeFixed,interFixed] = headerScaling(fixedInfo);

thresholdHU = -500;
oldThresholdStored = -500;                                  % as executed
huThresholdStored = (thresholdHU - interFixed)/slopeFixed;  % corrected

fprintf('Fixed CT scl_slope = %g, scl_inter = %g\n',slopeFixed,interFixed);
fprintf('Old threshold (stored)       : %g  (= %g HU)\n', ...
    oldThresholdStored,oldThresholdStored*slopeFixed+interFixed);
fprintf('Corrected threshold (stored) : %g  (= %g HU)\n\n', ...
    huThresholdStored,thresholdHU);

fixedMaskOld = makeWholePhantomMask(fixedCT,oldThresholdStored);
fixedMaskHU = makeWholePhantomMask(fixedCT,huThresholdStored);

fprintf('Fixed mask voxels: old = %d (%.1f%% of volume), HU = %d (%.1f%%)\n\n', ...
    nnz(fixedMaskOld),100*nnz(fixedMaskOld)/numel(fixedMaskOld), ...
    nnz(fixedMaskHU),100*nnz(fixedMaskHU)/numel(fixedMaskHU));

%% ============================================================
% 3. Loop over acquisitions 2-20
% =============================================================
subjects = (2:20)';
n = numel(subjects);

MovingScl_inter = nan(n,1);
Baseline_Dice_Old = nan(n,1);  Baseline_Jaccard_Old = nan(n,1);
Final_Dice_Old    = nan(n,1);  Final_Jaccard_Old    = nan(n,1);
Baseline_Dice_HU  = nan(n,1);  Baseline_Jaccard_HU  = nan(n,1);
Final_Dice_HU     = nan(n,1);  Final_Jaccard_HU     = nan(n,1);
Baseline_MaskVoxels_HU = nan(n,1);
Final_MaskVoxels_HU    = nan(n,1);

for k = 1:n
    s = subjects(k);
    fprintf('Acquisition %02d ... ',s);

    nativePath = fullfile(dataRoot,sprintf('Subject %d',s),'CT', ...
        sprintf('Subject_%d_CT.nii.gz',s));
    baselinePath = fullfile(transformFolder, ...
        sprintf('Subject_%02d_RigidTransform_To_Subject1.mat',s));
    finalPath = fullfile(transformFolder, ...
        sprintf(['Subject_%02d_RigidTransform_To_Subject1_' ...
        'InternalSphereCorrected.mat'],s));

    assert(isfile(nativePath),'Missing native CT: %s',nativePath);
    assert(isfile(baselinePath),'Missing transform: %s',baselinePath);
    assert(isfile(finalPath),'Missing transform: %s',finalPath);

    movingInfo = niftiinfo(nativePath);
    movingCT = double(squeeze(niftiread(movingInfo)));
    [slopeMoving,interMoving] = headerScaling(movingInfo);
    MovingScl_inter(k) = interMoving;
    assert(slopeMoving==slopeFixed && interMoving==interFixed, ...
        'Acquisition %d has different CT scaling from acquisition 1.',s);

    movingSpacing = double(movingInfo.PixelDimensions(1:3));
    Rmoving = imref3d(size(movingCT), ...
        movingSpacing(2),movingSpacing(1),movingSpacing(3));

    fillValue = min(movingCT(:));      % identical to scripts 05 and 06

    B = load(baselinePath);  assert(isfield(B,'tform'));
    F = load(finalPath);     assert(isfield(F,'tform'));

    baselineRegistered = double(imwarp(movingCT,Rmoving,B.tform, ...
        'OutputView',Rfixed,'InterpolationMethod','linear', ...
        'FillValues',fillValue));
    finalRegistered = double(imwarp(movingCT,Rmoving,F.tform, ...
        'OutputView',Rfixed,'InterpolationMethod','linear', ...
        'FillValues',fillValue));

    % Old (as executed) threshold
    [Baseline_Dice_Old(k),Baseline_Jaccard_Old(k)] = diceJaccard( ...
        fixedMaskOld,makeWholePhantomMask(baselineRegistered,oldThresholdStored));
    [Final_Dice_Old(k),Final_Jaccard_Old(k)] = diceJaccard( ...
        fixedMaskOld,makeWholePhantomMask(finalRegistered,oldThresholdStored));

    % Corrected HU threshold
    mb = makeWholePhantomMask(baselineRegistered,huThresholdStored);
    mf = makeWholePhantomMask(finalRegistered,huThresholdStored);
    Baseline_MaskVoxels_HU(k) = nnz(mb);
    Final_MaskVoxels_HU(k) = nnz(mf);
    [Baseline_Dice_HU(k),Baseline_Jaccard_HU(k)] = diceJaccard(fixedMaskHU,mb);
    [Final_Dice_HU(k),Final_Jaccard_HU(k)] = diceJaccard(fixedMaskHU,mf);

    fprintf('Dice HU: baseline %.4f -> final %.4f\n', ...
        Baseline_Dice_HU(k),Final_Dice_HU(k));
end

%% ============================================================
% 4. Save
% =============================================================
T = table(subjects,MovingScl_inter, ...
    Baseline_Dice_Old,Final_Dice_Old, ...
    Baseline_Jaccard_Old,Final_Jaccard_Old, ...
    Baseline_Dice_HU,Final_Dice_HU, ...
    Baseline_Jaccard_HU,Final_Jaccard_HU, ...
    Baseline_MaskVoxels_HU,Final_MaskVoxels_HU, ...
    'VariableNames',{'Acquisition','scl_inter', ...
    'Baseline_Dice_OldThreshold','Final_Dice_OldThreshold', ...
    'Baseline_Jaccard_OldThreshold','Final_Jaccard_OldThreshold', ...
    'Baseline_Dice_HU','Final_Dice_HU', ...
    'Baseline_Jaccard_HU','Final_Jaccard_HU', ...
    'Baseline_MaskVoxels_HU','Final_MaskVoxels_HU'});
writetable(T,outCSV);

fid = fopen(outTXT,'w');
fprintf(fid,'Whole-phantom overlap recheck (QC only)\n');
fprintf(fid,'Run: %s\n\n',stamp);
fprintf(fid,'CT scl_slope = %g, scl_inter = %g\n',slopeFixed,interFixed);
fprintf(fid,'Old threshold: %g stored (= %g HU)\n', ...
    oldThresholdStored,oldThresholdStored*slopeFixed+interFixed);
fprintf(fid,'Corrected threshold: %g stored (= %g HU)\n\n', ...
    huThresholdStored,thresholdHU);
fprintf(fid,'Fixed mask voxels: old %d, HU %d (of %d)\n\n', ...
    nnz(fixedMaskOld),nnz(fixedMaskHU),numel(fixedMaskHU));
writeRange(fid,'Baseline Dice (old) ',Baseline_Dice_Old);
writeRange(fid,'Final Dice (old)    ',Final_Dice_Old);
writeRange(fid,'Baseline Dice (HU)  ',Baseline_Dice_HU);
writeRange(fid,'Final Dice (HU)     ',Final_Dice_HU);
writeRange(fid,'Baseline Jaccard(HU)',Baseline_Jaccard_HU);
writeRange(fid,'Final Jaccard (HU)  ',Final_Jaccard_HU);
fclose(fid);

fprintf('\nSaved:\n  %s\n  %s\n',outCSV,outTXT);

end

%% ============================================================
% Helpers
% =============================================================
function [slope,inter] = headerScaling(info)
slope = 1; inter = 0;
if isfield(info,'MultiplicativeScaling') && info.MultiplicativeScaling~=0
    slope = double(info.MultiplicativeScaling);
end
if isfield(info,'AdditiveOffset')
    inter = double(info.AdditiveOffset);
end
end

function writeRange(fid,label,v)
fprintf(fid,'%s: median %.4f, min %.4f, max %.4f\n', ...
    label,median(v,'omitnan'),min(v),max(v));
end

function mask = makeWholePhantomMask(CT,threshold)
% Identical construction to scripts 05 and 06; threshold is on the
% stored (unscaled) value scale.
candidate = CT>threshold;
candidate(~isfinite(CT)) = false;
CC = bwconncomp(candidate,26);
assert(CC.NumObjects>0,'No connected component found.');
componentSizes = cellfun(@numel,CC.PixelIdxList);
[~,largestIndex] = max(componentSizes);
mask = false(size(candidate));
mask(CC.PixelIdxList{largestIndex}) = true;
end

function [Dice,Jaccard] = diceJaccard(A,B)
intersectionCount = nnz(A&B);
unionCount = nnz(A|B);
Dice = 2*intersectionCount/(nnz(A)+nnz(B));
Jaccard = intersectionCount/unionCount;
end
