function S14_PET_Percentiles()
% S14_PET_Percentiles
%
% PURPOSE
% -------
% Calculate every INTEGER percentile from P0 through P100 for all 8 PET ROIs
% across all 20 RIDER phantom acquisitions using the FINAL corrected PET masks.
%
% This avoids arbitrarily choosing only a few percentile levels.
%
% Percentiles:
%   P0, P1, P2, ... P99, P100
%
% P0   = minimum
% P50  = median
% P100 = maximum
%
% INPUTS
% ------
% Native PET:
%   I:\1.Rider Project\Raw data\Subject X\PET\Subject_X_PET.nii.gz
%
% Corrected PET-space mask:
%   I:\1.Rider Project\Raw data\Subject X\PET\Subject_X_ReferenceMask_On_PET.nii.gz
%
% ROI LABELS
% ----------
% 1 = 36 mm hot sphere
% 2 = 27 mm hot sphere
% 3 = 21 mm hot sphere
% 4 = 16 mm hot sphere
% 5 = 12 mm hot sphere
% 6 =  9 mm hot sphere
% 7 = 20 mm central background
% 8 = 20 mm other background
%
% OUTPUTS
% -------
% I:\1.Rider Project\output\PET_Quantification\Batch_All20\
%
% 1) Corrected_PET_ROI_Percentiles_P0_P100_All20_Wide.csv
%       160 rows = 20 subjects x 8 ROIs
%       columns P0 ... P100
%
% 2) Corrected_PET_ROI_Percentiles_P0_P100_All20_Long.csv
%       16,160 rows = 20 x 8 x 101 percentiles
%
% 3) Corrected_PET_ROI_Percentiles_P0_P100_Summary.txt
%
% IMPORTANT
% ---------
% Native PET images and masks are READ ONLY.
% No PET, CT, mask, registration, or metadata file is modified.
%
% Activity values are reported in kBq/mL, matching the final PET
% quantification workflow. Native PET voxel values are assumed to be Bq/mL
% and are divided by 1000.

clc;
close all;

tAll = tic;

%% ============================================================
% 1. Paths and locked structure
% =============================================================
projectRoot = 'I:\1.Rider Project';
rawRoot = fullfile(projectRoot,'Raw data');
batchFolder = fullfile(projectRoot,'output','PET_Quantification','Batch_All20');

if ~isfolder(batchFolder)
    error('Batch output folder does not exist:\n%s',batchFolder);
end

wideCsv = fullfile(batchFolder,...
    'Corrected_PET_ROI_Percentiles_P0_P100_All20_Wide.csv');

longCsv = fullfile(batchFolder,...
    'Corrected_PET_ROI_Percentiles_P0_P100_All20_Long.csv');

summaryTxt = fullfile(batchFolder,...
    'Corrected_PET_ROI_Percentiles_P0_P100_Summary.txt');

subjects = 1:20;
labels = 1:8;
percentiles = 0:100;

labelNames = { ...
    '36 mm hot sphere'
    '27 mm hot sphere'
    '21 mm hot sphere'
    '16 mm hot sphere'
    '12 mm hot sphere'
    '9 mm hot sphere'
    '20 mm central background'
    '20 mm other background'
    };

diameterMM = [36 27 21 16 12 9 20 20];

%% ============================================================
% 2. Preflight
% =============================================================
fprintf('\n============================================================\n');
fprintf(' RIDER PET ALL INTEGER PERCENTILES â€” P0 TO P100\n');
fprintf('============================================================\n');
fprintf('Subjects    : 20\n');
fprintf('ROI labels  : 8\n');
fprintf('Percentiles : P0 through P100 (101 levels)\n');
fprintf('Output unit : kBq/mL\n\n');

for s = subjects
    petPath = fullfile(rawRoot,sprintf('Subject %d',s),'PET',...
        sprintf('Subject_%d_PET.nii.gz',s));

    maskPath = fullfile(rawRoot,sprintf('Subject %d',s),'PET',...
        sprintf('Subject_%d_ReferenceMask_On_PET.nii.gz',s));

    assert(isfile(petPath), ...
        'Missing native PET for Subject %d:\n%s',s,petPath);

    assert(isfile(maskPath), ...
        'Missing corrected PET mask for Subject %d:\n%s',s,maskPath);
end

