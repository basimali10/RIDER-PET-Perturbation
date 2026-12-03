function S13_PET_ICC()
% S13_PET_ICC
%
% OVERALL ICC USING ALL 20 RIDER "SUBJECTS"/ACQUISITIONS
% ======================================================
%
% IMPORTANT DESIGN
% ----------------
% The RIDER phantom dataset contains one physical sphere of each size.
% Therefore a separate ICC cannot be estimated for one sphere alone.
%
% For this exploratory overall ICC:
%   - measurement targets/objects = 6 sphere sizes (labels 1-6)
%   - repeated measurements      = Subjects 1-20 / 20 acquisitions
%
% Thus each quantitative metric forms a 6 x 20 matrix.
%
% PRIMARY ICC
% -----------
% ICC(2,1): two-way random-effects, absolute-agreement, single-measure ICC.
%
% Formula:
%
% ICC(2,1) =
%   (MSR - MSE) /
%   [MSR + (k-1)*MSE + k*(MSC-MSE)/n]
%
% where:
%   n   = number of measurement targets = 6 spheres
%   k   = number of repeated measurements = 20 subjects/acquisitions
%   MSR = mean square for rows/spheres
%   MSC = mean square for columns/acquisitions
%   MSE = residual/error mean square
%
% INPUT
% -----
% I:\1.Rider Project\output\PET_Quantification\Batch_All20\
%   Corrected_PET_Derived_Metrics_All20.csv
%
% OUTPUTS
% -------
% Same existing Batch_All20 folder:
%
%   Corrected_PET_ICC_All20Subjects.csv
%   Corrected_PET_ICC_All20Subjects_Summary.txt
%
% METRICS
% -------
% SphereMean_kBq_mL
% SphereMaximum_kBq_mL
% TBRmean
% TBRmax
% RCmean
% RCmax
% CRCmean_percent
% CRCmax_percent
% SNR
% CNR
%
% No PET/CT/mask/transform file is modified.

clc;
close all;

timerAll = tic;

%% ============================================================
% 1. Paths
% =============================================================
projectRoot = 'I:\1.Rider Project';
batchFolder = fullfile(projectRoot,'output','PET_Quantification','Batch_All20');

inputPath = fullfile(batchFolder,'Corrected_PET_Derived_Metrics_All20.csv');
outputCsv = fullfile(batchFolder,'Corrected_PET_ICC_All20Subjects.csv');
outputTxt = fullfile(batchFolder,'Corrected_PET_ICC_All20Subjects_Summary.txt');

assert(isfile(inputPath), ...
    'Input Stage-2 file not found:\n%s',inputPath);

%% ============================================================
% 2. Load and validate Stage-2 data
% =============================================================
T = readtable(inputPath,'VariableNamingRule','preserve');

requiredVars = { ...
    'Subject','Label', ...
    'SphereMean_kBq_mL','SphereMaximum_kBq_mL', ...
    'TBRmean','TBRmax','RCmean','RCmax', ...
    'CRCmean_percent','CRCmax_percent','SNR','CNR'};

for i = 1:numel(requiredVars)
    assert(ismember(requiredVars{i},T.Properties.VariableNames), ...
        'Missing required column: %s',requiredVars{i});
end

assert(height(T)==120, ...
    'Expected 120 rows (20 subjects x 6 spheres); found %d.',height(T));

