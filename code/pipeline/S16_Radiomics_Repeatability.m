function S16_Radiomics_Repeatability()
% S16_Radiomics_Repeatability
%
% OBJECTIVE 5B â€” SPHERE-SPECIFIC RADIOMIC REPEATABILITY + FEATURE RANKING
% =========================================================================
%
% PURPOSE
% -------
% Use the validated Objective 5A MATLAB radiomics feature table to compute
% repeatability separately for every:
%
%   Modality (PET, CT)
%   x Radiomic feature (12)
%   x Sphere size (6)
%
% Input rows:
%   20 subjects x 6 spheres x 2 modalities = 240 rows
%
% Repeatability rows:
%   2 modalities x 12 features x 6 spheres = 144 rows
%
% Feature-ranking rows:
%   2 modalities x 12 features = 24 rows
%
% -------------------------------------------------------------------------
% LOCKED REPEATABILITY DEFINITIONS
% -------------------------------------------------------------------------
%
% For each modality-feature-sphere combination across the 20 repeated
% phantom acquisitions:
%
% Mean:
%   mean(x)
%
% SD:
%   sample standard deviation across the 20 repeated acquisitions
%   std(x,0)
%
% CV (%):
%   100 * SD / abs(Mean)
%
% Within-phantom SD (wSD):
%   sample SD across the 20 repeated acquisitions
%
% RC95:
%   1.96 * sqrt(2) * wSD
%
% Relative RC95 (%):
%   100 * RC95 / abs(Mean)
%
% MDC95:
%   1.96 * sqrt(2) * wSD
%
% NOTE
% ----
% Under the current single stable phantom repeated-acquisition model,
% wSD is operationally the across-acquisition sample SD, so RC95 and
% MDC95 have the same numerical value.
%
% CV and Relative RC95 are undefined only if the arithmetic mean is
% exactly zero. No arbitrary near-zero threshold is introduced.
%
% -------------------------------------------------------------------------
% FEATURE STABILITY RANKING
% -------------------------------------------------------------------------
%
% For each modality separately, each feature is summarized across the six
% sphere sizes using:
%
%   1. Median sphere-specific CV (%)
%   2. Worst-sphere CV (%) = maximum CV across the six spheres
%
% Features are ranked ascending by:
%   Median CV first
%   Worst-sphere CV second
%
% This follows the locked Objective 5 radiomic repeatability plan.
%
% -------------------------------------------------------------------------
% QC
% -------------------------------------------------------------------------
%
% Input QC:
%   - 240 rows exactly
%   - 120 PET + 120 CT
%   - Subjects 1-20 all present
%   - Labels 1-6 all present
%   - exactly one row per Subject x Modality x Label
%   - all 12 radiomic feature columns present
%   - all 2880 feature values finite
%
% Repeatability QC:
%   - exactly 20 repeated values per modality-feature-sphere
%   - 144 repeatability rows generated
%   - SD/wSD/RC95/MDC95 non-negative
%   - CV and RelativeRC95 finite unless mean is exactly zero
%   - 24 feature-ranking rows generated
%   - each ranked feature uses exactly 6 sphere-specific CV values
%
% -------------------------------------------------------------------------
% INPUT
% -------------------------------------------------------------------------
% I:\1.Rider Project\output\
%   Objective5_MATLAB_Radiomics_Features_All20.csv
%
% -------------------------------------------------------------------------
% OUTPUTS
% -------------------------------------------------------------------------
% I:\1.Rider Project\output\Radiomics Extraction\
%
% 1) Objective5_MATLAB_Radiomics_Repeatability_BySphere_AllFeatures.csv
% 2) Objective5_MATLAB_Radiomics_Feature_Ranking_ByModality.csv
% 3) Objective5_MATLAB_Radiomics_Repeatability_QC.csv
% 4) Objective5_MATLAB_Radiomics_Repeatability_Summary.txt
%
% No image, mask, transform, metadata, or Objective 5A feature file is
% modified.
% =========================================================================

