function Step22_Boundary_Voxel_Fraction()
% Step22_Boundary_Voxel_Fraction
%
% REVISION ANALYSIS (descriptive; reads ROI masks only)
% =====================================================
% Question: how much of each analysis ROI lies on its own boundary on the
% native PET grid? In a very small ROI almost every voxel is a boundary
% voxel, so the S18 boundary-weighted shrinkage behaves close to random
% voxel removal. This script measures that fraction.
%
% INPUT (in this repository, not modified)
%   data/masks/Acquisition_NN/Subject_N_ReferenceMask_On_PET.nii.gz
%       PET-grid label masks, labels 1-6 = 36, 27, 21, 16, 12, 9 mm spheres,
%       labels 7-8 = background ROIs.
%   results/perturbations/ROI_Perturbation_Batch/Results/
%       ROI_AllSubjects_QC_Metrics.xlsx (sheet Label_QC) - used only to
%       confirm that the masks read here are the masks S18 perturbed.
%
% DEFINITIONS
%   Boundary voxel (6-connected): ROI voxel with at least one face
%       neighbour outside the ROI.
%   Boundary voxel (26-connected): ROI voxel with at least one face, edge
%       or corner neighbour outside the ROI.
%   Interior voxel: ROI voxel that is not a boundary voxel.
%
% OUTPUTS (results/output/Revision_Boundary_Voxels/)
%   Boundary_Voxels_ByAcquisition.csv   (20 acquisitions x 8 labels)
%   Boundary_Voxels_Summary_ByLabel.csv (8 labels)
%   Boundary_Voxels_Notes.txt
%
% No PET values are read. No image processing toolbox is required.

clc;

scriptDir = fileparts(mfilename('fullpath'));
repoRoot  = fullfile(scriptDir,'..','..');
maskRoot  = fullfile(repoRoot,'data','masks');
qcFile    = fullfile(repoRoot,'results','perturbations', ...
    'ROI_Perturbation_Batch','Results','ROI_AllSubjects_QC_Metrics.xlsx');
outFolder = fullfile(repoRoot,'results','output','Revision_Boundary_Voxels');
if ~isfolder(outFolder), mkdir(outFolder); end

assert(isfolder(maskRoot),'Mask folder not found: %s',maskRoot);
assert(isfile(qcFile),'S18 QC file not found: %s',qcFile);

roiNames = ["36 mm sphere","27 mm sphere","21 mm sphere","16 mm sphere", ...
    "12 mm sphere","9 mm sphere","Background ROI 7","Background ROI 8"];
diam = [36 27 21 16 12 9 NaN NaN];

fprintf('Step22 boundary-voxel fraction\n');
fprintf('Masks : %s\n\n',maskRoot);

nA = 20; nL = 8;
rows = cell(nA*nL,1); k = 0;
for a = 1:nA
    f = fullfile(maskRoot,sprintf('Acquisition_%02d',a), ...
        sprintf('Subject_%d_ReferenceMask_On_PET.nii.gz',a));
    assert(isfile(f),'Mask not found: %s',f);
    info = niftiinfo(f);
    M = uint8(squeeze(niftiread(info)));
    for L = 1:nL
        BW = (M==L);
        n = nnz(BW);
        assert(n>0,'Label %d empty in acquisition %d.',L,a);
        in6  = interiorMask(BW,6);
        in26 = interiorMask(BW,26);
        k = k+1;
        rows{k} = table(a,L,roiNames(L),diam(L),n, ...
            n-nnz(in6),nnz(in6),100*(n-nnz(in6))/n, ...
            n-nnz(in26),nnz(in26),100*(n-nnz(in26))/n, ...
            'VariableNames',{'Acquisition','Label','ROI','Diameter_mm', ...
            'PETVoxels','Boundary6_Voxels','Interior6_Voxels', ...
            'Boundary6_percent','Boundary26_Voxels','Interior26_Voxels', ...
            'Boundary26_percent'});
    end
end
A = vertcat(rows{:});

%% Check: same masks as S18 (clean voxel counts)
Q = readtable(qcFile,'Sheet','Label_QC','TextType','string', ...
    'VariableNamingRule','preserve');
