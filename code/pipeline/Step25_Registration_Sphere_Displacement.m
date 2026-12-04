function Step25_Registration_Sphere_Displacement()
% Step25_Registration_Sphere_Displacement
%
% REVISION ANALYSIS (descriptive; existing S17 outputs and ROI masks)
% ===================================================================
% For every registration perturbation of S17, computes the physical
% displacement (mm) of each sphere centre implied by the applied rigid
% transform, and sets it beside the achieved (voxelized) centroid shift
% of the perturbed mask. This shows which severities are within plausible
% PET/CT misregistration and which are stress tests.
%
% Transform convention reproduced from S17 (rigidMaskNearest):
%   rotation pivot = centroid of all labeled voxels of the clean PET mask;
%   R = Rz*Ry*Rx (degrees per axis); forward Pout = R*Pin + t (mm);
%   x = column, y = row, z = slice direction on the native PET grid.
%   Nominal displacement of a centre p (relative to pivot) = |R*p + t - p|.
%
% INPUTS (in this repository, not modified)
%   data/masks/Acquisition_NN/Subject_N_ReferenceMask_On_PET.nii.gz
%   results/perturbations/Registration Perturbation Batch/Results/
%       Registration_AllSubjects_QC_Metrics.xlsx (sheet Label_QC)
%
% OUTPUTS (results/output/Revision_Registration_Displacement/)
%   Sphere_Displacement_ByRealization.csv  (4800 rows)
%   Sphere_Displacement_Summary.csv        (severity x label)
%   Transform_Magnitude_Summary.csv        (severity)
%   Registration_Displacement_Notes.txt

clc;

scriptDir = fileparts(mfilename('fullpath'));
repoRoot  = fullfile(scriptDir,'..','..');
maskRoot  = fullfile(repoRoot,'data','masks');
qcFile    = fullfile(repoRoot,'results','perturbations', ...
    'Registration Perturbation Batch','Results','Registration_AllSubjects_QC_Metrics.xlsx');
outDir    = fullfile(repoRoot,'results','output','Revision_Registration_Displacement');
if ~isfolder(outDir), mkdir(outDir); end
assert(isfile(qcFile),'Not found: %s',qcFile);

fprintf('Step25 registration sphere-centre displacement\n\n');

Q = readtable(qcFile,'Sheet','Label_QC','TextType','string','VariableNamingRule','preserve');
assert(height(Q)==4800,'Expected 4800 Label_QC rows, found %d.',height(Q));

diam = [36 27 21 16 12 9 NaN NaN];
names = ["36 mm sphere","27 mm sphere","21 mm sphere","16 mm sphere", ...
    "12 mm sphere","9 mm sphere","Background ROI 7","Background ROI 8"];

%% Geometry per acquisition: pivot, label centroids (mm, relative to pivot)
P = cell(20,1); cnt = zeros(20,8);
for a = 1:20
    f = fullfile(maskRoot,sprintf('Acquisition_%02d',a), ...
        sprintf('Subject_%d_ReferenceMask_On_PET.nii.gz',a));
    info = niftiinfo(f);
    M = uint8(squeeze(niftiread(info)));
    sp = double(info.PixelDimensions(1:3));      % [row(y) col(x) slice(z)]
    [r,c,z] = ind2sub(size(M),find(M>0));
    piv = [mean(r) mean(c) mean(z)];
    pl = nan(8,3);
    for L = 1:8
        [r,c,z] = ind2sub(size(M),find(M==L));
        cnt(a,L) = numel(r);
        ci = [mean(r) mean(c) mean(z)];
        pl(L,:) = [(ci(2)-piv(2))*sp(2), (ci(1)-piv(1))*sp(1), (ci(3)-piv(3))*sp(3)]; % x,y,z mm
    end
    P{a} = pl;
end

%% Check: same masks as S17
mis = 0;
for i = 1:height(Q)
    if cnt(Q.Subject(i),Q.Label(i)) ~= Q.CleanVoxelCount(i), mis = mis+1; end
end
checks = strings(0,1);
checks(end+1) = sprintf('%s: mask voxel counts equal S17 clean voxel counts (%d rows, %d mismatches)',passFail(mis==0),height(Q),mis);

%% Nominal displacement per row
nomD = nan(height(Q),1); tMagErr = 0;
for i = 1:height(Q)
    t = [Q.TranslationX_mm(i); Q.TranslationY_mm(i); Q.TranslationZ_mm(i)];
    a = deg2rad([Q.RotationX_deg(i) Q.RotationY_deg(i) Q.RotationZ_deg(i)]);
    Rx = [1 0 0; 0 cos(a(1)) -sin(a(1)); 0 sin(a(1)) cos(a(1))];
    Ry = [cos(a(2)) 0 sin(a(2)); 0 1 0; -sin(a(2)) 0 cos(a(2))];
    Rz = [cos(a(3)) -sin(a(3)) 0; sin(a(3)) cos(a(3)) 0; 0 0 1];
    R = Rz*Ry*Rx;
    p = P{Q.Subject(i)}(Q.Label(i),:)';
    nomD(i) = norm(R*p + t - p);
    tMagErr = max(tMagErr,abs(norm(t)-Q.TranslationMagnitude_mm(i)));
