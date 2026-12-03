function S09_Resample_CT_To_PET_QC()
% Native CT -> native PET grid for Subjects 1-20.
% CT is sampled with linear interpolation using NIfTI world coordinates.
% PET image values are never modified.
% Old Subject_N_CT_Rigid_Resampled_To_PET.nii.gz files are deleted only
% after the new direct native-CT-on-native-PET output passes QC.
%
% New output:
%   Raw data\Subject N\PET\Subject_N_CT_Resampled_To_NativePET.nii.gz
%
% QC output:
%   output\PET_Quantification\Alignment_QC_All20
%
% QC:
%   - matrix, spacing, affine match native PET
%   - PET-grid physical coverage by native CT
%   - coverage of PET-space ROI labels 1-8 by CT
%   - descriptive PET/CT mutual information
%   - per-label CT HU summaries
%   - CT/PET fusion + ROI overlay PNG
%
% No rigid transform is applied again here.
% No arbitrary numerical pass/fail threshold is imposed for MI/coverage.

clc;
close all;
totalTimer = tic;

projectRoot = 'I:\1.Rider Project';
dataRoot = fullfile(projectRoot,'Raw data');
qcFolder = fullfile(projectRoot,'output','PET_Quantification','Alignment_QC_All20');

assert(isfolder(projectRoot),'Project root not found:\n%s',projectRoot);
assert(isfolder(qcFolder), ...
    'Existing QC folder not found:\n%s',qcFolder);

subjectQCPath = fullfile(qcFolder,'NativeCT_On_NativePET_Subject_QC_All20.csv');
labelQCPath = fullfile(qcFolder,'NativeCT_On_NativePET_Label_QC_All20.csv');
summaryPath = fullfile(qcFolder,'NativeCT_On_NativePET_QC_Summary.txt');

fprintf('\n============================================================\n');
fprintf(' NATIVE CT -> NATIVE PET GRID â€” ALL 20 SUBJECTS\n');
fprintf('============================================================\n');
fprintf('CT source       : same-subject native CT\n');
fprintf('PET grid        : same-subject native PET\n');
fprintf('CT interpolation: linear\n');
fprintf('Rigid transform : NOT applied again\n');
fprintf('PET files       : READ ONLY / unchanged\n');
fprintf('QC folder       : %s\n',qcFolder);
fprintf('============================================================\n\n');

%% Preflight
for s = 1:20
    ctPath = fullfile(dataRoot,sprintf('Subject %d',s),'CT',sprintf('Subject_%d_CT.nii.gz',s));
    petPath = fullfile(dataRoot,sprintf('Subject %d',s),'PET',sprintf('Subject_%d_PET.nii.gz',s));
    maskPath = fullfile(dataRoot,sprintf('Subject %d',s),'PET',sprintf('Subject_%d_ReferenceMask_On_PET.nii.gz',s));
    assert(isfile(ctPath),'Missing CT for Subject %d',s);
    assert(isfile(petPath),'Missing PET for Subject %d',s);
    assert(isfile(maskPath),'Missing corrected PET mask for Subject %d',s);
end
fprintf('PREFLIGHT PASS: CT, PET and corrected PET masks found for 20/20.\n\n');

%% Subject-level outputs
Subject = (1:20)';
MatrixMatch = false(20,1);
SpacingMatch = false(20,1);
AffineMatch = false(20,1);
PETGrid_CTCoverage_percent = nan(20,1);
Minimum_ROI_CTCoverage_percent = nan(20,1);
All_ROIs_FullyCovered = false(20,1);
PET_CT_MI_bits = nan(20,1);
OldRigidDeleted_CTFolder = false(20,1);
OldRigidDeleted_PETFolder = false(20,1);
ExistingNewOutput_Replaced = false(20,1);
Runtime_seconds = nan(20,1);