clc;
close all;

tAll = tic;

%% ========================================================================
% 1. Paths
% =========================================================================
projectRoot = 'I:\1.Rider Project';
outputRoot = fullfile(projectRoot,'output');

% Objective 5 radiomics outputs are kept together here.
radiomicsFolder = fullfile(outputRoot,'Radiomics Extraction');

if ~isfolder(radiomicsFolder)
    mkdir(radiomicsFolder);
end

% Objective 5A feature CSV may currently still be in the main output
% folder from the completed extraction stage.
inputCsv = fullfile(outputRoot,...
    'Objective5_MATLAB_Radiomics_Features_All20.csv');

% If the Objective 5A feature CSV has already been moved into the
% Radiomics Extraction folder, use that copy instead.
inputCsvInRadiomicsFolder = fullfile(radiomicsFolder,...
    'Objective5_MATLAB_Radiomics_Features_All20.csv');

if isfile(inputCsvInRadiomicsFolder)
    inputCsv = inputCsvInRadiomicsFolder;
end

repeatabilityCsv = fullfile(radiomicsFolder,...
    'Objective5_MATLAB_Radiomics_Repeatability_BySphere_AllFeatures.csv');

rankingCsv = fullfile(radiomicsFolder,...
    'Objective5_MATLAB_Radiomics_Feature_Ranking_ByModality.csv');

qcCsv = fullfile(radiomicsFolder,...
    'Objective5_MATLAB_Radiomics_Repeatability_QC.csv');

summaryTxt = fullfile(radiomicsFolder,...
    'Objective5_MATLAB_Radiomics_Repeatability_Summary.txt');

assert(isfile(inputCsv),'Objective 5A feature CSV not found:\n%s',inputCsv);

%% ========================================================================
% 2. Locked feature list
% =========================================================================
featureVars = { ...
    'FirstOrder_Mean'
    'FirstOrder_Maximum'
    'FirstOrder_StandardDeviation'
    'FirstOrder_Skewness'
    'FirstOrder_Kurtosis'
    'FirstOrder_Entropy'
    'FirstOrder_Uniformity'
    'GLCM_Contrast'
    'GLCM_Correlation'
    'GLCM_Homogeneity_IDM'
    'GLRLM_ShortRunEmphasis'
    'GLSZM_SmallAreaEmphasis'};

modalities = ["PET","CT"];
labels = 1:6;
diameters = [36 27 21 16 12 9];
subjects = 1:20;

%% ========================================================================
% 3. Load and validate Objective 5A table
% =========================================================================
fprintf('\n============================================================\n');
fprintf(' RIDER OBJECTIVE 5B â€” RADIOMIC REPEATABILITY\n');
fprintf('============================================================\n');
fprintf('Output folder: %s\n\n',radiomicsFolder);

T = readtable(inputCsv,'VariableNamingRule','preserve');

requiredMeta = {'Subject','Modality','Label','Diameter_mm'};

for i = 1:numel(requiredMeta)
    assert(ismember(requiredMeta{i},T.Properties.VariableNames),...
        'Missing required input column: %s',requiredMeta{i});
end

for i = 1:numel(featureVars)
    assert(ismember(featureVars{i},T.Properties.VariableNames),...
        'Missing radiomic feature column: %s',featureVars{i});
end

% Normalize modality to string.
T.Modality = string(T.Modality);

assert(height(T)==240,...
    'Expected 240 Objective 5A rows; found %d.',height(T));

assert(nnz(T.Modality=="PET")==120,...
    'Expected 120 PET rows; found %d.',nnz(T.Modality=="PET"));

assert(nnz(T.Modality=="CT")==120,...
    'Expected 120 CT rows; found %d.',nnz(T.Modality=="CT"));

