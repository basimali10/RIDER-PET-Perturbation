function S02_DICOM_Metadata()
% S02_DICOM_Metadata
%
% RIDER manuscript data audit â€” Phase 2
%
% PURPOSE
%   1. Extract scanner, acquisition and reconstruction metadata.
%   2. Classify PET, diagnostic CT and CT scout series.
%   3. Verify metadata consistency within every DICOM series.
%   4. Identify missing PET and CT quantitative metadata.
%   5. Generate manuscript-ready series-level audit tables.
%
% IMPORTANT
%   - Source DICOM files are read only.
%   - Nothing is renamed, moved, converted or modified.
%   - Phase 1 must already have passed.

clc;
close all;

%% ============================================================
% 1. Project paths
% =============================================================

desktopRoot = fullfile( ...
    getenv('USERPROFILE'), ...
    'OneDrive', ...
    'Desktop');

projectRoot = fullfile( ...
    desktopRoot, ...
    'RIDER_Methodology');

phase01Results = fullfile( ...
    projectRoot, ...
    '01_Data_Audit', ...
    'Phase_01_Raw_DICOM_Integrity', ...
    'Results');

phase02Root = fullfile( ...
    projectRoot, ...
    '01_Data_Audit', ...
    'Phase_02_DICOM_Metadata_Consistency');

codeRoot = fullfile(phase02Root, 'Code');
resultsRoot = fullfile(phase02Root, 'Results');
logsRoot = fullfile(phase02Root, 'Logs');

phase01InventoryPath = fullfile( ...
    phase01Results, ...
    '02_Readable_DICOM_Object_Inventory.csv');

assert(isfile(phase01InventoryPath), ...
    ['Phase 1 readable-DICOM inventory was not found:\n%s'], ...
    phase01InventoryPath);

if ~isfolder(codeRoot)
    mkdir(codeRoot);
end

if ~isfolder(resultsRoot)
    mkdir(resultsRoot);
end

if ~isfolder(logsRoot)
    mkdir(logsRoot);
end

%% ============================================================
% 2. Start execution log
% =============================================================

timestamp = char(datetime( ...
    'now', ...
    'Format', ...
    'yyyyMMdd_HHmmss'));

logFile = fullfile( ...
    logsRoot, ...
    ['Phase02_Execution_Log_' timestamp '.txt']);

diary(logFile);
diaryCleanup = onCleanup(@() diary('off')); %#ok<NASGU>

fprintf('\n============================================================\n');
fprintf(' RIDER PHASE 02 â€” DICOM METADATA CONSISTENCY AUDIT\n');
fprintf('============================================================\n');

fprintf('Start time       : %s\n', char(datetime('now')));
fprintf('Phase 1 inventory: %s\n', phase01InventoryPath);
fprintf('Results folder   : %s\n\n', resultsRoot);

%% ============================================================
% 3. Read the Phase 1 readable-DICOM inventory
% =============================================================

importOptions = detectImportOptions( ...
    phase01InventoryPath, ...
    'VariableNamingRule', ...
    'preserve');

phase01Table = readtable( ...
    phase01InventoryPath, ...
    importOptions);

assert(ismember('FullPath', phase01Table.Properties.VariableNames), ...
    'The Phase 1 inventory does not contain a FullPath column.');

dicomPaths = string(phase01Table.FullPath);
numberOfObjects = numel(dicomPaths);

fprintf('Readable DICOM objects from Phase 1: %d\n\n', ...
    numberOfObjects);

assert(numberOfObjects > 0, ...
    'No readable DICOM objects were listed by Phase 1.');

%% ============================================================
% 4. Preallocate instance-level metadata
% =============================================================

FullPath = strings(numberOfObjects, 1);

StudyInstanceUID = strings(numberOfObjects, 1);
SeriesInstanceUID = strings(numberOfObjects, 1);
SOPInstanceUID = strings(numberOfObjects, 1);
SOPClassUID = strings(numberOfObjects, 1);

Modality = strings(numberOfObjects, 1);
PatientID = strings(numberOfObjects, 1);

StudyDate = strings(numberOfObjects, 1);
SeriesDate = strings(numberOfObjects, 1);
AcquisitionDate = strings(numberOfObjects, 1);
ContentDate = strings(numberOfObjects, 1);

StudyTime = strings(numberOfObjects, 1);
SeriesTime = strings(numberOfObjects, 1);
AcquisitionTime = strings(numberOfObjects, 1);
ContentTime = strings(numberOfObjects, 1);

Manufacturer = strings(numberOfObjects, 1);
ManufacturerModelName = strings(numberOfObjects, 1);
SoftwareVersions = strings(numberOfObjects, 1);
StationName = strings(numberOfObjects, 1);
InstitutionName = strings(numberOfObjects, 1);

SeriesDescription = strings(numberOfObjects, 1);
ProtocolName = strings(numberOfObjects, 1);
ImageType = strings(numberOfObjects, 1);

SeriesNumber = nan(numberOfObjects, 1);
InstanceNumber = nan(numberOfObjects, 1);

Rows = nan(numberOfObjects, 1);
Columns = nan(numberOfObjects, 1);

PixelSpacingRow = nan(numberOfObjects, 1);
PixelSpacingColumn = nan(numberOfObjects, 1);

SliceThickness = nan(numberOfObjects, 1);
SpacingBetweenSlices = nan(numberOfObjects, 1);

Orientation1 = nan(numberOfObjects, 1);
Orientation2 = nan(numberOfObjects, 1);
Orientation3 = nan(numberOfObjects, 1);
Orientation4 = nan(numberOfObjects, 1);
Orientation5 = nan(numberOfObjects, 1);
Orientation6 = nan(numberOfObjects, 1);

PositionX = nan(numberOfObjects, 1);
PositionY = nan(numberOfObjects, 1);
PositionZ = nan(numberOfObjects, 1);

RescaleSlope = nan(numberOfObjects, 1);
RescaleIntercept = nan(numberOfObjects, 1);

% CT parameters
KVP = nan(numberOfObjects, 1);
XRayTubeCurrent = nan(numberOfObjects, 1);
ExposureTime = nan(numberOfObjects, 1);
Exposure = nan(numberOfObjects, 1);
SpiralPitchFactor = nan(numberOfObjects, 1);
GantryDetectorTilt = nan(numberOfObjects, 1);
ReconstructionDiameter = nan(numberOfObjects, 1);
ConvolutionKernel = strings(numberOfObjects, 1);

% PET parameters
Units = strings(numberOfObjects, 1);
DecayCorrection = strings(numberOfObjects, 1);
CorrectedImage = strings(numberOfObjects, 1);
ReconstructionMethod = strings(numberOfObjects, 1);

