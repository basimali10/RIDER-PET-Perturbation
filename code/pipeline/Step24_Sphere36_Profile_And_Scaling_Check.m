function Step24_Sphere36_Profile_And_Scaling_Check(rawRoot,dicomRoot)
% Step24_Sphere36_Profile_And_Scaling_Check
%
% REVISION ANALYSIS (verification; reads images, writes new files only)
% =====================================================================
% Purpose: help explain the low 36-mm RCmean (about 0.70) against an
% RCmax near 0.95, and check the activity scale used throughout.
%
% PART 1  PET activity scale
%   1a NIfTI header: data type and stored scaling (scl_slope/scl_inter).
%   1b NIfTI vs original DICOM, voxel by voxel: DICOM value x RescaleSlope
%      + RescaleIntercept (per slice) compared with the NIfTI used by S10.
%   1c DICOM PET fields: Units, DecayCorrection, DecayFactor,
%      DoseCalibrationFactor, radionuclide and half-life, CorrectedImage.
%   1d Measured background (labels 7-8) against nominal background.
%
% PART 2  36-mm sphere (label 1)
%   Mean in the S10 ROI (checked against S10), mean in a central core
%   (<= 9 mm from the ROI centroid), mean in three radial shells,
%   maximum, all divided by the nominal decay-corrected hot concentration;
%   TBR-based recovery using the measured background.
%   Figures for acquisition 1 and for the acquisition with the lowest
%   RCmean: line profiles through the ROI centroid along x, y and z with the
%   ROI extent, nominal hot, nominal background and measured background,
%   plus the histogram of voxel values inside the ROI.
%
% Nominal values and decay follow S11 exactly (Ge-68, half-life 271 d,
% assay 22-Jan-2007, decay interval from the acquisition date,
% 64.75 and 16.28 kBq/mL); they are read from the S11 output.
%
% INPUTS
%   Project files (set projectRoot / dicomRoot below if different):
%     <projectRoot>\Raw data\Subject N\PET\Subject_N_PET.nii.gz
%     <projectRoot>\Raw data\Subject N\PET\Subject_N_ReferenceMask_On_PET.nii.gz
%     original DICOM files listed in 01_DICOM_Instance_Metadata.csv
%   Repository files:
%     results/output/Data_Audit/Phase_02_DICOM_Metadata_Consistency/
%         Results/01_DICOM_Instance_Metadata.csv
%     results/output/PET_Quantification/Batch_All20/
%         Corrected_PET_Background_Metrics_All20.csv (S11)
%         Corrected_PET_ROI_Statistics_All20.csv     (S10)
%
% OUTPUTS (results/output/Revision_Sphere36_Scaling/)
%   Scaling_Check_ByAcquisition.csv
%   Sphere36_Recovery_ByAcquisition.csv
%   Sphere36_Recovery_Summary.csv
%   Sphere36_Profile_Acq01.png/.pdf, Sphere36_Profile_AcqNN.png/.pdf
%   Sphere36_Scaling_Notes.txt
%
% Nothing existing is modified. PET values are read exactly as in S10
% (niftiread, Bq/mL divided by 1000).

clc; close all;

%% Paths (no editing needed: pass them as arguments)
%   rawRoot   : folder that contains 'Subject 1' ... 'Subject 20'
%               default 'I:\1.Rider Project\1.Raw data'
%   dicomRoot : folder that contains the TCIA download (the folder that was
%               I:\TCIA\RIDER-PHANTOM-PET-CT when S01/S02 ran). Optional:
%               if empty or not found, the voxel-by-voxel NIfTI-vs-DICOM
%               comparison (1b) is skipped and DICOM fields are taken from
%               the S02 audit table instead.
if nargin<1 || isempty(rawRoot),   rawRoot = 'I:\1.Rider Project\1.Raw data'; end
if nargin<2, dicomRoot = ''; end
rawRoot = char(rawRoot); dicomRoot = char(dicomRoot);
oldDicomRoot = 'I:\TCIA\RIDER-PHANTOM-PET-CT';
useDicom = ~isempty(dicomRoot) && isfolder(dicomRoot);

