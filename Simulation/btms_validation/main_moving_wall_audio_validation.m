function result=main_moving_wall_audio_validation(cfg)
%MAIN_MOVING_WALL_AUDIO_VALIDATION Low-Mach moving BTMS experiment entry point.
% Input optional moving_wall_audio_config; output result, actual-WAV components,
% inspection CSVs, figures and MAT. Production dataset generator is unchanged.
root=fileparts(mfilename('fullpath'));old=path;clean=onCleanup(@()path(old));
addpath(root,fileparts(root),fullfile(root,'tests'),fullfile(fileparts(root),'tests'));
if nargin<1,cfg=moving_wall_audio_config();end
id="BTMS_MOVING_"+string(datetime('now','TimeZone','Asia/Tokyo','Format','yyyyMMdd_HHmmss_SSS'));
out=fullfile(cfg.outputDir,id);assert(~isfolder(out));mkdir(out);fprintf('Output: %s\n',out);
result=run_moving_wall_tests(cfg,out);result.runID=id;result.outputDir=out;result.matlabVersion=version;
result.supplementChecks=run_moving_supplement_tests(cfg);
result.regressionChecks=table();
if cfg.runExistingRegressions
    fprintf('Unchanged static regression suites...\n');
    a=run_finite_wall_tests(finite_wall_config());b=run_btms_tests(btms_config());
    result.regressionChecks=[a.checks;b.checks];
end
names=["checks" "supplementChecks" "wavChecks" "wavManifest" "convergence" "boundaryEvents" "regressionChecks"];
for name=names,writetable(result.(name),fullfile(out,name+'.csv'),'Encoding','UTF-8');end
save(fullfile(out,'results.mat'),'result','-v7.3');
exportChecks=table();
for name=names
    back=readtable(fullfile(out,name+'.csv'),'VariableNamingRule','preserve');
    exportChecks=[exportChecks;researchtest.check('EXPORT',name+' row count',height(back),height(result.(name)),0,'rows','CSV reopened.')]; %#ok<AGROW>
end
for j=1:numel(cfg.cases)
    im=imfinfo(fullfile(out,'figures',cfg.cases(j).name+'.png'));
    exportChecks=[exportChecks;researchtest.check('EXPORT',cfg.cases(j).name+' PNG',double(im.Width>0),1,0,'boolean','PNG reopened.')]; %#ok<AGROW>
end
back=load(fullfile(out,'results.mat'),'result');
exportChecks=[exportChecks;researchtest.check('EXPORT','MAT check count',height(back.result.checks),height(result.checks),0,'rows','MAT reopened.')];
result.exportChecks=exportChecks;writetable(exportChecks,fullfile(out,'export_checks.csv'),'Encoding','UTF-8');
save(fullfile(out,'results.mat'),'result','-v7.3');
for name=["checks" "supplementChecks" "wavChecks" "regressionChecks" "exportChecks"]
    tab=result.(name);fprintf('%s PASS=%d FAIL=%d NOT_EVALUATED=%d\n',name,nnz(tab.Status=="PASS"),nnz(tab.Status=="FAIL"),nnz(tab.Status=="NOT_EVALUATED"));disp(tab(tab.Status=="FAIL",:));
end
end
