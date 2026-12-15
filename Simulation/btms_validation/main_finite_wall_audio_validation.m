function result=main_finite_wall_audio_validation(cfg)
%MAIN_FINITE_WALL_AUDIO_VALIDATION Actual siren through stationary BTMS wall.
% Input optional finite_wall_audio_config; output result, CSV, WAV, MAT, PNG.
% No production propagation or previous BTMS kernels/tests are changed.
root=fileparts(mfilename('fullpath')); old=path; cleanup=onCleanup(@()path(old));
addpath(root,fileparts(root),fullfile(root,'tests'),fullfile(fileparts(root),'tests'));
if nargin<1,cfg=finite_wall_audio_config();end
id="BTMS_WAV_"+string(datetime('now','TimeZone','Asia/Tokyo','Format','yyyyMMdd_HHmmss_SSS'));
out=fullfile(cfg.outputDir,id); assert(~isfolder(out)); mkdir(out);
fprintf('Stationary BTMS real WAV: %s\n',out);
result=run_finite_wall_audio_tests(cfg,out,id);
result.runID=id; result.outputDir=out; result.matlabVersion=version; result.environment=ver;
result.regressionChecks=table();
if cfg.runExistingRegressions
    fprintf('Running unchanged finite-wall and single-edge regression suites...\n');
    a=run_finite_wall_tests(finite_wall_config()); b=run_btms_tests(btms_config());
    result.regressionChecks=[a.checks;b.checks];
end
tables=["checks" "wavChecks" "cases" "boundaryMetrics" "wavManifest" "numericalDiagnostics"];
for name=tables,writetable(result.(name),fullfile(out,name+".csv"),'Encoding','UTF-8');end
if ~isempty(result.regressionChecks),writetable(result.regressionChecks,fullfile(out,'regression_checks.csv'),'Encoding','UTF-8');end
btms.saveFiniteWallAudioFigures(result,out);
result.exportChecks=table();
for name=tables
    tab=readtable(fullfile(out,name+".csv"),'VariableNamingRule','preserve');
    result.exportChecks=[result.exportChecks;researchtest.check('export',name+" row count",height(tab),height(result.(name)),0,'rows','CSV reopened.')];
end
for name=["geometry.png" "waveforms.png" "spectrograms.png" "boundary_continuity.png" "edge_waveforms.png"]
    meta=imfinfo(fullfile(out,name));
    result.exportChecks=[result.exportChecks;researchtest.check('export',name,double(meta.Width>0&&meta.Height>0),1,0,'boolean','PNG reopened.')];
end
save(fullfile(out,'results.mat'),'result','-v7.3');
back=load(fullfile(out,'results.mat'),'result');
result.exportChecks=[result.exportChecks;researchtest.check('export','MAT waveform readback', ...
    norm(back.result.examples(1).audio.signals.finalPa-result.examples(1).audio.signals.finalPa),0,0,'Pa','Pressure, IR and geometry retained.')];
writetable(result.exportChecks,fullfile(out,'export_checks.csv'),'Encoding','UTF-8');
save(fullfile(out,'results.mat'),'result','-v7.3');
for name=["checks" "wavChecks" "regressionChecks" "exportChecks"]
    t=result.(name); if isempty(t),continue;end
    fprintf('%s PASS=%d FAIL=%d INFO=%d NOT_EVALUATED=%d\n',name,nnz(t.Status=="PASS"),nnz(t.Status=="FAIL"),nnz(t.Status=="INFO"),nnz(t.Status=="NOT_EVALUATED"));
    disp(t(t.Status=="FAIL",:));
end
end
