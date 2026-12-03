function S06_CT_Targeted_Corrections()
% S06_CT_Targeted_Corrections
%
% TARGETED SECOND-PASS CORRECTION FOR SUBJECTS 8, 16, 20
% =======================================================
%
% WHY THIS SCRIPT
% ---------------
% After the first corrected batch:
%   - Subject 8 retained a coherent ~5 mm residual.
%   - Subject 20 retained a coherent ~5 mm residual.
%   - Subject 16 had labels 1-5 aligned near 0 mm, while only the
%     9-mm sphere (label 6) produced a distant false-looking match.
%
% CORRECTION RULE
% ---------------
% The registration correction is estimated ONLY from labels 1-5
% (36, 27, 21, 16 and 12 mm spheres).
%
% This is deliberate:
%   - these five spheres gave the stable consensus,
%   - the 9-mm sphere is the smallest/least robust CT target,
%   - label 6 is NOT allowed to move the whole rigid transform by itself.
%
% The correction remains RIGID:
%   current corrected rigid transform
%   + one additional median translation from labels 1-5.
%
% No scaling.
% No deformable registration.
%
% FINAL QC
% --------
% After the targeted correction, ALL SIX spheres are checked again.
% The final local QC uses a deliberately LOCAL validation window:
%   XY +/-5 mm
%   Z  +/-7.5 mm
%
% This final window is NOT a pass/fail threshold. It prevents a distant
% unrelated peak from being mistaken for the small 9-mm sphere after
% the large-sphere consensus has already established the sphere plane.
%
% FILE HANDLING
% -------------
% For Subjects 8, 16 and 20:
%   - native CT is always the resampling source,
%   - current canonical registered CT is replaced ONLY after the new
%     CT and transform are successfully created,
%   - original first rigid transform remains untouched,
%   - current _InternalSphereCorrected.mat transform is updated to the
%     final targeted transform.
%
% QC OUTPUT FOLDER
% ----------------
% I:\1.Rider Project\output\Rigid_CT_Registration\QC
%
% No ROI propagation.
% No PET processing.

clc;
close all;

totalTimer = tic;

%% ============================================================
% Paths
% =============================================================
projectRoot = 'I:\1.Rider Project';
dataRoot = fullfile(projectRoot,'Raw data');

fixedPath = fullfile( ...
    dataRoot,'Subject 1','CT','Subject_1_CT.nii.gz');

transformFolder = fullfile( ...
    projectRoot,'output','Rigid_CT_Registration','Transforms');

qcFolder = fullfile( ...
    projectRoot,'output','Rigid_CT_Registration','QC');

subjects = [8 16 20];

assert(isfile(fixedPath),'Subject 1 CT not found.');
assert(isfolder(transformFolder),'Transform folder not found.');
assert(isfolder(qcFolder),'QC folder not found.');

%% ============================================================
% Output paths
% =============================================================
internalQCPath = fullfile(qcFolder, ...
    'Targeted_Rigid_3Subjects_InternalSphere_QC.csv');

globalQCPath = fullfile(qcFolder, ...
    'Targeted_Rigid_3Subjects_Global_QC.csv');

summaryPath = fullfile(qcFolder, ...
    'Targeted_Rigid_3Subjects_Summary.txt');

%% ============================================================
% Fixed CT and fixed registration reference
% =============================================================
fixedInfo = niftiinfo(fixedPath);
fixedCT = double(squeeze(niftiread(fixedInfo)));

fixedSpacing = double(fixedInfo.PixelDimensions(1:3));

Rfixed = imref3d( ...
    size(fixedCT), ...
    fixedSpacing(2), ...
    fixedSpacing(1), ...
    fixedSpacing(3));

%% ============================================================
% Reference mask
% =============================================================
maskCandidates = {
    fullfile(dataRoot,'Subject 1','CT','Reference Roi.gz')
    fullfile(dataRoot,'Subject 1','CT','Reference Roi.nii.gz')
    fullfile(dataRoot,'Subject 1','CT','Reference Roi_Labeled_1-8.nii.gz')
    fullfile(dataRoot,'Subject 1','CT','Reference Roi Labeled 1-8.nii.gz')
    };

