function result = main_audio_stage_diagnosis(o)
%MAIN_AUDIO_STAGE_DIAGNOSIS Isolate existing real-WAV numerical processing.
% Input optional real_audio_config struct. Output RESULT and new CSV/MAT/PNG.
% Does not modify production models, old tests, thresholds, or datasets.
root=fileparts(mfilename('fullpath')); old=path;
cleanup=onCleanup(@()path(old));
addpath(root,fileparts(root),fullfile(root,'tests'),fullfile(fileparts(root),'tests'));
if nargin<1, o=real_audio_config(); end
o.referencePadding=4; o.referencePaddingCheck=8;
o.stageReferenceTolerance=1e-5;
o.bandEdgesHz=[0 1000 2000 4000 6000 8000];
o.edgeRegionSec=.05;
o.toneFrequenciesHz=[100 500 800 1000 2000 4000 6000 7000 7800];
o.fractionalDelays=[0 .25 .5 .75];
id="AUDIO_STAGES_"+string(datetime('now','TimeZone','Asia/Tokyo','Format','yyyyMMdd_HHmmss_SSS'));
out=fullfile(o.outputDir,id); assert(~isfolder(out)); mkdir(out);
fprintf('Stage diagnosis: %s\n',out);
result=run_audio_stage_diagnosis(o,out,id);
result.runID=id; result.outputDir=out; result.matlabVersion=version;
result.environment=ver;
names=["checks" "stages" "bands" "regions" "calibration" "tones" "ablation"];
for name=names
    writetable(result.(name),fullfile(out,name+".csv"),'Encoding','UTF-8');
end
btms.saveAudioStageFigures(result,out);
result.exportChecks=table();
for name=names
    tab=readtable(fullfile(out,name+".csv"),'VariableNamingRule','preserve');
    result.exportChecks=[result.exportChecks;researchtest.check('export',name+" rows",height(tab),height(result.(name)),0,'rows','CSV reopened.')];
end
for name=["ablation.png" "band_errors.png" "tone_response.png" "stage_errors.png"]
    meta=imfinfo(fullfile(out,name));
    result.exportChecks=[result.exportChecks;researchtest.check('export',name,double(meta.Width>0&&meta.Height>0),1,0,'boolean','PNG reopened.')];
end
save(fullfile(out,'results.mat'),'result','-v7.3');
a=load(fullfile(out,'results.mat'),'result');
result.exportChecks=[result.exportChecks;researchtest.check('export','MAT signal readback', ...
    norm(a.result.examples(1).signals-result.examples(1).signals,'fro'),0,0,'Pa','Diagnostic signals and full settings retained.')];
writetable(result.exportChecks,fullfile(out,'export_checks.csv'),'Encoding','UTF-8');
save(fullfile(out,'results.mat'),'result','-v7.3');
fprintf('Checks PASS=%d FAIL=%d NOT_EVALUATED=%d; exports PASS=%d FAIL=%d\n', ...
    nnz(result.checks.Status=="PASS"),nnz(result.checks.Status=="FAIL"),nnz(result.checks.Status=="NOT_EVALUATED"), ...
    nnz(result.exportChecks.Status=="PASS"),nnz(result.exportChecks.Status=="FAIL"));
disp(result.checks(result.checks.Status=="FAIL",:));
end