fprintf('PREFLIGHT PASS: all 20 PET images and corrected PET masks found.\n\n');

%% ============================================================
% 3. Preallocate output
% =============================================================
nWideRows = numel(subjects) * numel(labels);      % 160
nLongRows = nWideRows * numel(percentiles);       % 16,160

Subject = nan(nWideRows,1);
Label = nan(nWideRows,1);
Diameter_mm = nan(nWideRows,1);
ROI_Name = strings(nWideRows,1);
VoxelCount = nan(nWideRows,1);

PctMatrix = nan(nWideRows,numel(percentiles));

LongSubject = nan(nLongRows,1);
LongLabel = nan(nLongRows,1);
LongDiameter = nan(nLongRows,1);
LongROIName = strings(nLongRows,1);
LongPercentile = nan(nLongRows,1);
LongValue = nan(nLongRows,1);

wideRow = 0;
longRow = 0;

qcFinite = true(20,8);
qcP0 = true(20,8);
qcP50 = true(20,8);
qcP100 = true(20,8);

%% ============================================================
% 4. Percentile calculation
% =============================================================
for s = subjects

    petPath = fullfile(rawRoot,sprintf('Subject %d',s),'PET',...
        sprintf('Subject_%d_PET.nii.gz',s));

    maskPath = fullfile(rawRoot,sprintf('Subject %d',s),'PET',...
        sprintf('Subject_%d_ReferenceMask_On_PET.nii.gz',s));

    PET = double(niftiread(petPath));
    MASK = double(niftiread(maskPath));

    assert(isequal(size(PET),size(MASK)), ...
        'PET/mask matrix mismatch for Subject %d.',s);

    presentLabels = unique(MASK(:));
    for lab = labels
        assert(any(presentLabels==lab), ...
            'Subject %d missing ROI label %d.',s,lab);
    end

    fprintf('Subject %02d / 20\n',s);

    for lab = labels

        values_Bq_mL = PET(MASK==lab);
        values_Bq_mL = values_Bq_mL(isfinite(values_Bq_mL));

        assert(~isempty(values_Bq_mL), ...
            'Subject %d Label %d has no finite PET voxels.',s,lab);

        % Final PET workflow unit
        values = values_Bq_mL / 1000;  % kBq/mL

        % MATLAB percentiles P0..P100.
        % prctile uses interpolation for non-integer ranks as required.
        pct = prctile(values,percentiles);

        wideRow = wideRow + 1;

        Subject(wideRow) = s;
        Label(wideRow) = lab;
        Diameter_mm(wideRow) = diameterMM(lab);
        ROI_Name(wideRow) = string(labelNames{lab});
        VoxelCount(wideRow) = numel(values);
        PctMatrix(wideRow,:) = pct;

        % Internal QC
        qcFinite(s,lab) = all(isfinite(pct));

        tol = 1e-10 * max(1,max(abs(values)));

        qcP0(s,lab) = abs(pct(1)-min(values)) <= tol;
        qcP50(s,lab) = abs(pct(51)-median(values)) <= max(tol,1e-12);
        qcP100(s,lab) = abs(pct(101)-max(values)) <= tol;

        for p = percentiles
            longRow = longRow + 1;

            LongSubject(longRow) = s;
            LongLabel(longRow) = lab;
            LongDiameter(longRow) = diameterMM(lab);
            LongROIName(longRow) = string(labelNames{lab});
            LongPercentile(longRow) = p;
            LongValue(longRow) = pct(p+1);
        end
    end
end

assert(wideRow==160,'Expected 160 wide rows; produced %d.',wideRow);
assert(longRow==16160,'Expected 16160 long rows; produced %d.',longRow);

%% ============================================================
% 5. Build wide table
% =============================================================
Wide = table(Subject,Label,Diameter_mm,ROI_Name,VoxelCount);

for p = percentiles
    varName = sprintf('P%d_kBq_mL',p);
    Wide.(varName) = PctMatrix(:,p+1);
end

%% ============================================================
% 6. Build long table
% =============================================================
Long = table( ...
    LongSubject,LongLabel,LongDiameter,LongROIName,...
    LongPercentile,LongValue,...
    'VariableNames',{ ...
    'Subject','Label','Diameter_mm','ROI_Name',...
    'Percentile','Activity_kBq_mL'});