[referenceMask,maskSource,tempAlias,maskMode] = ...
    loadReferenceMaskForQC(maskCandidates,fixedCT,fixedInfo);

templates = buildSphereTemplates(fixedCT,referenceMask);

fprintf('\n============================================================\n');
fprintf(' TARGETED RIGID CORRECTION â€” SUBJECTS 8, 16, 20\n');
fprintf('============================================================\n');
fprintf('Correction consensus : sphere labels 1-5 only\n');
fprintf('Final QC             : all labels 1-6\n');
fprintf('Final QC window      : +/-5 mm XY, +/-7.5 mm Z\n');
fprintf('Scaling              : NO\n');
fprintf('Deformable           : NO\n');
fprintf('ROI propagation      : NO\n');
fprintf('PET processing       : NO\n');
fprintf('QC folder            : %s\n',qcFolder);
fprintf('Reference mask       : %s\n',maskSource);
fprintf('Mask mode            : %s\n',maskMode);
fprintf('============================================================\n\n');

%% ============================================================
% Search windows
% =============================================================
% Correction estimation: current batch result is already close.
correctionXYSearchMM = 7;
correctionZSearchMM = 10;

% Final local validation window.
finalXYSearchMM = 5;
finalZSearchMM = 7.5;

%% ============================================================
% Preflight
% =============================================================
for subjectNumber = subjects

    subjectCTFolder = fullfile( ...
        dataRoot,sprintf('Subject %d',subjectNumber),'CT');

    nativePath = fullfile( ...
        subjectCTFolder, ...
        sprintf('Subject_%d_CT.nii.gz',subjectNumber));

    currentCorrectedTransformPath = fullfile( ...
        transformFolder, ...
        sprintf(['Subject_%02d_RigidTransform_To_Subject1_' ...
        'InternalSphereCorrected.mat'],subjectNumber));

    assert(isfile(nativePath), ...
        'Native CT missing for Subject %d.',subjectNumber);

    assert(isfile(currentCorrectedTransformPath), ...
        ['Current corrected transform missing for Subject %d:\n%s'], ...
        subjectNumber,currentCorrectedTransformPath);
end

fprintf('Preflight PASS for Subjects 8, 16, 20.\n\n');

%% ============================================================
% Output arrays
% =============================================================
nSubjects = numel(subjects);
nRows = nSubjects*6;

Subject = zeros(nRows,1);
Label = zeros(nRows,1);
ROI = strings(nRows,1);

Before_X_mm = nan(nRows,1);
Before_Y_mm = nan(nRows,1);
Before_Z_mm = nan(nRows,1);
Before_3D_mm = nan(nRows,1);
Before_LocalNCC = nan(nRows,1);

After_X_mm = nan(nRows,1);
After_Y_mm = nan(nRows,1);
After_Z_mm = nan(nRows,1);
After_3D_mm = nan(nRows,1);
After_LocalNCC = nan(nRows,1);
After_BoundaryHit = false(nRows,1);

Correction_X_mm = nan(nSubjects,1);
Correction_Y_mm = nan(nSubjects,1);
Correction_Z_mm = nan(nSubjects,1);

Before_NCC = nan(nSubjects,1);
After_NCC = nan(nSubjects,1);
Before_MI_bits = nan(nSubjects,1);
After_MI_bits = nan(nSubjects,1);
Before_MSE = nan(nSubjects,1);
After_MSE = nan(nSubjects,1);
Before_Dice = nan(nSubjects,1);
After_Dice = nan(nSubjects,1);
Before_Jaccard = nan(nSubjects,1);
After_Jaccard = nan(nSubjects,1);

Mean_Final_Residual_mm = nan(nSubjects,1);
Max_Final_Residual_mm = nan(nSubjects,1);
Runtime_seconds = nan(nSubjects,1);

fixedWholeMask = makeWholePhantomMask(fixedCT,-500);

outRow = 0;

