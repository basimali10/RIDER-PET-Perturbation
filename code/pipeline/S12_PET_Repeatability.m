function S12_PET_Repeatability()
% S12_PET_Repeatability
%
% FORMAL PET REPEATABILITY â€” FINAL CORRECTED QUANTITATIVE RESULTS
% ===============================================================
%
% PURPOSE
% -------
% Evaluate repeatability independently for each hot sphere (labels 1-6)
% across the 20 repeated RIDER phantom acquisitions, using the FINAL
% Stage-2 quantitative metrics.
%
% INPUT
% -----
% I:\1.Rider Project\output\PET_Quantification\Batch_All20\
%   Corrected_PET_Derived_Metrics_All20.csv
%
% OUTPUTS
% -------
% Same EXISTING folder:
%
%   Corrected_PET_Repeatability_BySphere_AllMetrics.csv
%   Corrected_PET_Repeatability_Summary.txt
%
% METRICS ANALYZED
% ----------------
% 1) SphereMean_kBq_mL
% 2) SphereMaximum_kBq_mL
% 3) TBRmean
% 4) TBRmax
% 5) RCmean
% 6) RCmax
% 7) CRCmean_percent
% 8) CRCmax_percent
% 9) SNR
% 10) CNR
%
% Bias is not included in CV-based repeatability because bias is centered
% on a negative value in this dataset and is algebraically dependent on
% recovery coefficient. This avoids applying CV to a signed error metric.
%
% LOCKED REPEATABILITY FORMULAS
% -----------------------------
% For one sphere and one quantitative metric, with n=20 repeated
% acquisitions:
%
%   Mean = mean(x)
%
%   SD = sample standard deviation across acquisitions
%
%   CV (%) = 100 * SD / abs(Mean)
%
%   Within-phantom SD (wSD) = SD across the 20 repeated acquisitions
%
%   RC95 = 1.96 * sqrt(2) * wSD
%
%   Relative RC95 (%) = 100 * RC95 / abs(Mean)
%
%   MDC95 = 1.96 * sqrt(2) * wSD
%
% Under this single-stable-phantom repeated-measurement model, wSD is the
% measurement-error SD. Therefore RC95 and MDC95 are numerically identical:
% both represent the 95% threshold for a difference between two repeated
% measurements under the same conditions.
%
% ICC
% ---
% The locked manuscript lists ICC, but a sphere-specific ICC is NOT
% identifiable from the current data structure:
%
%   one fixed phantom
%   one value per sphere per acquisition
%   20 repeated acquisitions
%
% A sphere-specific ICC requires an additional crossed/nested replicate
% dimension (for example, multiple independent phantom units each measured
% repeatedly, or another explicitly justified unit-by-repeat structure).
%
% This script therefore DOES NOT invent an ICC. It records ICC = NaN and a
% clear status message in every output row. This preserves statistical
% validity and flags the manuscript item for later methodological revision.
%
% IMPORTANT
% ---------
% - No PET, CT, mask, transform, or metadata file is modified.
% - No new inferential test, ranking, threshold, or plot is added.
% - This script performs only the requested repeatability summary.

clc;
close all;

totalTimer = tic;

%% ============================================================
% 1. Paths
% =============================================================
projectRoot = 'I:\1.Rider Project';

batchFolder = fullfile( ...
    projectRoot,'output','PET_Quantification','Batch_All20');

inputPath = fullfile( ...
    batchFolder,'Corrected_PET_Derived_Metrics_All20.csv');

outputPath = fullfile( ...
    batchFolder,'Corrected_PET_Repeatability_BySphere_AllMetrics.csv');

summaryPath = fullfile( ...
    batchFolder,'Corrected_PET_Repeatability_Summary.txt');

assert(isfolder(projectRoot), ...
    'Project root not found:\n%s',projectRoot);

assert(isfolder(batchFolder), ...
    'Existing Batch_All20 folder not found:\n%s',batchFolder);

assert(isfile(inputPath), ...
    'Stage-2 derived metrics file not found:\n%s',inputPath);

%% ============================================================
% 2. Load Stage-2 results
% =============================================================
T = readtable(inputPath,'VariableNamingRule','preserve');

requiredVariables = { ...
    'Subject','Label','ROI','Diameter_mm','ROI_Volume_mL', ...
    'SphereMean_kBq_mL','SphereMaximum_kBq_mL', ...
    'TBRmean','TBRmax','RCmean','RCmax', ...
    'CRCmean_percent','CRCmax_percent','SNR','CNR'};

