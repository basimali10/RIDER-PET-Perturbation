function RIDER_Pilot_RegistrationPerturbation_Subject1_v2()
% Subject 1 registration-perturbation pilot.
% Creates 10 perturbed PET-space masks and quantifies the unchanged native PET.
% Clean PET/mask are read-only.
% Results are written as Excel workbooks, and a copy of this .m file is
% preserved inside the registration perturbation folder for reproducibility.

clc; close all;

%% Paths
projectRoot = 'I:\1.Rider Project';
petPath = fullfile(projectRoot,'Raw data','Subject 1','PET','Subject_1_PET.nii.gz');
maskPath = fullfile(projectRoot,'Raw data','Subject 1','PET','Subject_1_ReferenceMask_On_PET.nii.gz');

pilotRoot = fullfile(projectRoot,'Pilot_Perturbation','01_Registration');
maskOut = fullfile(pilotRoot,'Masks');
qcOut   = fullfile(pilotRoot,'QC');
logOut  = fullfile(pilotRoot,'Logs');
if ~isfolder(maskOut), mkdir(maskOut); end
if ~isfolder(qcOut), mkdir(qcOut); end
if ~isfolder(logOut), mkdir(logOut); end

% Preserve an exact copy of this MATLAB script inside the registration
% perturbation folder for reproducibility.
sourceScriptPath = [mfilename('fullpath') '.m'];
savedScriptPath = fullfile(pilotRoot, ...
    'RIDER_Pilot_RegistrationPerturbation_Subject1_v2.m');

if isfile(sourceScriptPath)
    if ~strcmpi(sourceScriptPath,savedScriptPath)
        copyfile(sourceScriptPath,savedScriptPath,'f');
    end
end

assert(isfile(petPath),'PET missing');
assert(isfile(maskPath),'Mask missing');

%% Locked pilot settings
nR = 10;
seeds = (1001:1010)';
translationLimit_mm = 2.0;
rotationLimit_deg = 1.0;

%% Load native PET and clean PET-space mask
pInfo = niftiinfo(petPath);
mInfo = niftiinfo(maskPath);
PET = double(squeeze(niftiread(pInfo))) / 1000; % kBq/mL
M0  = uint8(squeeze(niftiread(mInfo)));

