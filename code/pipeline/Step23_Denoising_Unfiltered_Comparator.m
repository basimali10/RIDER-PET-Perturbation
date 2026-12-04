function Step23_Denoising_Unfiltered_Comparator()
% Step23_Denoising_Unfiltered_Comparator
%
% REVISION ANALYSIS (descriptive; existing S20 outputs only)
% ==========================================================
% Adds the unfiltered noisy input ("No filter") beside the three filters,
% using the same residual from the matching unperturbed acquisition, so the
% reader can see whether filtering improved an endpoint at all. Also shows
% the spread across the 20 acquisitions (acquisition-level means of the 10
% realizations; median and interquartile range).
%
% INPUTS (in this repository, not modified)
%   results/perturbations/Denoising_Perturbation_Batch/Results/
%       Denoising_AllSubjects_Quantitative_Metrics.csv  (State = Clean,
%           Noisy, Denoised; residual columns ResidualFromClean_*)
%       Denoising_AllSubjects_Background_Metrics.csv
%   figures/numerical_summaries/ (locked, used for checks only)
%       Denoising_Residuals_From_Clean.csv
%       Denoising_Background_COV.csv
%       Noise_Signed_and_Absolute_Changes.csv
%
% OUTPUTS (results/output/Revision_Denoising_Comparator/)
%   Comparator_Residuals_BySphere.csv     filter x severity x diameter
%   Comparator_Background_COV.csv         filter x severity
%   Table3_With_NoFilter.csv              Table 3 layout incl. "No filter"
%   Figure_4_Revised.pdf / .tif / _Preview.png
%   Comparator_Notes.txt                  checks and definitions
%
% Figure 4 (manuscript) = makeFigure6 in RIDER_Generate_Publication_Figures.m.
% The revised figure keeps its layout and adds a grey "No filter" bar and
% interquartile-range whiskers across the 20 acquisition-level means.

clc; close all;

scriptDir = fileparts(mfilename('fullpath'));
repoRoot  = fullfile(scriptDir,'..','..');
resDir  = fullfile(repoRoot,'results','perturbations', ...
    'Denoising_Perturbation_Batch','Results');
lockDir = fullfile(repoRoot,'figures','numerical_summaries');
outDir  = fullfile(repoRoot,'results','output','Revision_Denoising_Comparator');
if ~isfolder(outDir), mkdir(outDir); end

qFile = fullfile(resDir,'Denoising_AllSubjects_Quantitative_Metrics.csv');
bFile = fullfile(resDir,'Denoising_AllSubjects_Background_Metrics.csv');
assert(isfile(qFile),'Not found: %s',qFile);
assert(isfile(bFile),'Not found: %s',bFile);

fprintf('Step23 denoising unfiltered comparator\n\n');

Q = readtable(qFile,'TextType','string','VariableNamingRule','preserve');
B = readtable(bFile,'TextType','string','VariableNamingRule','preserve');

% Mean unperturbed background COV (dotted line in panel A)
cleanMean = mean(B.BackgroundCOV_percent(B.State=="Clean"));
assert(nnz(B.State=="Clean")==20,'Expected 20 unperturbed background rows.');

% Analysis label: No filter for the noisy input, filter name otherwise
Q = Q(Q.State~="Clean" & Q.Label<=6,:);
B = B(B.State~="Clean",:);
Q.Method = Q.Filter; Q.Method(Q.State=="Noisy") = "No filter";
B.Method = B.Filter; B.Method(B.State=="Noisy") = "No filter";

methods  = ["Gaussian","Bilateral","NLM","No filter"];
sev      = ["Moderate","High","Very_High"];
sevLabel = ["Moderate","High","Very high"];
diam     = [9 12 16 21 27 36];

assert(all(ismember(unique(Q.Method),methods)));
checks = strings(0,1); allPass = true;

