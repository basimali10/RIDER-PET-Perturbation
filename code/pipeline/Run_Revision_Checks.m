function Run_Revision_Checks(rawRoot,dicomRoot)
% Run_Revision_Checks
%
% Runs the revision checks Step21-Step26 in order and records the whole
% console output in results/output/Revision_Run_Log_<timestamp>.txt.
% A failure in one step is reported and the remaining steps still run.
%
% Usage (from any folder):
%   Run_Revision_Checks                       % raw data in I:\1.Rider Project\1.Raw data, no DICOM comparison
%   Run_Revision_Checks(rawRoot)              % other raw-data folder
%   Run_Revision_Checks(rawRoot,dicomRoot)    % also compare NIfTI with original DICOM (Step24)

if nargin<1, rawRoot = ''; end
if nargin<2, dicomRoot = ''; end

here = fileparts(mfilename('fullpath'));
addpath(here);
logDir = fullfile(here,'..','..','results','output');
if ~isfolder(logDir), mkdir(logDir); end
logFile = fullfile(logDir,sprintf('Revision_Run_Log_%s.txt',datestr(now,'yyyymmdd_HHMMSS')));
diary(logFile); diary on;
cleanup = onCleanup(@() diary('off'));

steps = { ...
    'Step21_Achieved_ROI_Summary',               @() Step21_Achieved_ROI_Summary(); ...
    'Step22_Boundary_Voxel_Fraction',            @() Step22_Boundary_Voxel_Fraction(); ...
    'Step23_Denoising_Unfiltered_Comparator',    @() Step23_Denoising_Unfiltered_Comparator(); ...
    'Step24_Sphere36_Profile_And_Scaling_Check', @() Step24_Sphere36_Profile_And_Scaling_Check(rawRoot,dicomRoot); ...
    'Step25_Registration_Sphere_Displacement',   @() Step25_Registration_Sphere_Displacement(); ...
    'Step26_RC95_Exceedance',                    @() Step26_RC95_Exceedance()};

status = strings(size(steps,1),1);
for i = 1:size(steps,1)
    fprintf('\n==================== %s ====================\n',steps{i,1});
    t = tic;
    try
        steps{i,2}();
        status(i) = sprintf('OK      %6.1f s',toc(t));
    catch ME
        status(i) = "ERROR   " + string(ME.message);
        fprintf(2,'ERROR in %s:\n%s\n',steps{i,1},getReport(ME,'basic'));
    end
end

fprintf('\n==================== SUMMARY ====================\n');
for i = 1:size(steps,1)
    fprintf('%-44s %s\n',steps{i,1},status(i));
end
fprintf('\nLog saved to:\n  %s\n',logFile);
end