end
checks(end+1) = sprintf('%s: translation magnitude reproduces S17 (max diff %.2e mm)',passFail(tMagErr<1e-9),tMagErr);

D = table(Q.Subject,Q.Severity,Q.Realization,Q.Label,names(Q.Label)',diam(Q.Label)', ...
    Q.TranslationMagnitude_mm,Q.RotationVectorMagnitude_deg,nomD,Q.CentroidDisplacement_mm, ...
    Q.Dice,Q.Dice>=1-1e-12,Q.VolumeDifference_percent, ...
    'VariableNames',{'Acquisition','Severity','Realization','Label','ROI','Diameter_mm', ...
    'TranslationMagnitude_mm','RotationMagnitude_deg','NominalCentreDisplacement_mm', ...
    'AchievedCentroidShift_mm','Dice','MaskUnchanged','VolumeDifference_percent'});
writetable(D,fullfile(outDir,'Sphere_Displacement_ByRealization.csv'));

%% Summaries
sev = ["Moderate","High","Very_High"];
S = table();
for s = sev
    for L = 1:8
        r = D(D.Severity==s & D.Label==L,:);
        assert(height(r)==200);
        n = r.NominalCentreDisplacement_mm; ach = r.AchievedCentroidShift_mm;
        rad = diam(L)/2;
        S = [S; table(s,L,names(L),diam(L),height(r), ...
            median(n),pctl(n,25),pctl(n,75),pctl(n,95),max(n), ...
            median(ach),max(ach),median(ach-n), ...
            100*mean(r.MaskUnchanged),median(r.Dice), ...
            100*mean(n>2),100*mean(n>rad), ...
            'VariableNames',{'Severity','Label','ROI','Diameter_mm','N', ...
            'Nominal_Median_mm','Nominal_Q1_mm','Nominal_Q3_mm','Nominal_P95_mm','Nominal_Max_mm', ...
            'Achieved_Median_mm','Achieved_Max_mm','AchievedMinusNominal_Median_mm', ...
            'MaskUnchanged_percent','Dice_Median', ...
            'NominalOver2mm_percent','NominalOverSphereRadius_percent'})]; %#ok<AGROW>
    end
end
writetable(S,fullfile(outDir,'Sphere_Displacement_Summary.csv'));

W = table();
for s = sev
    r = D(D.Severity==s & D.Label==1,:);       % one row per realization
    W = [W; table(s,height(r),median(r.TranslationMagnitude_mm),max(r.TranslationMagnitude_mm), ...
        median(r.RotationMagnitude_deg),max(r.RotationMagnitude_deg), ...
        'VariableNames',{'Severity','N','Translation_Median_mm','Translation_Max_mm', ...
        'Rotation_Median_deg','Rotation_Max_deg'})]; %#ok<AGROW>
end
writetable(W,fullfile(outDir,'Transform_Magnitude_Summary.csv'));

%% Notes and console
fid = fopen(fullfile(outDir,'Registration_Displacement_Notes.txt'),'w');
fprintf(fid,'STEP25 REGISTRATION SPHERE-CENTRE DISPLACEMENT (revision, descriptive)\n');
fprintf(fid,'Generated: %s\nMATLAB: %s\n\n',datestr(now,'yyyy-mm-dd HH:MM:SS'),version);
fprintf(fid,'Nominal displacement: |R*p + t - p|, p = label centroid relative to the S17 pivot (mm).\n');
fprintf(fid,'Achieved shift: centroid shift of the perturbed (nearest-neighbour) mask, from S17 QC.\n');
fprintf(fid,'Mask unchanged: Dice = 1 with the clean mask.\n\n');
for i = 1:numel(checks), fprintf(fid,'%s\n',checks(i)); end
fclose(fid);

for i = 1:numel(checks), fprintf('%s\n',checks(i)); end
fprintf('\nCombined transform size per severity (median / max):\n');
for i = 1:height(W)
    fprintf('  %-10s translation %.2f / %.2f mm   rotation %.2f / %.2f deg\n', ...
        W.Severity(i),W.Translation_Median_mm(i),W.Translation_Max_mm(i), ...
        W.Rotation_Median_deg(i),W.Rotation_Max_deg(i));
end
fprintf('\nNominal sphere-centre displacement, median [P95, max] mm; masks unchanged %%:\n');
for s = sev
    fprintf('  %s\n',s);
    for L = 1:6
        r = S(S.Severity==s & S.Label==L,:);
        fprintf('    %-13s %5.2f [%5.2f, %5.2f]   unchanged %5.1f%%   >radius %5.1f%%\n', ...
            r.ROI,r.Nominal_Median_mm,r.Nominal_P95_mm,r.Nominal_Max_mm, ...
            r.MaskUnchanged_percent,r.NominalOverSphereRadius_percent);
    end
end
fprintf('\nFiles written to:\n  %s\n',outDir);
end

% -------------------------------------------------------------------------
function q = pctl(x,p)
x = sort(x(:)); n = numel(x);
pos = 100*((1:n)'-0.5)/n;
if p<=pos(1), q = x(1); elseif p>=pos(end), q = x(end);
else, q = interp1(pos,x,p); end
end

function s = passFail(tf)
if tf, s = 'PASS'; else, s = 'FAIL'; end
end
