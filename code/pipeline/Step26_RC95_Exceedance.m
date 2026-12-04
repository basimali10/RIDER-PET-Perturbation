function Step26_RC95_Exceedance()
% Step26_RC95_Exceedance
%
% REVISION ANALYSIS (new descriptive analysis of existing outputs)
% ================================================================
% How often did each imposed disturbance move a measurement by more than
% the baseline repeatability benchmark of that sphere and endpoint?
%
% Benchmark: relative repeatability coefficient rRC95 (%) of sphere mean
% and sphere maximum activity from the 20 baseline acquisitions (S12).
%
% Exceedance: |relative change from the matching unperturbed acquisition|
% > rRC95 of the same sphere and endpoint.
%   Registration (S17): Delta_MeanActivity / Delta_MaxActivity
%   Hot-sphere ROI adaptation (S18): same columns, hot-sphere experiment
%   Background noise (S19): same columns
%   Denoising (S20): ResidualFromClean_* for each filter and for the
%       unfiltered noisy input ("No filter")
%
% For every condition: pooled % of 200 outputs exceeding rRC95, and the
% acquisition-level fraction (of 10 realizations) summarized across the
% 20 acquisitions (median, IQR, min, max, number of acquisitions with any
% exceedance).
%
% CAVEAT (state in the paper): rRC95 describes the expected difference
% between two independent repeat measurements; perturbation changes are
% paired against the same acquisition. rRC95 is used as a reference scale,
% not as a statistical test.
%
% INPUTS (in this repository, not modified)
%   results/output/PET_Quantification/Batch_All20/
%       Corrected_PET_Repeatability_BySphere_AllMetrics.csv
%   results/perturbations/Registration Perturbation Batch/Results/Registration_AllSubjects_Quantitative_Metrics.xlsx
%   results/perturbations/ROI_Perturbation_Batch/Results/ROI_AllSubjects_Quantitative_Metrics.xlsx
%   results/perturbations/Noise_Perturbation_Batch/Results/Noise_AllSubjects_Quantitative_Metrics.xlsx
%   results/perturbations/Denoising_Perturbation_Batch/Results/Denoising_AllSubjects_Quantitative_Metrics.csv
%   figures/numerical_summaries/*.csv (locked; checks only)
%
% OUTPUTS (results/output/Revision_RC95_Exceedance/)
%   RC95_Benchmarks.csv
%   RC95_Exceedance_Summary.csv
%   RC95_Exceedance_ByAcquisition.csv
%   RC95_Exceedance_Notes.txt

clc;

scriptDir = fileparts(mfilename('fullpath'));
repoRoot  = fullfile(scriptDir,'..','..');
pert = fullfile(repoRoot,'results','perturbations');
lock = fullfile(repoRoot,'figures','numerical_summaries');
outDir = fullfile(repoRoot,'results','output','Revision_RC95_Exceedance');
if ~isfolder(outDir), mkdir(outDir); end

fprintf('Step26 rRC95 exceedance\n\n');
rd = @(f,varargin) readtable(f,'TextType','string','VariableNamingRule','preserve',varargin{:});

diamOf = [36 27 21 16 12 9];

%% Benchmarks
Rep = rd(fullfile(repoRoot,'results','output','PET_Quantification','Batch_All20', ...
    'Corrected_PET_Repeatability_BySphere_AllMetrics.csv'));
B = table();
for L = 1:6
    m = Rep(Rep.Label==L & Rep.QuantitativeMetric=="SphereMean_kBq_mL",:);
    x = Rep(Rep.Label==L & Rep.QuantitativeMetric=="SphereMaximum_kBq_mL",:);
    assert(height(m)==1 && height(x)==1);
    B = [B; table(L,diamOf(L),m.RelativeRC95_percent,x.RelativeRC95_percent, ...
        'VariableNames',{'Label','Diameter_mm','rRC95_Mean_percent','rRC95_Max_percent'})]; %#ok<AGROW>
end
writetable(B,fullfile(outDir,'RC95_Benchmarks.csv'));

checks = strings(0,1);
LR = rd(fullfile(lock,'Baseline_Repeatability_AllMetrics.csv'));
d = 0;
for L = 1:6
    d = max(d,abs(B.rRC95_Mean_percent(L)-LR.RelativeRC95_percent(LR.Label==L & LR.QuantitativeMetric=="SphereMean_kBq_mL")));
    d = max(d,abs(B.rRC95_Max_percent(L) -LR.RelativeRC95_percent(LR.Label==L & LR.QuantitativeMetric=="SphereMaximum_kBq_mL")));
end
checks(end+1) = sprintf('%s: rRC95 values equal the locked Baseline_Repeatability_AllMetrics.csv (max diff %.2e)',passFail(d<1e-9),d);

%% Assemble long table of changes: Family, Condition, Severity, Label, Subject, Realization, dMean, dMax
X = table();

T = rd(fullfile(pert,'Registration Perturbation Batch','Results','Registration_AllSubjects_Quantitative_Metrics.xlsx'),'Sheet','All_Perturbed');
T = T(T.Label<=6,:);
X = [X; mk("Registration",repmat("Rigid transform",height(T),1),T,T.Delta_MeanActivity_percent,T.Delta_MaxActivity_percent)];

T = rd(fullfile(pert,'ROI_Perturbation_Batch','Results','ROI_AllSubjects_Quantitative_Metrics.xlsx'),'Sheet','All_Perturbed');
T = T(T.Label<=6 & T.Experiment=="Hot_Sphere_ROI",:);
X = [X; mk("Hot-sphere ROI",T.PerturbationType,T,T.Delta_MeanActivity_percent,T.Delta_MaxActivity_percent)];

T = rd(fullfile(pert,'Noise_Perturbation_Batch','Results','Noise_AllSubjects_Quantitative_Metrics.xlsx'),'Sheet','All_Perturbed');
T = T(T.Label<=6,:);
X = [X; mk("Background noise",repmat("Additive noise",height(T),1),T,T.Delta_MeanActivity_percent,T.Delta_MaxActivity_percent)];

T = rd(fullfile(pert,'Denoising_Perturbation_Batch','Results','Denoising_AllSubjects_Quantitative_Metrics.csv'));
T = T(T.Label<=6 & T.State~="Clean",:);
cond = T.Filter; cond(T.State=="Noisy") = "No filter";
X = [X; mk("Denoising",cond,T,T.ResidualFromClean_MeanActivity_percent,T.ResidualFromClean_MaxActivity_percent)];

X.rRC95_Mean = B.rRC95_Mean_percent(X.Label);
X.rRC95_Max  = B.rRC95_Max_percent(X.Label);
X.ExceedMean = abs(X.dMean) > X.rRC95_Mean;
X.ExceedMax  = abs(X.dMax)  > X.rRC95_Max;

%% Summaries
[g,fam,cnd,sev,lab] = findgroups(X.Family,X.Condition,X.Severity,X.Label);
S = table(); A = table();
for k = 1:max(g)
    r = X(g==k,:);
    assert(height(r)==200,'%s %s %s label %d: %d rows.',fam(k),cnd(k),sev(k),lab(k),height(r));
    [ga,subj] = findgroups(r.Subject);
    assert(numel(subj)==20);
    fM = splitapply(@mean,double(r.ExceedMean),ga);
    fX = splitapply(@mean,double(r.ExceedMax),ga);
    S = [S; table(fam(k),cnd(k),sev(k),lab(k),diamOf(lab(k)),height(r), ...
        r.rRC95_Mean(1),mean(abs(r.dMean)),mean(r.dMean),100*mean(r.ExceedMean), ...
        100*median(fM),100*pctl(fM,25),100*pctl(fM,75),100*min(fM),100*max(fM),nnz(fM>0), ...
        r.rRC95_Max(1),mean(abs(r.dMax)),mean(r.dMax),100*mean(r.ExceedMax), ...
        100*median(fX),100*pctl(fX,25),100*pctl(fX,75),100*min(fX),100*max(fX),nnz(fX>0), ...
        'VariableNames',{'Family','Condition','Severity','Label','Diameter_mm','N', ...
        'rRC95_Mean_percent','MeanAbsChange_Mean_percent','MeanSignedChange_Mean_percent','Exceed_Mean_Pooled_percent', ...
        'Exceed_Mean_AcqMedian_percent','Exceed_Mean_AcqQ1_percent','Exceed_Mean_AcqQ3_percent', ...
        'Exceed_Mean_AcqMin_percent','Exceed_Mean_AcqMax_percent','Exceed_Mean_AcqWithAny', ...
        'rRC95_Max_percent','MeanAbsChange_Max_percent','MeanSignedChange_Max_percent','Exceed_Max_Pooled_percent', ...
        'Exceed_Max_AcqMedian_percent','Exceed_Max_AcqQ1_percent','Exceed_Max_AcqQ3_percent', ...
        'Exceed_Max_AcqMin_percent','Exceed_Max_AcqMax_percent','Exceed_Max_AcqWithAny'})]; %#ok<AGROW>
    A = [A; table(repmat(fam(k),20,1),repmat(cnd(k),20,1),repmat(sev(k),20,1), ...
        repmat(lab(k),20,1),repmat(diamOf(lab(k)),20,1),subj,100*fM,100*fX, ...
        'VariableNames',{'Family','Condition','Severity','Label','Diameter_mm', ...
        'Acquisition','Exceed_Mean_percent','Exceed_Max_percent'})]; %#ok<AGROW>
end
sevRank = containers.Map({'Moderate','High','Very_High'},{1,2,3});
S.SevRank = cellfun(@(s) sevRank(s),cellstr(S.Severity));
S = sortrows(S,{'Family','Condition','SevRank','Diameter_mm'});
S = removevars(S,'SevRank');
writetable(S,fullfile(outDir,'RC95_Exceedance_Summary.csv'));
writetable(A,fullfile(outDir,'RC95_Exceedance_ByAcquisition.csv'));

%% Checks: mean absolute changes reproduce locked summaries
d = cmpLock(S,"Registration","Rigid transform",rd(fullfile(lock,'Registration_Signed_and_Absolute_Changes.csv')),"");
checks(end+1) = sprintf('%s: registration mean |change| equals locked summary (max diff %.2e)',passFail(d<1e-9),d);
LRo = rd(fullfile(lock,'ROI_Signed_and_Absolute_Changes.csv'));
LRo = LRo(LRo.Experiment=="Hot_Sphere_ROI",:);
d = cmpLock(S,"Hot-sphere ROI","",LRo,"PerturbationType");
checks(end+1) = sprintf('%s: hot-sphere ROI mean |change| equals locked summary (max diff %.2e)',passFail(d<1e-9),d);
d = cmpLock(S,"Background noise","Additive noise",rd(fullfile(lock,'Noise_Signed_and_Absolute_Changes.csv')),"");
checks(end+1) = sprintf('%s: noise mean |change| equals locked summary (max diff %.2e)',passFail(d<1e-9),d);
LD = rd(fullfile(lock,'Denoising_Residuals_From_Clean.csv'));
d = 0;
for i = 1:height(LD)
    r = S(S.Family=="Denoising" & S.Condition==LD.Filter(i) & S.Severity==LD.Severity(i) & S.Diameter_mm==LD.Diameter_mm(i),:);
    d = max([d,abs(r.MeanAbsChange_Mean_percent-LD.MeanAbs_ResidualFromClean_MeanActivity_percent(i)), ...
        abs(r.MeanAbsChange_Max_percent-LD.MeanAbs_ResidualFromClean_MaxActivity_percent(i))]);
end
checks(end+1) = sprintf('%s: denoising mean |residual| equals locked summary (max diff %.2e)',passFail(d<1e-9),d);

%% Notes and console
fid = fopen(fullfile(outDir,'RC95_Exceedance_Notes.txt'),'w');
fprintf(fid,'STEP26 rRC95 EXCEEDANCE (revision; new descriptive analysis)\n');
fprintf(fid,'Generated: %s\nMATLAB: %s\n\n',datestr(now,'yyyy-mm-dd HH:MM:SS'),version);
fprintf(fid,'Exceedance: |change from matching unperturbed acquisition| > rRC95 of the same sphere and endpoint.\n');
fprintf(fid,'Pooled: %% of 200 outputs. Acquisition-level: %% of 10 realizations per acquisition, summarized across 20 acquisitions.\n');
fprintf(fid,'Caveat: rRC95 refers to two independent repeat measurements; perturbation changes are paired. Reference scale only, not a test.\n\n');
for i = 1:numel(checks), fprintf(fid,'%s\n',checks(i)); end
fclose(fid);

for i = 1:numel(checks), fprintf('%s\n',checks(i)); end
fprintf('\nrRC95 (%%) mean | max activity:\n');
for L = [6 5 4 3 2 1]
    fprintf('  %2d mm  %6.2f | %6.2f\n',B.Diameter_mm(L),B.rRC95_Mean_percent(L),B.rRC95_Max_percent(L));
end
fprintf('\nHighest severity: pooled %% of outputs exceeding rRC95 (mean | max activity), 9 / 12 / 36 mm\n');
show = unique(S(:,{'Family','Condition'}));
for i = 1:height(show)
    fprintf('  %-17s %-16s',show.Family(i),show.Condition(i));
    for dm = [9 12 36]
        r = S(S.Family==show.Family(i) & S.Condition==show.Condition(i) & S.Severity=="Very_High" & S.Diameter_mm==dm,:);
        fprintf('  %5.1f|%5.1f',r.Exceed_Mean_Pooled_percent,r.Exceed_Max_Pooled_percent);
    end
    fprintf('\n');
end
fprintf('\nFiles written to:\n  %s\n',outDir);
end

% -------------------------------------------------------------------------
function T = mk(family,cond,src,dMean,dMax)
T = table(repmat(family,height(src),1),string(cond),src.Severity,src.Label, ...
    src.Subject,src.Realization,dMean,dMax, ...
    'VariableNames',{'Family','Condition','Severity','Label','Subject','Realization','dMean','dMax'});
end

function d = cmpLock(S,family,condition,L,condCol)
d = 0;
for i = 1:height(L)
    if condCol=="", c = condition; else, c = L.(condCol)(i); end
    r = S(S.Family==family & S.Condition==c & S.Severity==L.Severity(i) & S.Diameter_mm==L.Diameter_mm(i),:);
    assert(height(r)==1,'No unique match for %s %s %s %g mm.',family,c,L.Severity(i),L.Diameter_mm(i));
    d = max([d,abs(r.MeanAbsChange_Mean_percent-L.MeanAbs_Delta_MeanActivity_percent(i)), ...
        abs(r.MeanAbsChange_Max_percent-L.MeanAbs_Delta_MaxActivity_percent(i))]);
end
end

function q = pctl(x,p)
x = sort(x(:)); n = numel(x);
pos = 100*((1:n)'-0.5)/n;
if p<=pos(1), q = x(1); elseif p>=pos(end), q = x(end);
else, q = interp1(pos,x,p); end
end

function s = passFail(tf)
if tf, s = 'PASS'; else, s = 'FAIL'; end
end