AttenuationCorrectionMethod = strings(numberOfObjects, 1);
ScatterCorrectionMethod = strings(numberOfObjects, 1);
RandomsCorrectionMethod = strings(numberOfObjects, 1);
CountsSource = strings(numberOfObjects, 1);
SeriesType = strings(numberOfObjects, 1);

Radiopharmaceutical = strings(numberOfObjects, 1);
RadionuclideHalfLife = nan(numberOfObjects, 1);
RadionuclideTotalDose = nan(numberOfObjects, 1);
RadiopharmaceuticalStartTime = strings(numberOfObjects, 1);

ReadSuccessful = false(numberOfObjects, 1);
ReadError = strings(numberOfObjects, 1);

%% ============================================================
% 5. Extract metadata from every DICOM object
% =============================================================

fprintf('Extracting DICOM metadata...\n');

progressStep = max(1, floor(numberOfObjects / 20));

for objectIndex = 1:numberOfObjects

    currentPath = dicomPaths(objectIndex);
    FullPath(objectIndex) = currentPath;

    try
        info = dicominfo(char(currentPath));

        ReadSuccessful(objectIndex) = true;

        StudyInstanceUID(objectIndex) = ...
            getTextField(info, 'StudyInstanceUID');

        SeriesInstanceUID(objectIndex) = ...
            getTextField(info, 'SeriesInstanceUID');

        SOPInstanceUID(objectIndex) = ...
            getTextField(info, 'SOPInstanceUID');

        SOPClassUID(objectIndex) = ...
            getTextField(info, 'SOPClassUID');

        Modality(objectIndex) = ...
            getTextField(info, 'Modality');

        PatientID(objectIndex) = ...
            getTextField(info, 'PatientID');

        StudyDate(objectIndex) = ...
            getTextField(info, 'StudyDate');

        SeriesDate(objectIndex) = ...
            getTextField(info, 'SeriesDate');

        AcquisitionDate(objectIndex) = ...
            getTextField(info, 'AcquisitionDate');

        ContentDate(objectIndex) = ...
            getTextField(info, 'ContentDate');

        StudyTime(objectIndex) = ...
            getTextField(info, 'StudyTime');

        SeriesTime(objectIndex) = ...
            getTextField(info, 'SeriesTime');

        AcquisitionTime(objectIndex) = ...
            getTextField(info, 'AcquisitionTime');

        ContentTime(objectIndex) = ...
            getTextField(info, 'ContentTime');

        Manufacturer(objectIndex) = ...
            getTextField(info, 'Manufacturer');

        ManufacturerModelName(objectIndex) = ...
            getTextField(info, 'ManufacturerModelName');

        SoftwareVersions(objectIndex) = ...
            getTextField(info, 'SoftwareVersions');

        StationName(objectIndex) = ...
            getTextField(info, 'StationName');

        InstitutionName(objectIndex) = ...
            getTextField(info, 'InstitutionName');

        SeriesDescription(objectIndex) = ...
            getTextField(info, 'SeriesDescription');

        ProtocolName(objectIndex) = ...
            getTextField(info, 'ProtocolName');

        ImageType(objectIndex) = ...
            getTextField(info, 'ImageType');

        SeriesNumber(objectIndex) = ...
            getNumericField(info, 'SeriesNumber');

        InstanceNumber(objectIndex) = ...
            getNumericField(info, 'InstanceNumber');

        Rows(objectIndex) = ...
            getNumericField(info, 'Rows');

        Columns(objectIndex) = ...
            getNumericField(info, 'Columns');

        pixelSpacing = getVectorField( ...
            info, ...
            'PixelSpacing', ...
            2);

        PixelSpacingRow(objectIndex) = pixelSpacing(1);
        PixelSpacingColumn(objectIndex) = pixelSpacing(2);

        SliceThickness(objectIndex) = ...
            getNumericField(info, 'SliceThickness');

        SpacingBetweenSlices(objectIndex) = ...
            getNumericField(info, 'SpacingBetweenSlices');

        orientation = getVectorField( ...
            info, ...
            'ImageOrientationPatient', ...
            6);

        Orientation1(objectIndex) = orientation(1);
        Orientation2(objectIndex) = orientation(2);
        Orientation3(objectIndex) = orientation(3);
        Orientation4(objectIndex) = orientation(4);
        Orientation5(objectIndex) = orientation(5);
        Orientation6(objectIndex) = orientation(6);

        position = getVectorField( ...
            info, ...
            'ImagePositionPatient', ...
            3);

        PositionX(objectIndex) = position(1);
        PositionY(objectIndex) = position(2);
        PositionZ(objectIndex) = position(3);

        RescaleSlope(objectIndex) = ...
            getNumericField(info, 'RescaleSlope');

        RescaleIntercept(objectIndex) = ...
            getNumericField(info, 'RescaleIntercept');

        % CT fields
        KVP(objectIndex) = ...
            getNumericField(info, 'KVP');

        XRayTubeCurrent(objectIndex) = ...
            getNumericField(info, 'XRayTubeCurrent');

        ExposureTime(objectIndex) = ...
            getNumericField(info, 'ExposureTime');

        Exposure(objectIndex) = ...
            getNumericField(info, 'Exposure');

        SpiralPitchFactor(objectIndex) = ...
            getNumericField(info, 'SpiralPitchFactor');

        GantryDetectorTilt(objectIndex) = ...
            getNumericField(info, 'GantryDetectorTilt');

        ReconstructionDiameter(objectIndex) = ...
            getNumericField(info, 'ReconstructionDiameter');

        ConvolutionKernel(objectIndex) = ...
            getTextField(info, 'ConvolutionKernel');

        % PET fields
        Units(objectIndex) = ...
            getTextField(info, 'Units');

        DecayCorrection(objectIndex) = ...
            getTextField(info, 'DecayCorrection');

        CorrectedImage(objectIndex) = ...
            getTextField(info, 'CorrectedImage');

        ReconstructionMethod(objectIndex) = ...
            getTextField(info, 'ReconstructionMethod');

        AttenuationCorrectionMethod(objectIndex) = ...
            getTextField(info, 'AttenuationCorrectionMethod');

        ScatterCorrectionMethod(objectIndex) = ...
            getTextField(info, 'ScatterCorrectionMethod');

        RandomsCorrectionMethod(objectIndex) = ...
            getTextField(info, 'RandomsCorrectionMethod');

        CountsSource(objectIndex) = ...
            getTextField(info, 'CountsSource');

        SeriesType(objectIndex) = ...
            getTextField(info, 'SeriesType');

        Radiopharmaceutical(objectIndex) = ...
            getSequenceTextField( ...
                info, ...
                'RadiopharmaceuticalInformationSequence', ...
                'Radiopharmaceutical');

        RadionuclideHalfLife(objectIndex) = ...
            getSequenceNumericField( ...
                info, ...
                'RadiopharmaceuticalInformationSequence', ...
                'RadionuclideHalfLife');

        RadionuclideTotalDose(objectIndex) = ...
            getSequenceNumericField( ...
                info, ...
                'RadiopharmaceuticalInformationSequence', ...
                'RadionuclideTotalDose');

        RadiopharmaceuticalStartTime(objectIndex) = ...
            getSequenceTextField( ...
                info, ...
                'RadiopharmaceuticalInformationSequence', ...
                'RadiopharmaceuticalStartTime');

    catch ME
        ReadSuccessful(objectIndex) = false;
        ReadError(objectIndex) = string(ME.message);
    end

    if mod(objectIndex, progressStep) == 0 || ...
            objectIndex == numberOfObjects

        fprintf('Processed %d of %d DICOM objects...\n', ...
            objectIndex, numberOfObjects);
    end