%% Residual summaries by method x severity x diameter
R = table();
for m = methods
    for s = sev
        for d = diam
            r = Q(Q.Method==m & Q.Severity==s & Q.Diameter_mm==d,:);
            assert(height(r)==200,'%s %s %d mm: %d rows, expected 200.',m,s,d,height(r));
            yM = r.ResidualFromClean_MeanActivity_percent;
            yX = r.ResidualFromClean_MaxActivity_percent;
            [aM,aX] = acqMeans(r.Subject,abs(yM),abs(yX));
            R = [R; table(m,s,d,height(r), ...
                mean(yM),mean(abs(yM)),max(abs(yM)), ...
                median(aM),pctl(aM,25),pctl(aM,75),min(aM),max(aM), ...
                mean(yX),mean(abs(yX)),max(abs(yX)), ...
                median(aX),pctl(aX,25),pctl(aX,75),min(aX),max(aX), ...
                'VariableNames',{'Method','Severity','Diameter_mm','N', ...
                'MeanSigned_Mean_percent','MeanAbs_Mean_percent','MaxAbs_Mean_percent', ...
                'AcqMeanAbs_Mean_Median','AcqMeanAbs_Mean_Q1','AcqMeanAbs_Mean_Q3', ...
                'AcqMeanAbs_Mean_Min','AcqMeanAbs_Mean_Max', ...
                'MeanSigned_Max_percent','MeanAbs_Max_percent','MaxAbs_Max_percent', ...
                'AcqMeanAbs_Max_Median','AcqMeanAbs_Max_Q1','AcqMeanAbs_Max_Q3', ...
                'AcqMeanAbs_Max_Min','AcqMeanAbs_Max_Max'})]; %#ok<AGROW>
        end
    end
end
writetable(R,fullfile(outDir,'Comparator_Residuals_BySphere.csv'));

%% Background COV by method x severity
C = table();
for m = methods
    for s = sev
        r = B(B.Method==m & B.Severity==s,:);
        assert(height(r)==200,'%s %s background: %d rows.',m,s,height(r));
        a = splitapply(@mean,r.BackgroundCOV_percent,findgroups(r.Subject));
        C = [C; table(m,s,height(r),mean(r.BackgroundCOV_percent), ...
            median(a),pctl(a,25),pctl(a,75), ...
            'VariableNames',{'Method','Severity','N','Mean_BackgroundCOV_percent', ...
            'AcqMean_Median','AcqMean_Q1','AcqMean_Q3'})]; %#ok<AGROW>
    end
end
writetable(C,fullfile(outDir,'Comparator_Background_COV.csv'));

%% Checks against locked summaries
L = readtable(fullfile(lockDir,'Denoising_Residuals_From_Clean.csv'), ...
    'TextType','string','VariableNamingRule','preserve');
dmax = 0;
for i = 1:height(L)
    r = R(R.Method==L.Filter(i) & R.Severity==L.Severity(i) & R.Diameter_mm==L.Diameter_mm(i),:);
    dmax = max([dmax, ...
        abs(r.MeanAbs_Mean_percent-L.MeanAbs_ResidualFromClean_MeanActivity_percent(i)), ...
        abs(r.MeanAbs_Max_percent -L.MeanAbs_ResidualFromClean_MaxActivity_percent(i)), ...
        abs(r.MeanSigned_Mean_percent-L.Mean_ResidualFromClean_MeanActivity_percent(i))]);
end
ok = dmax<1e-9; allPass = allPass && ok;
checks(end+1) = sprintf('%s: filtered residuals reproduce locked Denoising_Residuals_From_Clean.csv (max diff %.2e)',passFail(ok),dmax);

LB = readtable(fullfile(lockDir,'Denoising_Background_COV.csv'), ...
    'TextType','string','VariableNamingRule','preserve');
dmax = 0;
for i = 1:height(LB)
    r = C(C.Method==LB.Filter(i) & C.Severity==LB.Severity(i),:);
    dmax = max(dmax,abs(r.Mean_BackgroundCOV_percent-LB.Mean_BackgroundCOV_percent(i)));
end
ok = dmax<1e-9; allPass = allPass && ok;
checks(end+1) = sprintf('%s: filtered background COV reproduces locked Denoising_Background_COV.csv (max diff %.2e)',passFail(ok),dmax);

LN = readtable(fullfile(lockDir,'Noise_Signed_and_Absolute_Changes.csv'), ...
    'TextType','string','VariableNamingRule','preserve');
dmax = 0;
for i = 1:height(LN)
    r = R(R.Method=="No filter" & R.Severity==LN.Severity(i) & R.Diameter_mm==LN.Diameter_mm(i),:);
    dmax = max([dmax, ...
        abs(r.MeanAbs_Mean_percent-LN.MeanAbs_Delta_MeanActivity_percent(i)), ...
        abs(r.MeanAbs_Max_percent -LN.MeanAbs_Delta_MaxActivity_percent(i))]);
