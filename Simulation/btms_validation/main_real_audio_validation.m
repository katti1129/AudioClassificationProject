function result = main_real_audio_validation(o)
%MAIN_REAL_AUDIO_VALIDATION Execute stages A/B with the full real siren WAV.
% Input optional real_audio_config; output RESULT with CSV checks and signals.
% Reuses the unmodified production loader, full pipeline and WAV exporter.
root=fileparts(mfilename('fullpath'));
oldPath=path; cleanup=onCleanup(@()path(oldPath));
addpath(root,fileparts(root),fullfile(root,'tests'),fullfile(fileparts(root),'tests'));
if nargin<1, o=real_audio_config(); end
id="REAL_AUDIO_"+string(datetime('now','TimeZone','Asia/Tokyo','Format','yyyyMMdd_HHmmss_SSS'));
out=fullfile(o.outputDir,id);
assert(~isfolder(out),'btms:outputExists','Refusing to overwrite prior results.');
mkdir(out);
fprintf('Real WAV stationary free-field validation: %s\n',out);
result=run_real_audio_tests(o,out,id);
result.outputDir=out; result.runID=id;
result.matlabVersion=version; result.toolboxVersions=ver;
writetable(result.checks,fullfile(out,'checks.csv'),'Encoding','UTF-8');
writetable(result.metrics,fullfile(out,'case_metrics.csv'),'Encoding','UTF-8');
writetable(struct2table(result.inputMetadata),fullfile(out,'input_metadata.csv'),'Encoding','UTF-8');
writetable(result.wavManifest,fullfile(out,'wav_manifest.csv'),'Encoding','UTF-8');
btms.saveRealAudioFigures(result,out);
exports=table();
for name=["checks.csv" "case_metrics.csv" "input_metadata.csv" "wav_manifest.csv"]
    a=readtable(fullfile(out,name),'VariableNamingRule','preserve');
    exports=[exports;researchtest.check('export',name+" readable",double(height(a)>0),1,0,'boolean','Saved CSV reopened.')]; %#ok<AGROW>
end
for name=["waveforms.png" "spectrograms.png" "error_metrics.png"]
    a=imfinfo(fullfile(out,name));
    exports=[exports;researchtest.check('export',name+" readable",double(a.Width>0&&a.Height>0),1,0,'boolean','Saved PNG reopened.')]; %#ok<AGROW>
end
result.exportChecks=exports;
save(fullfile(out,'results.mat'),'result','-v7.3');
back=load(fullfile(out,'results.mat'),'result');
exports=[exports;researchtest.check('export','MAT waveform readback', ...
    norm(back.result.cases(1).finalPa-result.cases(1).finalPa),0,0,'Pa','Physical signals and options saved.')];
result.exportChecks=exports;
writetable(exports,fullfile(out,'export_checks.csv'),'Encoding','UTF-8');
save(fullfile(out,'results.mat'),'result','-v7.3');
fprintf('Checks: PASS=%d FAIL=%d WARN=%d INFO=%d NOT_EVALUATED=%d\n', ...
    nnz(result.checks.Status=="PASS"),nnz(result.checks.Status=="FAIL"), ...
    nnz(result.checks.Status=="WARN"),nnz(result.checks.Status=="INFO"),nnz(result.checks.Status=="NOT_EVALUATED"));
fprintf('Exports: PASS=%d FAIL=%d\n',nnz(exports.Status=="PASS"),nnz(exports.Status=="FAIL"));
disp(result.checks(result.checks.Status=="FAIL",:));
end
