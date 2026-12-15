function result=run_moving_wall_tests(cfg,out)
%RUN_MOVING_WALL_TESTS Static limit, analytical kinematics and moving real WAV.
% Inputs CFG, OUT. Outputs tables and saved paths. Numerical convergence is
% tested separately from physical validation; FAIL rows are preserved.
checks=table();wavChecks=table();convergence=table();events=table();
base=default_config();wall=btms.rectangleScreen(cfg.screen);
short=cfg;short.outputFs=cfg.fs;short.updateSec=.01;
ts=(0:round(.5*cfg.fs)-1)'/cfg.fs;x=sin(2*pi*400*ts);
sc=cfg.cases(3);sc.name="STATIC_LIMIT";sc.receiver.initialPositionM=[5 .8 1.8];
sc.receiver.initialVelocityMps=[0 0 0];
a=btms.renderMovingAudio(x,sc,short);
h=btms.screenResponse(wall,sc.source.initialPositionM,sc.receiver.initialPositionM,short);
b=btms.renderStaticAudio(x,h,short);
add(sc.name,'zero velocity vs existing static renderer',norm(a.signals.finalPa-b.signals.finalPa)/norm(b.signals.finalPa),0,1e-10,'relative','Identical IR discretization, no parameter retuning.');
for j=1:4
    sc=cfg.cases(1);sc.wallEnabled=false;sc.name="TONE_"+j;
    sc.source.initialPositionM=[-8 6 1.5];sc.receiver.initialPositionM=[5 6 1.5];
    vs=[.5 0 .5 .5];vr=[0 -.5 -.25 -.25];
    sc.source.initialVelocityMps=[vs(j) 0 0];sc.receiver.initialVelocityMps=[vr(j) 0 0];
    if j==4,sc.source.accelerationMps2=[.1 0 0];end
    tt=(0:round(cfg.testDurationSec*cfg.fs)-1)'/cfg.fs;
    tone=sin(2*pi*400*tt);a=btms.renderMovingAudio(tone,sc,short);
    t=a.timeSec;p=acoustics.solveDirectPath(sc.source,sc.receiver,t,cfg.c,base.solver);
    B=(cfg.c-vr(j))*t-13;V=cfg.c-vs(j);acc=sc.source.accelerationMps2(1);
    if acc==0,expectedTau=B/V;else,expectedTau=2*B./(V+sqrt(V^2-2*acc*B));end
    add(sc.name,'independent collinear emission solution',max(abs(p.emissionTimeSec-expectedTau)),0,2e-10,'s','Closed-form constant acceleration root.');
    keep=t>.25&t<cfg.testDurationSec-.25;
    expected=sin(2*pi*400*expectedTau).*cfg.audioReferenceDistanceM./p.distanceM;
    add(sc.name,'rendered 400 Hz waveform vs analytic delay and 1/r', ...
        norm(a.signals.finalPa(keep)-expected(keep))/norm(expected(keep)),0,.04,'relative','4% budget includes existing nearest-bin IR and linear interpolation.');
    analytic=hilbert(a.signals.finalPa);phase=unwrap(angle(analytic));
    fit=polyfit(t(keep),phase(keep),1); measured=fit(1)/(2*pi);
    fitRef=polyfit(t(keep),2*pi*400*expectedTau(keep),1);
    add(sc.name,'measured phase-slope frequency',measured,fitRef(1)/(2*pi),.2,'Hz','Interior phase fit; acceleration compared by identical time-window fit.');
    add(sc.name,'positive causal emission progression',double(a.minimumEmissionStepSec>0),1,0,'boolean','No reversed or frozen emission time.');
end
% Constant input removes the siren waveform's own derivatives from boundary test.
sc=cfg.cases(3);sc.name="DC_BOUNDARY";sc.receiver.initialPositionM=[5 3 1.5];sc.receiver.initialVelocityMps=[0 1 0];
dc=ones(round(2*cfg.fs),1);a=btms.renderMovingAudio(dc,sc,short);
finer=short;finer.updateSec=short.updateSec/2;b=btms.renderMovingAudio(dc,sc,finer);
win=a.timeSec>.8&a.timeSec<1.2;
add(sc.name,'update refinement near boundary',norm(a.signals.finalPa(win)-b.signals.finalPa(win))/norm(b.signals.finalPa(win)),0,cfg.convergenceTolerance,'relative','10 vs 5 ms; constant input isolates geometric response.');
add(sc.name,'DC summed-field adjacent-sample jump',max(abs(diff(a.signals.finalPa(win)))),0,1e-3,'Pa for 1 Pa input','Absolute numerical screen, NOT a proof of moving-wave accuracy.');
writetable(checks,fullfile(out,'checks_progress.csv'),'Encoding','UTF-8');

