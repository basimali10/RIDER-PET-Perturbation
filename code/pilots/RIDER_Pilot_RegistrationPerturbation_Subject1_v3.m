function RIDER_Pilot_RegistrationPerturbation_Subject1_v3()
% RIDER_Pilot_RegistrationPerturbation_Subject1_v3
%
% MULTI-SEVERITY REGISTRATION PERTURBATION PILOT — SUBJECT 1
%
% Creates three controlled rigid-registration severity conditions:
%
%   Moderate : +/-2 mm translation per axis, +/-1 degree rotation per axis
%   High     : +/-4 mm translation per axis, +/-2 degrees rotation per axis
%   VeryHigh : +/-6 mm translation per axis, +/-3 degrees rotation per axis
%
% Ten realizations are generated at EACH severity (30 perturbed masks total).
%
% IMPORTANT CONTROL FEATURE
% -------------------------
% Realization directions are paired across severity levels. For a given seed,
% the same base random translation/rotation vector is used and then scaled by
% 1x, 2x, and 3x. Thus:
%
%   High     = 2 x Moderate
%   VeryHigh = 3 x Moderate
%
% for the same realization number. This gives a controlled dose-response
% design rather than unrelated random perturbations at each severity.
%
% Native PET is NEVER resampled or modified. Only the PET-space ROI mask is
% rigidly perturbed using nearest-neighbor inverse sampling.
%
% Outputs are Excel workbooks plus NIfTI perturbed masks. A copy of this .m
% file is saved inside the registration perturbation folder.
%
% This pilot calculates conventional PET quantitative metrics and P0-P100
% percentiles. Radiomics are intentionally NOT included here.

clc;
close all;

%% ========================================================================
% 1. Paths
% =========================================================================
projectRoot = 'I:\1.Rider Project';

petPath = fullfile( ...
    projectRoot,'Raw data','Subject 1','PET','Subject_1_PET.nii.gz');

maskPath = fullfile( ...
    projectRoot,'Raw data','Subject 1','PET', ...
    'Subject_1_ReferenceMask_On_PET.nii.gz');

pilotRoot = fullfile(projectRoot,'Pilot_Perturbation','01_Registration');

maskOut = fullfile(pilotRoot,'Masks_Multiseverity');
qcOut   = fullfile(pilotRoot,'QC_Multiseverity');
logOut  = fullfile(pilotRoot,'Logs_Multiseverity');

if ~isfolder(maskOut), mkdir(maskOut); end
if ~isfolder(qcOut), mkdir(qcOut); end
if ~isfolder(logOut), mkdir(logOut); end

% Severity-specific mask folders
severityNames = ["Moderate","High","VeryHigh"];
for s = 1:numel(severityNames)
    d = fullfile(maskOut,char(severityNames(s)));
    if ~isfolder(d), mkdir(d); end
end

% Preserve exact MATLAB script in the registration perturbation folder.
sourceScriptPath = [mfilename('fullpath') '.m'];
savedScriptPath = fullfile( ...
    pilotRoot,'RIDER_Pilot_RegistrationPerturbation_Subject1_v3.m');

if isfile(sourceScriptPath)
    if ~strcmpi(sourceScriptPath,savedScriptPath)
        copyfile(sourceScriptPath,savedScriptPath,'f');
    end
end

assert(isfile(petPath),'PET missing:\n%s',petPath);
assert(isfile(maskPath),'Mask missing:\n%s',maskPath);

%% ========================================================================
% 2. Controlled severity design
% =========================================================================
nR = 10;
seeds = (1001:1010)';

% The original pilot is the 1x condition.
baseTranslationLimit_mm = 2.0;
baseRotationLimit_deg   = 1.0;

severityMultiplier = [1 2 3];

translationLimit_mm = ...
    baseTranslationLimit_mm .* severityMultiplier; % [2 4 6]

rotationLimit_deg = ...
    baseRotationLimit_deg .* severityMultiplier;   % [1 2 3]

assert(numel(severityNames)==numel(severityMultiplier));

%% ========================================================================
% 3. Load native PET and clean PET-space mask
% =========================================================================
pInfo = niftiinfo(petPath);
mInfo = niftiinfo(maskPath);

PET = double(squeeze(niftiread(pInfo))) / 1000; % Bq/mL -> kBq/mL
M0  = uint8(squeeze(niftiread(mInfo)));

assert(isequal(size(PET),size(M0)),'PET/mask matrix mismatch');

spacing = double(pInfo.PixelDimensions(1:3));

assert(all(abs(spacing-double(mInfo.PixelDimensions(1:3)))<1e-9), ...
    'PET/mask spacing mismatch');

