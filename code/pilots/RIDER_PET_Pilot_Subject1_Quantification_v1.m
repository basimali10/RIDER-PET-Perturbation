function RIDER_PET_Pilot_Subject1_Quantification_v1()
% RIDER_PET_Pilot_Subject1_Quantification_v1
%
% PILOT ONLY — SUBJECT 1
%
% Purpose:
%   1) Verify Subject 1 native PET and PET-space labeled mask geometry.
%   2) Verify labels 0-8 are present.
%   3) Audit PET activity-unit evidence without guessing.
%   4) Extract per-ROI PET statistics in native PET values.
%   5) If an explicit PET unit is found and recognized, also report kBq/mL.
%
% No repeatability statistics are calculated in this pilot.
% No PET voxel values are modified.
% No percentile levels are invented because the locked methodology does
% not specify which percentile levels should be used.
%
% Correct project root:
%   I:\1.Rider Project
%
% Inputs:
%   I:\1.Rider Project\Raw data\Subject 1\PET\Subject_1_PET.nii.gz
%   I:\1.Rider Project\Raw data\Subject 1\PET\
%       Subject_1_ReferenceMask_On_PET.nii.gz
%
% Output:
%   I:\1.Rider Project\output\PET_Quantification\Pilot_Subject1\
%       Subject_1_PET_ROI_Statistics_Pilot.csv
%       Subject_1_PET_Unit_Audit.txt

clc;
close all;

projectRoot = 'I:\1.Rider Project';
subjectPETFolder = fullfile(projectRoot,'Raw data','Subject 1','PET');

petPath = fullfile(subjectPETFolder,'Subject_1_PET.nii.gz');
maskPath = fullfile(subjectPETFolder,'Subject_1_ReferenceMask_On_PET.nii.gz');

outputFolder = fullfile(projectRoot,'output','PET_Quantification','Pilot_Subject1');
if ~isfolder(outputFolder)
    mkdir(outputFolder);
end

csvPath = fullfile(outputFolder,'Subject_1_PET_ROI_Statistics_Pilot.csv');
auditPath = fullfile(outputFolder,'Subject_1_PET_Unit_Audit.txt');

fprintf('\n============================================================\n');
fprintf(' RIDER PET QUANTIFICATION PILOT — SUBJECT 1\n');
fprintf('============================================================\n');
fprintf('PET values     : unchanged\n');
fprintf('Mask labels    : expected 0-8\n');
fprintf('Repeatability  : NOT calculated in pilot\n');
fprintf('============================================================\n\n');

assert(isfile(petPath),'Subject 1 PET not found:\n%s',petPath);
assert(isfile(maskPath),'Subject 1 PET-space mask not found:\n%s',maskPath);

%% Load PET and mask
petInfo = niftiinfo(petPath);
maskInfo = niftiinfo(maskPath);

pet = double(squeeze(niftiread(petInfo)));
mask = squeeze(niftiread(maskInfo));

assert(ndims(pet)==3,'Subject 1 PET must be 3-D.');
assert(ndims(mask)==3,'Subject 1 mask must be 3-D.');

%% Exact grid verification
assert(isequal(size(pet),size(mask)), ...
    'PET and mask matrix sizes do not match.');

assert(max(abs(double(petInfo.PixelDimensions(1:3)) - ...
    double(maskInfo.PixelDimensions(1:3)))) < 1e-6, ...
    'PET and mask voxel spacings do not match.');

if ~isempty(petInfo.Transform) && ~isempty(maskInfo.Transform)
    assert(max(abs(double(petInfo.Transform.T(:)) - ...
        double(maskInfo.Transform.T(:)))) < 1e-4, ...
        'PET and mask NIfTI affines do not match.');
end

fprintf('PET/mask matrix : %s\n',mat2str(size(pet)));
fprintf('PET voxel size  : %.6f x %.6f x %.6f mm\n', ...
    double(petInfo.PixelDimensions(1)), ...
    double(petInfo.PixelDimensions(2)), ...
    double(petInfo.PixelDimensions(3)));
fprintf('Grid check      : PASS\n');

%% Label verification
labels = unique(double(mask(:)))';
expectedLabels = 0:8;

fprintf('Mask labels     : ');
fprintf('%g ',labels);
fprintf('\n');

assert(isequal(labels,expectedLabels), ...
    ['STOPPED: Subject 1 PET-space mask does not contain exactly ' ...
     'labels 0-8. Found: %s'],mat2str(labels));