end

%% ============================================================
% 6. Create instance-level metadata table
% =============================================================

instanceTable = table( ...
    FullPath, ...
    StudyInstanceUID, ...
    SeriesInstanceUID, ...
    SOPInstanceUID, ...
    SOPClassUID, ...
    Modality, ...
    PatientID, ...
    StudyDate, ...
    SeriesDate, ...
    AcquisitionDate, ...
    ContentDate, ...
    StudyTime, ...
    SeriesTime, ...
    AcquisitionTime, ...
    ContentTime, ...
    Manufacturer, ...
    ManufacturerModelName, ...
    SoftwareVersions, ...
    StationName, ...
    InstitutionName, ...
    SeriesDescription, ...
    ProtocolName, ...
    ImageType, ...
    SeriesNumber, ...
    InstanceNumber, ...
    Rows, ...
    Columns, ...
    PixelSpacingRow, ...
    PixelSpacingColumn, ...
    SliceThickness, ...
    SpacingBetweenSlices, ...
    Orientation1, ...
    Orientation2, ...
    Orientation3, ...
    Orientation4, ...
    Orientation5, ...
    Orientation6, ...
    PositionX, ...
    PositionY, ...
    PositionZ, ...
    RescaleSlope, ...
    RescaleIntercept, ...
    KVP, ...
    XRayTubeCurrent, ...
    ExposureTime, ...
    Exposure, ...
    SpiralPitchFactor, ...
    GantryDetectorTilt, ...
    ReconstructionDiameter, ...
    ConvolutionKernel, ...
    Units, ...
    DecayCorrection, ...
    CorrectedImage, ...
    ReconstructionMethod, ...
    AttenuationCorrectionMethod, ...
    ScatterCorrectionMethod, ...
    RandomsCorrectionMethod, ...
    CountsSource, ...
    SeriesType, ...
    Radiopharmaceutical, ...
    RadionuclideHalfLife, ...
    RadionuclideTotalDose, ...
    RadiopharmaceuticalStartTime, ...
    ReadSuccessful, ...
    ReadError);

failedReadTable = instanceTable(~instanceTable.ReadSuccessful, :);

successfulTable = instanceTable(instanceTable.ReadSuccessful, :);

%% ============================================================
% 7. Group instances into series
% =============================================================

validSeriesRows = ...
    strlength(successfulTable.StudyInstanceUID) > 0 & ...
    strlength(successfulTable.SeriesInstanceUID) > 0;

seriesSource = successfulTable(validSeriesRows, :);

[groupID, groupedStudyUID, groupedSeriesUID] = findgroups( ...
    seriesSource.StudyInstanceUID, ...
    seriesSource.SeriesInstanceUID);

numberOfSeries = max(groupID);

fprintf('\nUnique DICOM series identified: %d\n', ...
    numberOfSeries);

%% ============================================================
% 8. Preallocate series-level summary
% =============================================================

SeriesStudyUID = groupedStudyUID;
SeriesUID = groupedSeriesUID;

SeriesModality = strings(numberOfSeries, 1);
SeriesRole = strings(numberOfSeries, 1);

SeriesPatientID = strings(numberOfSeries, 1);

SeriesStudyDate = strings(numberOfSeries, 1);
SeriesDateValue = strings(numberOfSeries, 1);
SeriesAcquisitionDate = strings(numberOfSeries, 1);

SeriesNumberValue = nan(numberOfSeries, 1);

SeriesDescriptionValue = strings(numberOfSeries, 1);
ProtocolNameValue = strings(numberOfSeries, 1);
ImageTypeValue = strings(numberOfSeries, 1);

ManufacturerValue = strings(numberOfSeries, 1);
ModelValue = strings(numberOfSeries, 1);
SoftwareValue = strings(numberOfSeries, 1);
StationValue = strings(numberOfSeries, 1);
InstitutionValue = strings(numberOfSeries, 1);
SOPClassValue = strings(numberOfSeries, 1);

InstanceCount = zeros(numberOfSeries, 1);

RowsValue = nan(numberOfSeries, 1);
ColumnsValue = nan(numberOfSeries, 1);
PixelSpacingRowValue = nan(numberOfSeries, 1);
PixelSpacingColumnValue = nan(numberOfSeries, 1);
SliceThicknessValue = nan(numberOfSeries, 1);
SpacingBetweenSlicesValue = nan(numberOfSeries, 1);

OrientationText = strings(numberOfSeries, 1);
PositionZMinimum = nan(numberOfSeries, 1);
PositionZMaximum = nan(numberOfSeries, 1);

RescaleSlopeValue = nan(numberOfSeries, 1);
RescaleInterceptValue = nan(numberOfSeries, 1);

KVPValue = nan(numberOfSeries, 1);
TubeCurrentValue = nan(numberOfSeries, 1);
ExposureTimeValue = nan(numberOfSeries, 1);
ExposureValue = nan(numberOfSeries, 1);
PitchValue = nan(numberOfSeries, 1);
GantryTiltValue = nan(numberOfSeries, 1);
ReconstructionDiameterValue = nan(numberOfSeries, 1);
ConvolutionKernelValue = strings(numberOfSeries, 1);

UnitsValue = strings(numberOfSeries, 1);
DecayCorrectionValue = strings(numberOfSeries, 1);
CorrectedImageValue = strings(numberOfSeries, 1);
ReconstructionMethodValue = strings(numberOfSeries, 1);

AttenuationCorrectionValue = strings(numberOfSeries, 1);
ScatterCorrectionValue = strings(numberOfSeries, 1);
RandomsCorrectionValue = strings(numberOfSeries, 1);
CountsSourceValue = strings(numberOfSeries, 1);
SeriesTypeValue = strings(numberOfSeries, 1);

RadiopharmaceuticalValue = strings(numberOfSeries, 1);
RadionuclideHalfLifeValue = nan(numberOfSeries, 1);
RadionuclideTotalDoseValue = nan(numberOfSeries, 1);
RadiopharmaceuticalStartTimeValue = strings(numberOfSeries, 1);