scriptDir = fileparts(mfilename('fullpath'));
repoRoot  = fullfile(scriptDir,'..','..');
instCSV = fullfile(repoRoot,'results','output','Data_Audit', ...
    'Phase_02_DICOM_Metadata_Consistency','Results','01_DICOM_Instance_Metadata.csv');
bgCSV   = fullfile(repoRoot,'results','output','PET_Quantification', ...
    'Batch_All20','Corrected_PET_Background_Metrics_All20.csv');
roiCSV  = fullfile(repoRoot,'results','output','PET_Quantification', ...
    'Batch_All20','Corrected_PET_ROI_Statistics_All20.csv');
outDir  = fullfile(repoRoot,'results','output','Revision_Sphere36_Scaling');
if ~isfolder(outDir), mkdir(outDir); end

assert(isfolder(rawRoot),'Raw data folder not found: %s\nRun as Step24_Sphere36_Profile_And_Scaling_Check(''<folder with Subject 1..20>'').',rawRoot);
if useDicom, fprintf('DICOM root: %s\n',dicomRoot);
else, fprintf('DICOM root not given or not found: voxel-by-voxel DICOM comparison skipped.\n'); end
for f = {instCSV,bgCSV,roiCSV}, assert(isfile(f{1}),'Not found: %s',f{1}); end

fprintf('Step24 36-mm profile and activity-scale check\n\n');

opts = detectImportOptions(instCSV,'VariableNamingRule','preserve');
opts = setvartype(opts,opts.VariableNames,'string');
I  = readtable(instCSV,opts);
I  = I(I.Modality=="PT",:);
BG = readtable(bgCSV,'TextType','string','VariableNamingRule','preserve');
RS = readtable(roiCSV,'TextType','string','VariableNamingRule','preserve');

checks = strings(0,1);
SC = table(); RC = table();