assert(isequal(size(PET),size(M0)),'PET/mask matrix mismatch');
spacing = double(pInfo.PixelDimensions(1:3));
assert(all(abs(spacing-double(mInfo.PixelDimensions(1:3)))<1e-9),'Spacing mismatch');
assert(all(ismember(0:8,double(unique(M0(:))'))),'Labels 0-8 not all present');

voxelVol_mL = prod(spacing)/1000;

% Subject 1 Ge-68 expected concentrations (5 days after assay)
DF = 2^(-5/271);
ExpectedHot = 64.75*DF;
ExpectedBG  = 16.28*DF;
TrueTBR = 4.00;

% Rotate around centroid of all labeled phantom ROIs.
[r0,c0,z0] = ind2sub(size(M0),find(M0>0));
pivot = [mean(r0) mean(c0) mean(z0)];

fprintf('\n============================================================\n');
fprintf(' RIDER REGISTRATION PERTURBATION PILOT + METRICS\n');
fprintf('============================================================\n');
fprintf('Subject              : 1\n');
fprintf('Realizations         : 10\n');
fprintf('Translation          : Uniform[-2,+2] mm per axis\n');
fprintf('Rotation             : Uniform[-1,+1] deg per axis\n');
fprintf('PET handling         : native / read only / not resampled\n');
fprintf('Mask interpolation   : nearest-neighbor\n');
fprintf('Expected hot         : %.6f kBq/mL\n',ExpectedHot);
fprintf('Expected background  : %.6f kBq/mL\n',ExpectedBG);
fprintf('============================================================\n\n');

%% Clean metrics
[cleanHot,cleanBG,cleanPct] = quantifyPET(PET,M0,voxelVol_mL,ExpectedHot,ExpectedBG,TrueTBR);
cleanHot.Realization = zeros(height(cleanHot),1);
cleanHot.Seed = zeros(height(cleanHot),1);
cleanHot.IsClean = true(height(cleanHot),1);
cleanHot.TranslationX_mm = zeros(height(cleanHot),1);
cleanHot.TranslationY_mm = zeros(height(cleanHot),1);
cleanHot.TranslationZ_mm = zeros(height(cleanHot),1);
cleanHot.RotationX_deg = zeros(height(cleanHot),1);
cleanHot.RotationY_deg = zeros(height(cleanHot),1);
cleanHot.RotationZ_deg = zeros(height(cleanHot),1);
cleanHot.DeltaMean_percent = zeros(height(cleanHot),1);
cleanHot.DeltaRCmean_percent = zeros(height(cleanHot),1);
cleanHot.DeltaCRCmean_pp = zeros(height(cleanHot),1);

cleanBG.Realization = 0; cleanBG.Seed = 0; cleanBG.IsClean = true;
cleanBG.TranslationX_mm=0; cleanBG.TranslationY_mm=0; cleanBG.TranslationZ_mm=0;
cleanBG.RotationX_deg=0; cleanBG.RotationY_deg=0; cleanBG.RotationZ_deg=0;
cleanBG.DeltaBackgroundCOV_pp=0;

cleanPct.Realization=zeros(height(cleanPct),1);
cleanPct.Seed=zeros(height(cleanPct),1);
cleanPct.IsClean=true(height(cleanPct),1);

AllHot = cleanHot;
AllBG = cleanBG;
AllPct = cleanPct;
AllQC = table();
Log = table();

%% 10 perturbation realizations
for r = 1:nR
    rng(seeds(r),'twister');

    t = (2*rand(1,3)-1)*translationLimit_mm; % X Y Z mm
    a = (2*rand(1,3)-1)*rotationLimit_deg;   % X Y Z deg

    Mp = rigidMaskNearest(M0,spacing,t,a,pivot);
    assert(all(ismember(1:8,double(unique(Mp(:))'))), ...
        'Realization %d lost one or more labels.',r);

    % Save perturbed mask only; clean files never touched.
    base = fullfile(maskOut,sprintf('Subject_1_RegPerturb_R%02d_Mask',r));
    gz = [base '.nii.gz'];
    if isfile(gz)
        error('Pilot output already exists: %s',gz);
    end
    outInfo = mInfo;
    outInfo.Datatype = 'uint8';
    outInfo.BitsPerPixel = 8;
    niftiwrite(Mp,base,outInfo,'Compressed',true);

    % QC
    Q = maskQC(M0,Mp,spacing,voxelVol_mL);
    Q.Realization = repmat(r,height(Q),1);
    Q.Seed = repmat(seeds(r),height(Q),1);
    Q.TranslationX_mm = repmat(t(1),height(Q),1);
    Q.TranslationY_mm = repmat(t(2),height(Q),1);
    Q.TranslationZ_mm = repmat(t(3),height(Q),1);
    Q.RotationX_deg = repmat(a(1),height(Q),1);
    Q.RotationY_deg = repmat(a(2),height(Q),1);
    Q.RotationZ_deg = repmat(a(3),height(Q),1);
    AllQC = [AllQC; Q]; %#ok<AGROW>

    % Same quantitative PET metrics as clean baseline
    [H,B,Pct] = quantifyPET(PET,Mp,voxelVol_mL,ExpectedHot,ExpectedBG,TrueTBR);
    H.Realization = repmat(r,height(H),1);
    H.Seed = repmat(seeds(r),height(H),1);
    H.IsClean = false(height(H),1);
    H.TranslationX_mm = repmat(t(1),height(H),1);
    H.TranslationY_mm = repmat(t(2),height(H),1);
    H.TranslationZ_mm = repmat(t(3),height(H),1);
    H.RotationX_deg = repmat(a(1),height(H),1);
    H.RotationY_deg = repmat(a(2),height(H),1);
    H.RotationZ_deg = repmat(a(3),height(H),1);

    % Change from clean for each sphere
    H.DeltaMean_percent = nan(height(H),1);
    H.DeltaRCmean_percent = nan(height(H),1);
    H.DeltaCRCmean_pp = nan(height(H),1);
    for L = 1:6
        ci = cleanHot.Label==L;
        hi = H.Label==L;
        H.DeltaMean_percent(hi) = 100*(H.Mean_kBq_mL(hi)-cleanHot.Mean_kBq_mL(ci))/abs(cleanHot.Mean_kBq_mL(ci));
        H.DeltaRCmean_percent(hi) = 100*(H.RCmean(hi)-cleanHot.RCmean(ci))/abs(cleanHot.RCmean(ci));
        H.DeltaCRCmean_pp(hi) = H.CRCmean_percent(hi)-cleanHot.CRCmean_percent(ci);
    end

    B.Realization = r; B.Seed = seeds(r); B.IsClean = false;
    B.TranslationX_mm=t(1); B.TranslationY_mm=t(2); B.TranslationZ_mm=t(3);
    B.RotationX_deg=a(1); B.RotationY_deg=a(2); B.RotationZ_deg=a(3);
    B.DeltaBackgroundCOV_pp = B.BackgroundCOV_percent-cleanBG.BackgroundCOV_percent;

    Pct.Realization=repmat(r,height(Pct),1);
    Pct.Seed=repmat(seeds(r),height(Pct),1);
    Pct.IsClean=false(height(Pct),1);

    AllHot = [AllHot; H]; %#ok<AGROW>
    AllBG = [AllBG; B]; %#ok<AGROW>
    AllPct = [AllPct; Pct]; %#ok<AGROW>

    A0 = M0>0; A1 = Mp>0;
    d = 2*nnz(A0&A1)/(nnz(A0)+nnz(A1));
    c0 = centroidIdx(A0); c1 = centroidIdx(A1);
    cd = centroidMM(c0,c1,spacing);

    Log = [Log; table(r,seeds(r),t(1),t(2),t(3),a(1),a(2),a(3),d,cd, ...
        'VariableNames',{'Realization','Seed','TranslationX_mm','TranslationY_mm','TranslationZ_mm', ...
        'RotationX_deg','RotationY_deg','RotationZ_deg','WholeMaskDice','WholeMaskCentroidDisplacement_mm'})]; %#ok<AGROW>

    fprintf('R%02d seed %d | T[%+.2f %+.2f %+.2f] mm | R[%+.2f %+.2f %+.2f] deg | Dice %.4f\n', ...
        r,seeds(r),t(1),t(2),t(3),a(1),a(2),a(3),d);
end

%% Pilot variability summary across the 10 perturbed realizations only
metricVars = {'Mean_kBq_mL','Maximum_kBq_mL','TBRmean','TBRmax','RCmean','RCmax','CRCmean_percent','CRCmax_percent','SNR','CNR'};
metricNames = {'Mean activity','Maximum activity','TBR mean','TBR maximum','RC mean','RC maximum','CRC mean','CRC maximum','SNR','CNR'};
Summary = table();
P = AllHot(~AllHot.IsClean,:);
for L = 1:6
    for m = 1:numel(metricVars)
        x = P.(metricVars{m})(P.Label==L);
        mu = mean(x); sd = std(x,0);
        covp = 100*sd/abs(mu);
        rc95 = 1.96*sqrt(2)*sd;
        rrc95 = 100*rc95/abs(mu);
        cleanVal = cleanHot.(metricVars{m})(cleanHot.Label==L);
        deltaPct = 100*(mu-cleanVal)/abs(cleanVal);
        Summary = [Summary; table(L,cleanHot.Diameter_mm(cleanHot.Label==L),string(metricNames{m}),string(metricVars{m}), ...
            numel(x),cleanVal,mu,sd,covp,rc95,rrc95,deltaPct, ...
            'VariableNames',{'Label','Sphere_mm','Metric','Variable','N','CleanValue','PerturbedMean','PerturbedSD', ...
            'PerturbationCOV_percent','PerturbationRC95','PerturbationRelativeRC95_percent','MeanDifferenceFromClean_percent'})]; %#ok<AGROW>
    end
end

%% Save outputs as Excel workbooks
transformLogXlsx = fullfile(logOut,'Registration_Pilot_Transform_Log.xlsx');
labelQcXlsx = fullfile(qcOut,'Registration_Pilot_Label_QC.xlsx');
quantMetricsXlsx = fullfile(qcOut,'Registration_Pilot_Quantitative_Metrics.xlsx');
backgroundXlsx = fullfile(qcOut,'Registration_Pilot_Background_Metrics.xlsx');
percentilesXlsx = fullfile(qcOut,'Registration_Pilot_Percentiles_P0_P100.xlsx');
variabilityXlsx = fullfile(qcOut,'Registration_Pilot_Perturbation_Variability.xlsx');

writetable(Log,transformLogXlsx,'Sheet','Transform_Log');
writetable(AllQC,labelQcXlsx,'Sheet','Label_QC');
writetable(AllHot,quantMetricsXlsx,'Sheet','Quantitative_Metrics');
writetable(AllBG,backgroundXlsx,'Sheet','Background_Metrics');
writetable(AllPct,percentilesXlsx,'Sheet','P0_P100');
writetable(Summary,variabilityXlsx,'Sheet','Perturbation_Variability');

fprintf('\n============================================================\n');
fprintf(' PILOT COMPLETE\n');
fprintf('============================================================\n');
fprintf('Masks created          : 10\n');
fprintf('PET resampled           : NO\n');
fprintf('Clean files overwritten : NO\n');
fprintf('Saved MATLAB script:\n%s\n',savedScriptPath);
fprintf('Metrics Excel:\n%s\n',quantMetricsXlsx);
fprintf('Variability Excel:\n%s\n',variabilityXlsx);
fprintf('QC Excel:\n%s\n',labelQcXlsx);
fprintf('Transform log Excel:\n%s\n',transformLogXlsx);
fprintf('============================================================\n');
end

function [H,B,Pct] = quantifyPET(PET,M,voxelVol,ExpectedHot,ExpectedBG,TrueTBR)
names = ["36 mm sphere";"27 mm sphere";"21 mm sphere";"16 mm sphere";"12 mm sphere";"9 mm sphere";"20 mm background center";"20 mm background other"];
diam = [36;27;21;16;12;9;20;20];
Label=(1:8)'; ROI=names; Diameter_mm=diam;
VoxelCount=zeros(8,1); ROI_Volume_mL=zeros(8,1); Mean_kBq_mL=nan(8,1); Median_kBq_mL=nan(8,1);
SD_kBq_mL=nan(8,1); Minimum_kBq_mL=nan(8,1); Maximum_kBq_mL=nan(8,1);
P=nan(8,101);
for L=1:8
    x=PET(M==L); assert(~isempty(x),'Empty label %d',L); assert(all(isfinite(x)),'Nonfinite ROI values');
    VoxelCount(L)=numel(x); ROI_Volume_mL(L)=numel(x)*voxelVol;
    Mean_kBq_mL(L)=mean(x); Median_kBq_mL(L)=median(x); SD_kBq_mL(L)=std(x,0);
    Minimum_kBq_mL(L)=min(x); Maximum_kBq_mL(L)=max(x);
    P(L,:)=prctile(x,0:100);
end
pNames=arrayfun(@(q)sprintf('P%d',q),0:100,'UniformOutput',false);
Pct=[table(Label,ROI,Diameter_mm,VoxelCount,ROI_Volume_mL),array2table(P,'VariableNames',pNames)];
BGmean=(Mean_kBq_mL(7)+Mean_kBq_mL(8))/2;
BGsd=sqrt((SD_kBq_mL(7)^2+SD_kBq_mL(8)^2)/2);
BGCOV=100*BGsd/BGmean;
B=table(BGmean,BGsd,BGCOV,ExpectedBG,Mean_kBq_mL(7),Mean_kBq_mL(8),SD_kBq_mL(7),SD_kBq_mL(8), ...
    'VariableNames',{'BackgroundMean_kBq_mL','BackgroundSD_kBq_mL','BackgroundCOV_percent','ExpectedBackground_kBq_mL', ...
    'Background7Mean_kBq_mL','Background8Mean_kBq_mL','Background7SD_kBq_mL','Background8SD_kBq_mL'});
H=table(Label(1:6),ROI(1:6),Diameter_mm(1:6),VoxelCount(1:6),ROI_Volume_mL(1:6),Mean_kBq_mL(1:6),Median_kBq_mL(1:6),SD_kBq_mL(1:6),Minimum_kBq_mL(1:6),Maximum_kBq_mL(1:6), ...
    'VariableNames',{'Label','ROI','Diameter_mm','VoxelCount','ROI_Volume_mL','Mean_kBq_mL','Median_kBq_mL','SD_kBq_mL','Minimum_kBq_mL','Maximum_kBq_mL'});
H.BackgroundMean_kBq_mL=repmat(BGmean,6,1); H.BackgroundSD_kBq_mL=repmat(BGsd,6,1); H.BackgroundCOV_percent=repmat(BGCOV,6,1);
H.ExpectedHot_kBq_mL=repmat(ExpectedHot,6,1); H.ExpectedBackground_kBq_mL=repmat(ExpectedBG,6,1);
H.TBRmean=H.Mean_kBq_mL/BGmean; H.TBRmax=H.Maximum_kBq_mL/BGmean;
H.RCmean=H.Mean_kBq_mL/ExpectedHot; H.RCmax=H.Maximum_kBq_mL/ExpectedHot;
H.CRCmean_percent=100*(H.TBRmean-1)/(TrueTBR-1); H.CRCmax_percent=100*(H.TBRmax-1)/(TrueTBR-1);
H.SNR=H.Mean_kBq_mL/BGsd; H.CNR=(H.Mean_kBq_mL-BGmean)/BGsd;
H.BiasMean_percent=100*(H.Mean_kBq_mL-ExpectedHot)/ExpectedHot;
H.BiasMax_percent=100*(H.Maximum_kBq_mL-ExpectedHot)/ExpectedHot;
end

function Q=maskQC(A,B,spacing,voxelVol)
names=["36 mm sphere";"27 mm sphere";"21 mm sphere";"16 mm sphere";"12 mm sphere";"9 mm sphere";"20 mm background center";"20 mm background other"];
Label=(1:8)'; ROI=names; CleanVoxelCount=zeros(8,1); PerturbedVoxelCount=zeros(8,1); VolumeDifference_percent=nan(8,1); Dice=nan(8,1); Jaccard=nan(8,1); CentroidDisplacement_mm=nan(8,1);
for L=1:8
    X=A==L; Y=B==L; CleanVoxelCount(L)=nnz(X); PerturbedVoxelCount(L)=nnz(Y);
    VolumeDifference_percent(L)=100*(PerturbedVoxelCount(L)-CleanVoxelCount(L))/CleanVoxelCount(L);
    inter=nnz(X&Y); uni=nnz(X|Y); Dice(L)=2*inter/(nnz(X)+nnz(Y)); Jaccard(L)=inter/uni;
    CentroidDisplacement_mm(L)=centroidMM(centroidIdx(X),centroidIdx(Y),spacing);
end
CleanVolume_mL=CleanVoxelCount*voxelVol; PerturbedVolume_mL=PerturbedVoxelCount*voxelVol;
Q=table(Label,ROI,CleanVoxelCount,PerturbedVoxelCount,CleanVolume_mL,PerturbedVolume_mL,VolumeDifference_percent,Dice,Jaccard,CentroidDisplacement_mm);
end

function Mout=rigidMaskNearest(M,spacing,t,a,pivot)
[nr,nc,nz]=size(M); dy=spacing(1); dx=spacing(2); dz=spacing(3);
[r,c,z]=ndgrid(1:nr,1:nc,1:nz);
xOut=(double(c)-pivot(2))*dx;
yOut=(double(r)-pivot(1))*dy;
zOut=(double(z)-pivot(3))*dz;
P=[xOut(:)'; yOut(:)'; zOut(:)'];
rx=deg2rad(a(1)); ry=deg2rad(a(2)); rz=deg2rad(a(3));
Rx=[1 0 0;0 cos(rx) -sin(rx);0 sin(rx) cos(rx)];
Ry=[cos(ry) 0 sin(ry);0 1 0;-sin(ry) 0 cos(ry)];
Rz=[cos(rz) -sin(rz) 0;sin(rz) cos(rz) 0;0 0 1];
R=Rz*Ry*Rx;
Pin=R'*(P-t(:));
ci=round(Pin(1,:)/dx+pivot(2)); ri=round(Pin(2,:)/dy+pivot(1)); zi=round(Pin(3,:)/dz+pivot(3));
valid=ri>=1 & ri<=nr & ci>=1 & ci<=nc & zi>=1 & zi<=nz;
Mout=zeros(size(M),'uint8'); outIdx=find(valid); inIdx=sub2ind(size(M),ri(valid),ci(valid),zi(valid)); Mout(outIdx)=M(inIdx);
end

function c=centroidIdx(B)
[r,col,z]=ind2sub(size(B),find(B)); assert(~isempty(r),'Empty mask'); c=[mean(r) mean(col) mean(z)];
end

function d=centroidMM(c1,c2,s)
dv=[(c2(1)-c1(1))*s(1),(c2(2)-c1(2))*s(2),(c2(3)-c1(3))*s(3)]; d=sqrt(sum(dv.^2));
end