ModalityConsistent = false(numberOfSeries, 1);
ScannerIdentityConsistent = false(numberOfSeries, 1);
MatrixConsistent = false(numberOfSeries, 1);
PixelSpacingConsistent = false(numberOfSeries, 1);
SliceThicknessConsistent = false(numberOfSeries, 1);
OrientationConsistent = false(numberOfSeries, 1);
RescaleConsistent = false(numberOfSeries, 1);
OverallWithinSeriesConsistency = false(numberOfSeries, 1);

CriticalIssues = strings(numberOfSeries, 1);
MissingCriticalMetadata = strings(numberOfSeries, 1);

%% ============================================================
% 9. Create one summary row per DICOM series
% =============================================================

for seriesIndex = 1:numberOfSeries

    currentSeries = seriesSource(groupID == seriesIndex, :);

    InstanceCount(seriesIndex) = height(currentSeries);

    SeriesModality(seriesIndex) = ...
        firstNonMissingText(currentSeries.Modality);

    SeriesPatientID(seriesIndex) = ...
        firstNonMissingText(currentSeries.PatientID);

    SeriesStudyDate(seriesIndex) = ...
        firstNonMissingText(currentSeries.StudyDate);

    SeriesDateValue(seriesIndex) = ...
        firstNonMissingText(currentSeries.SeriesDate);

    SeriesAcquisitionDate(seriesIndex) = ...
        firstNonMissingText(currentSeries.AcquisitionDate);

    SeriesNumberValue(seriesIndex) = ...
        firstFiniteValue(currentSeries.SeriesNumber);

    SeriesDescriptionValue(seriesIndex) = ...
        firstNonMissingText(currentSeries.SeriesDescription);

    ProtocolNameValue(seriesIndex) = ...
        firstNonMissingText(currentSeries.ProtocolName);

    ImageTypeValue(seriesIndex) = ...
        firstNonMissingText(currentSeries.ImageType);

    ManufacturerValue(seriesIndex) = ...
        firstNonMissingText(currentSeries.Manufacturer);

    ModelValue(seriesIndex) = ...
        firstNonMissingText(currentSeries.ManufacturerModelName);

    SoftwareValue(seriesIndex) = ...
        firstNonMissingText(currentSeries.SoftwareVersions);

    StationValue(seriesIndex) = ...
        firstNonMissingText(currentSeries.StationName);

    InstitutionValue(seriesIndex) = ...
        firstNonMissingText(currentSeries.InstitutionName);

    SOPClassValue(seriesIndex) = ...
        firstNonMissingText(currentSeries.SOPClassUID);

    RowsValue(seriesIndex) = ...
        firstFiniteValue(currentSeries.Rows);

    ColumnsValue(seriesIndex) = ...
        firstFiniteValue(currentSeries.Columns);

    PixelSpacingRowValue(seriesIndex) = ...
        firstFiniteValue(currentSeries.PixelSpacingRow);

    PixelSpacingColumnValue(seriesIndex) = ...
        firstFiniteValue(currentSeries.PixelSpacingColumn);

    SliceThicknessValue(seriesIndex) = ...
        firstFiniteValue(currentSeries.SliceThickness);

    SpacingBetweenSlicesValue(seriesIndex) = ...
        firstFiniteValue(currentSeries.SpacingBetweenSlices);

    orientationMatrix = [ ...
        currentSeries.Orientation1, ...
        currentSeries.Orientation2, ...
        currentSeries.Orientation3, ...
        currentSeries.Orientation4, ...
        currentSeries.Orientation5, ...
        currentSeries.Orientation6];

    OrientationText(seriesIndex) = ...
        firstVectorAsText(orientationMatrix);

    validZ = currentSeries.PositionZ( ...
        isfinite(currentSeries.PositionZ));

    if ~isempty(validZ)
        PositionZMinimum(seriesIndex) = min(validZ);
        PositionZMaximum(seriesIndex) = max(validZ);
    end

    RescaleSlopeValue(seriesIndex) = ...
        firstFiniteValue(currentSeries.RescaleSlope);

    RescaleInterceptValue(seriesIndex) = ...
        firstFiniteValue(currentSeries.RescaleIntercept);

    KVPValue(seriesIndex) = ...
        firstFiniteValue(currentSeries.KVP);

    TubeCurrentValue(seriesIndex) = ...
        firstFiniteValue(currentSeries.XRayTubeCurrent);

    ExposureTimeValue(seriesIndex) = ...
        firstFiniteValue(currentSeries.ExposureTime);

    ExposureValue(seriesIndex) = ...
        firstFiniteValue(currentSeries.Exposure);

    PitchValue(seriesIndex) = ...
        firstFiniteValue(currentSeries.SpiralPitchFactor);

    GantryTiltValue(seriesIndex) = ...
        firstFiniteValue(currentSeries.GantryDetectorTilt);

    ReconstructionDiameterValue(seriesIndex) = ...
        firstFiniteValue(currentSeries.ReconstructionDiameter);

    ConvolutionKernelValue(seriesIndex) = ...
        firstNonMissingText(currentSeries.ConvolutionKernel);

    UnitsValue(seriesIndex) = ...
        firstNonMissingText(currentSeries.Units);

    DecayCorrectionValue(seriesIndex) = ...
        firstNonMissingText(currentSeries.DecayCorrection);

    CorrectedImageValue(seriesIndex) = ...
        firstNonMissingText(currentSeries.CorrectedImage);

    ReconstructionMethodValue(seriesIndex) = ...
        firstNonMissingText(currentSeries.ReconstructionMethod);

    AttenuationCorrectionValue(seriesIndex) = ...
        firstNonMissingText( ...
            currentSeries.AttenuationCorrectionMethod);

    ScatterCorrectionValue(seriesIndex) = ...
        firstNonMissingText( ...
            currentSeries.ScatterCorrectionMethod);

    RandomsCorrectionValue(seriesIndex) = ...
        firstNonMissingText( ...
            currentSeries.RandomsCorrectionMethod);

    CountsSourceValue(seriesIndex) = ...
        firstNonMissingText(currentSeries.CountsSource);

    SeriesTypeValue(seriesIndex) = ...
        firstNonMissingText(currentSeries.SeriesType);

    RadiopharmaceuticalValue(seriesIndex) = ...
        firstNonMissingText(currentSeries.Radiopharmaceutical);

    RadionuclideHalfLifeValue(seriesIndex) = ...
        firstFiniteValue(currentSeries.RadionuclideHalfLife);

    RadionuclideTotalDoseValue(seriesIndex) = ...
        firstFiniteValue(currentSeries.RadionuclideTotalDose);

    RadiopharmaceuticalStartTimeValue(seriesIndex) = ...
        firstNonMissingText( ...
            currentSeries.RadiopharmaceuticalStartTime);

    SeriesRole(seriesIndex) = classifySeriesRole( ...
        SeriesModality(seriesIndex), ...
        SeriesDescriptionValue(seriesIndex), ...
        ProtocolNameValue(seriesIndex), ...
        ImageTypeValue(seriesIndex), ...
        InstanceCount(seriesIndex));

    % --------------------------------------------------------
    % Within-series consistency checks
    % --------------------------------------------------------

    ModalityConsistent(seriesIndex) = ...
        countUniqueText(currentSeries.Modality) <= 1;

    scannerManufacturerConsistent = ...
        countUniqueText(currentSeries.Manufacturer) <= 1;

    scannerModelConsistent = ...
        countUniqueText( ...
            currentSeries.ManufacturerModelName) <= 1;

    ScannerIdentityConsistent(seriesIndex) = ...
        scannerManufacturerConsistent && ...
        scannerModelConsistent;

    rowsConsistent = ...
        countUniqueNumeric(currentSeries.Rows, 6) <= 1;

    columnsConsistent = ...
        countUniqueNumeric(currentSeries.Columns, 6) <= 1;

    MatrixConsistent(seriesIndex) = ...
        rowsConsistent && columnsConsistent;

    rowSpacingConsistent = ...
        countUniqueNumeric( ...
            currentSeries.PixelSpacingRow, 6) <= 1;

    columnSpacingConsistent = ...
        countUniqueNumeric( ...
            currentSeries.PixelSpacingColumn, 6) <= 1;

    PixelSpacingConsistent(seriesIndex) = ...
        rowSpacingConsistent && ...
        columnSpacingConsistent;

    SliceThicknessConsistent(seriesIndex) = ...
        countUniqueNumeric( ...
            currentSeries.SliceThickness, 6) <= 1;

    OrientationConsistent(seriesIndex) = ...
        countUniqueRowsNumeric(orientationMatrix, 6) <= 1;

    % CT normally uses one consistent slope/intercept throughout a series.