end
ok = dmax<1e-4; allPass = allPass && ok;
checks(end+1) = sprintf('%s: "No filter" residuals equal the noise-batch changes in Noise_Signed_and_Absolute_Changes.csv (max diff %.2e)',passFail(ok),dmax);

%% Table 3 layout with No filter rows
T3 = table();
for s = sev
    for m = methods
        r9  = R(R.Method==m & R.Severity==s & R.Diameter_mm==9,:);
        r12 = R(R.Method==m & R.Severity==s & R.Diameter_mm==12,:);
        T3 = [T3; table(sevLabel(sev==s),m, ...
            r9.MeanSigned_Mean_percent,r9.MeanSigned_Max_percent, ...
            r12.MaxAbs_Mean_percent,r9.MaxAbs_Mean_percent,r9.MaxAbs_Max_percent, ...
            r9.MeanAbs_Mean_percent,r9.MeanAbs_Max_percent, ...
            'VariableNames',{'Severity','Filter','MeanSigned_9mm_Mean_percent', ...
            'MeanSigned_9mm_Max_percent','LargestAbs_12mm_Mean_percent', ...
            'LargestAbs_9mm_Mean_percent','LargestAbs_9mm_Max_percent', ...
            'MeanAbs_9mm_Mean_percent','MeanAbs_9mm_Max_percent'})]; %#ok<AGROW>
    end
end
writetable(T3,fullfile(outDir,'Table3_With_NoFilter.csv'));

%% Revised Figure 4
st = figureStyle();
col = [st.c; 0.62 0.62 0.62];
Y = cell(1,3); E1 = cell(1,3); E2 = cell(1,3);
for p = 1:3
    Y{p} = nan(3,4); E1{p} = nan(3,4); E2{p} = nan(3,4);
end
for si = 1:3
    for mi = 1:4
        c = C(C.Method==methods(mi) & C.Severity==sev(si),:);
        Y{1}(si,mi) = c.Mean_BackgroundCOV_percent; E1{1}(si,mi) = c.AcqMean_Q1; E2{1}(si,mi) = c.AcqMean_Q3;
        r = R(R.Method==methods(mi) & R.Severity==sev(si) & R.Diameter_mm==9,:);
        Y{2}(si,mi) = r.MeanAbs_Mean_percent; E1{2}(si,mi) = r.AcqMeanAbs_Mean_Q1; E2{2}(si,mi) = r.AcqMeanAbs_Mean_Q3;
        Y{3}(si,mi) = r.MeanAbs_Max_percent;  E1{3}(si,mi) = r.AcqMeanAbs_Max_Q1;  E2{3}(si,mi) = r.AcqMeanAbs_Max_Q3;
    end
end

fig = figure('Color','w','Units','centimeters','Position',[2 2 st.widthCm 24],'Visible','off');
tl = tiledlayout(fig,3,1,'TileSpacing','loose','Padding','compact');
ylabs = {'Background COV (%)',{'Mean absolute','residual (%)'},{'Mean absolute','residual (%)'}};
tits  = {'(A) Background COV','(B) 9-mm mean activity','(C) 9-mm maximum activity'};
for p = 1:3
    ax = nexttile(tl); hold(ax,'on'); styleAxes(ax,st); ax.Layer = 'bottom';
    hb = bar(ax,1:3,Y{p},'grouped','BarWidth',0.85,'EdgeColor','k','LineWidth',0.5);
    for mi = 1:4
        hb(mi).FaceColor = col(mi,:);
        xe = hb(mi).XEndPoints;
        errorbar(ax,xe,Y{p}(:,mi),Y{p}(:,mi)-E1{p}(:,mi),E2{p}(:,mi)-Y{p}(:,mi), ...
            'k','LineStyle','none','LineWidth',0.7,'CapSize',3);
    end
    if p==1, hl = yline(ax,cleanMean,':','Color','k','LineWidth',0.9); hb1 = hb; end
    top = max([E2{p}(:);Y{p}(:)])*1.12;
    step = niceStep(top);
    ylim(ax,[0 ceil(top/step)*step]); yticks(ax,0:step:ceil(top/step)*step);
    ytickformat(ax,'%.1f');
    xlim(ax,[0.5 3.5]); xticks(ax,1:3); xticklabels(ax,cellstr(sevLabel));
    ylabel(ax,ylabs{p},'FontSize',st.label);
    title(ax,tits{p},'FontSize',st.title,'FontWeight','normal','FontName',st.font, ...
        'HorizontalAlignment','left','Units','normalized','Position',[0 1.02 0]);
    if p==3, xlabel(ax,'Input severity','FontSize',st.label+1); end