%% ============================================================
% Process targeted subjects
% =============================================================
for k = 1:nSubjects

    subjectNumber = subjects(k);
    subjectTimer = tic;

    fprintf('\n============================================================\n');
    fprintf(' SUBJECT %02d\n',subjectNumber);
    fprintf('============================================================\n');

    subjectCTFolder = fullfile( ...
        dataRoot,sprintf('Subject %d',subjectNumber),'CT');

    nativePath = fullfile( ...
        subjectCTFolder, ...
        sprintf('Subject_%d_CT.nii.gz',subjectNumber));

    canonicalRegisteredPath = fullfile( ...
        subjectCTFolder, ...
        sprintf('Subject_%d_CT_Rigid_To_Subject1.nii.gz', ...
        subjectNumber));

    correctedTransformPath = fullfile( ...
        transformFolder, ...
        sprintf(['Subject_%02d_RigidTransform_To_Subject1_' ...
        'InternalSphereCorrected.mat'],subjectNumber));

    tempCTBase = fullfile( ...
        subjectCTFolder, ...
        sprintf('Subject_%d_TargetedRigid_NEW_TEMP',subjectNumber));

    tempCTPath = [tempCTBase '.nii.gz'];

    tempTransformPath = fullfile( ...
        transformFolder, ...
        sprintf('Subject_%02d_TargetedRigid_NEW_TEMP.mat', ...
        subjectNumber));

    if isfile(tempCTPath)
        delete(tempCTPath);
    end

    if isfile(tempTransformPath)
        delete(tempTransformPath);
    end

    %% Native CT
    movingInfo = niftiinfo(nativePath);
    movingCT = double(squeeze(niftiread(movingInfo)));

    movingSpacing = double(movingInfo.PixelDimensions(1:3));

    Rmoving = imref3d( ...
        size(movingCT), ...
        movingSpacing(2), ...
        movingSpacing(1), ...
        movingSpacing(3));

    fillValue = min(movingCT(:));

    %% Current corrected transform from batch
    transformData = load(correctedTransformPath);

    assert(isfield(transformData,'tform'), ...
        'Corrected transform for Subject %d lacks tform.', ...
        subjectNumber);

    currentTform = transformData.tform;
    currentMatrix = currentTform.T;

    %% Reconstruct CURRENT corrected CT from native CT
    currentRegistered = imwarp( ...
        movingCT, ...
        Rmoving, ...
        currentTform, ...
        'OutputView',Rfixed, ...
        'InterpolationMethod','linear', ...
        'FillValues',fillValue);

    currentRegistered = double(currentRegistered);

    %% --------------------------------------------------------
    % Measure all six BEFORE using a local window
    % ---------------------------------------------------------
    Before = localizeSphereSet( ...
        currentRegistered, ...
        fixedInfo, ...
        templates, ...
        1:6, ...
        finalXYSearchMM, ...
        finalZSearchMM);

    %% --------------------------------------------------------
    % Correction consensus from labels 1-5 ONLY
    % ---------------------------------------------------------
    Consensus = localizeSphereSet( ...
        currentRegistered, ...
        fixedInfo, ...
        templates, ...
        1:5, ...
        correctionXYSearchMM, ...
        correctionZSearchMM);

    residualX = median(Consensus.Residual_X_mm,'omitnan');
    residualY = median(Consensus.Residual_Y_mm,'omitnan');
    residualZ = median(Consensus.Residual_Z_mm,'omitnan');

    correctionX = -residualX;
    correctionY = -residualY;
    correctionZ = -residualZ;

    Correction_X_mm(k) = correctionX;
    Correction_Y_mm(k) = correctionY;
    Correction_Z_mm(k) = correctionZ;

    fprintf('Labels 1-5 consensus residual:\n');
    fprintf('  X = %+7.3f mm\n',residualX);
    fprintf('  Y = %+7.3f mm\n',residualY);
    fprintf('  Z = %+7.3f mm\n',residualZ);

    fprintf('Targeted correction:\n');
    fprintf('  X = %+7.3f mm\n',correctionX);
    fprintf('  Y = %+7.3f mm\n',correctionY);
    fprintf('  Z = %+7.3f mm\n',correctionZ);

    %% Final combined rigid transform
    correctionMatrix = eye(4);
    correctionMatrix(4,1:3) = [ ...
        correctionX,correctionY,correctionZ];

    finalMatrix = currentMatrix*correctionMatrix;
    tform = affine3d(finalMatrix); %#ok<NASGU>

    %% Resample native CT ONCE with final transform
    finalRegistered = imwarp( ...
        movingCT, ...
        Rmoving, ...
        tform, ...
        'OutputView',Rfixed, ...
        'InterpolationMethod','linear', ...
        'FillValues',fillValue);

    finalRegistered = double(finalRegistered);

    %% Final ALL-SIX local QC
    After = localizeSphereSet( ...
        finalRegistered, ...
        fixedInfo, ...
        templates, ...
        1:6, ...
        finalXYSearchMM, ...
        finalZSearchMM);

    Mean_Final_Residual_mm(k) = ...
        mean(After.Residual_3D_mm,'omitnan');

    Max_Final_Residual_mm(k) = ...
        max(After.Residual_3D_mm,[],'omitnan');

    %% Global QC before/after targeted correction
    [Before_NCC(k),Before_MSE(k)] = ...
        calculateNCCandMSE(fixedCT,currentRegistered);

    Before_MI_bits(k) = ...
        calculateMutualInformation( ...
        fixedCT,currentRegistered,64);

    [After_NCC(k),After_MSE(k)] = ...
        calculateNCCandMSE(fixedCT,finalRegistered);

    After_MI_bits(k) = ...
        calculateMutualInformation( ...
        fixedCT,finalRegistered,64);

    beforeWholeMask = ...
        makeWholePhantomMask(currentRegistered,-500);

    afterWholeMask = ...
        makeWholePhantomMask(finalRegistered,-500);

    [Before_Dice(k),Before_Jaccard(k)] = ...
        diceJaccard(fixedWholeMask,beforeWholeMask);

    [After_Dice(k),After_Jaccard(k)] = ...
        diceJaccard(fixedWholeMask,afterWholeMask);

    %% Store all-six QC
    for j = 1:6

        outRow = outRow+1;

        Subject(outRow) = subjectNumber;
        Label(outRow) = j;
        ROI(outRow) = Before.ROI(j);

        Before_X_mm(outRow) = Before.Residual_X_mm(j);
        Before_Y_mm(outRow) = Before.Residual_Y_mm(j);
        Before_Z_mm(outRow) = Before.Residual_Z_mm(j);
        Before_3D_mm(outRow) = Before.Residual_3D_mm(j);
        Before_LocalNCC(outRow) = Before.Local_NCC(j);

        After_X_mm(outRow) = After.Residual_X_mm(j);
        After_Y_mm(outRow) = After.Residual_Y_mm(j);
        After_Z_mm(outRow) = After.Residual_Z_mm(j);
        After_3D_mm(outRow) = After.Residual_3D_mm(j);
        After_LocalNCC(outRow) = After.Local_NCC(j);
        After_BoundaryHit(outRow) = After.Search_HitBoundary(j);
    end

    %% --------------------------------------------------------
    % Save temporary new CT
    % ---------------------------------------------------------
    outInfo = fixedInfo;
    outInfo.Datatype = 'single';
    outInfo.BitsPerPixel = 32;

    if isfield(outInfo,'Description')
        outInfo.Description = ...
            sprintf(['Subject %d final targeted rigid correction; ' ...
            'labels 1-5 consensus'],subjectNumber);
    end

    niftiwrite( ...
        single(finalRegistered), ...
        tempCTBase, ...
        outInfo, ...
        'Compressed',true);

    assert(isfile(tempCTPath), ...
        'Temporary targeted CT not created for Subject %d.', ...
        subjectNumber);

    %% Save temporary transform
    subjectNumberSaved = subjectNumber; %#ok<NASGU>
    previousCorrectedMatrix = currentMatrix; %#ok<NASGU>
    targetedCorrection_mm = [ ...
        correctionX,correctionY,correctionZ]; %#ok<NASGU>
    finalCorrectedMatrix = finalMatrix; %#ok<NASGU>
    nativeCTPath = nativePath; %#ok<NASGU>
    fixedReferencePath = fixedPath; %#ok<NASGU>

    save( ...
        tempTransformPath, ...
        'tform', ...
        'subjectNumberSaved', ...
        'previousCorrectedMatrix', ...
        'targetedCorrection_mm', ...
        'finalCorrectedMatrix', ...
        'nativeCTPath', ...
        'fixedReferencePath');

    assert(isfile(tempTransformPath), ...
        'Temporary targeted transform not created for Subject %d.', ...
        subjectNumber);

    %% --------------------------------------------------------
    % Replace canonical corrected transform
    % ---------------------------------------------------------
    if isfile(correctedTransformPath)
        delete(correctedTransformPath);
    end

    movefile(tempTransformPath,correctedTransformPath);

    assert(isfile(correctedTransformPath), ...
        'Targeted transform replacement failed for Subject %d.', ...
        subjectNumber);

    %% --------------------------------------------------------
    % Replace canonical registered CT
    % ---------------------------------------------------------
    if isfile(canonicalRegisteredPath)
        delete(canonicalRegisteredPath);
    end

    movefile(tempCTPath,canonicalRegisteredPath);

    assert(isfile(canonicalRegisteredPath), ...
        'Targeted registered CT replacement failed for Subject %d.', ...
        subjectNumber);

    %% QC images
    saveQCImages( ...
        fixedCT, ...
        finalRegistered, ...
        referenceMask, ...
        qcFolder, ...
        subjectNumber);

    Runtime_seconds(k) = toc(subjectTimer);

    fprintf('Final internal mean/max : %.3f / %.3f mm\n', ...
        Mean_Final_Residual_mm(k), ...
        Max_Final_Residual_mm(k));

    fprintf('NCC  : %.6f -> %.6f\n', ...
        Before_NCC(k),After_NCC(k));

    fprintf('Dice : %.6f -> %.6f\n', ...
        Before_Dice(k),After_Dice(k));

    fprintf('Runtime: %.2f s\n',Runtime_seconds(k));