% PET may legitimately use a different positive RescaleSlope for every
% slice to convert stored integer pixels into BQML activity values.

if SeriesRole(seriesIndex) == "PET"

    validPETSlopes = ...
        isfinite(currentSeries.RescaleSlope) & ...
        currentSeries.RescaleSlope > 0;

    validPETIntercepts = ...
        isfinite(currentSeries.RescaleIntercept);

    interceptConstant = ...
        countUniqueNumeric( ...
            currentSeries.RescaleIntercept, 8) <= 1;

    unitsAreBQML = all( ...
        strcmpi( ...
            strtrim(currentSeries.Units), ...
            "BQML"));

    RescaleConsistent(seriesIndex) = ...
        all(validPETSlopes) && ...
        all(validPETIntercepts) && ...
        interceptConstant && ...
        unitsAreBQML;

else

    slopeConsistent = ...
        countUniqueNumeric( ...
            currentSeries.RescaleSlope, 8) <= 1;

    interceptConsistent = ...
        countUniqueNumeric( ...
            currentSeries.RescaleIntercept, 8) <= 1;

    RescaleConsistent(seriesIndex) = ...
        slopeConsistent && interceptConsistent;
end
    OverallWithinSeriesConsistency(seriesIndex) = ...
        ModalityConsistent(seriesIndex) && ...
        ScannerIdentityConsistent(seriesIndex) && ...
        MatrixConsistent(seriesIndex) && ...
        PixelSpacingConsistent(seriesIndex) && ...
        SliceThicknessConsistent(seriesIndex) && ...
        OrientationConsistent(seriesIndex) && ...
        RescaleConsistent(seriesIndex);

    % --------------------------------------------------------
    % Record critical consistency issues
    % --------------------------------------------------------

    issueList = strings(0, 1);

    if ~ModalityConsistent(seriesIndex)
        issueList(end+1) = "Mixed modality within series"; %#ok<AGROW>
    end

    if ~ScannerIdentityConsistent(seriesIndex)
        issueList(end+1) = ...
            "Scanner identity changes within series"; %#ok<AGROW>
    end

    if ~MatrixConsistent(seriesIndex)
        issueList(end+1) = ...
            "Rows or columns vary within series"; %#ok<AGROW>
    end

    if ~PixelSpacingConsistent(seriesIndex)
        issueList(end+1) = ...
            "Pixel spacing varies within series"; %#ok<AGROW>
    end

    if ~SliceThicknessConsistent(seriesIndex)
        issueList(end+1) = ...
            "Slice thickness varies within series"; %#ok<AGROW>
    end

    if ~OrientationConsistent(seriesIndex)
        issueList(end+1) = ...
            "Image orientation varies within series"; %#ok<AGROW>
    end

    if ~RescaleConsistent(seriesIndex)
        issueList(end+1) = ...
            "Rescale slope/intercept vary within series"; %#ok<AGROW>
    end

    CriticalIssues(seriesIndex) = joinTextList(issueList);

    % --------------------------------------------------------
    % Check metadata required for scientific interpretation
    % --------------------------------------------------------

    missingList = strings(0, 1);

    if strlength(ManufacturerValue(seriesIndex)) == 0
        missingList(end+1) = "Manufacturer"; %#ok<AGROW>
    end

    if strlength(ModelValue(seriesIndex)) == 0
        missingList(end+1) = "ManufacturerModelName"; %#ok<AGROW>
    end

    if strlength(SeriesDescriptionValue(seriesIndex)) == 0
        missingList(end+1) = "SeriesDescription"; %#ok<AGROW>
    end

    if strlength(SeriesStudyDate(seriesIndex)) == 0
        missingList(end+1) = "StudyDate"; %#ok<AGROW>
    end

    if ~isfinite(RowsValue(seriesIndex)) || ...
            ~isfinite(ColumnsValue(seriesIndex))

        missingList(end+1) = "Rows/Columns"; %#ok<AGROW>
    end

    if ~isfinite(PixelSpacingRowValue(seriesIndex)) || ...
            ~isfinite(PixelSpacingColumnValue(seriesIndex))

        missingList(end+1) = "PixelSpacing"; %#ok<AGROW>
    end

    if strlength(OrientationText(seriesIndex)) == 0
        missingList(end+1) = ...
            "ImageOrientationPatient"; %#ok<AGROW>
    end

    if SeriesRole(seriesIndex) == "Diagnostic CT"

        if ~isfinite(KVPValue(seriesIndex))
            missingList(end+1) = "KVP"; %#ok<AGROW>
        end

        if ~isfinite(SliceThicknessValue(seriesIndex))
            missingList(end+1) = "SliceThickness"; %#ok<AGROW>
        end

        if strlength(ConvolutionKernelValue(seriesIndex)) == 0
            missingList(end+1) = "ConvolutionKernel"; %#ok<AGROW>
        end

    elseif SeriesRole(seriesIndex) == "PET"

        if strlength(UnitsValue(seriesIndex)) == 0
            missingList(end+1) = "PET Units"; %#ok<AGROW>
        end

        if strlength(DecayCorrectionValue(seriesIndex)) == 0
            missingList(end+1) = "DecayCorrection"; %#ok<AGROW>
        end

        if strlength(CorrectedImageValue(seriesIndex)) == 0
            missingList(end+1) = "CorrectedImage"; %#ok<AGROW>
        end

        if strlength(ReconstructionMethodValue(seriesIndex)) == 0
            missingList(end+1) = ...
                "ReconstructionMethod"; %#ok<AGROW>
        end

        if ~isfinite(SliceThicknessValue(seriesIndex))
            missingList(end+1) = "SliceThickness"; %#ok<AGROW>
        end
    end

    MissingCriticalMetadata(seriesIndex) = ...
        joinTextList(missingList);