for s = 1:20
    fprintf('Acquisition %2d ... ',s);
    petPath  = fullfile(rawRoot,sprintf('Subject %d',s),'PET',sprintf('Subject_%d_PET.nii.gz',s));
    maskPath = fullfile(rawRoot,sprintf('Subject %d',s),'PET',sprintf('Subject_%d_ReferenceMask_On_PET.nii.gz',s));
    assert(isfile(petPath),'Not found: %s',petPath);
    assert(isfile(maskPath),'Not found: %s',maskPath);

    pInfo = niftiinfo(petPath);
    rawP  = squeeze(niftiread(pInfo));
    pet   = double(rawP);                       % Bq/mL, exactly as S10
    M     = uint8(squeeze(niftiread(niftiinfo(maskPath))));
    sp    = double(pInfo.PixelDimensions(1:3));

    % ---- 1a NIfTI header
    sclSlope = getfieldOr(pInfo,'MultiplicativeScaling',NaN);
    sclInter = getfieldOr(pInfo,'AdditiveOffset',NaN);

    % ---- 1b/1c DICOM comparison
    b = BG(BG.Subject==s,:);
    pid = b.PatientID;
    Ip = I(strcmpi(I.PatientID,pid),:);
    assert(height(Ip)>0,'No PET DICOM instances for %s in the audit table.',pid);
    files = strings(0,1);
    if useDicom
        files = replace(Ip.FullPath,oldDicomRoot,dicomRoot);
        if ~isfile(files(1))
            error('DICOM file not found after path change:\n  %s\nCheck dicomRoot.',files(1));
        end
    end
    auditSlopes = str2double(Ip.RescaleSlope);
    % Candidate NIfTI slice stacks in 8 in-plane orientations
    stacks = {pet, permute(pet,[2 1 3]), flip(pet,1), flip(pet,2), ...
        flip(flip(pet,1),2), flip(permute(pet,[2 1 3]),1), ...
        flip(permute(pet,[2 1 3]),2), flip(flip(permute(pet,[2 1 3]),1),2)};
    Xn = cell(size(stacks));
    for o = 1:numel(stacks)
        X = reshape(stacks{o},[],size(stacks{o},3));
        Xn{o} = (X-mean(X,1))./std(X,0,1);     % constant slices become NaN
    end
    ratios = []; maxRel = 0; nMatched = 0; slopes = nan(numel(files),1);
    usedSlices = [];
    for k = 1:numel(files)
        di = dicominfo(files(k));
        if k==1, d1 = di; end
        slopes(k) = getfieldOr(di,'RescaleSlope',1);
        inter = getfieldOr(di,'RescaleIntercept',0);
        D = double(dicomread(di))*slopes(k) + inter;
        % Content match: highest correlation over all slices/orientations
        bestR = -Inf; Nb = [];
        if std(D(:))==0, nMatched = nMatched+1; continue; end  % constant slice: nothing to compare
        dz = (D(:)-mean(D(:)))/std(D(:));
        for o = 1:numel(stacks)
            S3 = stacks{o};
            if ~isequal([size(S3,1) size(S3,2)],size(D)), continue; end
            rr = (dz'*Xn{o})/(numel(dz)-1);
            [mr,kk] = max(rr);
            if mr>bestR, bestR = mr; Nb = S3(:,:,kk); kBest = kk; end
        end
        if bestR < 0.99, continue; end
        v = D > 1000;                           % voxels above 1 kBq/mL
        ratios = [ratios; Nb(v)./D(v)]; %#ok<AGROW>
        maxRel = max(maxRel, max(abs(Nb(v)-D(v))./D(v)));
        nMatched = nMatched+1; usedSlices(end+1) = kBest; %#ok<AGROW>
    end
    if useDicom && ~exist('d1','var'), d1 = dicominfo(files(1)); end
    if ~useDicom
        % Header fields from the S02 audit table (no DICOM access)
        d1 = struct('Units',Ip.Units(1),'DecayCorrection',Ip.DecayCorrection(1), ...
            'CorrectedImage',Ip.CorrectedImage(1));
        slopes = auditSlopes; nMatched = 0; usedSlices = [];
    end

    if isempty(ratios), ratios = NaN; maxRel = NaN; end
    radio = ""; hl = NaN; dose = NaN;
    if isfield(d1,'RadiopharmaceuticalInformationSequence')
        r1 = d1.RadiopharmaceuticalInformationSequence.Item_1;
        hl = getfieldOr(r1,'RadionuclideHalfLife',NaN);
        dose = getfieldOr(r1,'RadionuclideTotalDose',NaN);
        if isfield(r1,'RadionuclideCodeSequence')
            radio = string(getfieldOr(r1.RadionuclideCodeSequence.Item_1,'CodeMeaning',""));
        end
    end

    SC = [SC; table(s,pid,string(class(rawP)),sclSlope,sclInter, ...
        height(Ip),nMatched,numel(usedSlices),numel(unique(usedSlices)),median(ratios),min(ratios),max(ratios),maxRel*100, ...
        min(slopes),max(slopes), ...
        string(getfieldOr(d1,'Units',"")),string(getfieldOr(d1,'DecayCorrection',"")), ...
        getfieldOr(d1,'DecayFactor',NaN),getfieldOr(d1,'DoseCalibrationFactor',NaN), ...
        radio,hl,dose,string(strjoin(cellstr(string(getfieldOr(d1,'CorrectedImage',""))),'\')), ...
        b.BackgroundMean_kBq_mL,b.ExpectedBackground_kBq_mL, ...
        b.BackgroundMean_kBq_mL/b.ExpectedBackground_kBq_mL, ...
        'VariableNames',{'Acquisition','PatientID','NIfTI_DataClass', ...
        'NIfTI_scl_slope','NIfTI_scl_inter','DICOM_Slices','Slices_Matched','Slices_Compared','Distinct_NIfTI_Slices', ...
        'NIfTI_over_DICOM_Median','NIfTI_over_DICOM_Min','NIfTI_over_DICOM_Max', ...
        'MaxAbsRelDiff_percent','DICOM_RescaleSlope_Min','DICOM_RescaleSlope_Max', ...
        'DICOM_Units','DICOM_DecayCorrection','DICOM_DecayFactor', ...
        'DICOM_DoseCalibrationFactor','DICOM_Radionuclide','DICOM_HalfLife_s', ...
        'DICOM_TotalDose_Bq','DICOM_CorrectedImage', ...
        'BackgroundMeasured_kBq_mL','BackgroundNominal_kBq_mL','Background_Measured_over_Nominal'})]; %#ok<AGROW>
    clear d1

    % ---- Part 2: 36-mm sphere
    petk = pet/1000;
    BW = (M==1);
    [r,c,z] = ind2sub(size(BW),find(BW));
    cen = [mean(r) mean(c) mean(z)];
    [R1,C1,Z1] = ndgrid(1:size(BW,1),1:size(BW,2),1:size(BW,3));
    dist = sqrt(((R1-cen(1))*sp(1)).^2+((C1-cen(2))*sp(2)).^2+((Z1-cen(3))*sp(3)).^2);
    v = petk(BW);
    meanROI = mean(v);
    s10 = RS(RS.Subject==s & RS.Label==1,:);
    hotN = b.ExpectedHot_kBq_mL; bgN = b.ExpectedBackground_kBq_mL; bgM = b.BackgroundMean_kBq_mL;
    core  = petk(dist<=9);
    sh1 = petk(BW & dist<=6); sh2 = petk(BW & dist>6 & dist<=12); sh3 = petk(BW & dist>12);
    roiR = max(dist(BW));
    RC = [RC; table(s,nnz(BW),roiR,meanROI,s10.Mean_kBq_mL,max(v),hotN,bgN,bgM, ...
        meanROI/hotN,mean(core)/hotN,max(v)/hotN, ...
        mean(sh1)/hotN,mean(sh2)/hotN,mean(sh3)/hotN, ...
        (meanROI/bgM)/(hotN/bgN),(mean(core)/bgM)/(hotN/bgN), ...
        bgM/bgN,100*nnz(v>=0.9*hotN)/numel(v), ...
        'VariableNames',{'Acquisition','ROIVoxels','ROIMaxRadius_mm', ...
        'Mean_kBq_mL','S10_Mean_kBq_mL','Max_kBq_mL','NominalHot_kBq_mL', ...
        'NominalBG_kBq_mL','MeasuredBG_kBq_mL','RCmean','RCcore9mm','RCmax', ...
        'RC_Shell0to6mm','RC_Shell6to12mm','RC_ShellOver12mm', ...
        'TBRrecovery_Mean','TBRrecovery_Core9mm','BG_Measured_over_Nominal', ...
        'ROIVoxelsAtLeast90pctNominal_percent'})]; %#ok<AGROW>
    fprintf('done\n');
end

%% Checks
d = max(abs(RC.Mean_kBq_mL-RC.S10_Mean_kBq_mL));
checks(end+1) = sprintf('%s: 36-mm ROI mean reproduces S10 in all 20 acquisitions (max diff %.2e kBq/mL)',passFail(d<1e-9),d);
if useDicom
    checks(end+1) = sprintf('%s: every PET DICOM slice matched a distinct NIfTI slice (r >= 0.99; %d of %d)', ...
        passFail(all(SC.Slices_Matched==SC.DICOM_Slices & SC.Distinct_NIfTI_Slices==SC.Slices_Compared)), ...
        sum(SC.Slices_Matched),sum(SC.DICOM_Slices));
    checks(end+1) = sprintf('INFO: NIfTI/DICOM activity ratio median %.4f (range %.4f-%.4f); max voxel relative difference %.3f%%', ...
        median(SC.NIfTI_over_DICOM_Median),min(SC.NIfTI_over_DICOM_Min),max(SC.NIfTI_over_DICOM_Max),max(SC.MaxAbsRelDiff_percent));
else
    checks(end+1) = "SKIPPED: voxel-by-voxel NIfTI vs DICOM comparison (no dicomRoot given)";
end
checks(end+1) = sprintf('INFO: DICOM RescaleSlope range across all PET slices %.4f-%.4f (from %s)', ...
    min(SC.DICOM_RescaleSlope_Min),max(SC.DICOM_RescaleSlope_Max),ternary(useDicom,'DICOM','S02 audit table'));
checks(end+1) = sprintf('INFO: measured/nominal background median %.3f (range %.3f-%.3f)', ...
    median(SC.Background_Measured_over_Nominal),min(SC.Background_Measured_over_Nominal),max(SC.Background_Measured_over_Nominal));

writetable(SC,fullfile(outDir,'Scaling_Check_ByAcquisition.csv'));
writetable(RC,fullfile(outDir,'Sphere36_Recovery_ByAcquisition.csv'));

vars = {'RCmean','RCcore9mm','RCmax','RC_Shell0to6mm','RC_Shell6to12mm', ...
    'RC_ShellOver12mm','TBRrecovery_Mean','TBRrecovery_Core9mm', ...
    'BG_Measured_over_Nominal','ROIVoxelsAtLeast90pctNominal_percent'};
SM = table();
for i = 1:numel(vars)
    x = RC.(vars{i});
    SM = [SM; table(string(vars{i}),mean(x),median(x),min(x),max(x), ...
        'VariableNames',{'Quantity','Mean','Median','Min','Max'})]; %#ok<AGROW>
end
writetable(SM,fullfile(outDir,'Sphere36_Recovery_Summary.csv'));

%% Figures: acquisition 1 and lowest RCmean
[~,iLow] = min(RC.RCmean);
for s = unique([1 RC.Acquisition(iLow)])
    profileFigure(s,rawRoot,BG,outDir);
end

%% Notes and console
fid = fopen(fullfile(outDir,'Sphere36_Scaling_Notes.txt'),'w');
fprintf(fid,'STEP24 36-MM PROFILE AND ACTIVITY-SCALE CHECK (revision)\n');
fprintf(fid,'Generated: %s\nMATLAB: %s\n\n',datestr(now,'yyyy-mm-dd HH:MM:SS'),version);
fprintf(fid,'Nominal hot/background: S11 values (64.75/16.28 kBq/mL x 2^(-days/271), days from assay 22-Jan-2007 to acquisition date).\n');
fprintf(fid,'RCcore9mm: mean of all voxels within 9 mm of the 36-mm ROI centroid / nominal hot.\n');
fprintf(fid,'TBRrecovery: (sphere mean / measured background) / (nominal hot / nominal background).\n');
fprintf(fid,'NIfTI/DICOM: NIfTI value used by S10 divided by DICOM stored value x RescaleSlope + RescaleIntercept, voxels > 1 kBq/mL.\n\n');
for i = 1:numel(checks), fprintf(fid,'%s\n',checks(i)); end
fprintf(fid,'\nSummary across 20 acquisitions:\n');
for i = 1:height(SM)
    fprintf(fid,'  %-38s mean %.3f  median %.3f  range %.3f-%.3f\n',SM.Quantity(i),SM.Mean(i),SM.Median(i),SM.Min(i),SM.Max(i));
end
fclose(fid);

fprintf('\n');
for i = 1:numel(checks), fprintf('%s\n',checks(i)); end
fprintf('\nDICOM (acquisition 1): Units %s | DecayCorrection %s | DecayFactor %g | DoseCalibrationFactor %g | Radionuclide "%s" | half-life %g s\n', ...
    SC.DICOM_Units(1),SC.DICOM_DecayCorrection(1),SC.DICOM_DecayFactor(1), ...
    SC.DICOM_DoseCalibrationFactor(1),SC.DICOM_Radionuclide(1),SC.DICOM_HalfLife_s(1));
fprintf('NIfTI (acquisition 1): class %s | scl_slope %g | scl_inter %g\n', ...
    SC.NIfTI_DataClass(1),SC.NIfTI_scl_slope(1),SC.NIfTI_scl_inter(1));
fprintf('\n36-mm sphere, summary across 20 acquisitions:\n');
for i = 1:height(SM)
    fprintf('  %-38s median %.3f  range %.3f-%.3f\n',SM.Quantity(i),SM.Median(i),SM.Min(i),SM.Max(i));
end
fprintf('\nFiles written to:\n  %s\n',outDir);
end

% -------------------------------------------------------------------------
function profileFigure(s,rawRoot,BG,outDir)
petPath  = fullfile(rawRoot,sprintf('Subject %d',s),'PET',sprintf('Subject_%d_PET.nii.gz',s));
maskPath = fullfile(rawRoot,sprintf('Subject %d',s),'PET',sprintf('Subject_%d_ReferenceMask_On_PET.nii.gz',s));
pInfo = niftiinfo(petPath);
pet = double(squeeze(niftiread(pInfo)))/1000;
M = uint8(squeeze(niftiread(niftiinfo(maskPath))));
sp = double(pInfo.PixelDimensions(1:3));
b = BG(BG.Subject==s,:);
BW = (M==1);
[r,c,z] = ind2sub(size(BW),find(BW));
cen = round([mean(r) mean(c) mean(z)]);

fig = figure('Color','w','Units','centimeters','Position',[2 2 18 16],'Visible','off');
tl = tiledlayout(fig,2,2,'TileSpacing','compact','Padding','compact');
names = {'Row (y) direction','Column (x) direction','Slice (z) direction'};
for d = 1:3
    idx = {cen(1),cen(2),cen(3)}; idx{d} = ':';
    prof = squeeze(pet(idx{:}));
    inR  = squeeze(BW(idx{:}));
    pos  = ((1:numel(prof))-cen(d))*sp(d);
    keep = abs(pos)<=45;
    ax = nexttile(tl); hold(ax,'on');
    yl = [0 max(prof(keep))*1.15];
    inPos = pos(inR);
    if ~isempty(inPos)
        patch(ax,[min(inPos) max(inPos) max(inPos) min(inPos)]+[-1 1 1 -1]*sp(d)/2, ...
            [yl(1) yl(1) yl(2) yl(2)],[0.85 0.90 0.97],'EdgeColor','none');
    end
    stairs(ax,pos(keep)-sp(d)/2,prof(keep),'k','LineWidth',1.2);
    yline(ax,b.ExpectedHot_kBq_mL,'-','Color',[0.80 0.33 0.18],'LineWidth',1.2);
    yline(ax,b.ExpectedBackground_kBq_mL,'--','Color',[0.05 0.27 0.45],'LineWidth',1.0);
    yline(ax,b.BackgroundMean_kBq_mL,':','Color',[0.05 0.27 0.45],'LineWidth',1.4);
    xlim(ax,[-45 45]); ylim(ax,yl);
    xlabel(ax,'Distance from ROI centroid (mm)'); ylabel(ax,'kBq/mL');
    title(ax,names{d},'FontWeight','normal');
    set(ax,'FontName','Arial','FontSize',9,'Box','off','TickDir','out');
end
ax = nexttile(tl); hold(ax,'on');
histogram(ax,pet(BW),25,'FaceColor',[0.6 0.6 0.6],'EdgeColor','w');
xline(ax,b.ExpectedHot_kBq_mL,'-','Color',[0.80 0.33 0.18],'LineWidth',1.2);
xline(ax,mean(pet(BW)),'-k','LineWidth',1.2);
xlabel(ax,'Voxel value in 36-mm ROI (kBq/mL)'); ylabel(ax,'Voxels');
title(ax,'Values inside the ROI','FontWeight','normal');
set(ax,'FontName','Arial','FontSize',9,'Box','off','TickDir','out');
title(tl,sprintf('Acquisition %d, 36-mm sphere. Shaded: ROI extent. Orange: nominal hot. Blue dashed: nominal background; dotted: measured background. Black line (histogram): ROI mean.',s), ...
    'FontSize',8,'FontName','Arial');
base = fullfile(outDir,sprintf('Sphere36_Profile_Acq%02d',s));
exportgraphics(fig,[base '.png'],'Resolution',200,'BackgroundColor','white');
exportgraphics(fig,[base '.pdf'],'ContentType','vector','BackgroundColor','white');
close(fig);
end

function v = getfieldOr(S,f,default)
if isstruct(S) && isfield(S,f) && ~isempty(S.(f)), v = S.(f); else, v = default; end
if ischar(v), v = string(v); end
end

function s = passFail(tf)
if tf, s = 'PASS'; else, s = 'FAIL'; end
end

function out = ternary(c,a,b)
if c, out = a; else, out = b; end
end