end

%% ============================================================
% Save combined QC
% =============================================================
InternalQC = table( ...
    Subject,Label,ROI, ...
    Before_X_mm,Before_Y_mm,Before_Z_mm, ...
    Before_3D_mm,Before_LocalNCC, ...
    After_X_mm,After_Y_mm,After_Z_mm, ...
    After_3D_mm,After_LocalNCC,After_BoundaryHit);

writetable(InternalQC,internalQCPath);

GlobalQC = table( ...
    subjects(:), ...
    Correction_X_mm,Correction_Y_mm,Correction_Z_mm, ...
    Mean_Final_Residual_mm,Max_Final_Residual_mm, ...
    Before_NCC,After_NCC, ...
    Before_MI_bits,After_MI_bits, ...
    Before_MSE,After_MSE, ...
    Before_Dice,After_Dice, ...
    Before_Jaccard,After_Jaccard, ...
    Runtime_seconds, ...
    'VariableNames',{ ...
    'Subject', ...
    'Correction_X_mm','Correction_Y_mm','Correction_Z_mm', ...
    'Final_InternalMean_mm','Final_InternalMax_mm', ...
    'Before_NCC','After_NCC', ...
    'Before_MI_bits','After_MI_bits', ...
    'Before_MSE','After_MSE', ...
    'Before_Dice','After_Dice', ...
    'Before_Jaccard','After_Jaccard', ...
    'Runtime_seconds'});

