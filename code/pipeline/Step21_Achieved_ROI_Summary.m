function Step21_Achieved_ROI_Summary()
% Step21_Achieved_ROI_Summary
%
% REVISION ANALYSIS (descriptive; no new perturbations)
% =====================================================
% Summarizes the ROI-perturbation masks that were ACTUALLY generated in
% step S18, so that the hot-sphere and background ROI results can be read
% against the achieved (not only the requested) volume change.
%
% INPUT (existing S18 output, not modified)
%   results/perturbations/ROI_Perturbation_Batch/Results/
%       ROI_AllSubjects_QC_Metrics.xlsx, sheet "Label_QC"
%   One row per acquisition x realization x perturbed label.
%
% OUTPUTS (new folder results/output/Revision_Achieved_ROI/)
%   Achieved_ROI_Summary.csv
%       One row per experiment x direction x severity x label (48 rows):
%       baseline PET voxels (median, range), requested change, achieved
%       change (mean, SD, min, max), masks identical to the clean mask
%       (Dice = 1), masks with unchanged voxel count, Dice and centroid
%       shift.
%   Baseline_PET_VoxelCounts_ByLabel.csv
%       Baseline (clean) PET voxel counts per label across 20 acquisitions.
%   Baseline_PET_VoxelCounts_9mm_ByAcquisition.csv
%       Baseline PET voxel count of the 9-mm ROI (label 6) per acquisition.
%   Achieved_ROI_Summary_Notes.txt
%       Run record and the checks that were passed.
%
% Run from anywhere: the repository root is found from this file's
% location (code/pipeline/). To use another layout, set inputFile below.
%
% No images are read. No PET processing. Descriptive summaries only.

clc;

%% Paths
scriptDir = fileparts(mfilename('fullpath'));
repoRoot  = fullfile(scriptDir,'..','..');

inputFile = fullfile(repoRoot,'results','perturbations', ...
    'ROI_Perturbation_Batch','Results','ROI_AllSubjects_QC_Metrics.xlsx');
outFolder = fullfile(repoRoot,'results','output','Revision_Achieved_ROI');

assert(isfile(inputFile), ...
    'Input not found:\n  %s\nSet inputFile at the top of this script.', inputFile);
if ~isfolder(outFolder), mkdir(outFolder); end

fprintf('Step21 achieved-ROI summary\n');
fprintf('Input : %s\n', inputFile);
fprintf('Output: %s\n\n', outFolder);

%% Read
T = readtable(inputFile,'Sheet','Label_QC','TextType','string', ...
    'VariableNamingRule','preserve');

required = ["Label","CleanVoxelCount","PerturbedVoxelCount", ...
    "RequestedVolumeChange_percent","AchievedVolumeChange_percent", ...
    "Dice","CentroidDisplacement_mm","Subject","Experiment", ...
    "Severity","PerturbationType","Realization"];
missing = setdiff(required,string(T.Properties.VariableNames));
assert(isempty(missing),'Missing columns: %s',strjoin(missing,', '));

labelNames = containers.Map( ...
    {1,2,3,4,5,6,7,8}, ...
    {'36 mm sphere','27 mm sphere','21 mm sphere','16 mm sphere', ...
     '12 mm sphere','9 mm sphere','Background ROI 7','Background ROI 8'});
labelDiam = [36 27 21 16 12 9 NaN NaN];

%% Checks on the input
checks = strings(0,1);