end

%% ============================================================
% 10. Build final series summary table
% =============================================================

seriesSummary = table( ...
    SeriesStudyUID, ...
    SeriesUID, ...
    SeriesModality, ...
    SeriesRole, ...
    SeriesPatientID, ...
    SeriesStudyDate, ...
    SeriesDateValue, ...
    SeriesAcquisitionDate, ...
    SeriesNumberValue, ...
    SeriesDescriptionValue, ...
    ProtocolNameValue, ...
    ImageTypeValue, ...
    ManufacturerValue, ...
    ModelValue, ...
    SoftwareValue, ...
    StationValue, ...
    InstitutionValue, ...
    SOPClassValue, ...
    InstanceCount, ...
    RowsValue, ...
    ColumnsValue, ...
    PixelSpacingRowValue, ...
    PixelSpacingColumnValue, ...
    SliceThicknessValue, ...
    SpacingBetweenSlicesValue, ...
    OrientationText, ...
    PositionZMinimum, ...
    PositionZMaximum, ...
    RescaleSlopeValue, ...
    RescaleInterceptValue, ...
    KVPValue, ...
    TubeCurrentValue, ...
    ExposureTimeValue, ...
    ExposureValue, ...
    PitchValue, ...
    GantryTiltValue, ...
    ReconstructionDiameterValue, ...
    ConvolutionKernelValue, ...
    UnitsValue, ...
    DecayCorrectionValue, ...
    CorrectedImageValue, ...
    ReconstructionMethodValue, ...
    AttenuationCorrectionValue, ...
    ScatterCorrectionValue, ...
    RandomsCorrectionValue, ...
    CountsSourceValue, ...
    SeriesTypeValue, ...
    RadiopharmaceuticalValue, ...
    RadionuclideHalfLifeValue, ...
    RadionuclideTotalDoseValue, ...
    RadiopharmaceuticalStartTimeValue, ...
    ModalityConsistent, ...
    ScannerIdentityConsistent, ...
    MatrixConsistent, ...
    PixelSpacingConsistent, ...
    SliceThicknessConsistent, ...
    OrientationConsistent, ...
    RescaleConsistent, ...
    OverallWithinSeriesConsistency, ...
    CriticalIssues, ...
    MissingCriticalMetadata, ...
    'VariableNames', { ...
        'StudyInstanceUID', ...
        'SeriesInstanceUID', ...
        'Modality', ...
        'SeriesRole', ...
        'PatientID', ...
        'StudyDate', ...
        'SeriesDate', ...
        'AcquisitionDate', ...
        'SeriesNumber', ...
        'SeriesDescription', ...
        'ProtocolName', ...
        'ImageType', ...
        'Manufacturer', ...
        'ManufacturerModelName', ...
        'SoftwareVersions', ...
        'StationName', ...
        'InstitutionName', ...
        'SOPClassUID', ...
        'InstanceCount', ...
        'Rows', ...
        'Columns', ...
        'PixelSpacingRow_mm', ...
        'PixelSpacingColumn_mm', ...
        'SliceThickness_mm', ...
        'SpacingBetweenSlices_mm', ...
        'ImageOrientationPatient', ...
        'PositionZ_Min_mm', ...
        'PositionZ_Max_mm', ...
        'RescaleSlope', ...
        'RescaleIntercept', ...
        'KVP', ...
        'XRayTubeCurrent_mA', ...
        'ExposureTime_ms', ...
        'Exposure_mAs', ...
        'SpiralPitchFactor', ...
        'GantryDetectorTilt_deg', ...
        'ReconstructionDiameter_mm', ...
        'ConvolutionKernel', ...
        'PETUnits', ...
        'DecayCorrection', ...
        'CorrectedImage', ...
        'ReconstructionMethod', ...
        'AttenuationCorrectionMethod', ...
        'ScatterCorrectionMethod', ...
        'RandomsCorrectionMethod', ...
        'CountsSource', ...
        'SeriesType', ...
        'Radiopharmaceutical', ...
        'RadionuclideHalfLife_s', ...
        'RadionuclideTotalDose_Bq', ...
        'RadiopharmaceuticalStartTime', ...
        'ModalityConsistent', ...
        'ScannerIdentityConsistent', ...
        'MatrixConsistent', ...
        'PixelSpacingConsistent', ...
        'SliceThicknessConsistent', ...
        'OrientationConsistent', ...
        'RescaleConsistent', ...
        'OverallWithinSeriesConsistency', ...
        'CriticalIssues', ...
        'MissingCriticalMetadata'});

%% ============================================================
% 11. Create specialized output tables
% =============================================================

diagnosticCTTable = seriesSummary( ...
    seriesSummary.SeriesRole == "Diagnostic CT", :);

scoutCTTable = seriesSummary( ...
    seriesSummary.SeriesRole == "CT Scout", :);

petTable = seriesSummary( ...
    seriesSummary.SeriesRole == "PET", :);

otherSeriesTable = seriesSummary( ...
    ~ismember( ...
        seriesSummary.SeriesRole, ...
        ["Diagnostic CT", "CT Scout", "PET"]), :);

consistencyIssueTable = seriesSummary( ...
    ~seriesSummary.OverallWithinSeriesConsistency, :);

metadataMissingTable = seriesSummary( ...
    strlength(seriesSummary.MissingCriticalMetadata) > 0, :);

%% ============================================================
% 12. Create scanner/protocol value-frequency table
% =============================================================

frequencyFields = [ ...
    "Modality"
    "SeriesRole"
    "Manufacturer"
    "ManufacturerModelName"
    "SoftwareVersions"
    "StationName"
    "SeriesDescription"
    "ProtocolName"
    "ConvolutionKernel"
    "PETUnits"
    "DecayCorrection"
    "CorrectedImage"
    "ReconstructionMethod"
    "AttenuationCorrectionMethod"
    "ScatterCorrectionMethod"
    "RandomsCorrectionMethod"
    ];

frequencyTable = buildFrequencyTable( ...
    seriesSummary, ...
    frequencyFields);

%% ============================================================
% 13. Determine final phase status
% =============================================================

