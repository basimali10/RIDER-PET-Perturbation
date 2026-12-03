function S01_DICOM_Integrity()
% S01_DICOM_Integrity
%
% Phase 1 of the RIDER manuscript data audit.
%
% PURPOSE
%   1. Inventory every file in the original RIDER DICOM archive.
%   2. Identify valid DICOM objects.
%   3. Detect zero-byte and unreadable DICOM-candidate files.
%   4. Verify required DICOM identifiers.
%   5. Count studies, series, SOP classes and modalities.
%   6. Detect duplicated SOP Instance UIDs.
%
% IMPORTANT
%   - The original DICOM files are read only.
%   - Nothing in the source dataset is renamed, moved or modified.
%   - All outputs are written to the separate Results folder.

clc;
close all;

%% ------------------------------------------------------------
% 1. Fixed project paths
% -------------------------------------------------------------

dicomRoot = 'I:\TCIA\RIDER-PHANTOM-PET-CT';

desktopRoot = fullfile( ...
    getenv('USERPROFILE'), ...
    'OneDrive', ...
    'Desktop');

phaseRoot = fullfile( ...
    desktopRoot, ...
    'RIDER_Methodology', ...
    '01_Data_Audit', ...
    'Phase_01_Raw_DICOM_Integrity');

codeRoot = fullfile(phaseRoot, 'Code');
resultsRoot = fullfile(phaseRoot, 'Results');
logsRoot = fullfile(phaseRoot, 'Logs');

assert(isfolder(dicomRoot), ...
    'The original DICOM folder was not found: %s', dicomRoot);

if ~isfolder(codeRoot)
    mkdir(codeRoot);
end

if ~isfolder(resultsRoot)
    mkdir(resultsRoot);
end

if ~isfolder(logsRoot)
    mkdir(logsRoot);
end

%% ------------------------------------------------------------
% 2. Start execution log
% -------------------------------------------------------------

timestamp = char(datetime('now', 'Format', 'yyyyMMdd_HHmmss'));

logFile = fullfile( ...
    logsRoot, ...
    ['Phase01_Execution_Log_' timestamp '.txt']);

diary(logFile);
diaryCleanup = onCleanup(@() diary('off')); %#ok<NASGU>

fprintf('\n============================================================\n');
fprintf(' RIDER PHASE 01 â€” RAW DICOM INTEGRITY AUDIT\n');
fprintf('============================================================\n');

fprintf('Start time : %s\n', char(datetime('now')));
fprintf('DICOM root : %s\n', dicomRoot);
fprintf('Results    : %s\n', resultsRoot);
fprintf('Log        : %s\n\n', logFile);

%% ------------------------------------------------------------
% 3. Recursively inventory every source file
% -------------------------------------------------------------

fprintf('Searching the original archive...\n');

allEntries = dir(fullfile(dicomRoot, '**', '*'));
allEntries = allEntries(~[allEntries.isdir]);

numberOfFiles = numel(allEntries);

fprintf('Total source files found: %d\n\n', numberOfFiles);

if numberOfFiles == 0
    error('No files were found inside the DICOM archive.');
end

%% ------------------------------------------------------------
% 4. Preallocate audit variables
% -------------------------------------------------------------

FullPath = strings(numberOfFiles, 1);
RelativePath = strings(numberOfFiles, 1);
FileName = strings(numberOfFiles, 1);
Extension = strings(numberOfFiles, 1);
SizeBytes = zeros(numberOfFiles, 1);
LastModified = strings(numberOfFiles, 1);

IsZeroByte = false(numberOfFiles, 1);
IsDICOM = false(numberOfFiles, 1);
IsDICOMCandidate = false(numberOfFiles, 1);
IsSuspiciousUnreadable = false(numberOfFiles, 1);

ReadStatus = strings(numberOfFiles, 1);
ErrorMessage = strings(numberOfFiles, 1);

StudyInstanceUID = strings(numberOfFiles, 1);
SeriesInstanceUID = strings(numberOfFiles, 1);
SOPInstanceUID = strings(numberOfFiles, 1);
SOPClassUID = strings(numberOfFiles, 1);

Modality = strings(numberOfFiles, 1);
PatientID = strings(numberOfFiles, 1);
StudyDate = strings(numberOfFiles, 1);
SeriesDescription = strings(numberOfFiles, 1);