for L = 1:8
    assert(nnz(mask==L) > 0, ...
        'STOPPED: Label %d contains zero PET voxels.',L);
end

fprintf('Label check     : PASS\n\n');

%% ROI identity mapping
labelID = (1:8)';
roiName = {
    '36 mm sphere'
    '27 mm sphere'
    '21 mm sphere'
    '16 mm sphere'
    '12 mm sphere'
    '9 mm sphere'
    '20 mm center background ROI'
    '20 mm other background ROI'
    };

%% PET metadata / activity unit audit
fprintf('PET datatype    : %s\n',petInfo.Datatype);
fprintf('PET value range : %.10g to %.10g\n',min(pet(:)),max(pet(:)));

descriptionText = '';
if isfield(petInfo,'Description') && ~isempty(petInfo.Description)
    descriptionText = char(petInfo.Description);
end
fprintf('Description     : %s\n',descriptionText);

% Report NIfTI scaling metadata if present.
sclSlope = NaN;
sclInter = NaN;

if isfield(petInfo,'Raw')
    if isfield(petInfo.Raw,'scl_slope')
        sclSlope = double(petInfo.Raw.scl_slope);
    end
    if isfield(petInfo.Raw,'scl_inter')
        sclInter = double(petInfo.Raw.scl_inter);
    end
end

fprintf('NIfTI scl_slope : %g\n',sclSlope);
fprintf('NIfTI scl_inter : %g\n',sclInter);

%% Look for an explicit JSON sidecar unit
jsonCandidates = {
    fullfile(subjectPETFolder,'Subject_1_PET.json')
    fullfile(subjectPETFolder,'Subject_1_PET.nii.json')
    };

jsonPath = '';
for k = 1:numel(jsonCandidates)
    if isfile(jsonCandidates{k})
        jsonPath = jsonCandidates{k};
        break;
    end
end

unitEvidence = '';
unitSource = 'UNRESOLVED';
conversionToKBqPerML = NaN;

if ~isempty(jsonPath)
    try
        J = jsondecode(fileread(jsonPath));
        [foundUnit,foundValue] = findUnitFieldRecursive(J);

        if foundUnit
            unitEvidence = char(string(foundValue));
            unitSource = sprintf('JSON: %s',jsonPath);
        end
    catch ME
        fprintf('JSON sidecar read warning: %s\n',ME.message);
    end
end

% If no JSON unit, inspect the NIfTI description ONLY as evidence.
if isempty(unitEvidence) && ~isempty(descriptionText)
    unitEvidence = descriptionText;
    unitSource = 'NIfTI Description';
end

normalizedUnit = lower(regexprep(unitEvidence,'[^a-z0-9]',''));

% Convert only if explicit evidence is recognizable.
if contains(normalizedUnit,'kbqml') || contains(normalizedUnit,'kbqml')
    conversionToKBqPerML = 1;
elseif contains(normalizedUnit,'bqml') || contains(normalizedUnit,'bqml')
    conversionToKBqPerML = 0.001;
end

fprintf('\nActivity-unit evidence source : %s\n',unitSource);
fprintf('Activity-unit evidence        : %s\n',unitEvidence);

if isnan(conversionToKBqPerML)
    fprintf(['FINAL ACTIVITY UNIT            : UNRESOLVED\n' ...
        'No kBq/mL conversion will be guessed in this pilot.\n\n']);
else
    fprintf('Conversion to kBq/mL          : x %.10g\n\n',conversionToKBqPerML);
end

%% Extract per-ROI native PET statistics
voxelVolumeMM3 = prod(double(petInfo.PixelDimensions(1:3)));
voxelVolumeML = voxelVolumeMM3 / 1000;

voxelCount = zeros(8,1);
roiVolumeML = zeros(8,1);

nativeMean = zeros(8,1);
nativeMax = zeros(8,1);
nativeMedian = zeros(8,1);
nativeSD = zeros(8,1);
nativeMin = zeros(8,1);

for L = 1:8
    values = pet(mask==L);

    assert(~isempty(values),'Label %d has no PET voxels.',L);
    assert(all(isfinite(values)), ...
        'Label %d contains non-finite PET values.',L);

    voxelCount(L) = numel(values);
    roiVolumeML(L) = voxelCount(L) * voxelVolumeML;

    nativeMean(L) = mean(values);
    nativeMax(L) = max(values);
    nativeMedian(L) = median(values);
    nativeSD(L) = std(values,0);
    nativeMin(L) = min(values);