subjects = unique(T.Subject);
assert(isequal(subjects(:)',1:20),'Expected acquisitions 1-20.');
checks(end+1) = "Acquisitions are 1-20";

assert(height(T)==9600,'Expected 9600 Label_QC rows, found %d.',height(T));
checks(end+1) = "Label_QC has 9600 rows";

% Clean voxel count must be constant within acquisition x label
[gSL,sSL,lSL] = findgroups(T.Subject,T.Label);
nClean = splitapply(@(v) numel(unique(v)),T.CleanVoxelCount,gSL);
assert(all(nClean==1), ...
    'Clean voxel count varies within an acquisition x label.');
checks(end+1) = "Clean voxel count constant within each acquisition x label";

cleanSL = splitapply(@(v) v(1),T.CleanVoxelCount,gSL);

%% Baseline PET voxel counts by label
labels = unique(lSL)';
B = table();
for L = labels
    v  = cleanSL(lSL==L);
    sv = sSL(lSL==L);
    [mn,iMin] = min(v);
    [mx,iMax] = max(v);
    B = [B; table(L,string(labelNames(L)),labelDiam(L),numel(v), ...
        median(v),mn,sv(iMin),mx,sv(iMax), ...
        'VariableNames',{'Label','ROI','Diameter_mm','NAcquisitions', ...
        'PETVoxels_Median','PETVoxels_Min','Acquisition_Min', ...
        'PETVoxels_Max','Acquisition_Max'})]; %#ok<AGROW>
end
writetable(B,fullfile(outFolder,'Baseline_PET_VoxelCounts_ByLabel.csv'));

% 9-mm ROI per acquisition
idx9 = lSL==6;
B9 = table(sSL(idx9),cleanSL(idx9), ...
    'VariableNames',{'Acquisition','PETVoxels_9mm'});
B9 = sortrows(B9,'Acquisition');
writetable(B9,fullfile(outFolder,'Baseline_PET_VoxelCounts_9mm_ByAcquisition.csv'));

%% Achieved-change summary
sevOrder = ["Moderate","High","Very_High"];
[g,exper,dirn,sev,lab] = findgroups(T.Experiment,T.PerturbationType, ...
    T.Severity,T.Label);

nG = max(g);
S = table();
for k = 1:nG
    r = g==k;
    ach   = T.AchievedVolumeChange_percent(r);
    req   = unique(T.RequestedVolumeChange_percent(r));
    clean = T.CleanVoxelCount(r);
    pert  = T.PerturbedVoxelCount(r);
    dice  = T.Dice(r);
    cdisp = T.CentroidDisplacement_mm(r);

    assert(numel(req)==1,'Requested change not unique in group %d.',k);
    assert(nnz(r)==200,'Group %d has %d rows, expected 200.',k,nnz(r));

    identical = dice>=1-1e-12;
    sameCount = pert==clean;
    % Baseline voxels for this label across the 20 acquisitions
    cl20 = cleanSL(lSL==lab(k));

    S = [S; table(exper(k),dirn(k),sev(k),lab(k), ...
        string(labelNames(lab(k))),labelDiam(lab(k)), ...
        median(cl20),min(cl20),max(cl20), ...
        req,nnz(r), ...
        mean(ach),std(ach),min(ach),max(ach), ...
        nnz(identical),100*nnz(identical)/nnz(r), ...
        nnz(sameCount),100*nnz(sameCount)/nnz(r), ...
        median(dice),min(dice),median(cdisp),max(cdisp), ...
        'VariableNames',{'Experiment','Direction','Severity','Label', ...
        'ROI','Diameter_mm', ...
        'BaselinePETVoxels_Median','BaselinePETVoxels_Min','BaselinePETVoxels_Max', ...
        'RequestedChange_percent','NMasks', ...
        'AchievedChange_Mean_percent','AchievedChange_SD_percent', ...
        'AchievedChange_Min_percent','AchievedChange_Max_percent', ...
        'NIdenticalToClean','IdenticalToClean_percent', ...
        'NSameVoxelCount','SameVoxelCount_percent', ...
        'Dice_Median','Dice_Min', ...
        'CentroidShift_Median_mm','CentroidShift_Max_mm'})]; %#ok<AGROW>
end
checks(end+1) = "Every summary group has 200 masks (20 acquisitions x 10 realizations)";
checks(end+1) = "Requested change is unique within every group";

% Order: experiment (hot first), direction, severity, label
S.SevRank = arrayfun(@(s) find(sevOrder==s),S.Severity);
S.ExpRank = double(S.Experiment~="Hot_Sphere_ROI");
S.DirRank = double(S.Direction~="Shrinkage");
S = sortrows(S,{'ExpRank','DirRank','SevRank','Label'});
S = removevars(S,{'SevRank','ExpRank','DirRank'});

writetable(S,fullfile(outFolder,'Achieved_ROI_Summary.csv'));

%% Notes
fid = fopen(fullfile(outFolder,'Achieved_ROI_Summary_Notes.txt'),'w');
fprintf(fid,'STEP21 ACHIEVED-ROI SUMMARY (revision, descriptive)\n');
fprintf(fid,'Generated: %s\n',datestr(now,'yyyy-mm-dd HH:MM:SS'));
fprintf(fid,'MATLAB: %s\n',version);
fprintf(fid,'Input: %s (sheet Label_QC)\n',inputFile);
fprintf(fid,'Rows read: %d; summary groups: %d\n\n',height(T),height(S));
fprintf(fid,'Definitions\n');
fprintf(fid,'  Achieved change = AchievedVolumeChange_percent from S18 (perturbed vs clean voxel count).\n');
fprintf(fid,'  Identical to clean = Dice = 1 with the clean mask.\n');
fprintf(fid,'  Same voxel count = perturbed voxel count equals clean voxel count.\n');
fprintf(fid,'  Baseline PET voxels = clean PET-grid voxel count of that label across 20 acquisitions.\n');
fprintf(fid,'  SD uses N-1 normalization across the 200 masks of a group.\n\n');
fprintf(fid,'Checks passed\n');
for i = 1:numel(checks), fprintf(fid,'  PASS: %s\n',checks(i)); end
fclose(fid);

%% Console summary
fprintf('Checks passed: %d\n',numel(checks));
fprintf('Summary rows : %d\n',height(S));
fprintf('\nBaseline PET voxels by label (median [min-max]):\n');
for i = 1:height(B)
    fprintf('  %-17s %6.0f [%d-%d]\n',B.ROI(i),B.PETVoxels_Median(i), ...
        B.PETVoxels_Min(i),B.PETVoxels_Max(i));
end
fprintf('\nHot-sphere, very high (28%%) - achieved mean change and identical masks:\n');
h = S(S.Experiment=="Hot_Sphere_ROI" & S.Severity=="Very_High",:);
for i = 1:height(h)
    fprintf('  %-9s %-14s req %+4.0f%%  achieved %+7.2f%%  identical %5.1f%%\n', ...
        h.Direction(i),h.ROI(i),h.RequestedChange_percent(i), ...
        h.AchievedChange_Mean_percent(i),h.IdenticalToClean_percent(i));
end
fprintf('\nDone. Files written to:\n  %s\n',outFolder);
end
