function RIDER_Generate_Publication_Figures()
% RIDER_Generate_Publication_Figures
% -------------------------------------------------------------------------
% Regenerates the ten numerical-summary tables and the six publication
% figures of the RIDER phantom PET/CT repeatability and perturbation study
% from the stored result files, then checks every regenerated table against
% the locked tables of the 4 October 2026 figure run.
%
% This script replaces the original figure-generation script, which was not
% preserved. It was rebuilt from the locked numerical summaries, figure
% legends and run notes, and reproduces all ten locked summary tables.
%
% RUN
%   >> RIDER_Generate_Publication_Figures
%
% INPUT LAYOUT (detected automatically)
%   GitHub layout : this file in <repo>/code/figures/, inputs in
%                   <repo>/results/..., locked tables in
%                   <repo>/figures/numerical_summaries/
%   Project layout: inputs in I:\1.Rider Project\3.Output and
%                   \5.Perturbations, locked tables in
%                   \6.Publication_Figures\MATLAB_20261004_124647003\
%                   Numerical_Summaries
%
% OUTPUT (new folder, nothing existing is modified)
%   <figures folder>/REGENERATED_<yyyyMMdd_HHmmss>/
%       Numerical_Summaries/*.csv        ten regenerated tables
%       Figure_1.pdf ... Figure_6.pdf    vector figures
%       Figure_1.tif ... Figure_6.tif    600-dpi TIFF
%       Figure_1_Preview.png ...         150-dpi previews
%       Summary_Comparison_To_Locked.csv table-by-table comparison
%       Consistency_Checks.csv           data checks (as in the run notes)
%       Run_Notes.txt
%
% DEFINITIONS (as in the figure legends)
%   Mean     arithmetic mean of realization-level values
%   MeanAbs  arithmetic mean of absolute realization-level values
%   SD       sample SD (N-1)
%
% Requires MATLAB R2024a or later (tiledlayout, exportgraphics).
% -------------------------------------------------------------------------

clc;
close all;

%% ========================================================================
% 1. Paths
% =========================================================================
P = resolvePaths();
fprintf('Layout          : %s\n',P.layout);
fprintf('Output folder   : %s\n\n',P.outDir);
mkdir(P.outDir);
mkdir(fullfile(P.outDir,'Numerical_Summaries'));

%% ========================================================================
% 2. Read inputs
% =========================================================================
opts = {'TextType','string','VariableNamingRule','preserve'};

baseRep  = readtable(P.baseRep,opts{:});
baseDer  = readtable(P.baseDerived,opts{:});
radRep   = readtable(P.radRep,opts{:});
radFeat  = readtable(P.radFeatures,opts{:});
reg      = readtable(P.regXlsx,'Sheet','All_Perturbed',opts{:});
roi      = readtable(P.roiXlsx,'Sheet','All_Perturbed',opts{:});
noi      = readtable(P.noiseXlsx,'Sheet','All_Perturbed',opts{:});
noiBG    = readtable(P.noiseBGXlsx,'Sheet','All_Perturbed',opts{:});
den      = readtable(P.denCsv,opts{:});
denBG    = readtable(P.denBGCsv,opts{:});

denoised   = den(den.State=="Denoised",:);
denoisedBG = denBG(denBG.State=="Denoised",:);
cleanBG    = denBG(denBG.State=="Clean",:);

%% ========================================================================
% 3. Numerical summaries
% =========================================================================
deltaVars = {'Delta_MeanActivity_percent','Delta_MaxActivity_percent', ...
    'Delta_TBRmean_percent','Delta_TBRmax_percent', ...
    'Delta_RCmean_percent','Delta_RCmax_percent', ...
    'Delta_CRCmean_percentagePoints','Delta_CRCmax_percentagePoints', ...
    'Delta_SNR_percent','Delta_CNR_percent', ...
    'Delta_BiasMean_percentagePoints','Delta_BiasMax_percentagePoints'};

endpointStems = {'MeanActivity_percent','MaxActivity_percent', ...
    'TBRmean_percent','TBRmax_percent','RCmean_percent','RCmax_percent', ...
    'SNR_percent','CNR_percent', ...
    'CRCmean_percentagePoints','CRCmax_percentagePoints', ...
    'BiasMean_percentagePoints','BiasMax_percentagePoints'};
residualVars = strcat('ResidualFromClean_',endpointStems);
noisyVars    = strcat('DeltaFromNoisy_',endpointStems);

S = struct();
S.Baseline_Repeatability_AllMetrics = baseRep;
S.Radiomics_Repeatability_All12Features = radRep;
S.Registration_Signed_and_Absolute_Changes = ...
    summarizeGroups(reg,{'Severity','Diameter_mm'},deltaVars);
S.ROI_Signed_and_Absolute_Changes = ...
    summarizeGroups(roi,{'Experiment','PerturbationType','Severity','Diameter_mm'},deltaVars);
S.Noise_Signed_and_Absolute_Changes = ...
    summarizeGroups(noi,{'Severity','Diameter_mm'},deltaVars);
S.Noise_Achieved_COV = noiseAchievedCOV(noiBG);
S.Denoising_Residuals_From_Clean = ...
    summarizeGroups(denoised,{'Filter','Severity','Diameter_mm'},residualVars);
S.Denoising_Changes_From_Noisy = ...
    summarizeGroups(denoised,{'Filter','Severity','Diameter_mm'},noisyVars);
S.Denoising_Background_COV = ...
    summarizeGroups(denoisedBG,{'Filter','Severity'},{'BackgroundCOV_percent'});
S.Stored_Noisy_Input_Comparison = storedNoisyComparison(den,noi,denBG,noiBG);

names = fieldnames(S);
for k = 1:numel(names)
    writetable(S.(names{k}), ...
        fullfile(P.outDir,'Numerical_Summaries',[names{k} '.csv']));
end

%% ========================================================================
% 4. Compare with the locked tables
% =========================================================================
cmp = table('Size',[numel(names) 6], ...
    'VariableTypes',{'string','string','double','double','double','string'}, ...
    'VariableNames',{'Table','Status','Rows','Columns', ...
    'MaxScaledNumericDifference','Note'});
for k = 1:numel(names)
    lockedPath = fullfile(P.lockedDir,[names{k} '.csv']);
    [status,maxDiff,note] = compareToLocked(S.(names{k}),lockedPath);
    cmp.Table(k) = names{k};
    cmp.Status(k) = status;
    cmp.Rows(k) = height(S.(names{k}));
    cmp.Columns(k) = width(S.(names{k}));
    cmp.MaxScaledNumericDifference(k) = maxDiff;
    cmp.Note(k) = note;
    fprintf('%-45s %s  (max scaled diff %.3g) %s\n', ...
        names{k},status,maxDiff,note);
end
writetable(cmp,fullfile(P.outDir,'Summary_Comparison_To_Locked.csv'));

%% ========================================================================
% 5. Consistency checks (as recorded in the original run notes)
% =========================================================================
checks = consistencyChecks(baseRep,baseDer,radRep,radFeat, ...
    reg,roi,noi,noiBG,den,S);
writetable(checks,fullfile(P.outDir,'Consistency_Checks.csv'));
fprintf('\nConsistency checks: %d of %d PASS\n', ...
    sum(checks.Status=="PASS"),height(checks));

%% ========================================================================
% 6. Figures
% =========================================================================
st = figureStyle();
makeFigure1(S,st,P.outDir);
makeFigure2(S,st,P.outDir);
makeFigure3(S,st,P.outDir);
makeFigure4(S,st,P.outDir);
makeFigure5(S,st,P.outDir);
makeFigure6(S,cleanBG,st,P.outDir);

%% ========================================================================
% 7. Run notes
% =========================================================================
fid = fopen(fullfile(P.outDir,'Run_Notes.txt'),'w');
fprintf(fid,'RIDER PUBLICATION FIGURES - REGENERATED\n');
fprintf(fid,'Generated: %s\n',char(datetime('now','Format','yyyy-MM-dd HH:mm:ss')));
fprintf(fid,'MATLAB: %s\n',version);
fprintf(fid,'Layout: %s\n',P.layout);
fprintf(fid,'Locked tables compared: %s\n',P.lockedDir);
fprintf(fid,'Tables matching locked values: %d of %d\n', ...
    sum(cmp.Status=="MATCH"),height(cmp));
fprintf(fid,'Consistency checks passing: %d of %d\n', ...
    sum(checks.Status=="PASS"),height(checks));
fprintf(fid,['Figures are regenerated from the same summary values; ' ...
    'styling follows the locked figures but is not guaranteed to be ' ...
    'pixel-identical.\n']);
fclose(fid);

fprintf('\nDone. Tables matching locked values: %d of %d\n', ...
    sum(cmp.Status=="MATCH"),height(cmp));
fprintf('Output: %s\n',P.outDir);
end

%% ========================================================================
% PATHS
% =========================================================================
function P = resolvePaths()
here = fileparts(mfilename('fullpath'));
repoRoot = fullfile(here,'..','..');
stamp = char(datetime('now','Format','yyyyMMdd_HHmmss'));

if isfolder(fullfile(repoRoot,'results')) && ...
        isfolder(fullfile(repoRoot,'figures','numerical_summaries'))
    P.layout = 'GitHub repository';
    outRoot  = fullfile(repoRoot,'results','output');
    pertRoot = fullfile(repoRoot,'results','perturbations');
    P.lockedDir = fullfile(repoRoot,'figures','numerical_summaries');
    P.outDir = fullfile(repoRoot,'figures',['REGENERATED_' stamp]);
else
    projectRoot = 'I:\1.Rider Project';
    P.layout = 'Project folder';
    outRoot  = fullfile(projectRoot,'3.Output');
    pertRoot = fullfile(projectRoot,'5.Perturbations');
    P.lockedDir = fullfile(projectRoot,'6.Publication_Figures', ...
        'MATLAB_20261004_124647003','Numerical_Summaries');
    P.outDir = fullfile(projectRoot,'6.Publication_Figures', ...
        ['REGENERATED_' stamp]);
end

P.baseRep     = fullfile(outRoot,'PET_Quantification','Batch_All20', ...
    'Corrected_PET_Repeatability_BySphere_AllMetrics.csv');
P.baseDerived = fullfile(outRoot,'PET_Quantification','Batch_All20', ...
    'Corrected_PET_Derived_Metrics_All20.csv');
P.radRep      = fullfile(outRoot,'Radiomics Extraction', ...
    'Objective5_MATLAB_Radiomics_Repeatability_BySphere_AllFeatures.csv');
P.radFeatures = fullfile(outRoot,'Radiomics Extraction', ...
    'Objective5_MATLAB_Radiomics_Features_All20.csv');
P.regXlsx     = fullfile(pertRoot,'Registration Perturbation Batch','Results', ...
    'Registration_AllSubjects_Quantitative_Metrics.xlsx');
P.roiXlsx     = fullfile(pertRoot,'ROI_Perturbation_Batch','Results', ...
    'ROI_AllSubjects_Quantitative_Metrics.xlsx');
P.noiseXlsx   = fullfile(pertRoot,'Noise_Perturbation_Batch','Results', ...
    'Noise_AllSubjects_Quantitative_Metrics.xlsx');
P.noiseBGXlsx = fullfile(pertRoot,'Noise_Perturbation_Batch','Results', ...
    'Noise_AllSubjects_Background_Metrics.xlsx');
P.denCsv      = fullfile(pertRoot,'Denoising_Perturbation_Batch','Results', ...
    'Denoising_AllSubjects_Quantitative_Metrics.csv');
P.denBGCsv    = fullfile(pertRoot,'Denoising_Perturbation_Batch','Results', ...
    'Denoising_AllSubjects_Background_Metrics.csv');

inputs = {P.baseRep,P.baseDerived,P.radRep,P.radFeatures,P.regXlsx, ...
    P.roiXlsx,P.noiseXlsx,P.noiseBGXlsx,P.denCsv,P.denBGCsv};
for k = 1:numel(inputs)
    assert(isfile(inputs{k}),'Input not found:\n%s',inputs{k});
end
assert(isfolder(P.lockedDir),'Locked summary folder not found:\n%s',P.lockedDir);
end

%% ========================================================================
% SUMMARIES
% =========================================================================
function out = summarizeGroups(T,keyVars,valueVars)
% Groups are returned in sorted order (text alphabetical, numbers ascending).
[G,out] = findgroups(T(:,keyVars));
out.AcquisitionCount = splitapply(@(s) numel(unique(s)),T.Subject,G);
out.RealizationsPerAcquisition = splitapply(@(r) numel(unique(r)),T.Realization,G);
out.TechnicalRowCount = splitapply(@numel,T.Subject,G);
for k = 1:numel(valueVars)
    x = T.(valueVars{k});
    out.(['Mean_' valueVars{k}])    = splitapply(@mean,x,G);
    out.(['MeanAbs_' valueVars{k}]) = splitapply(@(v) mean(abs(v)),x,G);
end
end

function out = noiseAchievedCOV(noiBG)
sev = ["Moderate";"High";"Very_High"];
n = numel(sev);
out = table('Size',[n 9], ...
    'VariableTypes',[{'string'},repmat({'double'},1,8)], ...
    'VariableNames',{'Severity','TargetCOV_percent','MeanAchievedCOV_percent', ...
    'SDAchievedCOV_percent','MinAchievedCOV_percent','MaxAchievedCOV_percent', ...
    'AcquisitionCount','RealizationsPerAcquisition','TechnicalRowCount'});
for k = 1:n
    r = noiBG(noiBG.Severity==sev(k),:);
    x = r.BackgroundCOV_percent;
    target = unique(r.TargetBackgroundCOV_percent);
    assert(isscalar(target),'Severity %s has more than one target COV.',sev(k));
    out.Severity(k) = sev(k);
    out.TargetCOV_percent(k) = target;
    out.MeanAchievedCOV_percent(k) = mean(x);
    out.SDAchievedCOV_percent(k) = std(x);
    out.MinAchievedCOV_percent(k) = min(x);
    out.MaxAchievedCOV_percent(k) = max(x);
    out.AcquisitionCount(k) = numel(unique(r.Subject));
    out.RealizationsPerAcquisition(k) = numel(unique(r.Realization));
    out.TechnicalRowCount(k) = height(r);
end
end

function out = storedNoisyComparison(den,noi,denBG,noiBG)
% Compares the noisy endpoints stored by the noise branch (pre-save double
% values) with those read back by the denoising branch (float32 NIfTI).
tol = double(eps('single'));
scope = strings(0,1); endpoint = strings(0,1);
maxAbs = zeros(0,1); maxScaled = zeros(0,1);

keys = {'Subject','Severity','Realization','Label'};
hotEndpoints = {'Mean_kBq_mL','Maximum_kBq_mL','RCmean','RCmax','CRCmean_percent'};
A = den(den.State=="Noisy",[keys hotEndpoints]);
B = noi(:,[keys hotEndpoints]);
J = innerjoin(A,B,'Keys',keys);
assert(height(J)==height(B),'Noisy hot-sphere rows do not match one to one.');
for k = 1:numel(hotEndpoints)
    a = J.([hotEndpoints{k} '_A']); b = J.([hotEndpoints{k} '_B']);
    scope(end+1,1) = "Hot_spheres"; endpoint(end+1,1) = hotEndpoints{k}; %#ok<AGROW>
    maxAbs(end+1,1) = max(abs(a-b)); %#ok<AGROW>
    maxScaled(end+1,1) = max(abs(a-b)./(1+abs(b))); %#ok<AGROW>
end

keys = {'Subject','Severity','Realization'};
bgEndpoints = {'BackgroundMean_kBq_mL','BackgroundCOV_percent'};
A = denBG(denBG.State=="Noisy",[keys bgEndpoints]);
B = noiBG(:,[keys bgEndpoints]);
J = innerjoin(A,B,'Keys',keys);
assert(height(J)==height(B),'Noisy background rows do not match one to one.');
for k = 1:numel(bgEndpoints)
    a = J.([bgEndpoints{k} '_A']); b = J.([bgEndpoints{k} '_B']);
    scope(end+1,1) = "Background"; endpoint(end+1,1) = bgEndpoints{k}; %#ok<AGROW>
    maxAbs(end+1,1) = max(abs(a-b)); %#ok<AGROW>
    maxScaled(end+1,1) = max(abs(a-b)./(1+abs(b))); %#ok<AGROW>
end

out = table(scope,endpoint,maxAbs,maxScaled,repmat(tol,numel(scope),1), ...
    'VariableNames',{'Scope','Endpoint','MaxAbsoluteDifference', ...
    'MaxScaledDifference','ScaledTolerance'});
end

%% ========================================================================
% COMPARISON WITH LOCKED TABLES
% =========================================================================
function [status,maxDiff,note] = compareToLocked(newT,lockedPath)
tolerance = 1e-9;
maxDiff = 0;
if ~isfile(lockedPath)
    status = "NO_LOCKED_FILE"; maxDiff = NaN; note = string(lockedPath); return;
end
oldT = readtable(lockedPath,'TextType','string','VariableNamingRule','preserve');
if ~isequal(string(oldT.Properties.VariableNames),string(newT.Properties.VariableNames))
    status = "DIFFERENT"; maxDiff = NaN; note = "column names differ"; return;
end
if height(oldT)~=height(newT)
    status = "DIFFERENT"; maxDiff = NaN;
    note = sprintf("row count %d vs locked %d",height(newT),height(oldT)); return;
end
bad = strings(0,1);
for c = 1:width(newT)
    a = newT{:,c}; b = oldT{:,c};
    if isnumeric(a) && isnumeric(b)
        nanA = isnan(a); nanB = isnan(b);
        if ~isequal(nanA,nanB)
            bad(end+1) = string(newT.Properties.VariableNames{c}) + " (NaN pattern)"; %#ok<AGROW>
            continue;
        end
        ok = ~nanA;
        if any(ok)
            d = max(abs(a(ok)-b(ok))./(1+abs(b(ok))));
            maxDiff = max(maxDiff,d);
            if d>tolerance
                bad(end+1) = string(newT.Properties.VariableNames{c}); %#ok<AGROW>
            end
        end
    else
        a = fillmissing(string(a),'constant',""); b = fillmissing(string(b),'constant',"");
        if ~isequal(strtrim(a),strtrim(b))
            bad(end+1) = string(newT.Properties.VariableNames{c}) + " (text)"; %#ok<AGROW>
        end
    end
end
if isempty(bad)
    status = "MATCH"; note = "";
else
    status = "DIFFERENT"; note = strjoin(bad,"; ");
end
end

%% ========================================================================
% CONSISTENCY CHECKS
% =========================================================================
function checks = consistencyChecks(baseRep,baseDer,radRep,radFeat, ...
    reg,roi,noi,noiBG,den,S)
name = strings(0,1); status = strings(0,1); detail = strings(0,1);
    function add(n,pass,d)
        name(end+1,1) = n; status(end+1,1) = string(ternary(pass,"PASS","FAIL"));
        detail(end+1,1) = d;
    end

% Expected row counts
add("Registration perturbed rows = 3600",height(reg)==3600,sprintf("%d",height(reg)));
add("ROI perturbed rows = 14400",height(roi)==14400,sprintf("%d",height(roi)));
add("Noise perturbed rows = 3600",height(noi)==3600,sprintf("%d",height(noi)));
add("Noise background rows = 600",height(noiBG)==600,sprintf("%d",height(noiBG)));
add("Denoised rows = 10800",sum(den.State=="Denoised")==10800, ...
    sprintf("%d",sum(den.State=="Denoised")));

% Acquisitions 1-20 and balanced realizations
tabs = {S.Registration_Signed_and_Absolute_Changes,S.ROI_Signed_and_Absolute_Changes, ...
    S.Noise_Signed_and_Absolute_Changes,S.Denoising_Residuals_From_Clean, ...
    S.Denoising_Background_COV};
balanced = true;
for k = 1:numel(tabs)
    t = tabs{k};
    balanced = balanced && all(t.AcquisitionCount==20) && ...
        all(t.RealizationsPerAcquisition==10) && all(t.TechnicalRowCount==200);
end
add("Every summary cell: 20 acquisitions x 10 realizations = 200",balanced,"");
add("Acquisitions are 1-20",isequal(unique(reg.Subject)',1:20) && ...
    isequal(unique(den.Subject)',1:20),"");

% Baseline agreement: recompute mean and sample SD from per-acquisition values
d = 0;
for r = 1:height(baseRep)
    v = baseDer.(baseRep.QuantitativeMetric(r))(baseDer.Label==baseRep.Label(r));
    d = max([d, abs(mean(v)-baseRep.Mean(r))/(1+abs(baseRep.Mean(r))), ...
        abs(std(v)-baseRep.SD(r))/(1+abs(baseRep.SD(r))), ...
        abs(100*std(v)/abs(mean(v))-baseRep.CV_percent(r))/(1+abs(baseRep.CV_percent(r)))]);
end
add("Baseline mean/SD/COV recomputed from per-acquisition metrics",d<1e-9, ...
    sprintf("max scaled diff %.3g",d));

% Radiomic summary checks (144 rows)
d = 0;
for r = 1:height(radRep)
    v = radFeat.(radRep.Feature(r))(radFeat.Modality==radRep.Modality(r) & ...
        radFeat.Label==radRep.Label(r));
    d = max([d, abs(mean(v)-radRep.Mean(r))/(1+abs(radRep.Mean(r))), ...
        abs(std(v)-radRep.SD(r))/(1+abs(radRep.SD(r)))]);
end
add(sprintf("All %d radiomic summaries recomputed from features",height(radRep)), ...
    d<1e-9,sprintf("max scaled diff %.3g",d));

% Same noisy seed for every filter
[~,~,g] = unique(den(:,{'Subject','Severity','Realization'}));
nonClean = den.State~="Clean";
seedsPerKey = accumarray(g(nonClean),den.Seed(nonClean),[],@(s) numel(unique(s)));
add("All filters use the same noisy seed per realization", ...
    all(seedsPerKey(seedsPerKey>0)==1),"");

% Final NLM factors and noise targets
nlm = den(den.Filter=="NLM",:);
f = [unique(nlm.FilterParameterFactor(nlm.Severity=="Moderate")), ...
    unique(nlm.FilterParameterFactor(nlm.Severity=="High")), ...
    unique(nlm.FilterParameterFactor(nlm.Severity=="Very_High"))];
add("Final NLM factors 0.60/0.70/0.80",numel(f)==3 && all(abs(f-[0.6 0.7 0.8])<1e-12), ...
    strjoin(string(f),"/"));
add("Noise targets 15/20/25%",isequal(S.Noise_Achieved_COV.TargetCOV_percent',[15 20 25]),"");

% Stored noisy inputs agree within float32 storage precision
c = S.Stored_Noisy_Input_Comparison;
add("Noisy endpoints agree between branches within float32 precision", ...
    all(c.MaxScaledDifference<=c.ScaledTolerance), ...
    sprintf("max scaled diff %.3g",max(c.MaxScaledDifference)));

checks = table(name,status,detail,'VariableNames',{'Check','Status','Detail'});
end

function out = ternary(cond,a,b)
if cond, out = a; else, out = b; end
end

%% ========================================================================
% FIGURE STYLE
% =========================================================================
function st = figureStyle()
st.font = 'Arial';
st.tick = 13; st.label = 14; st.title = 15; st.legend = 13;   % sized to match the locked figures
st.widthCm = 18.0;
st.c = [14 69 116; 204 84 45; 0 130 116]/255;   % blue, orange, teal
st.line = {'-','--',':'};
st.marker = {'o','s','^'};
st.diam = [9 12 16 21 27 36];
st.sev = ["Moderate","High","Very_High"];
st.sevLabel = ["Moderate","High","Very high"];
st.grid = [0.90 0.90 0.90];
end

function fig = newFigure(st,heightCm)
fig = figure('Color','w','Units','centimeters', ...
    'Position',[2 2 st.widthCm heightCm],'Visible','off');
end

function styleAxes(ax,st)
set(ax,'FontName',st.font,'FontSize',st.tick,'Box','off','TickDir','out', ...
    'LineWidth',0.75,'XColor','k','YColor','k','Layer','top');
ax.YGrid = 'on'; ax.GridColor = st.grid; ax.GridAlpha = 1; ax.XGrid = 'off';
end

function diameterAxis(ax,st,showLabel)
xlim(ax,[6 39]); xticks(ax,st.diam);
if showLabel
    xlabel(ax,'Sphere diameter (mm)','FontSize',st.label,'FontName',st.font);
end
end

function panelTitle(ax,txt,st)
title(ax,txt,'FontSize',st.title,'FontWeight','normal','FontName',st.font, ...
    'HorizontalAlignment','left','Units','normalized','Position',[0 1.02 0]);
end

function h = sevLines(ax,T,var,st)
h = gobjects(1,3);
for s = 1:3
    r = T(T.Severity==st.sev(s),:);
    r = sortrows(r,'Diameter_mm');
    h(s) = plot(ax,r.Diameter_mm,r.(var),'LineStyle',st.line{s}, ...
        'Color',st.c(s,:),'LineWidth',2.0,'Marker',st.marker{s}, ...
        'MarkerSize',6,'MarkerFaceColor',st.c(s,:),'MarkerEdgeColor','w');
end
end

function saveFigure(fig,outDir,n)
base = fullfile(outDir,sprintf('Figure_%d',n));
exportgraphics(fig,[base '.pdf'],'ContentType','vector','BackgroundColor','white');
exportgraphics(fig,[base '.tif'],'Resolution',600,'BackgroundColor','white');
exportgraphics(fig,[base '_Preview.png'],'Resolution',150,'BackgroundColor','white');
close(fig);
end

%% ========================================================================
% FIGURE 1: baseline recovery and repeatability
% =========================================================================
function makeFigure1(S,st,outDir)
B = S.Baseline_Repeatability_AllMetrics;
pick = @(m) sortrows(B(B.QuantitativeMetric==m,:),'Diameter_mm');
rcm = pick("RCmean"); rcx = pick("RCmax");
mm  = pick("SphereMean_kBq_mL"); mx = pick("SphereMaximum_kBq_mL");

fig = newFigure(st,18.0);
tl = tiledlayout(fig,2,1,'TileSpacing','loose','Padding','compact');

ax = nexttile(tl); hold(ax,'on'); styleAxes(ax,st);
yline(ax,1,':','Color',[0.45 0.45 0.45],'LineWidth',0.75);
errorbar(ax,rcm.Diameter_mm,rcm.Mean,rcm.SD,'-o','Color',st.c(1,:), ...
    'LineWidth',2.0,'MarkerSize',6,'MarkerFaceColor',st.c(1,:),'MarkerEdgeColor','w','CapSize',4);
errorbar(ax,rcx.Diameter_mm,rcx.Mean,rcx.SD,'--s','Color',st.c(2,:), ...
    'LineWidth',2.0,'MarkerSize',6,'MarkerFaceColor',st.c(2,:),'MarkerEdgeColor','w','CapSize',4);
diameterAxis(ax,st,true); ylim(ax,[0.2 1.05]); yticks(ax,0.2:0.2:1.0);
ytickformat(ax,'%.2f');
ylabel(ax,'Recovery coefficient','FontSize',st.label);
panelTitle(ax,'(A) Baseline recovery',st);

ax = nexttile(tl); hold(ax,'on'); styleAxes(ax,st);
plot(ax,mm.Diameter_mm,mm.CV_percent,'-o','Color',st.c(1,:),'LineWidth',2.0, ...
    'MarkerSize',6,'MarkerFaceColor',st.c(1,:),'MarkerEdgeColor','w');
plot(ax,mx.Diameter_mm,mx.CV_percent,'--s','Color',st.c(2,:),'LineWidth',2.0, ...
    'MarkerSize',6,'MarkerFaceColor',st.c(2,:),'MarkerEdgeColor','w');
diameterAxis(ax,st,true); ylim(ax,[0 6.2]); yticks(ax,0:1:6); ytickformat(ax,'%.1f');
ylabel(ax,'Activity COV (%)','FontSize',st.label);
panelTitle(ax,'(B) Baseline repeatability',st);

k1 = plot(ax,nan,nan,'-o','Color',st.c(1,:),'LineWidth',2.0,'MarkerSize',6, ...
    'MarkerFaceColor',st.c(1,:),'MarkerEdgeColor','w');
k2 = plot(ax,nan,nan,'--s','Color',st.c(2,:),'LineWidth',2.0,'MarkerSize',6, ...
    'MarkerFaceColor',st.c(2,:),'MarkerEdgeColor','w');
lg = legend(ax,[k1 k2],{'Mean-based','Maximum-based'},'Orientation','horizontal', ...
    'Box','off','FontSize',st.legend);
lg.Layout.Tile = 'south';
saveFigure(fig,outDir,1);
end

%% ========================================================================
% FIGURE 2: baseline radiomic COV heatmaps
% =========================================================================
function makeFigure2(S,st,outDir)
R = S.Radiomics_Repeatability_All12Features;
feats = ["FirstOrder_StandardDeviation","FirstOrder_Kurtosis", ...
    "FirstOrder_Entropy","FirstOrder_Uniformity","GLCM_Contrast", ...
    "GLCM_Homogeneity_IDM","GLRLM_ShortRunEmphasis","GLSZM_SmallAreaEmphasis"];
labels = ["Intensity SD","Pearson kurtosis","Entropy","Uniformity", ...
    "GLCM contrast","GLCM homogeneity","GLRLM SRE","GLSZM SAE"];
mods = ["PET","CT"]; titles = ["(A) PET","(B) CT"];
cmap = blueMap(256);

fig = newFigure(st,20.5);
tl = tiledlayout(fig,2,1,'TileSpacing','loose','Padding','loose');
for m = 1:2
    M = nan(numel(feats),numel(st.diam));
    for i = 1:numel(feats)
        for j = 1:numel(st.diam)
            v = R.CV_percent(R.Modality==mods(m) & R.Feature==feats(i) & ...
                R.Diameter_mm==st.diam(j));
            M(i,j) = v;
        end
    end
    ax = nexttile(tl);
    imagesc(ax,M); colormap(ax,cmap); clim(ax,[0 90]);
    set(ax,'FontName',st.font,'FontSize',st.tick,'TickLength',[0 0], ...
        'XTick',1:6,'XTickLabel',string(st.diam),'YTick',1:8,'YTickLabel',labels, ...
        'Box','off','XColor','k','YColor','k');
    xlabel(ax,'Sphere diameter (mm)','FontSize',st.label+1);
    hold(ax,'on');
    for x = 0.5:1:6.5, plot(ax,[x x],[0.5 8.5],'w-','LineWidth',0.75); end
    for y = 0.5:1:8.5, plot(ax,[0.5 6.5],[y y],'w-','LineWidth',0.75); end
    for i = 1:8
        for j = 1:6
            tc = 'k'; if M(i,j)>40, tc = 'w'; end
            text(ax,j,i,sprintf('%.1f',M(i,j)),'HorizontalAlignment','center', ...
                'FontSize',st.tick+1,'FontName',st.font,'Color',tc);
        end
    end
    cb = colorbar(ax); cb.Label.String = 'COV (%)'; cb.FontSize = st.tick;
    cb.Ticks = [0 20 40 60 80 90]; cb.TickDirection = 'out'; cb.Box = 'on';
    title(ax,titles(m),'FontSize',st.title+2,'FontWeight','normal', ...
        'HorizontalAlignment','left','Units','normalized','Position',[0 1.04 0]);
end
saveFigure(fig,outDir,2);
end

function cmap = blueMap(n)
anchors = [243 248 252; 190 215 236; 107 170 208; 33 102 160; 11 37 70]/255;
xa = linspace(0,1,size(anchors,1));
xi = linspace(0,1,n);
cmap = [interp1(xa,anchors(:,1),xi)',interp1(xa,anchors(:,2),xi)',interp1(xa,anchors(:,3),xi)'];
end

%% ========================================================================
% FIGURE 3: registration sensitivity
% =========================================================================
function makeFigure3(S,st,outDir)
T = S.Registration_Signed_and_Absolute_Changes;
fig = newFigure(st,18.0);
tl = tiledlayout(fig,2,1,'TileSpacing','loose','Padding','compact');

ax = nexttile(tl); hold(ax,'on'); styleAxes(ax,st);
h = sevLines(ax,T,'MeanAbs_Delta_MeanActivity_percent',st);
diameterAxis(ax,st,true); ylim(ax,[0 25]); yticks(ax,0:5:25); ytickformat(ax,'%.1f');
ylabel(ax,{'Mean absolute','change (%)'},'FontSize',st.label);
panelTitle(ax,'(A) Mean activity',st);

ax = nexttile(tl); hold(ax,'on'); styleAxes(ax,st);
sevLines(ax,T,'MeanAbs_Delta_MaxActivity_percent',st);
diameterAxis(ax,st,true); ylim(ax,[-0.6 15.6]); yticks(ax,0:2.5:15); ytickformat(ax,'%.1f');
ylabel(ax,{'Mean absolute','change (%)'},'FontSize',st.label);
panelTitle(ax,'(B) Maximum activity',st);

lg = legend(ax,h,cellstr(st.sevLabel),'Orientation','horizontal','Box','off', ...
    'FontSize',st.legend);
lg.Layout.Tile = 'south';
saveFigure(fig,outDir,3);
end

%% ========================================================================
% FIGURE 4: ROI-volume sensitivity
% =========================================================================
function makeFigure4(S,st,outDir)
T = S.ROI_Signed_and_Absolute_Changes;
panels = {
    "Hot_Sphere_ROI","Shrinkage","Mean_Delta_MeanActivity_percent","(A) Hot-sphere shrinkage","Mean-activity change (%)",[-0.1 8.5],0:2:8,'%.1f';
    "Hot_Sphere_ROI","Expansion","Mean_Delta_MeanActivity_percent","(B) Hot-sphere expansion","Mean-activity change (%)",[-10 0.5],-10:2:0,'%.1f';
    "Background_ROI","Shrinkage","Mean_Delta_CRCmean_percentagePoints","(C) Background shrinkage","CRCmean change (pp)",[-0.06 0.04],-0.06:0.02:0.04,'%.2f';
    "Background_ROI","Expansion","Mean_Delta_CRCmean_percentagePoints","(D) Background expansion","CRCmean change (pp)",[-0.20 0.012],-0.20:0.05:0,'%.2f'};
fig = newFigure(st,20.0);
tl = tiledlayout(fig,2,2,'TileSpacing','loose','Padding','compact');
for p = 1:4
    sub = T(T.Experiment==panels{p,1} & T.PerturbationType==panels{p,2},:);
    ax = nexttile(tl); hold(ax,'on'); styleAxes(ax,st);
    yline(ax,0,':','Color',[0.55 0.55 0.55],'LineWidth',0.6);
    h = sevLines(ax,sub,panels{p,3},st);
    diameterAxis(ax,st,true); ylim(ax,panels{p,6}); yticks(ax,panels{p,7});
    ytickformat(ax,panels{p,8});
    ylabel(ax,panels{p,5},'FontSize',st.label);
    panelTitle(ax,panels{p,4},st);
end
lg = legend(ax,h,{'10% volume','20% volume','28% volume'},'Orientation','horizontal', ...
    'Box','off','FontSize',st.legend+1);
lg.Layout.Tile = 'south';
saveFigure(fig,outDir,4);
end

%% ========================================================================
% FIGURE 5: background-noise perturbations
% =========================================================================
function makeFigure5(S,st,outDir)
A = S.Noise_Achieved_COV;
T = S.Noise_Signed_and_Absolute_Changes;
fig = newFigure(st,24.0);
tl = tiledlayout(fig,3,1,'TileSpacing','loose','Padding','compact');

ax = nexttile(tl); hold(ax,'on'); styleAxes(ax,st);
x = 1:3; off = 0.12;
plot(ax,x-off,A.MeanAchievedCOV_percent,'-','Color',st.c(1,:),'LineWidth',1.8);
errorbar(ax,x-off,A.MeanAchievedCOV_percent,A.SDAchievedCOV_percent,'o', ...
    'Color',st.c(1,:),'MarkerFaceColor',st.c(1,:),'MarkerEdgeColor','w', ...
    'MarkerSize',7,'LineWidth',1.8,'CapSize',5);
plot(ax,x+off,A.TargetCOV_percent,'s','Color','k','MarkerFaceColor','w', ...
    'MarkerSize',7,'LineWidth',0.9);
xlim(ax,[0.5 3.5]); xticks(ax,1:3); xticklabels(ax,cellstr(st.sevLabel));
ylim(ax,[0 30]); yticks(ax,0:5:30); ytickformat(ax,'%.1f');
ylabel(ax,'Background COV (%)','FontSize',st.label);
panelTitle(ax,'(A) Achieved noise',st);

ax = nexttile(tl); hold(ax,'on'); styleAxes(ax,st);
h = sevLines(ax,T,'MeanAbs_Delta_MeanActivity_percent',st);
diameterAxis(ax,st,false); ylim(ax,[-0.1 4.2]); yticks(ax,0:1:4); ytickformat(ax,'%.1f');
ylabel(ax,{'Mean absolute','change (%)'},'FontSize',st.label);
panelTitle(ax,'(B) Mean-activity sensitivity',st);

ax = nexttile(tl); hold(ax,'on'); styleAxes(ax,st);
sevLines(ax,T,'Mean_Delta_MaxActivity_percent',st);
diameterAxis(ax,st,true); ylim(ax,[0 15.5]); yticks(ax,0:2.5:15); ytickformat(ax,'%.1f');
ylabel(ax,{'Signed change','(%)'},'FontSize',st.label);
panelTitle(ax,'(C) Maximum-activity sensitivity',st);

lg = legend(ax,h,cellstr(st.sevLabel),'Orientation','horizontal','Box','off', ...
    'FontSize',st.legend+1);
lg.Layout.Tile = 'south';
saveFigure(fig,outDir,5);
end

%% ========================================================================
% FIGURE 6: paired denoising outcomes
% =========================================================================
function makeFigure6(S,cleanBG,st,outDir)
B = S.Denoising_Background_COV;
R = S.Denoising_Residuals_From_Clean;
filters = ["Gaussian","Bilateral","NLM"];
cleanMean = mean(cleanBG.BackgroundCOV_percent);

Ycov = nan(3,3); Ymean = nan(3,3); Ymax = nan(3,3);
for s = 1:3
    for f = 1:3
        Ycov(s,f) = B.Mean_BackgroundCOV_percent(B.Filter==filters(f) & B.Severity==st.sev(s));
        r = R(R.Filter==filters(f) & R.Severity==st.sev(s) & R.Diameter_mm==9,:);
        Ymean(s,f) = r.MeanAbs_ResidualFromClean_MeanActivity_percent;
        Ymax(s,f)  = r.MeanAbs_ResidualFromClean_MaxActivity_percent;
    end
end

fig = newFigure(st,24.0);
tl = tiledlayout(fig,3,1,'TileSpacing','loose','Padding','compact');
data = {Ycov,Ymean,Ymax};
ylabs = {'Background COV (%)',{'Mean absolute','residual (%)'},{'Mean absolute','residual (%)'}};
tits = {'(A) Denoised background','(B) 9-mm mean activity','(C) 9-mm maximum activity'};
ylims = {[0 12],[0 8.5],[0 8.5]};
for p = 1:3
    ax = nexttile(tl); hold(ax,'on'); styleAxes(ax,st);
    ax.Layer = 'bottom';
    hb = bar(ax,1:3,data{p},'grouped','BarWidth',0.8,'EdgeColor','k','LineWidth',0.5);
    for f = 1:3, hb(f).FaceColor = st.c(f,:); end
    if p==1
        hl = yline(ax,cleanMean,':','Color','k','LineWidth',0.9);
    end
    xlim(ax,[0.5 3.5]); xticks(ax,1:3); xticklabels(ax,cellstr(st.sevLabel));
    ylim(ax,ylims{p}); yticks(ax,0:2:ylims{p}(2)); ytickformat(ax,'%.1f');
    ylabel(ax,ylabs{p},'FontSize',st.label);
    panelTitle(ax,tits{p},st);
    if p==3, xlabel(ax,'Input severity','FontSize',st.label+1); end
    if p==1, hb1 = hb; end
end
lg = legend(ax,[hb1 hl],{'Gaussian','Bilateral','NLM','Clean mean'}, ...
    'Orientation','horizontal','Box','off','FontSize',st.legend+1);
lg.Layout.Tile = 'south';
saveFigure(fig,outDir,6);
end