info=audioinfo(cfg.inputFile);c=base;c.audio.inputFile=cfg.inputFile;c.audio.loopInput=false;
c.audio.processingSampleRateHz=cfg.fs;c.audio.sampleRateHz=cfg.outputFs;
c.audio.referenceSPLdB=cfg.audioReferenceSPLdB;c.audio.referenceDistanceM=cfg.audioReferenceDistanceM;
c.simulation.durationSec=info.Duration;[source,~,sourceInfo]=acoustics.loadSourceAudio(c);
add('INPUT','entire input used once',numel(source)/cfg.fs,info.Duration,1/cfg.fs,'s','No loop, no excerpt for delivered WAVs.');
sourceOut=resample(source,cfg.outputFs,cfg.fs);scale=20e-6*10^(cfg.wavFullScaleSPLdB/20);
assert(max(abs(sourceOut/scale))<.99);file=fullfile(out,'input_calibrated.wav');
audiowrite(file,sourceOut/scale,cfg.outputFs,'BitsPerSample',32,'Comment',sprintf('PaPerFullScale=%.17g',scale));
[back,fs]=audioread(file);add('INPUT','saved source readback',norm(back*scale-sourceOut)/norm(sourceOut),0,2e-7,'relative','Full input at common physical scale.');
manifest=table("INPUT","input",string(file),scale,fs,numel(back),'VariableNames',{'Case','Component','File','PaPerFullScale','FsHz','Samples'});
for j=1:numel(cfg.cases)
    sc=cfg.cases(j);fprintf('Real WAV %d/%d: %s\n',j,numel(cfg.cases),sc.name);
    a=btms.renderMovingAudio(source,sc,cfg);
    add(sc.name,'partition of unity',a.partitionError,0,1e-12,'weight','Shared temporal basis for all components.');
    add(sc.name,'retarded equation residual',a.maximumRetardedResidualSec,0,base.solver.timeToleranceSec,'s','Source at emission, receiver at observation.');
    add(sc.name,'positive emission progression',double(a.minimumEmissionStepSec>0),1,0,'boolean','No path-ID switching in delay anchor.');
    add(sc.name,'component reconstruction',norm(a.signals.finalPa-a.gaOnlyPa-a.signals.diffractedPa)/max(norm(a.signals.finalPa),eps),0,1e-12,'relative','Signed pressure sum.');
    add(sc.name,'finite pressure',double(all(isfinite(a.signals.finalPa))),1,0,'boolean','All output samples.');
    add(sc.name,'nonzero BTMS diffraction',double(norm(a.signals.diffractedPa)>1e-8),1,0,'boolean','Not just free-field delay and attenuation.');
    add(sc.name,'silent tail',norm(a.signals.finalPa(end-round(.02*cfg.outputFs):end))/norm(a.signals.finalPa),0,1e-8,'relative','Full source plus configured maximum path support and margin.');
    fine=cfg;fine.updateSec=cfg.updateSec/2;fprintf('  Refinement: %.4g s\n',fine.updateSec);
    b=btms.renderMovingAudio(source,sc,fine);
    nrmse=norm(a.signals.finalPa-b.signals.finalPa)/max(norm(b.signals.finalPa),eps);
    add(sc.name,'real WAV update refinement',nrmse,0,cfg.convergenceTolerance,'relative','10 vs 5 ms is a numerical comparison, not independent physical truth.');
    convergence=[convergence;table(sc.name,cfg.updateSec,fine.updateSec,nrmse, ...
        max(a.frames.FrozenSourceDisplacementM),max(a.frames.ExcessDelaySec),a.maximumMach, ...
        'VariableNames',{'Case','UpdateSec','FineUpdateSec','NRMSE','MaxFrozenSourceDisplacementM','MaxExcessDelaySec','MaxMach'})]; %#ok<AGROW>
    transitions=find(diff(a.frames.DirectWeight)~=0|diff(a.frames.ReflectionWeight)~=0);
    expectedCount=2*double(sc.name~="SOURCE_APPROACH");
    % Exact half-weight nodes can split one physical event into two frame changes.
    times=a.frames.TimeSec(transitions);
    if ~isempty(times),times=times([true;diff(times)>1.5*cfg.updateSec]);end
    add(sc.name,'expected boundary crossings',numel(times),expectedCount,0,'events','Known trajectory intersects two single-edge boundaries, no corner.');
    for te=times.'
        win=abs(a.timeSec-te)<.05;
        e=norm(a.signals.finalPa(win)-b.signals.finalPa(win))/max(norm(b.signals.finalPa(win)),eps);
        add(sc.name,"boundary refinement at "+te+" s",e,0,cfg.convergenceTolerance,'relative','100 ms local window, fine/coarse comparison.');
        events=[events;table(sc.name,te,e,max(abs(diff(a.signals.finalPa(win)))), ...
            max(abs(diff(a.gaOnlyPa(win)))),'VariableNames',{'Case','TimeSec','RefinementNRMSE','MaxFinalSampleStepPa','MaxGASampleStepPa'})]; %#ok<AGROW>
    end
    [a,m,w]=btms.saveMovingAudioCase(a,cfg,out);manifest=[manifest;m];wavChecks=[wavChecks;w]; %#ok<AGROW>
    btms.saveMovingAudioFigures(a,out);
    % Preserve fine outputs in Pa for independent inspection without duplicating WAVs.
    save(fullfile(a.output.directory,'refinement.mat'),'b','-v7.3');
    writetable(checks,fullfile(out,'checks_progress.csv'),'Encoding','UTF-8');
end
checks=[checks;researchtest.row('SCOPE','independent moving wave-equation comparison','NOT_EVALUATED',NaN,NaN,NaN,'','No BEM/FDTD/measurement reference.'); ...
    researchtest.row('SCOPE','highway speed and multiple obstacles','NOT_EVALUATED',NaN,NaN,NaN,'','Only declared low-Mach single-screen cases.'); ...
    researchtest.row('SCOPE','subjective click/overlap listening','NOT_EVALUATED',NaN,NaN,NaN,'','WAVs supplied; numerical tests are not listening certification.')];
result=struct('checks',checks,'wavChecks',wavChecks,'wavManifest',manifest,'convergence',convergence, ...
    'boundaryEvents',events,'sourceInfo',sourceInfo,'config',cfg);
    function add(cas,name,value,expected,tol,unit,detail)
        checks=[checks;researchtest.check(cas,name,value,expected,tol,unit,detail)];
    end
end