for k = 1:numel(requiredVariables)
    assert(ismember(requiredVariables{k},T.Properties.VariableNames), ...
        'Input table is missing variable: %s',requiredVariables{k});
end

assert(height(T)==120, ...
    'Expected 120 Stage-2 hot-sphere rows; found %d.',height(T));

assert(all(ismember(1:20,unique(T.Subject)')), ...
    'Input does not contain Subjects 1-20.');

assert(all(ismember(1:6,unique(T.Label)')), ...
    'Input does not contain hot-sphere labels 1-6.');

for L = 1:6
    rows = T.Label==L;

    assert(nnz(rows)==20, ...
        'Label %d does not contain exactly 20 repeated acquisitions.',L);

    subjectsForLabel = sort(T.Subject(rows))';

    assert(isequal(subjectsForLabel,1:20), ...
        'Label %d does not contain exact Subjects 1-20.',L);
end

fprintf('\n============================================================\n');
fprintf(' RIDER PET FORMAL REPEATABILITY â€” ALL 20 ACQUISITIONS\n');
fprintf('============================================================\n');
fprintf('Input                    : %s\n',inputPath);
fprintf('Hot spheres              : labels 1-6\n');
fprintf('Repeats per sphere       : 20\n');
fprintf('Repeatability metrics    : 10 quantitative measures\n');
fprintf('RC95 formula             : 1.96 * sqrt(2) * wSD\n');
fprintf('Relative RC95            : 100 * RC95 / abs(mean)\n');
fprintf('MDC95                    : 1.96 * sqrt(2) * wSD\n');
fprintf('ICC                      : NOT ESTIMABLE per sphere\n');
fprintf('Files/images modified    : NONE\n');
fprintf('============================================================\n\n');

%% ============================================================
% 3. Quantitative metrics to evaluate
% =============================================================
metricVariables = { ...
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

metricUnits = { ...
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

nSpheres = 6;
nMetrics = numel(metricVariables);
nRows = nSpheres*nMetrics;

%% ============================================================
% 4. Preallocate output
% =============================================================
Label = zeros(nRows,1);
ROI = strings(nRows,1);
Diameter_mm = zeros(nRows,1);
Mean_ROI_Volume_mL = nan(nRows,1);

QuantitativeMetric = strings(nRows,1);
Unit = strings(nRows,1);

N_Acquisitions = zeros(nRows,1);

Mean = nan(nRows,1);
SD = nan(nRows,1);
CV_percent = nan(nRows,1);

WithinPhantomSD = nan(nRows,1);
RC95 = nan(nRows,1);
RelativeRC95_percent = nan(nRows,1);
MDC95 = nan(nRows,1);

ICC = nan(nRows,1);
ICC_Status = strings(nRows,1);

Min = nan(nRows,1);
Max = nan(nRows,1);

row = 0;

%% ============================================================
% 5. Sphere-specific repeatability
% =============================================================
for L = 1:6

    sphereRows = T.Label==L;

    sphereName = string(T.ROI(find(sphereRows,1,'first')));
    diameter = T.Diameter_mm(find(sphereRows,1,'first'));
    meanVolume = mean(T.ROI_Volume_mL(sphereRows),'omitnan');

    fprintf('------------------------------------------------------------\n');
    fprintf('LABEL %d â€” %s\n',L,sphereName);
    fprintf('Diameter: %.1f mm | n=20\n',diameter);

    for m = 1:nMetrics

        row = row+1;

        metricName = metricVariables{m};
        values = double(T.(metricName)(sphereRows));
        values = values(isfinite(values));

        assert(numel(values)==20, ...
            'Label %d metric %s does not contain 20 finite values.', ...
            L,metricName);

        meanValue = mean(values);
        sdValue = std(values,0);

        assert(isfinite(meanValue) && isfinite(sdValue), ...
            'Non-finite repeatability result for label %d, metric %s.', ...
            L,metricName);

        % With one fixed phantom measured once per acquisition, the sample
        % SD across repeated acquisitions is the within-phantom error SD.
        wSD = sdValue;

        rc95 = 1.96*sqrt(2)*wSD;
        mdc95 = 1.96*sqrt(2)*wSD;

        if abs(meanValue)>eps
            cvPercent = 100*sdValue/abs(meanValue);
            relativeRC = 100*rc95/abs(meanValue);
        else
            cvPercent = NaN;
            relativeRC = NaN;
        end

        Label(row) = L;
        ROI(row) = sphereName;
        Diameter_mm(row) = diameter;
        Mean_ROI_Volume_mL(row) = meanVolume;

        QuantitativeMetric(row) = string(metricName);
        Unit(row) = string(metricUnits{m});

        N_Acquisitions(row) = numel(values);

        Mean(row) = meanValue;
        SD(row) = sdValue;
        CV_percent(row) = cvPercent;

        WithinPhantomSD(row) = wSD;
        RC95(row) = rc95;
        RelativeRC95_percent(row) = relativeRC;
        MDC95(row) = mdc95;

        % Deliberately not fabricated.
        ICC(row) = NaN;
        ICC_Status(row) = ...
            "Not estimable per sphere from one fixed phantom with one value per acquisition";

        Min(row) = min(values);
        Max(row) = max(values);

        if strcmp(metricName,'SphereMean_kBq_mL') || ...
                strcmp(metricName,'RCmean') || ...
                strcmp(metricName,'CRCmean_percent')

            fprintf('  %-22s mean=%10.5f | SD=%9.5f | CV=%6.3f%% | RC95=%9.5f\n', ...
                metricName,meanValue,sdValue,cvPercent,rc95);
        end
    end
end

%% ============================================================
% 6. Build final table
% =============================================================
Repeatability = table( ...
    Label,ROI,Diameter_mm,Mean_ROI_Volume_mL, ...
    QuantitativeMetric,Unit,N_Acquisitions, ...
    Mean,SD,CV_percent,WithinPhantomSD, ...
    RC95,RelativeRC95_percent,MDC95, ...
    ICC,ICC_Status,Min,Max);

assert(height(Repeatability)==60, ...
    'Expected 60 repeatability rows; found %d.',height(Repeatability));

assert(all(Repeatability.N_Acquisitions==20), ...
    'One or more repeatability rows does not contain 20 acquisitions.');

finiteRequired = { ...
    'Mean','SD','CV_percent','WithinPhantomSD', ...
    'RC95','RelativeRC95_percent','MDC95','Min','Max'};

for k = 1:numel(finiteRequired)
    values = Repeatability.(finiteRequired{k});
    assert(all(isfinite(values)), ...
        'Non-finite values found in %s.',finiteRequired{k});
end

% Exact consistency checks.
assert(max(abs(Repeatability.SD-Repeatability.WithinPhantomSD))<1e-12, ...
    'SD and within-phantom SD consistency check failed.');

assert(max(abs(Repeatability.RC95-Repeatability.MDC95))<1e-12, ...
    'RC95 and MDC95 consistency check failed.');

%% ============================================================
% 7. Save CSV
% =============================================================
writetable(Repeatability,outputPath);

%% ============================================================
% 8. Summary TXT
% =============================================================
totalSeconds = toc(totalTimer);

fid = fopen(summaryPath,'w');
assert(fid~=-1,'Could not create repeatability summary.');

fprintf(fid,'RIDER PET FORMAL REPEATABILITY â€” FINAL CORRECTED RESULTS\n');
fprintf(fid,'=========================================================\n\n');

fprintf(fid,'Input: %s\n',inputPath);
fprintf(fid,'Hot spheres: 6\n');
fprintf(fid,'Repeated acquisitions per sphere: 20\n');
fprintf(fid,'Quantitative metrics evaluated: %d\n',nMetrics);
fprintf(fid,'Total repeatability rows: %d\n\n',height(Repeatability));

fprintf(fid,'LOCKED FORMULAS\n');
fprintf(fid,'---------------\n');
fprintf(fid,'Mean = arithmetic mean across 20 repeated acquisitions.\n');
fprintf(fid,'SD = sample SD across repeated acquisitions.\n');
fprintf(fid,'CV(%%) = 100*SD/abs(mean).\n');
fprintf(fid,'Within-phantom SD = sample SD across the 20 repeats.\n');
fprintf(fid,'RC95 = 1.96*sqrt(2)*within-phantom SD.\n');
fprintf(fid,'Relative RC95(%%) = 100*RC95/abs(mean).\n');
fprintf(fid,'MDC95 = 1.96*sqrt(2)*within-phantom SD.\n\n');

fprintf(fid,'RC95 / MDC95 NOTE\n');
fprintf(fid,'-----------------\n');
fprintf(fid,[ ...
    'For this single stable phantom with one measurement per sphere per ' ...
    'acquisition, the within-phantom SD is used as the measurement-error SD. ' ...
    'Therefore RC95 and MDC95 are numerically identical under this model.\n\n']);

fprintf(fid,'ICC STATUS\n');
fprintf(fid,'----------\n');
fprintf(fid,[ ...
    'Sphere-specific ICC was NOT calculated. A valid sphere-specific ICC ' ...
    'cannot be identified from one fixed phantom with one value per sphere ' ...
    'per acquisition and no additional crossed/nested replicate dimension. ' ...
    'No ICC model was invented.\n\n']);

fprintf(fid,'PRIMARY ACTIVITY-CONCENTRATION REPEATABILITY\n');
fprintf(fid,'--------------------------------------------\n');

for L = 1:6

    idx = Repeatability.Label==L & ...
        Repeatability.QuantitativeMetric=="SphereMean_kBq_mL";

    fprintf(fid, ...
        ['Label %d | %s | %.0f mm | mean %.6f kBq/mL | SD %.6f | ' ...
         'CV %.3f%% | wSD %.6f | RC95 %.6f kBq/mL | ' ...
         'relative RC95 %.3f%% | MDC95 %.6f kBq/mL\n'], ...
        L,char(Repeatability.ROI(idx)),Repeatability.Diameter_mm(idx), ...
        Repeatability.Mean(idx),Repeatability.SD(idx), ...
        Repeatability.CV_percent(idx),Repeatability.WithinPhantomSD(idx), ...
        Repeatability.RC95(idx),Repeatability.RelativeRC95_percent(idx), ...
        Repeatability.MDC95(idx));
end

fprintf(fid,'\nRCmean REPEATABILITY\n');
fprintf(fid,'--------------------\n');

for L = 1:6

    idx = Repeatability.Label==L & ...
        Repeatability.QuantitativeMetric=="RCmean";

    fprintf(fid, ...
        'Label %d | %.0f mm | mean %.6f | SD %.6f | CV %.3f%% | RC95 %.6f | relative RC95 %.3f%%\n', ...
        L,Repeatability.Diameter_mm(idx),Repeatability.Mean(idx), ...
        Repeatability.SD(idx),Repeatability.CV_percent(idx), ...
        Repeatability.RC95(idx),Repeatability.RelativeRC95_percent(idx));
end

fprintf(fid,'\nCRCmean REPEATABILITY\n');
fprintf(fid,'---------------------\n');

for L = 1:6

    idx = Repeatability.Label==L & ...
        Repeatability.QuantitativeMetric=="CRCmean_percent";

    fprintf(fid, ...
        'Label %d | %.0f mm | mean %.6f%% | SD %.6f | CV %.3f%% | RC95 %.6f percentage points | relative RC95 %.3f%%\n', ...
        L,Repeatability.Diameter_mm(idx),Repeatability.Mean(idx), ...
        Repeatability.SD(idx),Repeatability.CV_percent(idx), ...
        Repeatability.RC95(idx),Repeatability.RelativeRC95_percent(idx));
end

fprintf(fid,'\nQC\n');
fprintf(fid,'--\n');
fprintf(fid,'Input Stage-2 rows: %d / 120\n',height(T));
fprintf(fid,'Repeatability output rows: %d / 60\n',height(Repeatability));
fprintf(fid,'Rows with n=20 acquisitions: %d / 60\n', ...
    nnz(Repeatability.N_Acquisitions==20));
fprintf(fid,'Finite repeatability rows: %d / 60\n', ...
    nnz(all(isfinite(Repeatability{:,finiteRequired}),2)));
fprintf(fid,'ICC values fabricated: 0\n');
fprintf(fid,'PET/CT/mask/transform files modified: 0\n');
fprintf(fid,'Total runtime: %.2f seconds\n',totalSeconds);

fclose(fid);

%% ============================================================
% 9. Console
% =============================================================
fprintf('\n============================================================\n');
fprintf(' FORMAL PET REPEATABILITY COMPLETE\n');
fprintf('============================================================\n');
fprintf('Input Stage-2 rows          : %d / 120\n',height(T));
fprintf('Output repeatability rows   : %d / 60\n',height(Repeatability));
fprintf('Rows with n=20 acquisitions : %d / 60\n', ...
    nnz(Repeatability.N_Acquisitions==20));
fprintf('Finite repeatability rows   : %d / 60\n', ...
    nnz(all(isfinite(Repeatability{:,finiteRequired}),2)));
fprintf('Sphere-specific ICC         : NOT ESTIMABLE / NOT INVENTED\n');
fprintf('Total runtime               : %.2f s\n\n',totalSeconds);

fprintf('Repeatability CSV:\n%s\n\n',outputPath);
fprintf('Summary TXT:\n%s\n\n',summaryPath);
fprintf('No PET, CT, mask, transform, or metadata file was modified.\n');
fprintf('============================================================\n');

end