SeriesNumber = nan(numberOfFiles, 1);
InstanceNumber = nan(numberOfFiles, 1);
Rows = nan(numberOfFiles, 1);
Columns = nan(numberOfFiles, 1);
NumberOfFrames = nan(numberOfFiles, 1);

%% ------------------------------------------------------------
% 5. Read and classify every file
% -------------------------------------------------------------

fprintf('Reading files with MATLAB dicominfo...\n');

progressStep = max(1, floor(numberOfFiles / 20));

for fileIndex = 1:numberOfFiles

    currentFile = allEntries(fileIndex);
    currentPath = fullfile(currentFile.folder, currentFile.name);

    FullPath(fileIndex) = string(currentPath);
    FileName(fileIndex) = string(currentFile.name);
    SizeBytes(fileIndex) = currentFile.bytes;
    LastModified(fileIndex) = string(currentFile.date);

    relativeStart = strlength(string(dicomRoot)) + 2;
    RelativePath(fileIndex) = extractAfter( ...
        string(currentPath), ...
        relativeStart - 1);

    [~, ~, currentExtension] = fileparts(currentFile.name);
    Extension(fileIndex) = lower(string(currentExtension));

    IsZeroByte(fileIndex) = currentFile.bytes == 0;

    % Files with explicit medical-image extensions are DICOM candidates.
% Extensionless files are considered candidates except for known
% archive-support documents such as LICENSE and README files.

knownSupportNames = [
    "LICENSE"
    "LICENSE.txt"
    "README"
    "README.txt"
];

isKnownSupportFile = any( ...
    strcmpi(FileName(fileIndex), knownSupportNames));

IsDICOMCandidate(fileIndex) = ...
    ~isKnownSupportFile && ( ...
        strlength(Extension(fileIndex)) == 0 || ...
        any(Extension(fileIndex) == [".dcm", ".ima"]) ...
    );

    if IsZeroByte(fileIndex)
        ReadStatus(fileIndex) = "Zero-byte file";
        ErrorMessage(fileIndex) = "File size is zero bytes";

        if IsDICOMCandidate(fileIndex)
            IsSuspiciousUnreadable(fileIndex) = true;
        end

        continue;
    end

    try
        info = dicominfo(currentPath);

        IsDICOM(fileIndex) = true;
        ReadStatus(fileIndex) = "Readable DICOM";

        StudyInstanceUID(fileIndex) = ...
            getTextField(info, 'StudyInstanceUID');

        SeriesInstanceUID(fileIndex) = ...
            getTextField(info, 'SeriesInstanceUID');

        SOPInstanceUID(fileIndex) = ...
            getTextField(info, 'SOPInstanceUID');

        SOPClassUID(fileIndex) = ...
            getTextField(info, 'SOPClassUID');

        Modality(fileIndex) = ...
            getTextField(info, 'Modality');

        PatientID(fileIndex) = ...
            getTextField(info, 'PatientID');

        StudyDate(fileIndex) = ...
            getTextField(info, 'StudyDate');

        SeriesDescription(fileIndex) = ...
            getTextField(info, 'SeriesDescription');

        SeriesNumber(fileIndex) = ...
            getNumericField(info, 'SeriesNumber');

        InstanceNumber(fileIndex) = ...
            getNumericField(info, 'InstanceNumber');

        Rows(fileIndex) = ...
            getNumericField(info, 'Rows');

        Columns(fileIndex) = ...
            getNumericField(info, 'Columns');

        NumberOfFrames(fileIndex) = ...
            getNumericField(info, 'NumberOfFrames');

    catch ME
        IsDICOM(fileIndex) = false;
        ErrorMessage(fileIndex) = string(ME.message);

        if IsDICOMCandidate(fileIndex)
            ReadStatus(fileIndex) = ...
                "Unreadable DICOM candidate";

            IsSuspiciousUnreadable(fileIndex) = true;
        else
            ReadStatus(fileIndex) = ...
                "Non-DICOM support file";
        end
    end

    if mod(fileIndex, progressStep) == 0 || ...
            fileIndex == numberOfFiles

        fprintf('Processed %d of %d files...\n', ...
            fileIndex, numberOfFiles);
    end
end

%% ------------------------------------------------------------
% 6. Create the complete source-file inventory
% -------------------------------------------------------------