[g,s,l] = findgroups(Q.Subject,Q.Label);
cleanQ = splitapply(@(v) v(1),Q.CleanVoxelCount,g);
nCompared = 0; nMismatch = 0;
for i = 1:numel(s)
    r = A.Acquisition==s(i) & A.Label==l(i);
    assert(nnz(r)==1);
    nCompared = nCompared+1;
    if A.PETVoxels(r)~=cleanQ(i), nMismatch = nMismatch+1; end
end
maskCheckPass = (nMismatch==0);

%% Summary by label
S = table();
for L = 1:nL
    r = A.Label==L;
    S = [S; table(L,roiNames(L),diam(L), ...
        median(A.PETVoxels(r)),min(A.PETVoxels(r)),max(A.PETVoxels(r)), ...
        median(A.Interior6_Voxels(r)),min(A.Interior6_Voxels(r)),max(A.Interior6_Voxels(r)), ...
        median(A.Boundary6_percent(r)),min(A.Boundary6_percent(r)),max(A.Boundary6_percent(r)), ...
        median(A.Boundary26_percent(r)),min(A.Boundary26_percent(r)),max(A.Boundary26_percent(r)), ...
        'VariableNames',{'Label','ROI','Diameter_mm', ...
        'PETVoxels_Median','PETVoxels_Min','PETVoxels_Max', ...
        'Interior6_Median','Interior6_Min','Interior6_Max', ...
        'Boundary6_percent_Median','Boundary6_percent_Min','Boundary6_percent_Max', ...
        'Boundary26_percent_Median','Boundary26_percent_Min','Boundary26_percent_Max'})]; %#ok<AGROW>
end

writetable(A,fullfile(outFolder,'Boundary_Voxels_ByAcquisition.csv'));
writetable(S,fullfile(outFolder,'Boundary_Voxels_Summary_ByLabel.csv'));

fid = fopen(fullfile(outFolder,'Boundary_Voxels_Notes.txt'),'w');
fprintf(fid,'STEP22 BOUNDARY-VOXEL FRACTION (revision, descriptive)\n');
fprintf(fid,'Generated: %s\nMATLAB: %s\n',datestr(now,'yyyy-mm-dd HH:MM:SS'),version);
fprintf(fid,'Masks: %s\n\n',maskRoot);
fprintf(fid,'Boundary (6-connected): ROI voxel with >=1 face neighbour outside the ROI.\n');
fprintf(fid,'Boundary (26-connected): ROI voxel with >=1 face/edge/corner neighbour outside the ROI.\n\n');
fprintf(fid,'%s: mask voxel counts equal S18 clean voxel counts (%d acquisition x label pairs, %d mismatches)\n', ...
    passFail(maskCheckPass),nCompared,nMismatch);
fclose(fid);

fprintf('%s: masks match S18 clean voxel counts (%d pairs, %d mismatches)\n\n', ...
    passFail(maskCheckPass),nCompared,nMismatch);
fprintf('%-17s %8s %16s %20s\n','ROI','voxels','interior(6) vox','boundary(6) %');
for i = 1:height(S)
    fprintf('%-17s %8.0f %7.0f [%d-%d] %8.1f [%.1f-%.1f]\n',S.ROI(i), ...
        S.PETVoxels_Median(i),S.Interior6_Median(i),S.Interior6_Min(i), ...
        S.Interior6_Max(i),S.Boundary6_percent_Median(i), ...
        S.Boundary6_percent_Min(i),S.Boundary6_percent_Max(i));
end
fprintf('\nDone. Files written to:\n  %s\n',outFolder);
end

% -------------------------------------------------------------------------
function inner = interiorMask(BW,conn)
% Interior voxels: all neighbours (6 or 26) are inside BW. Outside the
% array counts as outside the ROI.
sz = size(BW);
P = false(sz+2);
P(2:end-1,2:end-1,2:end-1) = BW;
inner = BW;
if conn==6
    offs = [1 0 0;-1 0 0;0 1 0;0 -1 0;0 0 1;0 0 -1];
else
    [d1,d2,d3] = ndgrid(-1:1,-1:1,-1:1);
    offs = [d1(:) d2(:) d3(:)];
    offs(all(offs==0,2),:) = [];
end
for k = 1:size(offs,1)
    o = offs(k,:);
    inner = inner & P((2:sz(1)+1)+o(1),(2:sz(2)+1)+o(2),(2:sz(3)+1)+o(3));
end
end

function s = passFail(tf)
if tf, s = 'PASS'; else, s = 'FAIL'; end
end