assert(isequal(sort(unique(T.Subject))',(1:20)), ...
    'Expected exact Subject IDs 1-20.');

assert(isequal(sort(unique(T.Label))',(1:6)), ...
    'Expected exact sphere labels 1-6.');

for s = 1:20
    Ts = T(T.Subject==s,:);
    assert(height(Ts)==6, ...
        'Subject %d does not contain exactly 6 hot-sphere rows.',s);
    assert(isequal(sort(Ts.Label)',1:6), ...
        'Subject %d does not contain exact labels 1-6.',s);
end

%% ============================================================
% 3. Metrics
% =============================================================
metricNames = { ...
    'SphereMean_kBq_mL'
    'SphereMaximum_kBq_mL'
    'TBRmean'
    'TBRmax'
    'RCmean'
    'RCmax'
    'CRCmean_percent'
    'CRCmax_percent'
    'SNR'
    'CNR'
    };

displayNames = { ...
    'Mean activity concentration'
    'Maximum activity concentration'
    'TBRmean'
    'TBRmax'
    'RCmean'
    'RCmax'
    'CRCmean'
    'CRCmax'
    'SNR'
    'CNR'
    };

units = { ...
    'kBq/mL'
    'kBq/mL'
    'ratio'
    'ratio'
    'ratio'
    'ratio'
    'percent'
    'percent'
    'ratio'
    'ratio'
    };

nMetrics = numel(metricNames);

%% ============================================================
% 4. Preallocate result table
% =============================================================
Metric = strings(nMetrics,1);
Variable = strings(nMetrics,1);
Unit = strings(nMetrics,1);

NumberOfSpheres = repmat(6,nMetrics,1);
NumberOfSubjects = repmat(20,nMetrics,1);

MS_Spheres = nan(nMetrics,1);
MS_Subjects = nan(nMetrics,1);
MS_Error = nan(nMetrics,1);

ICC_2_1 = nan(nMetrics,1);

%% ============================================================
% 5. Calculate ICC(2,1) using all 20 subjects
% =============================================================
fprintf('\n============================================================\n');
fprintf(' RIDER PET ICC USING ALL 20 SUBJECTS / ACQUISITIONS\n');
fprintf('============================================================\n');
fprintf('Design: 6 sphere targets x 20 repeated acquisitions\n');
fprintf('Primary statistic: ICC(2,1), absolute agreement\n\n');

for m = 1:nMetrics

    metric = metricNames{m};

    % Build 6 x 20 matrix:
    % rows    = sphere labels 1-6
    % columns = subjects/acquisitions 1-20
    X = nan(6,20);

    for label = 1:6
        for subject = 1:20

            idx = T.Label==label & T.Subject==subject;

            assert(nnz(idx)==1, ...
                'Expected one row for Label %d Subject %d.',label,subject);

            X(label,subject) = double(T.(metric)(idx));
        end
    end

    assert(all(isfinite(X(:))), ...
        'Non-finite values found for metric %s.',metric);

    n = size(X,1);   % 6 sphere targets
    k = size(X,2);   % 20 repeated acquisitions

    grandMean = mean(X(:));
    rowMeans = mean(X,2);
    colMeans = mean(X,1);

    SS_rows = k * sum((rowMeans-grandMean).^2);
    SS_cols = n * sum((colMeans-grandMean).^2);

    residual = X - rowMeans - colMeans + grandMean;
    SS_error = sum(residual(:).^2);

    MSR = SS_rows/(n-1);
    MSC = SS_cols/(k-1);
    MSE = SS_error/((n-1)*(k-1));

    icc21 = (MSR-MSE) / ...
        (MSR + (k-1)*MSE + k*(MSC-MSE)/n);

    Metric(m) = string(displayNames{m});
    Variable(m) = string(metric);
    Unit(m) = string(units{m});

    MS_Spheres(m) = MSR;
    MS_Subjects(m) = MSC;
    MS_Error(m) = MSE;
    ICC_2_1(m) = icc21;

    fprintf('%-32s ICC(2,1) = %.6f\n',displayNames{m},icc21);
end

%% ============================================================
% 6. Final output table
% =============================================================
Results = table( ...
    Metric,Variable,Unit, ...
    NumberOfSpheres,NumberOfSubjects, ...
    MS_Spheres,MS_Subjects,MS_Error,ICC_2_1);

assert(height(Results)==10, ...
    'Expected 10 ICC result rows.');

assert(all(isfinite(Results.ICC_2_1)), ...
    'One or more ICC values is non-finite.');

writetable(Results,outputCsv);

%% ============================================================
% 7. Summary TXT
% =============================================================
elapsed = toc(timerAll);

fid = fopen(outputTxt,'w');
assert(fid~=-1,'Could not create ICC summary file.');

fprintf(fid,'RIDER PET OVERALL ICC USING ALL 20 SUBJECTS / ACQUISITIONS\n');
fprintf(fid,'===========================================================\n\n');

fprintf(fid,'Input: %s\n',inputPath);
fprintf(fid,'Subjects/acquisitions included: 20 / 20\n');
fprintf(fid,'Sphere targets included: 6 / 6\n');
fprintf(fid,'Matrix per metric: 6 spheres x 20 subjects/acquisitions\n');
fprintf(fid,'ICC model: ICC(2,1), two-way random-effects, absolute agreement, single measure\n\n');

fprintf(fid,'FORMULA\n');
fprintf(fid,'-------\n');
fprintf(fid,['ICC(2,1) = (MSR-MSE) / ' ...
    '[MSR + (k-1)*MSE + k*(MSC-MSE)/n]\n']);
fprintf(fid,'n = 6 sphere targets\n');
fprintf(fid,'k = 20 repeated subjects/acquisitions\n');
fprintf(fid,'MSR = mean square for sphere rows\n');
fprintf(fid,'MSC = mean square for acquisition columns\n');
fprintf(fid,'MSE = residual/error mean square\n\n');

fprintf(fid,'RESULTS\n');
fprintf(fid,'-------\n');

for m = 1:height(Results)
    fprintf(fid,'%-32s ICC(2,1) = %.6f\n', ...
        char(Results.Metric(m)),Results.ICC_2_1(m));
end

fprintf(fid,'\nINTERPRETATION LIMIT\n');
fprintf(fid,'--------------------\n');
fprintf(fid,[ ...
    'These are exploratory OVERALL cross-sphere ICC values using all 20 ' ...
    'subjects/acquisitions. They measure how consistently the repeated ' ...
    'acquisitions preserve differences among the six sphere sizes. They are ' ...
    'NOT sphere-specific ICC values.\n\n']);

fprintf(fid,'QC\n');
fprintf(fid,'--\n');
fprintf(fid,'Stage-2 input rows: %d / 120\n',height(T));
fprintf(fid,'Subjects included: %d / 20\n',numel(unique(T.Subject)));
fprintf(fid,'Sphere labels included: %d / 6\n',numel(unique(T.Label)));
fprintf(fid,'ICC result rows: %d / 10\n',height(Results));
fprintf(fid,'Finite ICC results: %d / 10\n',nnz(isfinite(Results.ICC_2_1)));
fprintf(fid,'PET/CT/mask/transform files modified: 0\n');
fprintf(fid,'Runtime: %.2f seconds\n',elapsed);

fclose(fid);

%% ============================================================
% 8. Console completion
% =============================================================
fprintf('\n============================================================\n');
fprintf(' ICC CALCULATION COMPLETE\n');
fprintf('============================================================\n');
fprintf('Subjects included          : 20 / 20\n');
fprintf('Sphere targets included    : 6 / 6\n');
fprintf('ICC result rows            : 10 / 10\n');
fprintf('Finite ICC values          : %d / 10\n', ...
    nnz(isfinite(Results.ICC_2_1)));
fprintf('Runtime                    : %.2f s\n\n',elapsed);
fprintf('CSV:\n%s\n\n',outputCsv);
fprintf('Summary:\n%s\n\n',outputTxt);
fprintf('No image, mask, transform, or metadata file was modified.\n');
fprintf('============================================================\n');

end