assert(all(ismember(0:8,double(unique(M0(:))'))), ...
    'Labels 0-8 are not all present');

voxelVol_mL = prod(spacing)/1000;

%% ========================================================================
% 4. Subject 1 Ge-68 expected concentrations
% =========================================================================
DF = 2^(-5/271);

ExpectedHot = 64.75*DF;
ExpectedBG  = 16.28*DF;
TrueTBR = 4.00;

%% ========================================================================
% 5. Rotation pivot = centroid of all labeled ROIs
% =========================================================================
[r0,c0,z0] = ind2sub(size(M0),find(M0>0));
pivot = [mean(r0) mean(c0) mean(z0)];

fprintf('\n============================================================\n');
fprintf(' RIDER REGISTRATION PERTURBATION PILOT — MULTI-SEVERITY\n');
fprintf('============================================================\n');
fprintf('Subject                  : 1\n');
fprintf('Realizations / severity  : %d\n',nR);
fprintf('Total perturbed masks    : %d\n',nR*numel(severityNames));
fprintf('Moderate                 : +/-2 mm, +/-1 deg per axis\n');
fprintf('High                     : +/-4 mm, +/-2 deg per axis\n');
fprintf('Very high                : +/-6 mm, +/-3 deg per axis\n');
fprintf('Pairing                   : same random direction, scaled 1x/2x/3x\n');
fprintf('PET handling             : native / read only / not resampled\n');
fprintf('Mask interpolation       : nearest-neighbor\n');
fprintf('Matrix                   : %d x %d x %d\n', ...
    size(PET,1),size(PET,2),size(PET,3));
fprintf('Spacing                  : %.6f x %.6f x %.6f mm\n', ...
    spacing(1),spacing(2),spacing(3));
fprintf('Expected hot             : %.6f kBq/mL\n',ExpectedHot);
fprintf('Expected background      : %.6f kBq/mL\n',ExpectedBG);
fprintf('============================================================\n\n');

%% ========================================================================
% 6. Clean metrics
% =========================================================================
[cleanHot,cleanBG,cleanPct] = quantifyPET( ...
    PET,M0,voxelVol_mL,ExpectedHot,ExpectedBG,TrueTBR);

cleanHot.Severity = repmat("Clean",height(cleanHot),1);
cleanHot.SeverityMultiplier = zeros(height(cleanHot),1);
cleanHot.Realization = zeros(height(cleanHot),1);
cleanHot.Seed = zeros(height(cleanHot),1);
cleanHot.IsClean = true(height(cleanHot),1);
cleanHot.TranslationLimit_mm = zeros(height(cleanHot),1);
cleanHot.RotationLimit_deg = zeros(height(cleanHot),1);
cleanHot.TranslationX_mm = zeros(height(cleanHot),1);
cleanHot.TranslationY_mm = zeros(height(cleanHot),1);
cleanHot.TranslationZ_mm = zeros(height(cleanHot),1);
cleanHot.TranslationMagnitude_mm = zeros(height(cleanHot),1);
cleanHot.RotationX_deg = zeros(height(cleanHot),1);
cleanHot.RotationY_deg = zeros(height(cleanHot),1);
cleanHot.RotationZ_deg = zeros(height(cleanHot),1);
cleanHot.RotationVectorMagnitude_deg = zeros(height(cleanHot),1);
cleanHot.DeltaMean_percent = zeros(height(cleanHot),1);
cleanHot.DeltaMax_percent = zeros(height(cleanHot),1);
cleanHot.DeltaTBRmean_percent = zeros(height(cleanHot),1);
cleanHot.DeltaTBRmax_percent = zeros(height(cleanHot),1);
cleanHot.DeltaRCmean_percent = zeros(height(cleanHot),1);
cleanHot.DeltaRCmax_percent = zeros(height(cleanHot),1);
cleanHot.DeltaCRCmean_pp = zeros(height(cleanHot),1);
cleanHot.DeltaCRCmax_pp = zeros(height(cleanHot),1);
cleanHot.DeltaSNR_percent = zeros(height(cleanHot),1);
cleanHot.DeltaCNR_percent = zeros(height(cleanHot),1);

cleanBG.Severity = "Clean";
cleanBG.SeverityMultiplier = 0;
cleanBG.Realization = 0;
cleanBG.Seed = 0;
cleanBG.IsClean = true;
cleanBG.TranslationLimit_mm = 0;
cleanBG.RotationLimit_deg = 0;
cleanBG.TranslationX_mm = 0;
cleanBG.TranslationY_mm = 0;
cleanBG.TranslationZ_mm = 0;
cleanBG.TranslationMagnitude_mm = 0;
cleanBG.RotationX_deg = 0;
cleanBG.RotationY_deg = 0;
cleanBG.RotationZ_deg = 0;
cleanBG.RotationVectorMagnitude_deg = 0;
cleanBG.DeltaBackgroundMean_percent = 0;
cleanBG.DeltaBackgroundSD_percent = 0;
cleanBG.DeltaBackgroundCOV_pp = 0;

cleanPct.Severity = repmat("Clean",height(cleanPct),1);
cleanPct.SeverityMultiplier = zeros(height(cleanPct),1);
cleanPct.Realization = zeros(height(cleanPct),1);
cleanPct.Seed = zeros(height(cleanPct),1);
cleanPct.IsClean = true(height(cleanPct),1);

AllHot = cleanHot;
AllBG  = cleanBG;
AllPct = cleanPct;
AllQC  = table();
Log    = table();

%% ========================================================================
% 7. Generate paired multi-severity perturbations
% =========================================================================
for r = 1:nR

    rng(seeds(r),'twister');

    % Draw ONCE for each realization using original pilot limits.
    baseT = (2*rand(1,3)-1)*baseTranslationLimit_mm;
    baseA = (2*rand(1,3)-1)*baseRotationLimit_deg;

    fprintf('REALIZATION %02d | seed %d\n',r,seeds(r));

    for s = 1:numel(severityNames)

        severity = severityNames(s);
        mult = severityMultiplier(s);

        % Exact paired scaling across severity.
        t = mult*baseT;
        a = mult*baseA;

        tMag = norm(t);
        aMag = norm(a);

        fprintf('  %-8s | T[%+.2f %+.2f %+.2f] mm | |T| %.2f mm | ', ...
            severity,t(1),t(2),t(3),tMag);
        fprintf('R[%+.2f %+.2f %+.2f] deg | |R| %.2f deg\n', ...
            a(1),a(2),a(3),aMag);

        %% Rigid perturbation of mask only
        Mp = rigidMaskNearest(M0,spacing,t,a,pivot);

        assert(all(ismember(1:8,double(unique(Mp(:))'))), ...
            '%s realization %d lost one or more labels.',severity,r);

        %% Save perturbed mask
        severityDir = fullfile(maskOut,char(severity));

        base = fullfile(severityDir, ...
            sprintf('Subject_1_RegPerturb_%s_R%02d_Mask', ...
            char(severity),r));

        gz = [base '.nii.gz'];

        if isfile(gz)
            error(['Output already exists:\n%s\n' ...
                'Delete or rename the prior multiseverity pilot outputs ' ...
                'before rerunning.'],gz);
        end

        outInfo = mInfo;
        outInfo.Datatype = 'uint8';
        outInfo.BitsPerPixel = 8;

        niftiwrite(Mp,base,outInfo,'Compressed',true);

        %% Label QC
        Q = maskQC(M0,Mp,spacing,voxelVol_mL);

        Q.Severity = repmat(severity,height(Q),1);
        Q.SeverityMultiplier = repmat(mult,height(Q),1);
        Q.Realization = repmat(r,height(Q),1);
        Q.Seed = repmat(seeds(r),height(Q),1);
        Q.TranslationLimit_mm = repmat(translationLimit_mm(s),height(Q),1);
        Q.RotationLimit_deg = repmat(rotationLimit_deg(s),height(Q),1);
        Q.TranslationX_mm = repmat(t(1),height(Q),1);
        Q.TranslationY_mm = repmat(t(2),height(Q),1);
        Q.TranslationZ_mm = repmat(t(3),height(Q),1);
        Q.TranslationMagnitude_mm = repmat(tMag,height(Q),1);
        Q.RotationX_deg = repmat(a(1),height(Q),1);
        Q.RotationY_deg = repmat(a(2),height(Q),1);
        Q.RotationZ_deg = repmat(a(3),height(Q),1);
        Q.RotationVectorMagnitude_deg = repmat(aMag,height(Q),1);

        AllQC = [AllQC; Q]; %#ok<AGROW>

        %% Quantitative PET metrics against unchanged native PET
        [H,B,Pct] = quantifyPET( ...
            PET,Mp,voxelVol_mL,ExpectedHot,ExpectedBG,TrueTBR);

        H.Severity = repmat(severity,height(H),1);
        H.SeverityMultiplier = repmat(mult,height(H),1);
        H.Realization = repmat(r,height(H),1);
        H.Seed = repmat(seeds(r),height(H),1);
        H.IsClean = false(height(H),1);
        H.TranslationLimit_mm = repmat(translationLimit_mm(s),height(H),1);
        H.RotationLimit_deg = repmat(rotationLimit_deg(s),height(H),1);
        H.TranslationX_mm = repmat(t(1),height(H),1);
        H.TranslationY_mm = repmat(t(2),height(H),1);
        H.TranslationZ_mm = repmat(t(3),height(H),1);
        H.TranslationMagnitude_mm = repmat(tMag,height(H),1);
        H.RotationX_deg = repmat(a(1),height(H),1);
        H.RotationY_deg = repmat(a(2),height(H),1);
        H.RotationZ_deg = repmat(a(3),height(H),1);
        H.RotationVectorMagnitude_deg = repmat(aMag,height(H),1);

        % Changes from clean reference, sphere by sphere.
        H.DeltaMean_percent = nan(height(H),1);
        H.DeltaMax_percent = nan(height(H),1);
        H.DeltaTBRmean_percent = nan(height(H),1);
        H.DeltaTBRmax_percent = nan(height(H),1);
        H.DeltaRCmean_percent = nan(height(H),1);
        H.DeltaRCmax_percent = nan(height(H),1);
        H.DeltaCRCmean_pp = nan(height(H),1);
        H.DeltaCRCmax_pp = nan(height(H),1);
        H.DeltaSNR_percent = nan(height(H),1);
        H.DeltaCNR_percent = nan(height(H),1);

        for L = 1:6

            ci = cleanHot.Label==L;
            hi = H.Label==L;

            H.DeltaMean_percent(hi) = ...
                pctChange(H.Mean_kBq_mL(hi),cleanHot.Mean_kBq_mL(ci));

            H.DeltaMax_percent(hi) = ...
                pctChange(H.Maximum_kBq_mL(hi),cleanHot.Maximum_kBq_mL(ci));

            H.DeltaTBRmean_percent(hi) = ...
                pctChange(H.TBRmean(hi),cleanHot.TBRmean(ci));

            H.DeltaTBRmax_percent(hi) = ...
                pctChange(H.TBRmax(hi),cleanHot.TBRmax(ci));

            H.DeltaRCmean_percent(hi) = ...
                pctChange(H.RCmean(hi),cleanHot.RCmean(ci));

            H.DeltaRCmax_percent(hi) = ...
                pctChange(H.RCmax(hi),cleanHot.RCmax(ci));

            H.DeltaCRCmean_pp(hi) = ...
                H.CRCmean_percent(hi)-cleanHot.CRCmean_percent(ci);

            H.DeltaCRCmax_pp(hi) = ...
                H.CRCmax_percent(hi)-cleanHot.CRCmax_percent(ci);

            H.DeltaSNR_percent(hi) = ...
                pctChange(H.SNR(hi),cleanHot.SNR(ci));

            H.DeltaCNR_percent(hi) = ...
                pctChange(H.CNR(hi),cleanHot.CNR(ci));
        end

        %% Background metadata / clean deltas
        B.Severity = severity;
        B.SeverityMultiplier = mult;
        B.Realization = r;
        B.Seed = seeds(r);
        B.IsClean = false;
        B.TranslationLimit_mm = translationLimit_mm(s);
        B.RotationLimit_deg = rotationLimit_deg(s);
        B.TranslationX_mm = t(1);
        B.TranslationY_mm = t(2);
        B.TranslationZ_mm = t(3);
        B.TranslationMagnitude_mm = tMag;
        B.RotationX_deg = a(1);
        B.RotationY_deg = a(2);
        B.RotationZ_deg = a(3);
        B.RotationVectorMagnitude_deg = aMag;

        B.DeltaBackgroundMean_percent = ...
            pctChange(B.BackgroundMean_kBq_mL, ...
            cleanBG.BackgroundMean_kBq_mL);

        B.DeltaBackgroundSD_percent = ...
            pctChange(B.BackgroundSD_kBq_mL, ...
            cleanBG.BackgroundSD_kBq_mL);

        B.DeltaBackgroundCOV_pp = ...
            B.BackgroundCOV_percent-cleanBG.BackgroundCOV_percent;

        %% Percentile metadata
        Pct.Severity = repmat(severity,height(Pct),1);
        Pct.SeverityMultiplier = repmat(mult,height(Pct),1);
        Pct.Realization = repmat(r,height(Pct),1);
        Pct.Seed = repmat(seeds(r),height(Pct),1);
        Pct.IsClean = false(height(Pct),1);

        AllHot = [AllHot; H]; %#ok<AGROW>
        AllBG  = [AllBG; B]; %#ok<AGROW>
        AllPct = [AllPct; Pct]; %#ok<AGROW>

        %% Whole-mask QC and transform log
        A0 = M0>0;
        A1 = Mp>0;

        wholeDice = ...
            2*nnz(A0&A1)/(nnz(A0)+nnz(A1));

        wholeJaccard = ...
            nnz(A0&A1)/nnz(A0|A1);

        c0 = centroidIdx(A0);
        c1 = centroidIdx(A1);

        centroidDisp = centroidMM(c0,c1,spacing);

        thisLog = table( ...
            severity,mult,r,seeds(r), ...
            translationLimit_mm(s),rotationLimit_deg(s), ...
            t(1),t(2),t(3),tMag, ...
            a(1),a(2),a(3),aMag, ...
            wholeDice,wholeJaccard,centroidDisp, ...
            'VariableNames',{ ...
            'Severity','SeverityMultiplier','Realization','Seed', ...
            'TranslationLimit_mm','RotationLimit_deg', ...
            'TranslationX_mm','TranslationY_mm','TranslationZ_mm', ...
            'TranslationMagnitude_mm', ...
            'RotationX_deg','RotationY_deg','RotationZ_deg', ...
            'RotationVectorMagnitude_deg', ...
            'WholeMaskDice','WholeMaskJaccard', ...
            'WholeMaskCentroidDisplacement_mm'});

        Log = [Log; thisLog]; %#ok<AGROW>
    end
end

%% ========================================================================
% 8. Variability summary, separately for each severity
% =========================================================================
metricVars = { ...
    'Mean_kBq_mL', ...
    'Maximum_kBq_mL', ...
    'TBRmean', ...
    'TBRmax', ...
    'RCmean', ...
    'RCmax', ...
    'CRCmean_percent', ...
    'CRCmax_percent', ...
    'SNR', ...
    'CNR'};

metricNames = { ...
    'Mean activity', ...
    'Maximum activity', ...
    'TBR mean', ...
    'TBR maximum', ...
    'RC mean', ...
    'RC maximum', ...
    'CRC mean', ...
    'CRC maximum', ...
    'SNR', ...
    'CNR'};

Summary = table();

for s = 1:numel(severityNames)

    severity = severityNames(s);

    P = AllHot(~AllHot.IsClean & AllHot.Severity==severity,:);

    for L = 1:6

        for m = 1:numel(metricVars)

            x = P.(metricVars{m})(P.Label==L);

            assert(numel(x)==nR, ...
                'Expected %d values for %s, label %d, metric %s.', ...
                nR,severity,L,metricVars{m});

            mu = mean(x);
            sd = std(x,0);

            covp = 100*sd/abs(mu);

            rc95 = 1.96*sqrt(2)*sd;
            rrc95 = 100*rc95/abs(mu);

            cleanVal = ...
                cleanHot.(metricVars{m})(cleanHot.Label==L);

            deltaPct = ...
                100*(mu-cleanVal)/abs(cleanVal);

            Summary = [Summary; table( ...
                severity,severityMultiplier(s), ...
                translationLimit_mm(s),rotationLimit_deg(s), ...
                L,cleanHot.Diameter_mm(cleanHot.Label==L), ...
                string(metricNames{m}),string(metricVars{m}), ...
                numel(x),cleanVal,mu,sd,covp,rc95,rrc95,deltaPct, ...
                'VariableNames',{ ...
                'Severity','SeverityMultiplier', ...
                'TranslationLimit_mm','RotationLimit_deg', ...
                'Label','Sphere_mm','Metric','Variable','N', ...
                'CleanValue','PerturbedMean','PerturbedSD', ...
                'PerturbationCOV_percent','PerturbationRC95', ...
                'PerturbationRelativeRC95_percent', ...
                'MeanDifferenceFromClean_percent'})]; %#ok<AGROW>
        end
    end
end

%% ========================================================================
% 9. Compact dose-response summary for principal metrics
% =========================================================================
principalVars = { ...
    'Mean_kBq_mL', ...
    'RCmean', ...
    'CRCmean_percent', ...
    'CNR'};

principalNames = { ...
    'Mean activity', ...
    'RC mean', ...
    'CRC mean', ...
    'CNR'};

DoseResponse = table();

for L = 1:6

    for m = 1:numel(principalVars)

        cleanVal = ...
            cleanHot.(principalVars{m})(cleanHot.Label==L);

        for s = 1:numel(severityNames)

            sev = severityNames(s);

            X = AllHot( ...
                ~AllHot.IsClean & ...
                AllHot.Severity==sev & ...
                AllHot.Label==L,:);

            values = X.(principalVars{m});

            DoseResponse = [DoseResponse; table( ...
                L,cleanHot.Diameter_mm(cleanHot.Label==L), ...
                string(principalNames{m}), ...
                string(principalVars{m}), ...
                sev,severityMultiplier(s), ...
                translationLimit_mm(s),rotationLimit_deg(s), ...
                cleanVal,mean(values),std(values,0), ...
                100*(mean(values)-cleanVal)/abs(cleanVal), ...
                'VariableNames',{ ...
                'Label','Sphere_mm','Metric','Variable', ...
                'Severity','SeverityMultiplier', ...
                'TranslationLimit_mm','RotationLimit_deg', ...
                'CleanValue','PerturbedMean','PerturbedSD', ...
                'MeanDifferenceFromClean_percent'})]; %#ok<AGROW>
        end
    end
end

%% ========================================================================
% 10. Save Excel outputs
% =========================================================================
transformLogXlsx = fullfile( ...
    logOut,'Registration_Multiseverity_Transform_Log.xlsx');

labelQcXlsx = fullfile( ...
    qcOut,'Registration_Multiseverity_Label_QC.xlsx');

quantMetricsXlsx = fullfile( ...
    qcOut,'Registration_Multiseverity_Quantitative_Metrics.xlsx');

backgroundXlsx = fullfile( ...
    qcOut,'Registration_Multiseverity_Background_Metrics.xlsx');

percentilesXlsx = fullfile( ...
    qcOut,'Registration_Multiseverity_Percentiles_P0_P100.xlsx');

variabilityXlsx = fullfile( ...
    qcOut,'Registration_Multiseverity_Perturbation_Variability.xlsx');

doseResponseXlsx = fullfile( ...
    qcOut,'Registration_Multiseverity_Dose_Response.xlsx');

% ALL rows
writetable(Log,transformLogXlsx,'Sheet','All');
writetable(AllQC,labelQcXlsx,'Sheet','All');
writetable(AllHot,quantMetricsXlsx,'Sheet','All');
writetable(AllBG,backgroundXlsx,'Sheet','All');
writetable(AllPct,percentilesXlsx,'Sheet','All');
writetable(Summary,variabilityXlsx,'Sheet','All');
writetable(DoseResponse,doseResponseXlsx,'Sheet','Dose_Response');

% Severity-specific sheets for easier inspection
for s = 1:numel(severityNames)

    sev = severityNames(s);
    sheet = char(sev);

    writetable( ...
        Log(Log.Severity==sev,:), ...
        transformLogXlsx,'Sheet',sheet);

    writetable( ...
        AllQC(AllQC.Severity==sev,:), ...
        labelQcXlsx,'Sheet',sheet);

    writetable( ...
        AllHot(~AllHot.IsClean & AllHot.Severity==sev,:), ...
        quantMetricsXlsx,'Sheet',sheet);

    writetable( ...
        AllBG(~AllBG.IsClean & AllBG.Severity==sev,:), ...
        backgroundXlsx,'Sheet',sheet);

    writetable( ...
        AllPct(~AllPct.IsClean & AllPct.Severity==sev,:), ...
        percentilesXlsx,'Sheet',sheet);

    writetable( ...
        Summary(Summary.Severity==sev,:), ...
        variabilityXlsx,'Sheet',sheet);
end

% Clean reference sheets
writetable(cleanHot,quantMetricsXlsx,'Sheet','Clean');
writetable(cleanBG,backgroundXlsx,'Sheet','Clean');
writetable(cleanPct,percentilesXlsx,'Sheet','Clean');

%% ========================================================================
% 11. Save plain-text run summary
% =========================================================================
summaryTxt = fullfile( ...
    logOut,'Registration_Multiseverity_Run_Summary.txt');

fid = fopen(summaryTxt,'w');

assert(fid~=-1,'Could not create run summary text file.');

fprintf(fid,'RIDER REGISTRATION PERTURBATION PILOT - MULTI-SEVERITY\n');
fprintf(fid,'=======================================================\n\n');
fprintf(fid,'Subject: 1\n');
fprintf(fid,'Realizations per severity: %d\n',nR);
fprintf(fid,'Total perturbations: %d\n\n',nR*numel(severityNames));

fprintf(fid,'Severity design:\n');
fprintf(fid,'Moderate : +/-2 mm translation and +/-1 deg rotation per axis\n');
fprintf(fid,'High     : +/-4 mm translation and +/-2 deg rotation per axis\n');
fprintf(fid,'VeryHigh : +/-6 mm translation and +/-3 deg rotation per axis\n\n');

fprintf(fid,'Paired design: same base random vector scaled exactly 1x, 2x, 3x.\n');
fprintf(fid,'Native PET resampled: NO\n');
fprintf(fid,'Clean mask overwritten: NO\n');
fprintf(fid,'Interpolation for labels: nearest-neighbor\n\n');

for s = 1:numel(severityNames)

    sev = severityNames(s);
    rows = Log(Log.Severity==sev,:);

    fprintf(fid,'%s\n',char(sev));
    fprintf(fid,'  N = %d\n',height(rows));
    fprintf(fid,'  Translation magnitude range = %.3f to %.3f mm\n', ...
        min(rows.TranslationMagnitude_mm), ...
        max(rows.TranslationMagnitude_mm));
    fprintf(fid,'  Rotation-vector magnitude range = %.3f to %.3f deg\n', ...
        min(rows.RotationVectorMagnitude_deg), ...
        max(rows.RotationVectorMagnitude_deg));
    fprintf(fid,'  Whole-mask Dice range = %.6f to %.6f\n', ...
        min(rows.WholeMaskDice), ...
        max(rows.WholeMaskDice));
    fprintf(fid,'  Whole-mask centroid displacement range = %.3f to %.3f mm\n\n', ...
        min(rows.WholeMaskCentroidDisplacement_mm), ...
        max(rows.WholeMaskCentroidDisplacement_mm));
end

fprintf(fid,'Saved MATLAB script:\n%s\n\n',savedScriptPath);
fprintf(fid,'Quantitative metrics:\n%s\n\n',quantMetricsXlsx);
fprintf(fid,'Dose-response summary:\n%s\n\n',doseResponseXlsx);
fprintf(fid,'Transform log:\n%s\n',transformLogXlsx);

fclose(fid);

%% ========================================================================
% 12. Console completion
% =========================================================================
fprintf('\n============================================================\n');
fprintf(' MULTI-SEVERITY REGISTRATION PILOT COMPLETE\n');
fprintf('============================================================\n');
fprintf('Moderate masks          : %d\n',nR);
fprintf('High masks              : %d\n',nR);
fprintf('Very-high masks         : %d\n',nR);
fprintf('Total masks             : %d\n',nR*numel(severityNames));
fprintf('PET resampled           : NO\n');
fprintf('Clean files overwritten : NO\n');
fprintf('\nSaved MATLAB script:\n%s\n',savedScriptPath);
fprintf('\nMetrics Excel:\n%s\n',quantMetricsXlsx);
fprintf('\nDose-response Excel:\n%s\n',doseResponseXlsx);
fprintf('\nQC Excel:\n%s\n',labelQcXlsx);
fprintf('\nTransform log Excel:\n%s\n',transformLogXlsx);
fprintf('\nRun summary:\n%s\n',summaryTxt);
fprintf('============================================================\n');

end


%% =========================================================================
% PET quantification
% =========================================================================
function [H,B,Pct] = quantifyPET( ...
    PET,M,voxelVol,ExpectedHot,ExpectedBG,TrueTBR)

names = [ ...
    "36 mm sphere"
    "27 mm sphere"
    "21 mm sphere"
    "16 mm sphere"
    "12 mm sphere"
    "9 mm sphere"
    "20 mm background center"
    "20 mm background other"];

diam = [36;27;21;16;12;9;20;20];

Label = (1:8)';
ROI = names;
Diameter_mm = diam;

VoxelCount = zeros(8,1);
ROI_Volume_mL = zeros(8,1);
Mean_kBq_mL = nan(8,1);
Median_kBq_mL = nan(8,1);
SD_kBq_mL = nan(8,1);
Minimum_kBq_mL = nan(8,1);
Maximum_kBq_mL = nan(8,1);
P = nan(8,101);

for L = 1:8

    x = PET(M==L);

    assert(~isempty(x),'Empty label %d',L);
    assert(all(isfinite(x)),'Non-finite ROI values in label %d',L);

    VoxelCount(L) = numel(x);
    ROI_Volume_mL(L) = numel(x)*voxelVol;

    Mean_kBq_mL(L) = mean(x);
    Median_kBq_mL(L) = median(x);
    SD_kBq_mL(L) = std(x,0);
    Minimum_kBq_mL(L) = min(x);
    Maximum_kBq_mL(L) = max(x);

    P(L,:) = prctile(x,0:100);
end

pNames = arrayfun( ...
    @(q)sprintf('P%d',q),0:100,'UniformOutput',false);

Pct = [ ...
    table(Label,ROI,Diameter_mm,VoxelCount,ROI_Volume_mL), ...
    array2table(P,'VariableNames',pNames)];

% Equal-weight RMS combination of background ROI SDs.
BGmean = (Mean_kBq_mL(7)+Mean_kBq_mL(8))/2;

BGsd = sqrt( ...
    (SD_kBq_mL(7)^2 + SD_kBq_mL(8)^2)/2);

BGCOV = 100*BGsd/BGmean;

B = table( ...
    BGmean,BGsd,BGCOV,ExpectedBG, ...
    Mean_kBq_mL(7),Mean_kBq_mL(8), ...
    SD_kBq_mL(7),SD_kBq_mL(8), ...
    VoxelCount(7),VoxelCount(8), ...
    'VariableNames',{ ...
    'BackgroundMean_kBq_mL', ...
    'BackgroundSD_kBq_mL', ...
    'BackgroundCOV_percent', ...
    'ExpectedBackground_kBq_mL', ...
    'Background7Mean_kBq_mL', ...
    'Background8Mean_kBq_mL', ...
    'Background7SD_kBq_mL', ...
    'Background8SD_kBq_mL', ...
    'Background7VoxelCount', ...
    'Background8VoxelCount'});

H = table( ...
    Label(1:6),ROI(1:6),Diameter_mm(1:6), ...
    VoxelCount(1:6),ROI_Volume_mL(1:6), ...
    Mean_kBq_mL(1:6),Median_kBq_mL(1:6), ...
    SD_kBq_mL(1:6),Minimum_kBq_mL(1:6), ...
    Maximum_kBq_mL(1:6), ...
    'VariableNames',{ ...
    'Label','ROI','Diameter_mm','VoxelCount','ROI_Volume_mL', ...
    'Mean_kBq_mL','Median_kBq_mL','SD_kBq_mL', ...
    'Minimum_kBq_mL','Maximum_kBq_mL'});

H.BackgroundMean_kBq_mL = repmat(BGmean,6,1);
H.BackgroundSD_kBq_mL = repmat(BGsd,6,1);
H.BackgroundCOV_percent = repmat(BGCOV,6,1);

H.ExpectedHot_kBq_mL = repmat(ExpectedHot,6,1);
H.ExpectedBackground_kBq_mL = repmat(ExpectedBG,6,1);

H.TBRmean = H.Mean_kBq_mL/BGmean;
H.TBRmax = H.Maximum_kBq_mL/BGmean;

H.RCmean = H.Mean_kBq_mL/ExpectedHot;
H.RCmax = H.Maximum_kBq_mL/ExpectedHot;

H.CRCmean_percent = ...
    100*(H.TBRmean-1)/(TrueTBR-1);

H.CRCmax_percent = ...
    100*(H.TBRmax-1)/(TrueTBR-1);

H.SNR = H.Mean_kBq_mL/BGsd;
H.CNR = (H.Mean_kBq_mL-BGmean)/BGsd;

H.BiasMean_percent = ...
    100*(H.Mean_kBq_mL-ExpectedHot)/ExpectedHot;

H.BiasMax_percent = ...
    100*(H.Maximum_kBq_mL-ExpectedHot)/ExpectedHot;

end


%% =========================================================================
% Label-wise mask QC
% =========================================================================
function Q = maskQC(A,B,spacing,voxelVol)

names = [ ...
    "36 mm sphere"
    "27 mm sphere"
    "21 mm sphere"
    "16 mm sphere"
    "12 mm sphere"
    "9 mm sphere"
    "20 mm background center"
    "20 mm background other"];

Label = (1:8)';
ROI = names;

CleanVoxelCount = zeros(8,1);
PerturbedVoxelCount = zeros(8,1);
VolumeDifference_percent = nan(8,1);
Dice = nan(8,1);
Jaccard = nan(8,1);
CentroidDisplacement_mm = nan(8,1);

for L = 1:8

    X = A==L;
    Y = B==L;

    CleanVoxelCount(L) = nnz(X);
    PerturbedVoxelCount(L) = nnz(Y);

    VolumeDifference_percent(L) = ...
        100*(PerturbedVoxelCount(L)-CleanVoxelCount(L)) ...
        / CleanVoxelCount(L);

    inter = nnz(X&Y);
    uni = nnz(X|Y);

    Dice(L) = 2*inter/(nnz(X)+nnz(Y));
    Jaccard(L) = inter/uni;

    CentroidDisplacement_mm(L) = ...
        centroidMM(centroidIdx(X),centroidIdx(Y),spacing);
end

CleanVolume_mL = CleanVoxelCount*voxelVol;
PerturbedVolume_mL = PerturbedVoxelCount*voxelVol;

Q = table( ...
    Label,ROI, ...
    CleanVoxelCount,PerturbedVoxelCount, ...
    CleanVolume_mL,PerturbedVolume_mL, ...
    VolumeDifference_percent,Dice,Jaccard, ...
    CentroidDisplacement_mm);

end


%% =========================================================================
% Rigid nearest-neighbor mask perturbation
% =========================================================================
function Mout = rigidMaskNearest(M,spacing,t,a,pivot)

[nr,nc,nz] = size(M);

dy = spacing(1);
dx = spacing(2);
dz = spacing(3);

[r,c,z] = ndgrid(1:nr,1:nc,1:nz);

xOut = (double(c)-pivot(2))*dx;
yOut = (double(r)-pivot(1))*dy;
zOut = (double(z)-pivot(3))*dz;

P = [xOut(:)'; yOut(:)'; zOut(:)'];

rx = deg2rad(a(1));
ry = deg2rad(a(2));
rz = deg2rad(a(3));

Rx = [ ...
    1 0 0
    0 cos(rx) -sin(rx)
    0 sin(rx) cos(rx)];

Ry = [ ...
    cos(ry) 0 sin(ry)
    0 1 0
    -sin(ry) 0 cos(ry)];

Rz = [ ...
    cos(rz) -sin(rz) 0
    sin(rz) cos(rz) 0
    0 0 1];

R = Rz*Ry*Rx;

% Inverse mapping from output voxel centers into clean mask.
Pin = R'*(P-t(:));

ci = round(Pin(1,:)/dx+pivot(2));
ri = round(Pin(2,:)/dy+pivot(1));
zi = round(Pin(3,:)/dz+pivot(3));

valid = ...
    ri>=1 & ri<=nr & ...
    ci>=1 & ci<=nc & ...
    zi>=1 & zi<=nz;

Mout = zeros(size(M),'uint8');

outIdx = find(valid);

inIdx = sub2ind( ...
    size(M),ri(valid),ci(valid),zi(valid));

Mout(outIdx) = M(inIdx);

end


%% =========================================================================
% Binary centroid [row column slice]
% =========================================================================
function c = centroidIdx(B)

[r,col,z] = ind2sub(size(B),find(B));

assert(~isempty(r),'Empty mask');

c = [mean(r) mean(col) mean(z)];

end


%% =========================================================================
% Centroid displacement in mm
% =========================================================================
function d = centroidMM(c1,c2,s)

dv = [ ...
    (c2(1)-c1(1))*s(1), ...
    (c2(2)-c1(2))*s(2), ...
    (c2(3)-c1(3))*s(3)];

d = sqrt(sum(dv.^2));

end


%% =========================================================================
% Percent change helper
% =========================================================================
function p = pctChange(newValue,referenceValue)

p = 100*(newValue-referenceValue)/abs(referenceValue);

end