allFilesTable = table( ...
    FullPath, ...
    RelativePath, ...
    FileName, ...
    Extension, ...
    SizeBytes, ...
    LastModified, ...
    IsZeroByte, ...
    IsDICOMCandidate, ...
    IsDICOM, ...
    IsSuspiciousUnreadable, ...
    ReadStatus, ...
    ErrorMessage, ...
    StudyInstanceUID, ...
    SeriesInstanceUID, ...
    SOPInstanceUID, ...
    SOPClassUID, ...
    Modality, ...
    PatientID, ...
    StudyDate, ...
    SeriesDescription, ...
    SeriesNumber, ...
    InstanceNumber, ...
    Rows, ...
    Columns, ...
    NumberOfFrames);

dicomTable = allFilesTable(allFilesTable.IsDICOM, :);

supportFileTable = allFilesTable( ...
    ~allFilesTable.IsDICOM & ...
    ~allFilesTable.IsSuspiciousUnreadable, :);

unreadableTable = allFilesTable( ...
    allFilesTable.IsSuspiciousUnreadable, :);

zeroByteTable = allFilesTable( ...
    allFilesTable.IsZeroByte, :);

%% ------------------------------------------------------------
% 7. Check required DICOM identifiers
% -------------------------------------------------------------

missingIdentifierTable = dicomTable( ...
    strlength(dicomTable.StudyInstanceUID) == 0 | ...
    strlength(dicomTable.SeriesInstanceUID) == 0 | ...
    strlength(dicomTable.SOPInstanceUID) == 0 | ...
    strlength(dicomTable.SOPClassUID) == 0 | ...
    strlength(dicomTable.Modality) == 0, :);

%% ------------------------------------------------------------
% 8. Detect duplicated SOP Instance UIDs
% -------------------------------------------------------------

validSOPRows = strlength(dicomTable.SOPInstanceUID) > 0;

duplicateSOPTable = dicomTable([], :);

if any(validSOPRows)

    validSOPTable = dicomTable(validSOPRows, :);

    [sopGroups, sopUIDValues] = findgroups( ...
        validSOPTable.SOPInstanceUID);

    sopCounts = splitapply(@numel, ...
        validSOPTable.SOPInstanceUID, ...
        sopGroups);

    duplicatedUIDValues = sopUIDValues(sopCounts > 1);

    if ~isempty(duplicatedUIDValues)
        duplicateSOPTable = validSOPTable( ...
            ismember( ...
                validSOPTable.SOPInstanceUID, ...
                duplicatedUIDValues), :);
    end
end

%% ------------------------------------------------------------
% 9. Generate study and series summaries
% -------------------------------------------------------------

validSeriesRows = ...
    strlength(dicomTable.StudyInstanceUID) > 0 & ...
    strlength(dicomTable.SeriesInstanceUID) > 0;

studySeriesSummary = table();

if any(validSeriesRows)

    seriesSource = dicomTable(validSeriesRows, :);

    [seriesGroups, ...
        groupedStudyUID, ...
        groupedSeriesUID, ...
        groupedModality, ...
        groupedDescription] = findgroups( ...
            seriesSource.StudyInstanceUID, ...
            seriesSource.SeriesInstanceUID, ...
            seriesSource.Modality, ...
            seriesSource.SeriesDescription);

    seriesFileCount = splitapply( ...
        @numel, ...
        seriesSource.FullPath, ...
        seriesGroups);

    studySeriesSummary = table( ...
        groupedStudyUID, ...
        groupedSeriesUID, ...
        groupedModality, ...
        groupedDescription, ...
        seriesFileCount, ...
        'VariableNames', { ...
            'StudyInstanceUID', ...
            'SeriesInstanceUID', ...
            'Modality', ...
            'SeriesDescription', ...
            'FileCount'});
end

%% ------------------------------------------------------------
% 10. Generate modality and SOP-class summaries
% -------------------------------------------------------------

modalitySummary = table();

validModalityRows = strlength(dicomTable.Modality) > 0;

if any(validModalityRows)

    [modalityGroups, modalityNames] = findgroups( ...
        dicomTable.Modality(validModalityRows));

    modalityCounts = splitapply( ...
        @numel, ...
        dicomTable.Modality(validModalityRows), ...
        modalityGroups);

    modalitySummary = table( ...
        modalityNames, ...
        modalityCounts, ...
        'VariableNames', { ...
            'Modality', ...
            'DICOMObjectCount'});
end

sopClassSummary = table();