end
lg = legend(ax,[hb1 hl],{'Gaussian','Bilateral','NLM','No filter (noisy input)','Unperturbed mean'}, ...
    'Orientation','horizontal','Box','off','FontSize',st.legend,'NumColumns',3);
lg.Layout.Tile = 'south';
base = fullfile(outDir,'Figure_4_Revised');
exportgraphics(fig,[base '.pdf'],'ContentType','vector','BackgroundColor','white');
exportgraphics(fig,[base '.tif'],'Resolution',600,'BackgroundColor','white');
exportgraphics(fig,[base '_Preview.png'],'Resolution',150,'BackgroundColor','white');
close(fig);

%% Notes and console
fid = fopen(fullfile(outDir,'Comparator_Notes.txt'),'w');
fprintf(fid,'STEP23 DENOISING UNFILTERED COMPARATOR (revision, descriptive)\n');
fprintf(fid,'Generated: %s\nMATLAB: %s\n\n',datestr(now,'yyyy-mm-dd HH:MM:SS'),version);
fprintf(fid,'"No filter" = the stored noisy input (State = Noisy) with the same residual from the matching unperturbed acquisition as the filters.\n');
fprintf(fid,'Bars: arithmetic mean over 200 outputs (20 acquisitions x 10 realizations).\n');
fprintf(fid,'Whiskers: interquartile range of the 20 acquisition-level means (each the mean of 10 realizations); not confidence intervals.\n\n');
for i = 1:numel(checks), fprintf(fid,'%s\n',checks(i)); end
fclose(fid);

for i = 1:numel(checks), fprintf('%s\n',checks(i)); end
fprintf('\n9-mm mean absolute residual (%%), mean activity | maximum activity:\n');
fprintf('%-10s %10s %10s %10s %10s\n','Severity',methods(1),methods(2),methods(3),'No filter');
for si = 1:3
    fprintf('%-10s',sevLabel(si));
    for mi = 1:4, fprintf(' %10.2f',Y{2}(si,mi)); end
    fprintf('   |');
    for mi = 1:4, fprintf(' %6.2f',Y{3}(si,mi)); end
    fprintf('\n');
end
if allPass, fprintf('\nAll checks passed.\n'); else, fprintf('\nWARNING: at least one check failed.\n'); end
fprintf('Files written to:\n  %s\n',outDir);
end

% -------------------------------------------------------------------------
function [aM,aX] = acqMeans(subj,vM,vX)
g = findgroups(subj);
aM = splitapply(@mean,vM,g);
aX = splitapply(@mean,vX,g);
assert(numel(aM)==20,'Expected 20 acquisitions.');
end

function st = figureStyle()
st.font = 'Arial'; st.tick = 13; st.label = 14; st.title = 15; st.legend = 12;
st.widthCm = 18.0;
st.c = [14 69 116; 204 84 45; 0 130 116]/255;
st.grid = [0.90 0.90 0.90];
end

function styleAxes(ax,st)
set(ax,'FontName',st.font,'FontSize',st.tick,'Box','off','TickDir','out', ...
    'LineWidth',0.75,'XColor','k','YColor','k','Layer','top');
ax.YGrid = 'on'; ax.GridColor = st.grid; ax.GridAlpha = 1; ax.XGrid = 'off';
end

function q = pctl(x,p)
% Percentile with the same definition as MATLAB prctile (no toolbox needed)
x = sort(x(:)); n = numel(x);
pos = 100*((1:n)'-0.5)/n;
if p<=pos(1), q = x(1); elseif p>=pos(end), q = x(end);
else, q = interp1(pos,x,p); end
end

function s = niceStep(top)
c = [0.5 1 2 2.5 5 10 20];
s = c(find(top./c<=7,1,'first'));
if isempty(s), s = 50; end
end

function s = passFail(tf)
if tf, s = 'PASS'; else, s = 'FAIL'; end
end