numberOfFailedReads = height(failedReadTable);
numberOfConsistencyIssues = height(consistencyIssueTable);
numberOfMetadataGapSeries = height(metadataMissingTable);

numberOfPETSeries = height(petTable);
numberOfDiagnosticCTSeries = height(diagnosticCTTable);
numberOfScoutCTSeries = height(scoutCTTable);
numberOfOtherSeries = height(otherSeriesTable);

expectedSeriesStructure = ...
    numberOfPETSeries == 20 && ...
    numberOfDiagnosticCTSeries == 20 && ...
    numberOfScoutCTSeries == 20 && ...
    numberOfOtherSeries == 0;

if numberOfFailedReads > 0 || ...
        numberOfConsistencyIssues > 0 || ...
        ~expectedSeriesStructure

    phaseStatus = "REVIEW REQUIRED";

elseif numberOfMetadataGapSeries > 0

    phaseStatus = ...
        "PASS WITH DOCUMENTED METADATA GAPS";

else

    phaseStatus = "PASS";
end

%% ============================================================
% 14. Export results
% =============================================================

writetable( ...
    instanceTable, ...
    fullfile(resultsRoot, ...
    '01_DICOM_Instance_Metadata.csv'));

writetable( ...
    seriesSummary, ...
    fullfile(resultsRoot, ...
    '02_DICOM_Series_Metadata_Summary.csv'));

writetable( ...
    consistencyIssueTable, ...
    fullfile(resultsRoot, ...
    '03_Within_Series_Consistency_Issues.csv'));

writetable( ...
    diagnosticCTTable, ...
    fullfile(resultsRoot, ...
    '04_Diagnostic_CT_Series.csv'));

writetable( ...
    scoutCTTable, ...
    fullfile(resultsRoot, ...
    '05_CT_Scout_Series.csv'));

writetable( ...
    petTable, ...
    fullfile(resultsRoot, ...
    '06_PET_Series.csv'));

writetable( ...
    metadataMissingTable, ...
    fullfile(resultsRoot, ...
    '07_Missing_Critical_Metadata.csv'));

writetable( ...
    frequencyTable, ...
    fullfile(resultsRoot, ...
    '08_Scanner_Protocol_Value_Frequencies.csv'));

writetable( ...
    failedReadTable, ...
    fullfile(resultsRoot, ...
    '09_Phase02_DICOM_Read_Errors.csv'));

writetable( ...
    otherSeriesTable, ...
    fullfile(resultsRoot, ...
    '10_Unclassified_Series.csv'));

save( ...
    fullfile(resultsRoot, ...
    'Phase02_DICOM_Metadata_Consistency_Workspace.mat'), ...
    'instanceTable', ...
    'seriesSummary', ...
    'diagnosticCTTable', ...
    'scoutCTTable', ...
    'petTable', ...
    'consistencyIssueTable', ...
    'metadataMissingTable', ...
    'frequencyTable', ...
    'phaseStatus', ...
    '-v7.3');

%% ============================================================
% 15. Write human-readable summary
% =============================================================

summaryPath = fullfile( ...
    resultsRoot, ...
    '11_Phase02_Audit_Summary.txt');

summaryFile = fopen(summaryPath, 'w');

if summaryFile == -1
    error('Could not create the Phase 2 summary file.');
end

summaryCleanup = onCleanup(@() fclose(summaryFile)); %#ok<NASGU>

fprintf(summaryFile, ...
    'RIDER PHASE 02 â€” DICOM METADATA CONSISTENCY AUDIT\n');

fprintf(summaryFile, ...
    '==================================================\n\n');

fprintf(summaryFile, ...
    'Audit date: %s\n\n', char(datetime('now')));

fprintf(summaryFile, ...
    'Readable DICOM objects reviewed: %d\n', ...
    numberOfObjects);

fprintf(summaryFile, ...
    'Unique DICOM series: %d\n', ...
    height(seriesSummary));

fprintf(summaryFile, ...
    'PET series: %d\n', ...
    numberOfPETSeries);

fprintf(summaryFile, ...
    'Diagnostic CT series: %d\n', ...
    numberOfDiagnosticCTSeries);

fprintf(summaryFile, ...
    'CT scout series: %d\n', ...
    numberOfScoutCTSeries);

fprintf(summaryFile, ...
    'Other or unclassified series: %d\n', ...
    numberOfOtherSeries);

fprintf(summaryFile, ...
    'DICOM read failures: %d\n', ...
    numberOfFailedReads);

fprintf(summaryFile, ...
    'Series with internal consistency issues: %d\n', ...
    numberOfConsistencyIssues);

fprintf(summaryFile, ...
    'Series with documented metadata gaps: %d\n', ...
    numberOfMetadataGapSeries);

fprintf(summaryFile, ...
    'Expected 20 PET + 20 diagnostic CT + 20 scout structure: %s\n\n', ...
    yesNo(expectedSeriesStructure));

fprintf(summaryFile, ...
    'FINAL PHASE STATUS: %s\n', ...
    phaseStatus);

%% ============================================================
% 16. Display final MATLAB result
% =============================================================

fprintf('\n============================================================\n');
fprintf(' PHASE 02 RESULT\n');
fprintf('============================================================\n');

fprintf('Readable DICOM objects reviewed      : %d\n', ...
    numberOfObjects);

fprintf('Unique DICOM series                  : %d\n', ...
    height(seriesSummary));

fprintf('PET series                           : %d\n', ...
    numberOfPETSeries);

fprintf('Diagnostic CT series                 : %d\n', ...
    numberOfDiagnosticCTSeries);

fprintf('CT scout series                      : %d\n', ...
    numberOfScoutCTSeries);

fprintf('Other/unclassified series            : %d\n', ...
    numberOfOtherSeries);

fprintf('DICOM read failures                  : %d\n', ...
    numberOfFailedReads);

fprintf('Within-series consistency issues     : %d\n', ...
    numberOfConsistencyIssues);

fprintf('Series with metadata gaps            : %d\n', ...
    numberOfMetadataGapSeries);

fprintf('Expected series structure present    : %s\n', ...
    yesNo(expectedSeriesStructure));

fprintf('\nFINAL PHASE STATUS: %s\n', phaseStatus);

fprintf('\nResults saved to:\n%s\n', resultsRoot);
fprintf('\nExecution log saved to:\n%s\n', logFile);

end


%% ============================================================
% Safely read a text field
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