writetable(GlobalQC,globalQCPath);

%% ============================================================
% Text summary
% =============================================================
totalSeconds = toc(totalTimer);

fid = fopen(summaryPath,'w');
assert(fid~=-1,'Could not create targeted correction summary.');

fprintf(fid,'RIDER TARGETED RIGID CORRECTION â€” SUBJECTS 8, 16, 20\n');
fprintf(fid,'======================================================\n\n');

fprintf(fid,'Correction consensus: labels 1-5 only\n');
fprintf(fid,'Final validation: labels 1-6\n');
fprintf(fid,'Correction search: +/- %.1f mm XY, +/- %.1f mm Z\n', ...
    correctionXYSearchMM,correctionZSearchMM);
fprintf(fid,'Final QC search: +/- %.1f mm XY, +/- %.1f mm Z\n', ...
    finalXYSearchMM,finalZSearchMM);
fprintf(fid,'Search windows are not pass/fail thresholds.\n');
fprintf(fid,'Final transform: rigid only\n');
fprintf(fid,'Scaling: no\n');
fprintf(fid,'Deformable registration: no\n');
fprintf(fid,'ROI propagation: not performed\n');
fprintf(fid,'PET processing: not performed\n\n');

for k = 1:nSubjects

    fprintf(fid, ...
        ['Subject %02d | correction XYZ %+7.3f %+7.3f %+7.3f mm | ' ...
         'final internal mean %.3f mm | max %.3f mm | ' ...
         'NCC %.5f -> %.5f | Dice %.5f -> %.5f | runtime %.2f s\n'], ...
        subjects(k), ...
        Correction_X_mm(k), ...
        Correction_Y_mm(k), ...
        Correction_Z_mm(k), ...
        Mean_Final_Residual_mm(k), ...
        Max_Final_Residual_mm(k), ...
        Before_NCC(k),After_NCC(k), ...
        Before_Dice(k),After_Dice(k), ...
        Runtime_seconds(k));
