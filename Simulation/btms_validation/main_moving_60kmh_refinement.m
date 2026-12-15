function checks=main_moving_60kmh_refinement(runDir)
%MAIN_MOVING_60KMH_REFINEMENT Focused 5 vs 2.5 ms boundary convergence audit.
% Input completed 60-km/h RUN directory. Output CSV/MAT. Original full-length
% 10/5 ms WAVs and FAIL rows remain untouched. Uses 1 s of the SAME calibrated
% input and proves its 5 ms output matches the saved full-source reference
% over [0,0.8] s before interpreting local convergence. No RMS recalibration.
root=fileparts(mfilename('fullpath'));old=path;cleanup=onCleanup(@()path(old));
addpath(root,fileparts(root),fullfile(fileparts(root),'tests'));
data=load(fullfile(runDir,'results.mat'),'result');cfg=data.result.config;
c=default_config();c.audio.inputFile=cfg.inputFile;c.audio.loopInput=false;
c.audio.processingSampleRateHz=cfg.fs;c.audio.sampleRateHz=cfg.outputFs;
c.audio.referenceSPLdB=cfg.audioReferenceSPLdB;c.audio.referenceDistanceM=cfg.audioReferenceDistanceM;
info=audioinfo(cfg.inputFile);c.simulation.durationSec=info.Duration;
source=acoustics.loadSourceAudio(c);prefix=source(1:round(cfg.fs));
checks=table();diagnostics=table();components=table();
for j=1:numel(cfg.cases)
    sc=cfg.cases(j);fprintf('Focused 5/2.5 ms: %s\n',sc.name);
    saved=load(fullfile(runDir,'cases',sc.name,'refinement.mat'),'b');
    original=load(fullfile(runDir,'cases',sc.name,sc.name+"_physical_results.mat"),'a');
    coarse=[original.a.signals.directPa original.a.signals.reflectedPa original.a.signals.diffractedPa original.a.edgeSignalsPa];
    fine=[saved.b.signals.directPa saved.b.signals.reflectedPa saved.b.signals.diffractedPa saved.b.edgeSignalsPa];
    names=["direct" "reflected" "diffracted" "edge_bottom" "edge_right" "edge_top" "edge_left"];
    for q=1:numel(names)
        denom=norm(fine(:,q));delta=norm(coarse(:,q)-fine(:,q));
        if denom==0
            e=NaN;
            checks=[checks;researchtest.row(sc.name,names(q)+" component convergence","INFO",NaN,NaN,NaN,'relative','Absent component: relative error is undefined, not counted as PASS.')]; %#ok<AGROW>
        else
            e=delta/denom;
            add(sc.name,names(q)+" full 10ms vs 5ms",e,cfg.convergenceTolerance,'1% per-component numerical criterion; inspect energy relative to total separately.');
        end
        components=[components;table(sc.name,names(q),e,delta/norm(saved.b.signals.finalPa),sqrt(mean(fine(:,q).^2)), ...
            'VariableNames',{'Case','Component','NRMSE','ErrorRelativeToFinal','ReferenceRMSPa'})]; %#ok<AGROW>
    end
    small=cfg;small.irDuration=.2;small.updateSec=.005;
    a=btms.renderMovingAudio(prefix,sc,small);small.updateSec=.0025;
    b=btms.renderMovingAudio(prefix,sc,small);
    win=a.timeSec<.8;z=saved.b.signals.finalPa(1:numel(a.timeSec));
    equality=norm(a.signals.finalPa(win)-z(win))/max(norm(z(win)),eps);
    add(sc.name,'prefix vs full-source 5ms equivalence',equality,1e-10,'Verified before interpreting reduced-window experiment.');
    if equality>1e-10,error('btms:prefixAudit','Focused experiment does not reproduce full-source reference.');end
    e=norm(a.signals.finalPa(win)-b.signals.finalPa(win))/norm(b.signals.finalPa(win));
    add(sc.name,'first 0.8s: 5ms vs 2.5ms',e,cfg.convergenceTolerance,'Original 1% criterion.');
    rows=data.result.boundaryEvents(data.result.boundaryEvents.Case==sc.name,:);
    for k=1:height(rows)
        te=rows.TimeSec(k);assert(te+.05<.8,'btms:focusWindow','Boundary outside focused experiment.');
        win=abs(a.timeSec-te)<.05;
        e=norm(a.signals.finalPa(win)-b.signals.finalPa(win))/max(norm(b.signals.finalPa(win)),eps);
        add(sc.name,"boundary 5ms vs 2.5ms at "+te+" s",e,cfg.convergenceTolerance,'Same 100 ms window as original 10/5 ms audit.');
        diagnostics=[diagnostics;table(sc.name,te,rows.NRMSE(k),e, ...
            'VariableNames',{'Case','TimeSec','Error10vs5ms','Error5vs2p5ms'})]; %#ok<AGROW>
    end
end
writetable(checks,fullfile(runDir,'focusedRefinementChecks.csv'),'Encoding','UTF-8');
writetable(diagnostics,fullfile(runDir,'focusedRefinement.csv'),'Encoding','UTF-8');
writetable(components,fullfile(runDir,'componentConvergence.csv'),'Encoding','UTF-8');
back=readtable(fullfile(runDir,'focusedRefinementChecks.csv'),'VariableNamingRule','preserve');assert(height(back)==height(checks));
save(fullfile(runDir,'focusedRefinement.mat'),'checks','diagnostics','components','cfg');
fprintf('Focused checks PASS=%d FAIL=%d\n',nnz(checks.Status=="PASS"),nnz(checks.Status=="FAIL"));disp(checks);
    function add(cas,name,value,tol,detail)
        checks=[checks;researchtest.check(cas,name,value,0,tol,'relative',detail)];
    end
end