try
    if ischar(rawValue)
        rawStrings = string(cellstr(rawValue));

    elseif isstring(rawValue)
        rawStrings = rawValue(:);

    elseif iscell(rawValue)
        rawStrings = strings(numel(rawValue), 1);

        for index = 1:numel(rawValue)
            rawStrings(index) = string(rawValue{index});
        end

    elseif isnumeric(rawValue) || islogical(rawValue)
        rawStrings = string(rawValue(:));

    else
        rawStrings = string(rawValue);
        rawStrings = rawStrings(:);
    end

    rawStrings = strtrim(rawStrings);
    rawStrings = rawStrings(strlength(rawStrings) > 0);

    if ~isempty(rawStrings)
        value = strjoin(rawStrings, "\");
    end

catch
    value = "";
end

end


%% ============================================================
% Safely read a numeric field
% =============================================================

function value = getNumericField(info, fieldName)

value = NaN;

if ~isfield(info, fieldName)
    return;
end

rawValue = info.(fieldName);

if isempty(rawValue)
    return;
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


%% ============================================================
% Safely read a numeric vector field
% =============================================================

function value = getVectorField(info, fieldName, expectedLength)

value = nan(1, expectedLength);

if ~isfield(info, fieldName)
    return;
end

rawValue = info.(fieldName);

if isempty(rawValue)
    return;
end

try
    if isnumeric(rawValue) || islogical(rawValue)
        vectorValue = double(rawValue(:));

    else
        textValue = strrep(string(rawValue), "\", " ");
        vectorValue = sscanf(char(textValue), '%f');
    end

    copyLength = min(numel(vectorValue), expectedLength);

    if copyLength > 0
        value(1:copyLength) = vectorValue(1:copyLength);
    end

catch
    value = nan(1, expectedLength);
end

end


%% ============================================================
% Get first item from a DICOM sequence
% =============================================================

function item = getFirstSequenceItem(info, sequenceName)

item = struct();

if ~isfield(info, sequenceName)
    return;
end

sequence = info.(sequenceName);

if isempty(sequence) || ~isstruct(sequence)
    return;
end

itemFields = fieldnames(sequence);

itemIndex = find( ...
    startsWith(string(itemFields), "Item_"), ...
    1, ...
    'first');

if isempty(itemIndex)
    return;
end

item = sequence.(itemFields{itemIndex});

end


%% ============================================================
% Safely read text from first sequence item
% =============================================================

function value = getSequenceTextField( ...
    info, sequenceName, fieldName)

value = "";

item = getFirstSequenceItem(info, sequenceName);

if isempty(fieldnames(item))
    return;
end

value = getTextField(item, fieldName);

end


%% ============================================================
% Safely read numeric value from first sequence item
% =============================================================

function value = getSequenceNumericField( ...
    info, sequenceName, fieldName)

value = NaN;

item = getFirstSequenceItem(info, sequenceName);

if isempty(fieldnames(item))
    return;
end

value = getNumericField(item, fieldName);

end


%% ============================================================
% Return first non-empty string
% =============================================================

function value = firstNonMissingText(inputValues)

values = strtrim(string(inputValues));
values = values(strlength(values) > 0);

if isempty(values)
    value = "";
else
    value = values(1);
end

end


%% ============================================================
% Return first finite numeric value
% =============================================================

function value = firstFiniteValue(inputValues)

values = double(inputValues);
values = values(isfinite(values));

if isempty(values)
    value = NaN;
else
    value = values(1);
end

end


%% ============================================================
% Count unique non-empty text values
% =============================================================

function count = countUniqueText(inputValues)

values = lower(strtrim(string(inputValues)));
values = values(strlength(values) > 0);

if isempty(values)
    count = 0;
else
    count = numel(unique(values));
end

end


%% ============================================================
% Count unique finite numeric values after rounding
% =============================================================

function count = countUniqueNumeric(inputValues, digits)

values = double(inputValues);
values = values(isfinite(values));

if isempty(values)
    count = 0;
    return;
end

scale = 10^digits;
values = round(values .* scale) ./ scale;

count = numel(unique(values));

end


%% ============================================================
% Count unique rows of a numeric matrix
% =============================================================

function count = countUniqueRowsNumeric(inputMatrix, digits)

validRows = all(isfinite(inputMatrix), 2);
matrix = inputMatrix(validRows, :);

if isempty(matrix)
    count = 0;
    return;
end

scale = 10^digits;
matrix = round(matrix .* scale) ./ scale;

count = size(unique(matrix, 'rows'), 1);

end


%% ============================================================
% Convert first complete vector row to text
% =============================================================

function value = firstVectorAsText(inputMatrix)

value = "";

validRows = all(isfinite(inputMatrix), 2);

if ~any(validRows)
    return;
end

vectorValue = inputMatrix(find(validRows, 1, 'first'), :);

textParts = compose('%.8f', vectorValue);

value = strjoin(textParts, "\");

end


%% ============================================================
% Classify PET, diagnostic CT and CT scout
% =============================================================

function role = classifySeriesRole( ...
    modality, description, protocolName, imageType, instanceCount)

modalityText = upper(strtrim(string(modality)));

combinedText = lower(strjoin( ...
    [ ...
        string(description), ...
        string(protocolName), ...
        string(imageType) ...
    ], ...
    " "));

if modalityText == "PT"
    role = "PET";

elseif modalityText == "CT"

    scoutWords = [ ...
        "scout", ...
        "localizer", ...
        "topogram", ...
        "surview", ...
        "pilot" ...
        ];

    containsScoutWord = any(contains( ...
        combinedText, ...
        scoutWords, ...
        'IgnoreCase', ...
        true));

    if containsScoutWord || instanceCount <= 2
        role = "CT Scout";
    else
        role = "Diagnostic CT";
    end

else
    role = "Other";
end

end


%% ============================================================
% Join issue or missing-field list
% =============================================================

function value = joinTextList(inputList)

inputList = string(inputList);
inputList = inputList(strlength(inputList) > 0);

if isempty(inputList)
    value = "";
else
    value = strjoin(inputList, "; ");
end

end


%% ============================================================
% Build frequency table for selected series-level fields
% =============================================================

function outputTable = buildFrequencyTable( ...
    inputTable, fieldNames)

Field = strings(0, 1);
Value = strings(0, 1);
SeriesCount = zeros(0, 1);

for fieldIndex = 1:numel(fieldNames)

    currentField = fieldNames(fieldIndex);

    if ~ismember( ...
            currentField, ...
            string(inputTable.Properties.VariableNames))
        continue;
    end

    values = string(inputTable.(currentField));
    values = strtrim(values);

    values(strlength(values) == 0) = "<MISSING>";

    [uniqueValues, ~, groupIndex] = unique(values);

    counts = accumarray(groupIndex, 1);

    numberOfValues = numel(uniqueValues);

    Field = [ ...
        Field; ...
        repmat(currentField, numberOfValues, 1)]; %#ok<AGROW>

    Value = [ ...
        Value; ...
        uniqueValues]; %#ok<AGROW>

    SeriesCount = [ ...
        SeriesCount; ...
        counts]; %#ok<AGROW>
end

outputTable = table(Field, Value, SeriesCount);

end


%% ============================================================
% Yes/no helper
% =============================================================

function value = yesNo(condition)

if condition
    value = 'YES';
else
    value = 'NO';
end

end
