function result=run_moving_60kmh_tests(cfg,out)
%RUN_MOVING_60KMH_TESTS Independent tone timing plus full-WAV convergence.
% Input CFG and OUT directory; output tables. SI units except explicit km/h.
checks=table();wavChecks=table();conditions=table();convTable=table();events=table();
base=default_config();v=60/3.6;
% Prove zero-tap optimization preserves the previous algorithm (six signals).
c=moving_wall_audio_config();c.outputFs=c.fs;
sc=c.cases(2);sc.name="ZERO_TRIM_EQUIVALENCE";
t=(0:round(.25*c.fs)-1)'/c.fs;x=sin(2*pi*400*t)+.2*cos(2*pi*1700*t);
a=btms.renderMovingAudio(x,sc,c);c.trimConvolutionZeros=true;b=btms.renderMovingAudio(x,sc,c);
za=[a.signals.directPa a.signals.reflectedPa a.edgeSignalsPa];zb=[b.signals.directPa b.signals.reflectedPa b.edgeSignalsPa];
add(sc.name,'six-channel optimization equivalence',norm(za-zb,'fro')/norm(za,'fro'),0,1e-10,'relative','Only exact zeros are removed; fractional delay compensated.');
% Analytic collinear Doppler controls at actual test speed, not the old 0.5 m/s.
for j=1:4
    c=cfg;c.outputFs=c.fs;sc=cfg.cases(1);sc.wallEnabled=false;sc.name="TONE60_"+j;
    sc.source.initialPositionM=[-50 6 1.5];sc.receiver.initialPositionM=[50 6 1.5];
    vs=[v 0 v -v];vr=[0 -v v 0];
    sc.source.initialVelocityMps=[vs(j) 0 0];sc.receiver.initialVelocityMps=[vr(j) 0 0];
    t=(0:2*c.fs-1)'/c.fs;x=sin(2*pi*400*t);a=btms.renderMovingAudio(x,sc,c);
    p=acoustics.solveDirectPath(sc.source,sc.receiver,a.timeSec,c.c,base.solver);
    tau=((c.c-vr(j))*a.timeSec-100)/(c.c-vs(j));
    add(sc.name,'closed-form emission time',max(abs(p.emissionTimeSec-tau)),0,2e-10,'s','Independent collinear constant-speed solution.');
    keep=a.timeSec>.6&a.timeSec<1.7;
    expected=sin(2*pi*400*tau).*c.audioReferenceDistanceM./p.distanceM;
    add(sc.name,'400 Hz waveform vs analytic',norm(a.signals.finalPa(keep)-expected(keep))/norm(expected(keep)),0,.04,'relative','Same 4% tone tolerance as low-speed stage.');
    phase=unwrap(angle(hilbert(a.signals.finalPa)));fit=polyfit(a.timeSec(keep),phase(keep),1);
    add(sc.name,'rendered Doppler frequency',fit(1)/(2*pi),400*(c.c-vr(j))/(c.c-vs(j)),.2,'Hz','Source approach, receiver approach, same-velocity pair, source recession.');