assert(all(ismember(subjects,unique(T.Subject)')),...
    'Not all Subjects 1-20 are present.');

assert(all(ismember(labels,unique(T.Label)')),...
    'Not all labels 1-6 are present.');

% Exactly one row per Subject x Modality x Label.
duplicateCount = 0;

for s = subjects
    for m = modalities
        for lab = labels
            nMatch = nnz(T.Subject==s & T.Modality==m & T.Label==lab);
            if nMatch ~= 1
                duplicateCount = duplicateCount + 1;
            end
        end
    end
end

assert(duplicateCount==0,...
    'Input does not contain exactly one row per Subject x Modality x Label.');

% Validate feature finiteness.
featureMatrix = nan(height(T),numel(featureVars));

for j = 1:numel(featureVars)
    featureMatrix(:,j) = T.(featureVars{j});
end

inputFiniteCount = nnz(isfinite(featureMatrix));
inputTotalFeatureValues = numel(featureMatrix);

assert(inputFiniteCount==inputTotalFeatureValues,...
    ['Objective 5A input contains non-finite radiomic feature values. ' ...
     'Repeatability calculation stopped.']);

fprintf('INPUT QC PASS\n');
fprintf('  Rows                  : 240 / 240\n');
fprintf('  PET rows              : 120 / 120\n');
fprintf('  CT rows               : 120 / 120\n');
fprintf('  Feature values finite : %d / %d\n\n',...
    inputFiniteCount,inputTotalFeatureValues);

%% ========================================================================
% 4. Preallocate sphere-specific repeatability table
% =========================================================================
nRepeatRows = 2 * 12 * 6;  % 144

R_Modality = strings(nRepeatRows,1);
R_Feature = strings(nRepeatRows,1);
R_Label = nan(nRepeatRows,1);
R_Diameter_mm = nan(nRepeatRows,1);
R_N = nan(nRepeatRows,1);

R_Mean = nan(nRepeatRows,1);
R_SD = nan(nRepeatRows,1);
R_CV_percent = nan(nRepeatRows,1);
R_wSD = nan(nRepeatRows,1);
R_RC95 = nan(nRepeatRows,1);
R_RelativeRC95_percent = nan(nRepeatRows,1);
R_MDC95 = nan(nRepeatRows,1);

R_ZeroMean = false(nRepeatRows,1);
R_All20Finite = false(nRepeatRows,1);
R_RepeatabilityMathPass = false(nRepeatRows,1);

r = 0;

%% ========================================================================
% 5. Sphere-specific repeatability
% =========================================================================
for m = modalities

    fprintf('Processing %s radiomic repeatability...\n',m);

    for f = 1:numel(featureVars)

        featureName = featureVars{f};

        for lab = labels

            idx = T.Modality==m & T.Label==lab;
            x = double(T.(featureName)(idx));

            assert(numel(x)==20,...
                '%s %s Label %d has %d values; expected 20.',...
                m,featureName,lab,numel(x));

            allFinite = all(isfinite(x));
            assert(allFinite,...
                '%s %s Label %d contains non-finite values.',...
                m,featureName,lab);

            mu = mean(x);
            sd = std(x,0);      % sample SD
            wSD = sd;

            rc95 = 1.96 * sqrt(2) * wSD;
            mdc95 = 1.96 * sqrt(2) * wSD;

            zeroMean = (mu == 0);

            if zeroMean
                cv = NaN;
                relRC = NaN;
            else
                cv = 100 * sd / abs(mu);
                relRC = 100 * rc95 / abs(mu);
            end

            mathPass = ...
                isfinite(mu) && ...
                isfinite(sd) && sd>=0 && ...
                isfinite(wSD) && wSD>=0 && ...
                isfinite(rc95) && rc95>=0 && ...
                isfinite(mdc95) && mdc95>=0;

            if ~zeroMean
                mathPass = mathPass && ...
                    isfinite(cv) && cv>=0 && ...
                    isfinite(relRC) && relRC>=0;
            end

            r = r + 1;

            R_Modality(r) = m;
            R_Feature(r) = string(featureName);
            R_Label(r) = lab;
            R_Diameter_mm(r) = diameters(lab);
            R_N(r) = numel(x);

            R_Mean(r) = mu;
            R_SD(r) = sd;
            R_CV_percent(r) = cv;
            R_wSD(r) = wSD;
            R_RC95(r) = rc95;
            R_RelativeRC95_percent(r) = relRC;
            R_MDC95(r) = mdc95;

            R_ZeroMean(r) = zeroMean;
            R_All20Finite(r) = allFinite;
            R_RepeatabilityMathPass(r) = mathPass;
        end
    end
end

assert(r==nRepeatRows,...
    'Expected 144 repeatability rows; generated %d.',r);

Repeatability = table( ...
    R_Modality,R_Feature,R_Label,R_Diameter_mm,R_N, ...
    R_Mean,R_SD,R_CV_percent,R_wSD,R_RC95, ...
    R_RelativeRC95_percent,R_MDC95, ...
    R_ZeroMean,R_All20Finite,R_RepeatabilityMathPass, ...
    'VariableNames',{ ...
    'Modality','Feature','Label','Diameter_mm','N', ...
    'Mean','SD','CV_percent','wSD','RC95', ...
    'RelativeRC95_percent','MDC95', ...
    'ZeroMean','All20Finite','RepeatabilityMathPass'});

%% ========================================================================
% 6. Feature ranking by median CV + worst-sphere CV
% =========================================================================
nRankingRows = 2 * 12; % 24

K_Modality = strings(nRankingRows,1);
K_Feature = strings(nRankingRows,1);
K_SpheresAvailable = nan(nRankingRows,1);
K_MedianSphereCV_percent = nan(nRankingRows,1);
K_WorstSphereCV_percent = nan(nRankingRows,1);
K_BestSphereCV_percent = nan(nRankingRows,1);
K_WorstSphereLabel = nan(nRankingRows,1);
K_WorstSphereDiameter_mm = nan(nRankingRows,1);
K_Rank = nan(nRankingRows,1);
K_RankingPass = false(nRankingRows,1);

krow = 0;

for m = modalities

    modalityRows = zeros(numel(featureVars),1);

    for f = 1:numel(featureVars)

        featureName = featureVars{f};

        idx = Repeatability.Modality==m & ...
            Repeatability.Feature==string(featureName);

        sub = Repeatability(idx,:);

        assert(height(sub)==6,...
            '%s %s does not have six sphere-specific repeatability rows.',...
            m,featureName);

        cv = sub.CV_percent;

        finiteCV = isfinite(cv);
        nFiniteCV = nnz(finiteCV);

        if nFiniteCV > 0
            medianCV = median(cv(finiteCV));
            [worstCV,locWorstWithinFinite] = max(cv(finiteCV));
            bestCV = min(cv(finiteCV));

            finiteIndices = find(finiteCV);
            locWorst = finiteIndices(locWorstWithinFinite);

            worstLabel = sub.Label(locWorst);
            worstDiameter = sub.Diameter_mm(locWorst);
        else
            medianCV = NaN;
            worstCV = NaN;
            bestCV = NaN;
            worstLabel = NaN;
            worstDiameter = NaN;
        end

        krow = krow + 1;
        modalityRows(f) = krow;

        K_Modality(krow) = m;
        K_Feature(krow) = string(featureName);
        K_SpheresAvailable(krow) = nFiniteCV;
        K_MedianSphereCV_percent(krow) = medianCV;
        K_WorstSphereCV_percent(krow) = worstCV;
        K_BestSphereCV_percent(krow) = bestCV;
        K_WorstSphereLabel(krow) = worstLabel;
        K_WorstSphereDiameter_mm(krow) = worstDiameter;
        K_RankingPass(krow) = nFiniteCV==6 && ...
            isfinite(medianCV) && isfinite(worstCV);
    end

    % Rank features within this modality.
    localMedian = K_MedianSphereCV_percent(modalityRows);
    localWorst = K_WorstSphereCV_percent(modalityRows);

    % NaNs sort last.
    sortableMedian = localMedian;
    sortableWorst = localWorst;

    sortableMedian(~isfinite(sortableMedian)) = inf;
    sortableWorst(~isfinite(sortableWorst)) = inf;

    [~,order] = sortrows([sortableMedian sortableWorst],[1 2]);

    localRanks = nan(numel(featureVars),1);
    localRanks(order) = (1:numel(featureVars))';

    K_Rank(modalityRows) = localRanks;
end

assert(krow==nRankingRows,...
    'Expected 24 ranking rows; generated %d.',krow);

Ranking = table( ...
    K_Modality,K_Feature,K_SpheresAvailable, ...
    K_MedianSphereCV_percent,K_WorstSphereCV_percent, ...
    K_BestSphereCV_percent,K_WorstSphereLabel, ...
    K_WorstSphereDiameter_mm,K_Rank,K_RankingPass, ...
    'VariableNames',{ ...
    'Modality','Feature','SpheresAvailable', ...
    'MedianSphereCV_percent','WorstSphereCV_percent', ...
    'BestSphereCV_percent','WorstSphereLabel', ...
    'WorstSphereDiameter_mm','Rank','RankingPass'});

% Sort output for readability: PET rank 1-12, then CT rank 1-12.
petRank = Ranking(Ranking.Modality=="PET",:);
ctRank = Ranking(Ranking.Modality=="CT",:);

petRank = sortrows(petRank,'Rank','ascend');
ctRank = sortrows(ctRank,'Rank','ascend');

Ranking = [petRank; ctRank];

%% ========================================================================
% 7. Dedicated QC output
% =========================================================================
QC_Check = strings(0,1);
QC_Result = strings(0,1);
QC_Expected = strings(0,1);
QC_Observed = strings(0,1);

addqc('Input row count',height(T)==240,'240',string(height(T)));
addqc('Input PET rows',nnz(T.Modality=="PET")==120,'120',string(nnz(T.Modality=="PET")));
addqc('Input CT rows',nnz(T.Modality=="CT")==120,'120',string(nnz(T.Modality=="CT")));
addqc('Unique Subject x Modality x Label',duplicateCount==0,'all unique',string(duplicateCount)+" problematic combinations");
addqc('Input finite feature values',inputFiniteCount==2880,'2880',string(inputFiniteCount));

addqc('Repeatability row count',height(Repeatability)==144,'144',string(height(Repeatability)));
addqc('N=20 for all repeatability rows',all(Repeatability.N==20),'144/144',string(nnz(Repeatability.N==20))+"/144");
addqc('All 20 values finite',all(Repeatability.All20Finite),'144/144',string(nnz(Repeatability.All20Finite))+"/144");
addqc('Repeatability mathematical QC',all(Repeatability.RepeatabilityMathPass),'144/144',string(nnz(Repeatability.RepeatabilityMathPass))+"/144");

zeroMeanCount = nnz(Repeatability.ZeroMean);
undefinedCVCount = nnz(~isfinite(Repeatability.CV_percent));

addqc('Zero-mean repeatability rows',true,'reported, not thresholded',string(zeroMeanCount));
addqc('Undefined CV rows',undefinedCVCount==zeroMeanCount,'equal zero-mean count',string(undefinedCVCount));

addqc('Ranking row count',height(Ranking)==24,'24',string(height(Ranking)));
addqc('Six sphere CVs per ranked feature',all(Ranking.SpheresAvailable==6),'24/24',string(nnz(Ranking.SpheresAvailable==6))+"/24");
addqc('Ranking QC',all(Ranking.RankingPass),'24/24',string(nnz(Ranking.RankingPass))+"/24");

QC = table(QC_Check,QC_Result,QC_Expected,QC_Observed,...
    'VariableNames',{'Check','Result','Expected','Observed'});

%% ========================================================================
% 8. Final status
% =========================================================================
finalPass = ...
    height(T)==240 && ...
    inputFiniteCount==2880 && ...
    duplicateCount==0 && ...
    height(Repeatability)==144 && ...
    all(Repeatability.N==20) && ...
    all(Repeatability.All20Finite) && ...
    all(Repeatability.RepeatabilityMathPass) && ...
    height(Ranking)==24 && ...
    all(Ranking.SpheresAvailable==6) && ...
    all(Ranking.RankingPass);

%% ========================================================================
% 9. Save CSV outputs
% =========================================================================
writetable(Repeatability,repeatabilityCsv);
writetable(Ranking,rankingCsv);
writetable(QC,qcCsv);

%% ========================================================================
% 10. Summary
% =========================================================================
elapsed = toc(tAll);

fid = fopen(summaryTxt,'w');
assert(fid~=-1,'Could not create summary file.');

fprintf(fid,'RIDER OBJECTIVE 5B â€” RADIOMIC REPEATABILITY + FEATURE RANKING\n');
fprintf(fid,'==============================================================\n\n');

fprintf(fid,'INPUT\n');
fprintf(fid,'-----\n');
fprintf(fid,'Objective 5A rows: %d / 240\n',height(T));
fprintf(fid,'PET rows: %d / 120\n',nnz(T.Modality=="PET"));
fprintf(fid,'CT rows: %d / 120\n',nnz(T.Modality=="CT"));
fprintf(fid,'Finite radiomic feature values: %d / 2880\n\n',inputFiniteCount);

fprintf(fid,'REPEATABILITY FORMULAS\n');
fprintf(fid,'----------------------\n');
fprintf(fid,'Mean = arithmetic mean across 20 repeated acquisitions\n');
fprintf(fid,'SD = sample SD across 20 repeated acquisitions\n');
fprintf(fid,'CV(%%) = 100 * SD / abs(Mean)\n');
fprintf(fid,'wSD = sample SD across 20 repeated acquisitions\n');
fprintf(fid,'RC95 = 1.96 * sqrt(2) * wSD\n');
fprintf(fid,'Relative RC95(%%) = 100 * RC95 / abs(Mean)\n');
fprintf(fid,'MDC95 = 1.96 * sqrt(2) * wSD\n\n');

fprintf(fid,'REPEATABILITY OUTPUT\n');
fprintf(fid,'--------------------\n');
fprintf(fid,'Modalities: 2\n');
fprintf(fid,'Features: 12 per modality\n');
fprintf(fid,'Sphere sizes: 6 per feature\n');
fprintf(fid,'Repeatability rows: %d / 144\n',height(Repeatability));
fprintf(fid,'Rows with N=20: %d / 144\n',nnz(Repeatability.N==20));
fprintf(fid,'Mathematical QC PASS: %d / 144\n',nnz(Repeatability.RepeatabilityMathPass));
fprintf(fid,'Zero-mean rows: %d\n',zeroMeanCount);
fprintf(fid,'Undefined CV rows: %d\n\n',undefinedCVCount);

fprintf(fid,'FEATURE RANKING METHOD\n');
fprintf(fid,'----------------------\n');
fprintf(fid,'Primary ranking statistic: median CV across six spheres\n');
fprintf(fid,'Secondary ranking statistic: worst-sphere CV across six spheres\n');
fprintf(fid,'Lower CV indicates greater repeatability/stability.\n\n');

fprintf(fid,'PET FEATURE RANKING\n');
fprintf(fid,'-------------------\n');
pet = Ranking(Ranking.Modality=="PET",:);
for i = 1:height(pet)
    fprintf(fid,'%2d. %-34s Median CV = %10.4f %% | Worst CV = %10.4f %% | Worst sphere = %g mm\n',...
        pet.Rank(i),char(pet.Feature(i)),...
        pet.MedianSphereCV_percent(i),...
        pet.WorstSphereCV_percent(i),...
        pet.WorstSphereDiameter_mm(i));
end

fprintf(fid,'\nCT FEATURE RANKING\n');
fprintf(fid,'------------------\n');
ct = Ranking(Ranking.Modality=="CT",:);
for i = 1:height(ct)
    fprintf(fid,'%2d. %-34s Median CV = %10.4f %% | Worst CV = %10.4f %% | Worst sphere = %g mm\n',...
        ct.Rank(i),char(ct.Feature(i)),...
        ct.MedianSphereCV_percent(i),...
        ct.WorstSphereCV_percent(i),...
        ct.WorstSphereDiameter_mm(i));
end

fprintf(fid,'\nQC SUMMARY\n');
fprintf(fid,'----------\n');
fprintf(fid,'Input unique combinations: %s\n',passfail(duplicateCount==0));
fprintf(fid,'Input finite feature values: %s\n',passfail(inputFiniteCount==2880));
fprintf(fid,'Repeatability row count: %s\n',passfail(height(Repeatability)==144));
fprintf(fid,'All rows N=20: %s\n',passfail(all(Repeatability.N==20)));
fprintf(fid,'Repeatability math checks: %s\n',passfail(all(Repeatability.RepeatabilityMathPass)));
fprintf(fid,'Ranking row count: %s\n',passfail(height(Ranking)==24));
fprintf(fid,'Six sphere CV values per feature: %s\n',passfail(all(Ranking.SpheresAvailable==6)));
fprintf(fid,'Ranking QC: %s\n',passfail(all(Ranking.RankingPass)));

fprintf(fid,'\nFILE SAFETY\n');
fprintf(fid,'-----------\n');
fprintf(fid,'Objective 5A input CSV modified: 0\n');
fprintf(fid,'PET/CT images modified: 0\n');
fprintf(fid,'Masks modified: 0\n');
fprintf(fid,'Transforms/metadata modified: 0\n');
fprintf(fid,'Runtime: %.2f seconds\n',elapsed);

if finalPass
    fprintf(fid,'\nFINAL OBJECTIVE 5B STATUS: PASS\n');
else
    fprintf(fid,'\nFINAL OBJECTIVE 5B STATUS: REVIEW REQUIRED\n');
end

fclose(fid);

%% ========================================================================
% 11. Console completion
% =========================================================================
fprintf('\n============================================================\n');
fprintf(' OBJECTIVE 5B COMPLETE\n');
fprintf('============================================================\n');
fprintf('Repeatability rows       : %d / 144\n',height(Repeatability));
fprintf('Ranking rows             : %d / 24\n',height(Ranking));
fprintf('N=20 rows                : %d / 144\n',nnz(Repeatability.N==20));
fprintf('Repeatability math PASS  : %d / 144\n',nnz(Repeatability.RepeatabilityMathPass));
fprintf('Ranking PASS             : %d / 24\n',nnz(Ranking.RankingPass));

if finalPass
    fprintf('FINAL STATUS             : PASS\n');
else
    fprintf('FINAL STATUS             : REVIEW REQUIRED\n');
end

fprintf('Runtime                  : %.2f s\n\n',elapsed);
fprintf('Repeatability CSV:\n%s\n\n',repeatabilityCsv);
fprintf('Ranking CSV:\n%s\n\n',rankingCsv);
fprintf('QC CSV:\n%s\n\n',qcCsv);
fprintf('Summary:\n%s\n',summaryTxt);
fprintf('============================================================\n');

%% ========================================================================
% Nested helper for QC rows
% =========================================================================
    function addqc(checkName,isPass,expectedText,observedText)
        QC_Check(end+1,1) = string(checkName);
        if isPass
            QC_Result(end+1,1) = "PASS";
        else
            QC_Result(end+1,1) = "REVIEW REQUIRED";
        end
        QC_Expected(end+1,1) = string(expectedText);
        QC_Observed(end+1,1) = string(observedText);
    end

end


%% =========================================================================
% LOCAL FUNCTION: PASS/FAIL string
% ==========================================================================
function s = passfail(tf)
if tf
    s = 'PASS';
else
    s = 'REVIEW REQUIRED';
end
end