end

fprintf(fid,'\nTotal runtime: %.2f seconds\n',totalSeconds);
fprintf(fid,'Canonical registered CTs for Subjects 8,16,20 were replaced.\n');
fprintf(fid,'Their _InternalSphereCorrected.mat transforms were updated.\n');

fclose(fid);

%% Cleanup temporary reference alias
if ~isempty(tempAlias) && isfile(tempAlias)
    delete(tempAlias);
end

fprintf('\n============================================================\n');
fprintf(' TARGETED CORRECTION COMPLETE\n');
fprintf('============================================================\n');
disp(GlobalQC);

fprintf('Internal QC:\n%s\n\n',internalQCPath);
fprintf('Global QC:\n%s\n\n',globalQCPath);
fprintf('Summary:\n%s\n\n',summaryPath);

fprintf('Canonical CTs and corrected transforms updated for 8,16,20.\n');
fprintf('No ROI propagation or PET processing was performed.\n');
fprintf('============================================================\n');

end


%% ============================================================
% Build fixed sphere templates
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

    centerSlice = round(mean(double(s)));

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
    templates{L}.CenterSlice = centerSlice;
    templates{L}.R1 = r1;
    templates{L}.R2 = r2;
    templates{L}.C1 = c1;
    templates{L}.C2 = c2;
    templates{L}.Gradient = gradTemplate;
end

end


%% ============================================================
% Localize selected sphere labels
% =============================================================
function Results = localizeSphereSet( ...
    registeredCT,fixedInfo,templates,labelSet,xySearchMM,zSearchMM)

spacing = double(fixedInfo.PixelDimensions(1:3));

rowSpacingMM = spacing(1);
colSpacingMM = spacing(2);
sliceSpacingMM = spacing(3);

searchRows = ceil(xySearchMM/rowSpacingMM);
searchCols = ceil(xySearchMM/colSpacingMM);
searchSlices = ceil(zSearchMM/sliceSpacingMM);

n = numel(labelSet);

Label = labelSet(:);
ROI = strings(n,1);

Residual_X_mm = nan(n,1);
Residual_Y_mm = nan(n,1);
Residual_Z_mm = nan(n,1);
Residual_3D_mm = nan(n,1);
Local_NCC = nan(n,1);
Best_Slice = nan(n,1);
Search_HitBoundary = false(n,1);

