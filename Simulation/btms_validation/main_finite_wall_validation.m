function result = main_finite_wall_validation(cfg)
%MAIN_FINITE_WALL_VALIDATION Run and export isolated finite-screen checks.
% Input optional cfg from finite_wall_config. Output result with outputDir,
% numerical checks, four edge responses, boundary scans and export checks.
% No production code/WAV/dataset is modified. Existing regressions also run.
root=fileparts(mfilename('fullpath'));
oldPath=path; cleanup=onCleanup(@()path(oldPath));
addpath(root,fullfile(root,'tests'),fullfile(fileparts(root),'tests'));
if nargin<1, cfg=finite_wall_config(); end
runID=char(datetime('now','TimeZone','Asia/Tokyo','Format','yyyyMMdd_HHmmss_SSS'));
outDir=fullfile(cfg.outputDir,['FINITE_WALL_' runID]);
assert(~isfolder(outDir),'btms:outputExists','Refusing to overwrite prior results.');
mkdir(outDir);
fprintf('Finite screen (first order): %s\n',outDir);
result=run_finite_wall_tests(cfg);
result.runID=runID; result.outputDir=outDir;
result.matlabVersion=version; result.platform=computer;
fprintf('Finite-wall checks: PASS=%d FAIL=%d INFO=%d NOT_EVALUATED=%d\n', ...
    nnz(result.checks.Status=="PASS"),nnz(result.checks.Status=="FAIL"),nnz(result.checks.Status=="INFO"),nnz(result.checks.Status=="NOT_EVALUATED"));
% Run the old suite without editing its configuration, thresholds or source.
fprintf('Running existing single-edge regressions...\n');
baseline=run_btms_tests(btms_config());
result.regressionChecks=baseline.checks;
tables={result.checks,result.boundaryScan,result.boundaryMetrics,result.edgeDiagnostics,result.cornerScan,result.regressionChecks};
names=["checks.csv" "boundary_scan.csv" "boundary_metrics.csv" "edge_responses.csv" "corner_diagnostics.csv" "regression_checks.csv"];
for j=1:numel(names)
    writetable(tables{j},fullfile(outDir,names(j)),'Encoding','UTF-8');
end
save(fullfile(outDir,'results.mat'),'result','-v7.3');
btms.saveFiniteWallFigures(result,outDir);
exportChecks=table();
for j=1:numel(names)
    tab=readtable(fullfile(outDir,names(j)),'VariableNamingRule','preserve');
    exportChecks=[exportChecks; researchtest.check('export',names(j)+" row readback",height(tab),height(tables{j}),0,'rows','Saved CSV reopened in MATLAB.')]; %#ok<AGROW>
end
for name=["geometry.png" "boundary_continuity.png" "edge_responses.png" "impulse_components.png"]
    info=imfinfo(fullfile(outDir,name));
    exportChecks=[exportChecks; researchtest.check('export',name+" readable",double(info.Width>0&&info.Height>0),1,0,'boolean','PNG reopened after saving.')]; %#ok<AGROW>
end
loaded=load(fullfile(outDir,'results.mat'),'result');
exportChecks=[exportChecks; researchtest.check('export','MAT numerical readback',max(abs(loaded.result.example.H-result.example.H)),0,0,'1/m','Complex response and configuration retained.')];
result.exportChecks=exportChecks;
writetable(exportChecks,fullfile(outDir,'export_checks.csv'),'Encoding','UTF-8');
save(fullfile(outDir,'results.mat'),'result','-v7.3');
fprintf('Existing regressions: PASS=%d FAIL=%d\n',nnz(result.regressionChecks.Status=="PASS"),nnz(result.regressionChecks.Status=="FAIL"));
fprintf('Export checks: PASS=%d FAIL=%d\n',nnz(exportChecks.Status=="PASS"),nnz(exportChecks.Status=="FAIL"));
if any(result.checks.Status=="FAIL") || any(result.regressionChecks.Status=="FAIL") || any(exportChecks.Status=="FAIL")
    warning('btms:finiteWallValidationFailed','FAIL rows retained in CSV. This run must not be treated as validated.');
end
end