%% Label-level outputs
nRows = 20*8;
LabelSubject = zeros(nRows,1);
LabelNumber = zeros(nRows,1);
LabelName = strings(nRows,1);
ROI_VoxelCount_OnPET = zeros(nRows,1);
ROI_CT_Coverage_percent = nan(nRows,1);
Mean_CT_HU_OnPET = nan(nRows,1);
Median_CT_HU_OnPET = nan(nRows,1);
Min_CT_HU_OnPET = nan(nRows,1);
Max_CT_HU_OnPET = nan(nRows,1);
Std_CT_HU_OnPET = nan(nRows,1);

names = {
    '36 mm sphere'
    '27 mm sphere'
    '21 mm sphere'
    '16 mm sphere'
    '12 mm sphere'
    '9 mm sphere'
    '20 mm background center'
    '20 mm background other'
    };

row = 0;

for s = 1:20

    subjectTimer = tic;

    fprintf('\n============================================================\n');
    fprintf(' SUBJECT %02d / 20\n',s);
    fprintf('============================================================\n');

    ctFolder = fullfile(dataRoot,sprintf('Subject %d',s),'CT');
    petFolder = fullfile(dataRoot,sprintf('Subject %d',s),'PET');

    ctPath = fullfile(ctFolder,sprintf('Subject_%d_CT.nii.gz',s));
    petPath = fullfile(petFolder,sprintf('Subject_%d_PET.nii.gz',s));
    maskPath = fullfile(petFolder,sprintf('Subject_%d_ReferenceMask_On_PET.nii.gz',s));

    outputBase = fullfile(petFolder,sprintf('Subject_%d_CT_Resampled_To_NativePET',s));
    outputGz = [outputBase '.nii.gz'];

    tempBase = fullfile(petFolder,sprintf('Subject_%d_CT_Resampled_To_NativePET_NEW_TEMP',s));
    tempGz = [tempBase '.nii.gz'];

    oldCTFolder = fullfile(ctFolder,sprintf('Subject_%d_CT_Rigid_Resampled_To_PET.nii.gz',s));
    oldPETFolder = fullfile(petFolder,sprintf('Subject_%d_CT_Rigid_Resampled_To_PET.nii.gz',s));

    if isfile(tempGz), delete(tempGz); end

    %% Load CT / PET / corrected PET mask
    ctInfo = niftiinfo(ctPath);
    ct = double(squeeze(niftiread(ctInfo)));
    assert(ndims(ct)==3,'Subject %d CT must be 3-D.',s);
    assert(~isempty(ctInfo.Transform),'Subject %d CT lacks NIfTI affine.',s);

    finiteCT = ct(isfinite(ct));
    assert(~isempty(finiteCT),'Subject %d CT has no finite values.',s);
    fillValue = min(finiteCT);

    petInfo = niftiinfo(petPath);
    pet = double(squeeze(niftiread(petInfo)));
    assert(ndims(pet)==3,'Subject %d PET must be 3-D.',s);
    assert(~isempty(petInfo.Transform),'Subject %d PET lacks NIfTI affine.',s);

    petMaskInfo = niftiinfo(maskPath);
    petMask = uint8(squeeze(niftiread(petMaskInfo)));

    assert(isequal(size(petMask),size(pet)), ...
        'Subject %d PET mask matrix differs from PET.',s);
    assert(max(abs(double(petMaskInfo.PixelDimensions(1:3))-double(petInfo.PixelDimensions(1:3))))<1e-6, ...
        'Subject %d PET mask spacing differs from PET.',s);
    assert(max(abs(double(petMaskInfo.Transform.T(:))-double(petInfo.Transform.T(:))))<1e-4, ...
        'Subject %d PET mask affine differs from PET.',s);
    assert(all(ismember(1:8,unique(double(petMask(:)))')), ...
        'Subject %d PET mask does not contain all labels 1-8.',s);

    %% PET intrinsic -> world -> native CT intrinsic
    petSize = size(pet);
    [pr,pc,pz] = ndgrid(1:petSize(1),1:petSize(2),1:petSize(3));

    [wx,wy,wz] = transformPointsForward( ...
        petInfo.Transform,double(pc(:)),double(pr(:)),double(pz(:)));

    [ctx,cty,ctz] = transformPointsInverse( ...
        ctInfo.Transform,wx,wy,wz);

    validVector = ...
        ctx>=1 & ctx<=size(ct,2) & ...
        cty>=1 & cty<=size(ct,1) & ...
        ctz>=1 & ctz<=size(ct,3);

    coverageMask = reshape(validVector,petSize);

    PETGrid_CTCoverage_percent(s) = ...
        100*nnz(coverageMask)/numel(coverageMask);

    %% Linear CT sampling onto PET grid
    sampled = interpn(ct,cty,ctx,ctz,'linear',fillValue);
    ctOnPET = single(reshape(sampled,petSize));

    %% ROI coverage and HU summary
    roiCoverage = nan(8,1);

    for L = 1:8
        row = row+1;
        roi = petMask==L;
        nROI = nnz(roi);
        assert(nROI>0,'Subject %d label %d empty on PET.',s,L);

        nCovered = nnz(roi & coverageMask);
        roiCoverage(L) = 100*nCovered/nROI;

        vals = double(ctOnPET(roi & coverageMask));
        vals = vals(isfinite(vals));
        assert(~isempty(vals),'Subject %d label %d has no covered CT samples.',s,L);

        LabelSubject(row) = s;
        LabelNumber(row) = L;
        LabelName(row) = names{L};
        ROI_VoxelCount_OnPET(row) = nROI;
        ROI_CT_Coverage_percent(row) = roiCoverage(L);
        Mean_CT_HU_OnPET(row) = mean(vals);
        Median_CT_HU_OnPET(row) = median(vals);
        Min_CT_HU_OnPET(row) = min(vals);
        Max_CT_HU_OnPET(row) = max(vals);
        Std_CT_HU_OnPET(row) = std(vals);
    end

    Minimum_ROI_CTCoverage_percent(s) = min(roiCoverage);
    All_ROIs_FullyCovered(s) = all(abs(roiCoverage-100)<1e-12);

    %% Descriptive PET/CT mutual information
    validMI = coverageMask & isfinite(pet) & isfinite(double(ctOnPET));
    PET_CT_MI_bits(s) = mutualInformation64(pet(validMI),double(ctOnPET(validMI)));

    %% Save temporary output using exact PET geometry
    outInfo = petInfo;
    outInfo.Datatype = 'single';
    outInfo.BitsPerPixel = 32;
    if isfield(outInfo,'MultiplicativeScaling'), outInfo.MultiplicativeScaling = 1; end
    if isfield(outInfo,'AdditiveOffset'), outInfo.AdditiveOffset = 0; end
    if isfield(outInfo,'Description')
        outInfo.Description = sprintf('S%02d native CT on native PET grid; world-coordinate linear',s);
    end

    niftiwrite(ctOnPET,tempBase,outInfo,'Compressed',true);
    assert(isfile(tempGz),'Subject %d temporary CT-on-PET not saved.',s);

    %% Reload and grid QC
    savedInfo = niftiinfo(tempGz);
    savedCT = single(squeeze(niftiread(savedInfo)));

    MatrixMatch(s) = isequal(savedInfo.ImageSize,petInfo.ImageSize) && isequal(size(savedCT),size(pet));
    SpacingMatch(s) = max(abs(double(savedInfo.PixelDimensions(1:3))-double(petInfo.PixelDimensions(1:3))))<1e-6;
    AffineMatch(s) = max(abs(double(savedInfo.Transform.T(:))-double(petInfo.Transform.T(:))))<1e-4;

    assert(MatrixMatch(s),'Subject %d matrix QC failed.',s);
    assert(SpacingMatch(s),'Subject %d spacing QC failed.',s);
    assert(AffineMatch(s),'Subject %d affine QC failed.',s);

    %% Visual QC before file replacement/deletion
    saveQCImage(double(savedCT),pet,petMask,qcFolder,s);

    %% Delete obsolete old rigid CT-on-PET files only now
    if isfile(oldCTFolder)
        delete(oldCTFolder);
        OldRigidDeleted_CTFolder(s) = true;
        fprintf('Deleted obsolete CT-folder rigid CT-on-PET.\n');
    end

    if isfile(oldPETFolder)
        delete(oldPETFolder);
        OldRigidDeleted_PETFolder(s) = true;
        fprintf('Deleted obsolete PET-folder rigid CT-on-PET.\n');
    end

    %% Replace any older direct output only now
    if isfile(outputGz)
        delete(outputGz);
        ExistingNewOutput_Replaced(s) = true;
    end

    movefile(tempGz,outputGz);
    assert(isfile(outputGz),'Subject %d final CT-on-PET replacement failed.',s);

    Runtime_seconds(s) = toc(subjectTimer);

    fprintf('Matrix match            : PASS\n');
    fprintf('Spacing match           : PASS\n');
    fprintf('Affine match            : PASS\n');
    fprintf('PET-grid CT coverage    : %.4f %%\n',PETGrid_CTCoverage_percent(s));
    fprintf('Minimum ROI CT coverage : %.4f %%\n',Minimum_ROI_CTCoverage_percent(s));
    fprintf('PET/CT MI               : %.6f bits\n',PET_CT_MI_bits(s));
    fprintf('Runtime                 : %.2f s\n',Runtime_seconds(s));
    fprintf('Saved:\n%s\n',outputGz);

    %% Rolling QC
    c = 1:s;

    SubjectQC = table( ...
        Subject(c),MatrixMatch(c),SpacingMatch(c),AffineMatch(c), ...
        PETGrid_CTCoverage_percent(c),Minimum_ROI_CTCoverage_percent(c), ...
        All_ROIs_FullyCovered(c),PET_CT_MI_bits(c), ...
        OldRigidDeleted_CTFolder(c),OldRigidDeleted_PETFolder(c), ...
        ExistingNewOutput_Replaced(c),Runtime_seconds(c), ...
        'VariableNames',{ ...
        'Subject','MatrixMatch','SpacingMatch','AffineMatch', ...
        'PETGrid_CTCoverage_percent','Minimum_ROI_CTCoverage_percent', ...
        'All_ROIs_FullyCovered','PET_CT_MI_bits', ...
        'OldRigidDeleted_CTFolder','OldRigidDeleted_PETFolder', ...
        'ExistingNewOutput_Replaced','Runtime_seconds'});
    writetable(SubjectQC,subjectQCPath);

    validRows = LabelSubject>0;
    LabelQC = table( ...
        LabelSubject(validRows),LabelNumber(validRows),LabelName(validRows), ...
        ROI_VoxelCount_OnPET(validRows),ROI_CT_Coverage_percent(validRows), ...
        Mean_CT_HU_OnPET(validRows),Median_CT_HU_OnPET(validRows), ...
        Min_CT_HU_OnPET(validRows),Max_CT_HU_OnPET(validRows), ...
        Std_CT_HU_OnPET(validRows), ...
        'VariableNames',{ ...
        'Subject','Label','ROI','ROI_VoxelCount_OnPET', ...
        'ROI_CT_Coverage_percent','Mean_CT_HU_OnPET', ...
        'Median_CT_HU_OnPET','Min_CT_HU_OnPET','Max_CT_HU_OnPET', ...
        'Std_CT_HU_OnPET'});
    writetable(LabelQC,labelQCPath);
end

%% Final tables
SubjectQC = table( ...
    Subject,MatrixMatch,SpacingMatch,AffineMatch, ...
    PETGrid_CTCoverage_percent,Minimum_ROI_CTCoverage_percent, ...
    All_ROIs_FullyCovered,PET_CT_MI_bits, ...
    OldRigidDeleted_CTFolder,OldRigidDeleted_PETFolder, ...
    ExistingNewOutput_Replaced,Runtime_seconds);

LabelQC = table( ...
    LabelSubject,LabelNumber,LabelName,ROI_VoxelCount_OnPET, ...
    ROI_CT_Coverage_percent,Mean_CT_HU_OnPET,Median_CT_HU_OnPET, ...
    Min_CT_HU_OnPET,Max_CT_HU_OnPET,Std_CT_HU_OnPET);

writetable(SubjectQC,subjectQCPath);
writetable(LabelQC,labelQCPath);

%% Summary
totalSeconds = toc(totalTimer);

fid = fopen(summaryPath,'w');
assert(fid~=-1,'Could not create summary.');

fprintf(fid,'RIDER NATIVE CT -> NATIVE PET GRID QC â€” ALL 20\n');
fprintf(fid,'===============================================\n\n');
fprintf(fid,'CT source: same-subject native CT.\n');
fprintf(fid,'PET grid: same-subject native PET.\n');
fprintf(fid,'Mapping: PET intrinsic -> world -> native CT intrinsic.\n');
fprintf(fid,'CT interpolation: linear.\n');
fprintf(fid,'Rigid transform reapplied: no.\n');
fprintf(fid,'Native PET files modified: no.\n');
fprintf(fid,'Corrected PET-space ROI masks modified: no.\n');
fprintf(fid,'No arbitrary numerical pass/fail threshold for MI/coverage.\n\n');

for s = 1:20
    fprintf(fid, ...
        ['Subject %02d | matrix %d | spacing %d | affine %d | ' ...
         'PET-grid CT coverage %.4f%% | min ROI coverage %.4f%% | ' ...
         'all ROIs fully covered %d | PET/CT MI %.6f bits | runtime %.2f s\n'], ...
        s,MatrixMatch(s),SpacingMatch(s),AffineMatch(s), ...
        PETGrid_CTCoverage_percent(s),Minimum_ROI_CTCoverage_percent(s), ...
        All_ROIs_FullyCovered(s),PET_CT_MI_bits(s),Runtime_seconds(s));
end

fprintf(fid,'\nOVERALL\n');
fprintf(fid,'Matrix matches: %d / 20\n',nnz(MatrixMatch));
fprintf(fid,'Spacing matches: %d / 20\n',nnz(SpacingMatch));
fprintf(fid,'Affine matches: %d / 20\n',nnz(AffineMatch));
fprintf(fid,'Mean PET-grid CT coverage: %.4f%%\n',mean(PETGrid_CTCoverage_percent,'omitnan'));
fprintf(fid,'Minimum PET-grid CT coverage: %.4f%%\n',min(PETGrid_CTCoverage_percent,[],'omitnan'));
fprintf(fid,'Minimum ROI CT coverage across all labels: %.4f%%\n',min(ROI_CT_Coverage_percent,[],'omitnan'));
fprintf(fid,'Subjects with all ROI voxels fully CT-covered: %d / 20\n',nnz(All_ROIs_FullyCovered));
fprintf(fid,'Mean PET/CT MI: %.6f bits\n',mean(PET_CT_MI_bits,'omitnan'));
fprintf(fid,'Old rigid CT-on-PET deleted from CT folders: %d\n',nnz(OldRigidDeleted_CTFolder));
fprintf(fid,'Old rigid CT-on-PET deleted from PET folders: %d\n',nnz(OldRigidDeleted_PETFolder));
fprintf(fid,'Total runtime: %.2f seconds\n',totalSeconds);
fprintf(fid,'\nNative PET and corrected PET masks were not modified.\n');
fclose(fid);

fprintf('\n============================================================\n');
fprintf(' NATIVE CT -> NATIVE PET COMPLETE â€” SUBJECTS 1-20\n');
fprintf('============================================================\n');
fprintf('Matrix matches                 : %d / 20\n',nnz(MatrixMatch));
fprintf('Spacing matches                : %d / 20\n',nnz(SpacingMatch));
fprintf('Affine matches                 : %d / 20\n',nnz(AffineMatch));
fprintf('Mean PET-grid CT coverage      : %.4f %%\n',mean(PETGrid_CTCoverage_percent,'omitnan'));
fprintf('Minimum PET-grid CT coverage   : %.4f %%\n',min(PETGrid_CTCoverage_percent,[],'omitnan'));
fprintf('Minimum ROI CT coverage        : %.4f %%\n',min(ROI_CT_Coverage_percent,[],'omitnan'));
fprintf('All ROIs fully covered subjects: %d / 20\n',nnz(All_ROIs_FullyCovered));
fprintf('Mean PET/CT MI                 : %.6f bits\n',mean(PET_CT_MI_bits,'omitnan'));
fprintf('Total runtime                  : %.2f s\n\n',totalSeconds);
fprintf('Subject QC:\n%s\n\n',subjectQCPath);
fprintf('Label QC:\n%s\n\n',labelQCPath);
fprintf('Summary:\n%s\n\n',summaryPath);
fprintf('Old rigid CT-on-PET files were deleted where found.\n');
fprintf('Native PET and corrected PET masks remain unchanged.\n');
fprintf('============================================================\n');

end


function MI = mutualInformation64(A,B)

A = double(A(:));
B = double(B(:));
valid = isfinite(A)&isfinite(B);
A = A(valid);
B = B(valid);

if isempty(A)||isempty(B)
    MI = NaN;
    return;
end

if max(A)<=min(A) || max(B)<=min(B)
    MI = 0;
    return;
end

nBins = 64;
edgesA = linspace(min(A),max(A),nBins+1);
edgesB = linspace(min(B),max(B),nBins+1);
joint = histcounts2(A,B,edgesA,edgesB);

if sum(joint(:))==0
    MI = NaN;
    return;
end

P = joint./sum(joint(:));
PA = sum(P,2);
PB = sum(P,1);

MI = 0;
for i = 1:nBins
    for j = 1:nBins
        if P(i,j)>0 && PA(i)>0 && PB(j)>0
            MI = MI + P(i,j)*log2(P(i,j)/(PA(i)*PB(j)));
        end
    end
end

end


function saveQCImage(ctOnPET,pet,petMask,qcFolder,s)

foreground = petMask>0;
assert(any(foreground(:)),'Subject %d PET mask is empty.',s);

axialCounts = squeeze(sum(sum(foreground,1),2));
[~,z] = max(axialCounts);

coronalCounts = squeeze(sum(sum(foreground,1),3));
[~,r] = max(coronalCounts);

sagittalCounts = squeeze(sum(sum(foreground,2),3));
[~,c] = max(sagittalCounts);

ctViews = {
    squeeze(ctOnPET(:,:,z))
    squeeze(ctOnPET(r,:,:))'
    squeeze(ctOnPET(:,c,:))'
    };

petViews = {
    squeeze(pet(:,:,z))
    squeeze(pet(r,:,:))'
    squeeze(pet(:,c,:))'
    };

maskViews = {
    squeeze(petMask(:,:,z))
    squeeze(petMask(r,:,:))'
    squeeze(petMask(:,c,:))'
    };

names = {'Axial','Coronal','Sagittal'};

fig = figure('Visible','off','Color','w','Position',[100 100 1500 900]);
tiledlayout(fig,2,3,'Padding','compact','TileSpacing','compact');

for i = 1:3
    ctGray = mat2gray(double(ctViews{i}),[-400 400]);

    p = double(petViews{i});
    fp = p(isfinite(p));
    if isempty(fp) || max(fp)==min(fp)
        petGray = zeros(size(p));
    else
        petGray = mat2gray(p,[min(fp) max(fp)]);
    end

    nexttile(i);
    imshowpair(ctGray,petGray,'falsecolor','Scaling','joint');
    title(sprintf('%s CT/PET fusion',names{i}));
end

for i = 1:3
    ctGray = mat2gray(double(ctViews{i}),[-400 400]);
    M = uint8(maskViews{i});
    labs = unique(M(:));
    labs = labs(labs>0);

    nexttile(3+i);

    if isempty(labs)
        imshow(ctGray);
    else
        rgb = labeloverlay(ctGray,M,'Transparency',0.60,'IncludedLabels',labs);
        imshow(rgb);
    end

    title(sprintf('%s PET ROI labels on CT',names{i}));
end

sgtitle(sprintf('Subject %d native CT on native PET â€” QC',s));

pngPath = fullfile(qcFolder,sprintf('Subject_%02d_NativeCT_On_NativePET_QC.png',s));
exportgraphics(fig,pngPath,'Resolution',160);
close(fig);

end