for q = 1:n

    L = labelSet(q);
    T = templates{L};

    ROI(q) = string(T.Name);
    templateGrad = T.Gradient;

    z1 = max(1,T.CenterSlice-searchSlices);
    z2 = min(size(registeredCT,3),T.CenterSlice+searchSlices);

    bestScore = -Inf;
    bestSlice = NaN;
    bestCenterRow = NaN;
    bestCenterCol = NaN;

    searchR1 = max(1,T.R1-searchRows);
    searchR2 = min(size(registeredCT,1),T.R2+searchRows);

    searchC1 = max(1,T.C1-searchCols);
    searchC2 = min(size(registeredCT,2),T.C2+searchCols);

    for z = z1:z2

        searchRaw = registeredCT( ...
            searchR1:searchR2, ...
            searchC1:searchC2, ...
            z);

        searchGrad = gradientMagnitude2D(searchRaw);

        C = normxcorr2(templateGrad,searchGrad);

        templateH = size(templateGrad,1);
        templateW = size(templateGrad,2);

        searchH = size(searchGrad,1);
        searchW = size(searchGrad,2);

        % Full-template overlap only.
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

        if peakValue>bestScore

            bestScore = peakValue;
            bestSlice = z;
            bestCenterRow = matchedCenterRow;
            bestCenterCol = matchedCenterCol;
        end
    end

    referenceCenterRow = (T.R1+T.R2)/2;
    referenceCenterCol = (T.C1+T.C2)/2;

    dRow = bestCenterRow-referenceCenterRow;
    dCol = bestCenterCol-referenceCenterCol;
    dSlice = bestSlice-T.CenterSlice;

    Residual_X_mm(q) = dCol*colSpacingMM;
    Residual_Y_mm(q) = dRow*rowSpacingMM;
    Residual_Z_mm(q) = dSlice*sliceSpacingMM;

    Residual_3D_mm(q) = sqrt( ...
        Residual_X_mm(q)^2 + ...
        Residual_Y_mm(q)^2 + ...
        Residual_Z_mm(q)^2);

    Local_NCC(q) = bestScore;
    Best_Slice(q) = bestSlice;

    hitZ = bestSlice==z1 || bestSlice==z2;

    maxAllowedRow = searchRows;
    maxAllowedCol = searchCols;

    hitXY = ...
        abs(dRow)>=maxAllowedRow-0.51 || ...
        abs(dCol)>=maxAllowedCol-0.51;

    Search_HitBoundary(q) = hitZ || hitXY;
end

Results = table( ...
    Label,ROI, ...
    Residual_X_mm,Residual_Y_mm,Residual_Z_mm, ...
    Residual_3D_mm,Local_NCC,Best_Slice, ...
    Search_HitBoundary);

end


%% ============================================================
% Save targeted QC images
% =============================================================
function saveQCImages( ...
    fixedCT,finalCT,referenceMask,qcFolder,subjectNumber)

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

finalViews = {
    squeeze(finalCT(:,:,sliceCenter))
    squeeze(finalCT(rowCenter,:,:))'
    squeeze(finalCT(:,colCenter,:))'
    };

viewNames = {'Axial sphere plane','Coronal','Sagittal'};

checkerPath = fullfile( ...
    qcFolder, ...
    sprintf('Subject_%02d_Targeted_Rigid_Checkerboard.png', ...
    subjectNumber));

fusionPath = fullfile( ...
    qcFolder, ...
    sprintf('Subject_%02d_Targeted_Rigid_Fusion.png', ...
    subjectNumber));

differencePath = fullfile( ...
    qcFolder, ...
    sprintf('Subject_%02d_Targeted_Rigid_Difference.png', ...
    subjectNumber));

fig = figure( ...
    'Visible','off','Color','w','Position',[100 100 1500 500]);

tiledlayout(fig,1,3,'Padding','compact','TileSpacing','compact');

for i = 1:3
    nexttile;
    imshowpair(fixedViews{i},finalViews{i},'checkerboard');
    title(viewNames{i});
end

sgtitle(sprintf( ...
    'Subject %d targeted rigid correction â€” checkerboard', ...
    subjectNumber));

exportgraphics(fig,checkerPath,'Resolution',150);
close(fig);

fig = figure( ...
    'Visible','off','Color','w','Position',[100 100 1500 500]);

tiledlayout(fig,1,3,'Padding','compact','TileSpacing','compact');

for i = 1:3
    nexttile;
    imshowpair( ...
        fixedViews{i},finalViews{i}, ...
        'falsecolor','Scaling','joint');
    title(viewNames{i});
end

sgtitle(sprintf( ...
    'Subject %d targeted rigid correction â€” fusion', ...
    subjectNumber));

