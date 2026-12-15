function result=main_moving_wall_60kmh_validation(cfg)
%MAIN_MOVING_WALL_60KMH_VALIDATION Three real-WAV cases at 60 km/h.
% Input optional CFG, output result plus WAV/CSV/MAT/PNG; failures preserved.
% Reuses the existing moving BTMS model. NOT independent physical validation.
root=fileparts(mfilename('fullpath'));old=path;cleanup=onCleanup(@()path(old));
addpath(root,fileparts(root),fullfile(root,'tests'),fullfile(fileparts(root),'tests'));
if nargin<1,cfg=moving_wall_60kmh_config();end
id="BTMS_V060_"+string(datetime('now','TimeZone','Asia/Tokyo','Format','yyyyMMdd_HHmmss_SSS'));
out=fullfile(cfg.outputDir,id);assert(~isfolder(out));mkdir(out);fprintf('Output: %s\n',out);
result=run_moving_60kmh_tests(cfg,out);result.runID=id;result.outputDir=out;
result.config=cfg;result.matlabVersion=version;result.environment=ver;
result.regressionChecks=table();
if cfg.runExistingRegressions
    a=run_finite_wall_tests(finite_wall_config());b=run_btms_tests(btms_config());
    result.regressionChecks=[a.checks;b.checks];
end
names=["checks" "wavChecks" "wavManifest" "convergence" "boundaryEvents" "conditions" "regressionChecks"];
for name=names,writetable(result.(name),fullfile(out,name+".csv"),'Encoding','UTF-8');end
save(fullfile(out,'results.mat'),'result','-v7.3');
exports=table();
for name=names
    back=readtable(fullfile(out,name+".csv"),'VariableNamingRule','preserve');
    exports=[exports;researchtest.check('EXPORT',name,height(back),height(result.(name)),0,'rows','CSV reopened.')]; %#ok<AGROW>
end
for j=1:numel(cfg.cases)
    info=imfinfo(fullfile(out,'figures',cfg.cases(j).name+".png"));
    exports=[exports;researchtest.check('EXPORT',cfg.cases(j).name,double(info.Width>0),1,0,'boolean','PNG reopened.')]; %#ok<AGROW>
end
back=load(fullfile(out,'results.mat'),'result');
exports=[exports;researchtest.check('EXPORT','MAT',height(back.result.checks),height(result.checks),0,'rows','MAT reopened.')];
result.exportChecks=exports;writetable(exports,fullfile(out,'export_checks.csv'));
save(fullfile(out,'results.mat'),'result','-v7.3');
for name=["checks" "wavChecks" "regressionChecks" "exportChecks"]
    t=result.(name);fprintf('%s PASS=%d FAIL=%d NOT_EVALUATED=%d\n',name,nnz(t.Status=="PASS"),nnz(t.Status=="FAIL"),nnz(t.Status=="NOT_EVALUATED"));disp(t(t.Status=="FAIL",:));
end
end