validSOPClassRows = strlength(dicomTable.SOPClassUID) > 0;

if any(validSOPClassRows)

    [sopClassGroups, sopClassNames] = findgroups( ...
        dicomTable.SOPClassUID(validSOPClassRows));

    sopClassCounts = splitapply( ...
        @numel, ...
        dicomTable.SOPClassUID(validSOPClassRows), ...
        sopClassGroups);

    sopClassSummary = table( ...
        sopClassNames, ...
        sopClassCounts, ...
        'VariableNames', { ...
            'SOPClassUID', ...
            'DICOMObjectCount'});
end

%% ------------------------------------------------------------
% 11. Calculate overall counts
% -------------------------------------------------------------

validStudyUIDs = unique( ...
    dicomTable.StudyInstanceUID( ...
        strlength(dicomTable.StudyInstanceUID) > 0));

validSeriesUIDs = unique( ...
    dicomTable.SeriesInstanceUID( ...
        strlength(dicomTable.SeriesInstanceUID) > 0));

numberOfStudies = numel(validStudyUIDs);
numberOfSeries = numel(validSeriesUIDs);
numberOfDICOMObjects = height(dicomTable);
numberOfSupportFiles = height(supportFileTable);
numberOfUnreadableCandidates = height(unreadableTable);
numberOfZeroByteFiles = height(zeroByteTable);
numberOfMissingIdentifierFiles = height(missingIdentifierTable);
numberOfDuplicateSOPFiles = height(duplicateSOPTable);

phasePass = ...
    numberOfDICOMObjects > 0 && ...
    numberOfZeroByteFiles == 0 && ...
    numberOfUnreadableCandidates == 0 && ...
    numberOfMissingIdentifierFiles == 0 && ...
    numberOfDuplicateSOPFiles == 0;

%% ------------------------------------------------------------
% 12. Export all phase results
% -------------------------------------------------------------

writetable( ...
    allFilesTable, ...
    fullfile(resultsRoot, ...
    '01_All_Source_Files_Inventory.csv'));

writetable( ...
    dicomTable, ...
    fullfile(resultsRoot, ...
    '02_Readable_DICOM_Object_Inventory.csv'));

writetable( ...
    supportFileTable, ...
    fullfile(resultsRoot, ...
    '03_Non_DICOM_Support_Files.csv'));

writetable( ...
    unreadableTable, ...
    fullfile(resultsRoot, ...
    '04_Unreadable_DICOM_Candidates.csv'));

writetable( ...
    zeroByteTable, ...
    fullfile(resultsRoot, ...
    '05_Zero_Byte_Files.csv'));

writetable( ...
    missingIdentifierTable, ...
    fullfile(resultsRoot, ...
    '06_Missing_Required_DICOM_Identifiers.csv'));

writetable( ...
    duplicateSOPTable, ...
    fullfile(resultsRoot, ...
    '07_Duplicate_SOP_Instance_UIDs.csv'));

writetable( ...
    studySeriesSummary, ...
    fullfile(resultsRoot, ...
    '08_Study_Series_Summary.csv'));

writetable( ...
    modalitySummary, ...
    fullfile(resultsRoot, ...
    '09_Modality_Summary.csv'));

writetable( ...
    sopClassSummary, ...
    fullfile(resultsRoot, ...
    '10_SOP_Class_Summary.csv'));

save( ...
    fullfile(resultsRoot, ...
    'Phase01_Raw_DICOM_Integrity_Workspace.mat'), ...
    'allFilesTable', ...
    'dicomTable', ...
    'supportFileTable', ...
    'unreadableTable', ...
    'zeroByteTable', ...
    'missingIdentifierTable', ...
    'duplicateSOPTable', ...
    'studySeriesSummary', ...
    'modalitySummary', ...
    'sopClassSummary', ...
    'phasePass', ...
    '-v7.3');

%% ------------------------------------------------------------
% 13. Write the human-readable phase summary
% -------------------------------------------------------------

summaryPath = fullfile( ...
    resultsRoot, ...
    '11_Phase01_Audit_Summary.txt');

summaryFile = fopen(summaryPath, 'w');

if summaryFile == -1
    error('Could not create the phase summary file.');
end

summaryCleanup = onCleanup(@() fclose(summaryFile)); %#ok<NASGU>

fprintf(summaryFile, ...
    'RIDER PHASE 01 â€” RAW DICOM INTEGRITY AUDIT\n');