exportgraphics(fig,fusionPath,'Resolution',150);
close(fig);

fig = figure( ...
    'Visible','off','Color','w','Position',[100 100 1500 500]);

tiledlayout(fig,1,3,'Padding','compact','TileSpacing','compact');

for i = 1:3
    nexttile;
    imagesc(abs(double(fixedViews{i})-double(finalViews{i})));
    axis image off;
    colorbar;
    title(viewNames{i});
end

sgtitle(sprintf( ...
    'Subject %d targeted rigid correction â€” absolute difference', ...
    subjectNumber));

exportgraphics(fig,differencePath,'Resolution',150);
close(fig);

end


%% ============================================================
% Whole-phantom mask
% =============================================================
function mask = makeWholePhantomMask(CT,thresholdHU)

candidate = CT>thresholdHU;
candidate(~isfinite(CT)) = false;

CC = bwconncomp(candidate,26);

assert(CC.NumObjects>0, ...
    'No connected component found for whole-phantom QC.');

componentSizes = cellfun(@numel,CC.PixelIdxList);
[~,largestIndex] = max(componentSizes);

mask = false(size(candidate));
mask(CC.PixelIdxList{largestIndex}) = true;

end


%% ============================================================
% Dice / Jaccard
% =============================================================
function [Dice,Jaccard] = diceJaccard(A,B)

intersectionCount = nnz(A&B);
unionCount = nnz(A|B);

Dice = 2*intersectionCount/(nnz(A)+nnz(B));
Jaccard = intersectionCount/unionCount;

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
% Reference mask loader / binary fallback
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
            sprintf('RIDER_TargetedCorrection_Reference_%d.nii.gz',k));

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
    error('No usable reference mask found.');
end

CC = bwconncomp(binaryMask>0,26);

assert(CC.NumObjects==8, ...
    'Binary reference mask must contain exactly 8 components.');

componentSizes = cellfun(@numel,CC.PixelIdxList);
[~,order] = sort(componentSizes,'descend');

referenceMask = zeros(size(binaryMask));

referenceMask(CC.PixelIdxList{order(1)}) = 1;
referenceMask(CC.PixelIdxList{order(2)}) = 2;
referenceMask(CC.PixelIdxList{order(3)}) = 3;
referenceMask(CC.PixelIdxList{order(6)}) = 4;
referenceMask(CC.PixelIdxList{order(7)}) = 5;
referenceMask(CC.PixelIdxList{order(8)}) = 6;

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
    'In-memory relabeling failed.');

voxelVolumeMM3 = prod( ...
    double(fixedInfo.PixelDimensions(1:3)));

fprintf('Binary reference mask detected; reconstructing labels in memory.\n');

for L = 1:8

    n = nnz(referenceMask==L);
    volumeMM3 = n*voxelVolumeMM3;
    equivDiameter = (6*volumeMM3/pi)^(1/3);

    fprintf('  Label %d : equivalent diameter %.2f mm\n', ...
        L,equivDiameter);
end

fprintf('Source mask was NOT modified.\n\n');

sourcePath = binarySource;
tempAlias = binaryTemp;
modeText = ...
    'binary 0/1 mask relabeled in memory to locked labels 0-8';

end


%% ============================================================
% NCC + MSE
% =============================================================
function [NCC,MSE] = calculateNCCandMSE(A,B)

valid = isfinite(A)&isfinite(B);

a = A(valid);
b = B(valid);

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
% Mutual information
% =============================================================
function MI = calculateMutualInformation(A,B,nBins)

valid = isfinite(A)&isfinite(B);

A = A(valid);
B = B(valid);

if isempty(A)||isempty(B)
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

jointProbability = jointCounts./totalCount;
probabilityA = sum(jointProbability,2);
probabilityB = sum(jointProbability,1);

MI = 0;

for i = 1:nBins
    for j = 1:nBins

        pAB = jointProbability(i,j);

        if pAB>0 && probabilityA(i)>0 && probabilityB(j)>0

            MI = MI+pAB*log2( ...
                pAB/(probabilityA(i)*probabilityB(j)));
        end
    end
end

end