end
info=audioinfo(cfg.inputFile);c=base;c.audio.inputFile=cfg.inputFile;c.audio.loopInput=false;
c.audio.processingSampleRateHz=cfg.fs;c.audio.sampleRateHz=cfg.outputFs;
c.audio.referenceSPLdB=cfg.audioReferenceSPLdB;c.audio.referenceDistanceM=cfg.audioReferenceDistanceM;
c.simulation.durationSec=info.Duration;[source,~,sourceInfo]=acoustics.loadSourceAudio(c);
sourceOut=resample(source,cfg.outputFs,cfg.fs);scale=20e-6*10^(cfg.wavFullScaleSPLdB/20);
file=fullfile(out,'input_calibrated.wav');assert(max(abs(sourceOut/scale))<.99);
audiowrite(file,sourceOut/scale,cfg.outputFs,'BitsPerSample',32);
[read,fs]=audioread(file);add('INPUT','complete source duration',numel(source)/cfg.fs,info.Duration,1/cfg.fs,'s','Original complete WAV, no loop.');
add('INPUT','pressure readback',norm(read*scale-sourceOut)/norm(sourceOut),0,2e-7,'relative','Shared fixed scale.');
manifest=table("INPUT","input",string(file),scale,fs,numel(read),'VariableNames',{'Case','Component','File','PaPerFullScale','FsHz','Samples'});
writetable(checks,fullfile(out,'checks_progress.csv'));
for j=1:numel(cfg.cases)
    sc=cfg.cases(j);fprintf('60 km/h real WAV: %s\n',sc.name);
    sv=norm(sc.source.initialVelocityMps)*3.6;rv=norm(sc.receiver.initialVelocityMps)*3.6;
    add(sc.name,'Source speed',sv,60*double(j~=2),1e-12,'km/h','Original directions and initial positions unchanged.');
    add(sc.name,'Receiver speed',rv,60*double(j~=1),1e-12,'km/h','Both-moving case has same +y velocity, not opposing traffic.');
    a=btms.renderMovingAudio(source,sc,cfg);fine=cfg;fine.updateSec=cfg.updateSec/2;
    b=btms.renderMovingAudio(source,sc,fine);
    err=norm(a.signals.finalPa-b.signals.finalPa)/norm(b.signals.finalPa);
    add(sc.name,'full WAV update convergence',err,0,cfg.convergenceTolerance,'relative','10 vs 5 ms; original 1% threshold unchanged.');
    add(sc.name,'retarded residual',a.maximumRetardedResidualSec,0,base.solver.timeToleranceSec,'s','Numerical equation residual, not model error.');
    add(sc.name,'monotonic emission',double(a.minimumEmissionStepSec>0),1,0,'boolean','No reversed time.');
    add(sc.name,'partition unity',a.partitionError,0,1e-12,'weight','Shared interpolation.');
    add(sc.name,'component sum',norm(a.signals.finalPa-a.gaOnlyPa-a.signals.diffractedPa)/norm(a.signals.finalPa),0,1e-12,'relative','Signed pressure.');
    add(sc.name,'finite samples',double(all(isfinite(a.signals.finalPa))),1,0,'boolean','All samples.');
    add(sc.name,'nonzero diffraction',double(norm(a.signals.diffractedPa)>1e-8),1,0,'boolean','Actual four-edge BTMS response.');
    add(sc.name,'last 20 ms silent',norm(a.signals.finalPa(end-round(.02*cfg.outputFs):end))/norm(a.signals.finalPa),0,1e-8,'relative','1.2 s physical-delay budget plus 50 ms margin.');
    transition=find(diff(a.frames.DirectWeight)~=0);
    times=a.frames.TimeSec(transition);if ~isempty(times),times=times([true;diff(times)>1.5*cfg.updateSec]);end
    add(sc.name,'two shadow boundary crossings',numel(times),2,0,'events','Same starting positions; faster crossing near beginning of input.');
    for te=times.'
        win=abs(a.timeSec-te)<.05;
        e=norm(a.signals.finalPa(win)-b.signals.finalPa(win))/max(norm(b.signals.finalPa(win)),eps);
        add(sc.name,"boundary convergence at "+te+" s",e,0,cfg.convergenceTolerance,'relative','100 ms local window prevents full-file norm hiding local error.');
        events=[events;table(sc.name,te,e,'VariableNames',{'Case','TimeSec','NRMSE'})]; %#ok<AGROW>
    end
    convTable=[convTable;table(sc.name,cfg.updateSec,fine.updateSec,err,max(a.frames.FrozenSourceDisplacementM),a.maximumMach, ...
        'VariableNames',{'Case','UpdateSec','FineUpdateSec','NRMSE','MaxFrozenSourceDisplacementM','MaxMach'})]; %#ok<AGROW>
    conditions=[conditions;table(sc.name,sv,rv,sc.source.initialPositionM,sc.receiver.initialPositionM,cfg.irDuration, ...
        'VariableNames',{'Case','SourceSpeedKmh','ReceiverSpeedKmh','SourcePositionM','ReceiverPositionM','IRDurationSec'})]; %#ok<AGROW>
    [a,m,w]=btms.saveMovingAudioCase(a,cfg,out);manifest=[manifest;m];wavChecks=[wavChecks;w]; %#ok<AGROW>
    btms.saveMovingAudioFigures(a,out);save(fullfile(a.output.directory,'refinement.mat'),'b','-v7.3');
    % Fine final WAV supplied alongside baseline, using exactly the same scale.
    fineFile=fullfile(a.output.audioDirectory,sc.name+"_final_5ms.wav");
    assert(max(abs(b.signals.finalPa/scale))<.99);audiowrite(fineFile,b.signals.finalPa/scale,cfg.outputFs,'BitsPerSample',32);
    [back,ff]=audioread(fineFile);
    wavChecks=[wavChecks;researchtest.check(sc.name,'5ms WAV pressure',norm(back*scale-b.signals.finalPa)/norm(b.signals.finalPa),0,2e-7,'relative','Fine-reference audio, fixed scale.'); ...
        researchtest.check(sc.name,'5ms WAV length',numel(back),numel(b.signals.finalPa),0,'samples','Readback.'); ...
        researchtest.check(sc.name,'5ms WAV sample rate',ff,cfg.outputFs,0,'Hz','Readback.'); ...
        researchtest.check(sc.name,'5ms WAV clipping',double(max(abs(back))<.99),1,0,'boolean','Readback.')]; %#ok<AGROW>
    manifest=[manifest;table(sc.name,"final_5ms",string(fineFile),scale,ff,numel(back),'VariableNames',manifest.Properties.VariableNames)]; %#ok<AGROW>
    writetable(checks,fullfile(out,'checks_progress.csv'));
end
checks=[checks;researchtest.row('SCOPE','moving wave-equation or measured reference','NOT_EVALUATED',NaN,NaN,NaN,'','Speed is tested numerically; frozen-source BTMS approximation is not independently validated.'); ...
    researchtest.row('SCOPE','listening and multiple obstacles','NOT_EVALUATED',NaN,NaN,NaN,'','Single rigid screen only; no subjective certification.')];
result=struct('checks',checks,'wavChecks',wavChecks,'wavManifest',manifest,'conditions',conditions,'convergence',convTable,'boundaryEvents',events,'sourceInfo',sourceInfo);
    function add(cas,name,value,expected,tol,unit,detail)
        checks=[checks;researchtest.check(cas,name,value,expected,tol,unit,detail)];
    end
end