fprintf(summaryFile, ...
    '============================================\n\n');

fprintf(summaryFile, 'DICOM root: %s\n', dicomRoot);
fprintf(summaryFile, 'Audit date: %s\n\n', char(datetime('now')));

fprintf(summaryFile, ...
    'Total source files: %d\n', numberOfFiles);

fprintf(summaryFile, ...
    'Readable DICOM objects: %d\n', numberOfDICOMObjects);

fprintf(summaryFile, ...
    'Non-DICOM support files: %d\n', numberOfSupportFiles);

fprintf(summaryFile, ...
    'Zero-byte files: %d\n', numberOfZeroByteFiles);

fprintf(summaryFile, ...
    'Unreadable DICOM candidates: %d\n', ...
    numberOfUnreadableCandidates);

fprintf(summaryFile, ...
    'DICOM files missing required identifiers: %d\n', ...
    numberOfMissingIdentifierFiles);

fprintf(summaryFile, ...
    'Files involved in duplicate SOP Instance UIDs: %d\n', ...
    numberOfDuplicateSOPFiles);

fprintf(summaryFile, ...
    'Unique studies: %d\n', numberOfStudies);

fprintf(summaryFile, ...
    'Unique series: %d\n\n', numberOfSeries);

if phasePass
    fprintf(summaryFile, ...
        'FINAL PHASE STATUS: PASS\n');
else
    fprintf(summaryFile, ...
        'FINAL PHASE STATUS: REVIEW REQUIRED\n');
end

%% ------------------------------------------------------------
% 14. Display final result in MATLAB
% -------------------------------------------------------------

fprintf('\n============================================================\n');
fprintf(' PHASE 01 RESULT\n');
fprintf('============================================================\n');

fprintf('Total source files                  : %d\n', ...
    numberOfFiles);

fprintf('Readable DICOM objects              : %d\n', ...
    numberOfDICOMObjects);

fprintf('Non-DICOM support files             : %d\n', ...
    numberOfSupportFiles);

fprintf('Unique studies                      : %d\n', ...
    numberOfStudies);

fprintf('Unique series                       : %d\n', ...
    numberOfSeries);

fprintf('Zero-byte files                     : %d\n', ...
    numberOfZeroByteFiles);

fprintf('Unreadable DICOM candidates         : %d\n', ...
    numberOfUnreadableCandidates);

fprintf('Missing required DICOM identifiers  : %d\n', ...
    numberOfMissingIdentifierFiles);

fprintf('Duplicate SOP UID files             : %d\n', ...
    numberOfDuplicateSOPFiles);

fprintf('\nModality summary:\n');

if isempty(modalitySummary)
    fprintf('No modalities were identified.\n');
else
    disp(modalitySummary);
end

if phasePass
    fprintf('\nFINAL PHASE STATUS: PASS\n');
else
    fprintf('\nFINAL PHASE STATUS: REVIEW REQUIRED\n');
end

fprintf('\nResults saved to:\n%s\n', resultsRoot);
fprintf('\nExecution log saved to:\n%s\n', logFile);

end


%% ============================================================
% Local helper: safely read a DICOM text field
% =============================================================

function value = getTextField(info, fieldName)

value = "";

if ~isfield(info, fieldName)
    return;
end

rawValue = info.(fieldName);

if isempty(rawValue)
    return;
end

if ischar(rawValue)
    value = strtrim(string(rawValue));

elseif isstring(rawValue)
    value = strtrim(rawValue(1));

elseif isnumeric(rawValue) || islogical(rawValue)
    value = string(rawValue(1));

elseif iscell(rawValue) && ~isempty(rawValue)
    value = string(rawValue{1});

else
    try
        value = string(rawValue);
        value = value(1);
    catch
        value = "";
    end
end

end


%% ============================================================
% Local helper: safely read a DICOM numeric field
% =============================================================

function value = getNumericField(info, fieldName)

value = NaN;

if ~isfield(info, fieldName)
    return;
end

rawValue = info.(fieldName);

if isempty(rawValue)
    return;any(Extension(fileIndex) == [".dcm", ".ima"]);
end

if isnumeric(rawValue) || islogical(rawValue)
    value = double(rawValue(1));

elseif ischar(rawValue) || isstring(rawValue)
    convertedValue = str2double(string(rawValue));

    if ~isnan(convertedValue)
        value = convertedValue;
    end
end

end