%% ============================================================
% 7. Final QC
% =============================================================
assert(all(qcFinite(:)), ...
    'One or more ROI percentile vectors contains non-finite values.');

assert(all(qcP0(:)), ...
    'P0/minimum QC failed for one or more ROIs.');

assert(all(qcP50(:)), ...
    'P50/median QC failed for one or more ROIs.');

assert(all(qcP100(:)), ...
    'P100/maximum QC failed for one or more ROIs.');

assert(height(Wide)==160,'Wide output row count is not 160.');
assert(height(Long)==16160,'Long output row count is not 16160.');

%% ============================================================
% 8. Save CSV outputs
% =============================================================
writetable(Wide,wideCsv);
writetable(Long,longCsv);

%% ============================================================
% 9. Summary file
% =============================================================
elapsed = toc(tAll);

fid = fopen(summaryTxt,'w');
assert(fid~=-1,'Could not create summary file.');

fprintf(fid,'RIDER PET ALL INTEGER PERCENTILES â€” P0 TO P100\n');
fprintf(fid,'================================================\n\n');

fprintf(fid,'Subjects included: 20 / 20\n');
fprintf(fid,'ROI labels per subject: 8 / 8\n');
fprintf(fid,'Total subject-ROI rows: 160\n');
fprintf(fid,'Percentile levels per ROI: 101\n');
fprintf(fid,'Percentiles calculated: P0, P1, P2, ... P99, P100\n');
fprintf(fid,'Total long-format percentile rows: 16160\n');
fprintf(fid,'Output unit: kBq/mL\n\n');

fprintf(fid,'INTERPRETATION\n');
fprintf(fid,'--------------\n');
fprintf(fid,'P0 = minimum ROI activity concentration.\n');
fprintf(fid,'P50 = median ROI activity concentration.\n');
fprintf(fid,'P100 = maximum ROI activity concentration.\n');
fprintf(fid,'P1-P99 characterize the complete integer-percentile distribution.\n\n');

fprintf(fid,'ROI LABELS\n');
fprintf(fid,'----------\n');
for lab = labels
    fprintf(fid,'Label %d = %s\n',lab,labelNames{lab});
end

fprintf(fid,'\nQC\n');
fprintf(fid,'--\n');
fprintf(fid,'Finite percentile vectors: %d / 160\n',nnz(qcFinite));
fprintf(fid,'P0 equals ROI minimum: %d / 160\n',nnz(qcP0));
fprintf(fid,'P50 equals ROI median: %d / 160\n',nnz(qcP50));
fprintf(fid,'P100 equals ROI maximum: %d / 160\n',nnz(qcP100));
fprintf(fid,'Wide output rows: %d / 160\n',height(Wide));
fprintf(fid,'Long output rows: %d / 16160\n',height(Long));
fprintf(fid,'PET images modified: 0\n');
fprintf(fid,'PET masks modified: 0\n');
fprintf(fid,'CT/registration/metadata files modified: 0\n');
fprintf(fid,'Runtime: %.2f seconds\n',elapsed);

fclose(fid);

%% ============================================================
% 10. Console completion
% =============================================================
fprintf('\n============================================================\n');
fprintf(' ALL PERCENTILES COMPLETE\n');
fprintf('============================================================\n');
fprintf('Subjects                    : 20 / 20\n');
fprintf('ROIs                        : 160 / 160\n');
fprintf('Percentile levels per ROI   : 101 (P0-P100)\n');
fprintf('Wide rows                   : %d / 160\n',height(Wide));
fprintf('Long rows                   : %d / 16160\n',height(Long));
fprintf('Finite percentile vectors   : %d / 160\n',nnz(qcFinite));
fprintf('P0=min QC                   : %d / 160\n',nnz(qcP0));
fprintf('P50=median QC               : %d / 160\n',nnz(qcP50));
fprintf('P100=max QC                 : %d / 160\n',nnz(qcP100));
fprintf('Runtime                     : %.2f s\n\n',elapsed);

fprintf('Wide CSV:\n%s\n\n',wideCsv);
fprintf('Long CSV:\n%s\n\n',longCsv);
fprintf('Summary:\n%s\n\n',summaryTxt);

fprintf('No PET, CT, mask, transform, or metadata file was modified.\n');
fprintf('============================================================\n');

end