end

T = table( ...
    labelID,roiName,voxelCount,roiVolumeML, ...
    nativeMean,nativeMax,nativeMedian,nativeSD,nativeMin, ...
    'VariableNames',{ ...
    'Label','ROI','VoxelCount','ROI_Volume_mL', ...
    'Mean_NativePET','Maximum_NativePET','Median_NativePET', ...
    'SD_NativePET','Minimum_NativePET'});

%% Add kBq/mL only if supported by explicit unit evidence
if ~isnan(conversionToKBqPerML)
    T.Mean_kBq_per_mL = T.Mean_NativePET * conversionToKBqPerML;
    T.Maximum_kBq_per_mL = T.Maximum_NativePET * conversionToKBqPerML;
    T.Median_kBq_per_mL = T.Median_NativePET * conversionToKBqPerML;
    T.SD_kBq_per_mL = T.SD_NativePET * conversionToKBqPerML;
    T.Minimum_kBq_per_mL = T.Minimum_NativePET * conversionToKBqPerML;
end

writetable(T,csvPath);

%% Unit audit text
fid = fopen(auditPath,'w');
assert(fid~=-1,'Could not create unit-audit file.');

fprintf(fid,'RIDER PET UNIT AUDIT — SUBJECT 1\n');
fprintf(fid,'PET: %s\n',petPath);
fprintf(fid,'Mask: %s\n',maskPath);
fprintf(fid,'PET matrix: %s\n',mat2str(size(pet)));
fprintf(fid,'Pixel dimensions (mm): %.10g %.10g %.10g\n', ...
    double(petInfo.PixelDimensions(1)), ...
    double(petInfo.PixelDimensions(2)), ...
    double(petInfo.PixelDimensions(3)));
fprintf(fid,'PET datatype: %s\n',petInfo.Datatype);
fprintf(fid,'PET min: %.15g\n',min(pet(:)));
fprintf(fid,'PET max: %.15g\n',max(pet(:)));
fprintf(fid,'NIfTI description: %s\n',descriptionText);
fprintf(fid,'NIfTI scl_slope: %.15g\n',sclSlope);
fprintf(fid,'NIfTI scl_inter: %.15g\n',sclInter);
fprintf(fid,'Unit evidence source: %s\n',unitSource);
fprintf(fid,'Unit evidence: %s\n',unitEvidence);

if isnan(conversionToKBqPerML)
    fprintf(fid,'Conversion to kBq/mL: UNRESOLVED — no assumption made\n');
else
    fprintf(fid,'Conversion to kBq/mL factor: %.15g\n',conversionToKBqPerML);
end

fprintf(fid,'Labels verified: 0 1 2 3 4 5 6 7 8\n');
fprintf(fid,'Percentiles: NOT calculated because percentile levels are not specified in the locked methodology.\n');
fclose(fid);

%% Display table
fprintf('============================================================\n');
fprintf(' SUBJECT 1 ROI STATISTICS\n');
fprintf('============================================================\n');
disp(T);

fprintf('Saved pilot statistics:\n%s\n\n',csvPath);
fprintf('Saved PET unit audit:\n%s\n\n',auditPath);

if isnan(conversionToKBqPerML)
    fprintf('PILOT STATUS: GEOMETRY/LABEL/ROI EXTRACTION PASS; PET UNIT UNRESOLVED.\n');
    fprintf('Do NOT run final quantitative/repeatability batch until unit is resolved.\n');
else
    fprintf('PILOT STATUS: PASS.\n');
    fprintf('PET activity unit was explicitly recognized and kBq/mL values were produced.\n');
end

fprintf('============================================================\n\n');

end


function [found,value] = findUnitFieldRecursive(S)
% Search JSON structure recursively for a field named Units or Unit.
found = false;
value = '';

if isstruct(S)
    fields = fieldnames(S);

    for i = 1:numel(fields)
        f = fields{i};

        if strcmpi(f,'Units') || strcmpi(f,'Unit')
            candidate = S.(f);

            if ischar(candidate) || isstring(candidate)
                found = true;
                value = candidate;
                return;
            end
        end
    end

    for i = 1:numel(fields)
        candidate = S.(fields{i});

        if isstruct(candidate)
            [found,value] = findUnitFieldRecursive(candidate);
            if found
                return;
            end
        end
    end
end
end
