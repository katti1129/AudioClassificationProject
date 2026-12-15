function checks=run_moving_supplement_tests(cfg)
%RUN_MOVING_SUPPLEMENT_TESTS Recession, closest approach and slow-motion limit.
% Input CFG; output independent diagnostic table, no WAV or core mutation.
checks=table();c=cfg;c.outputFs=c.fs;base=default_config();
w=btms.rectangleScreen(c.screen);transferCfg=c;transferCfg.frequencies=[125 500 1000 2000 4000 7800];
reference=btms.screenResponse(w,[-5 0 1.5],[5 .8 1.8],transferCfg);
for origin=[-.00317 .00317]
    shifted=transferCfg;shifted.irTimeOriginSec=origin;
    response=btms.screenResponse(w,[-5 0 1.5],[5 .8 1.8],shifted);
    add('BIN_ORIGIN',"continuous transfer invariant for origin "+origin, ...
        max(abs(response.H-reference.H))*10,0,1e-5,'relative to 1/10 m','125 to 7800 Hz: different bins, identical physical-delay complex transfer.');
end
sc=cfg.cases(1);sc.name="RECEDING_TONE";sc.wallEnabled=false;
sc.source.initialVelocityMps=[-.5 0 0];sc.receiver.initialVelocityMps=[.25 0 0];
t=(0:2*c.fs-1)'/c.fs;x=sin(2*pi*400*t);
a=btms.renderMovingAudio(x,sc,c);tau=((c.c-.25)*a.timeSec-13)/(c.c+.5);
keep=a.timeSec>.25&a.timeSec<1.75;phase=unwrap(angle(hilbert(a.signals.finalPa)));
p=polyfit(a.timeSec(keep),phase(keep),1);f=400*(c.c-.25)/(c.c+.5);
add(sc.name,'receding measured frequency',p(1)/(2*pi),f,.2,'Hz','Independent classical collinear Doppler factor, below input frequency.');
path=acoustics.solveDirectPath(sc.source,sc.receiver,a.timeSec,c.c,base.solver);
add(sc.name,'receding closed-form emission time',max(abs(path.emissionTimeSec-tau)),0,2e-10,'s','Not derived from sampled rendered output.');
sc.name="CLOSEST_APPROACH";sc.source.initialPositionM=[-5 -2 1.5];sc.source.initialVelocityMps=[0 2 0];
sc.receiver.initialPositionM=[5 0 1.5];sc.receiver.initialVelocityMps=[0 0 0];
tc=1+10/c.c; % source at CPA at emission=1 s; arrives after 10/c seconds.
p=acoustics.solveDirectPath(sc.source,sc.receiver,[tc-.5;tc;tc+.5],c.c,base.solver);
add(sc.name,'approach before CPA',double(p.dopplerFactor(1)>1),1,0,'boolean','CPA evaluated at retarded reception time.');
add(sc.name,'unity Doppler at CPA',p.dopplerFactor(2),1,1e-12,'ratio','Independent geometric CPA time.');
add(sc.name,'recession after CPA',double(p.dopplerFactor(3)<1),1,0,'boolean','No sign reversal or discontinuity required.');
sc=cfg.cases(3);sc.name="SLOW_MOTION_LIMIT";sc.receiver.initialPositionM=[5 .8 1.8];
sc.receiver.initialVelocityMps=[0 1e-6 0];x=x(1:round(.5*c.fs));
a=btms.renderMovingAudio(x,sc,c);w=btms.rectangleScreen(c.screen);
b=btms.renderStaticAudio(x,btms.screenResponse(w,sc.source.initialPositionM,sc.receiver.initialPositionM,c),c);
add(sc.name,'slow motion vs static',norm(a.signals.finalPa-b.signals.finalPa)/norm(b.signals.finalPa),0,1e-4,'relative','Receiver 1 micrometre per second; same stationary BTMS kernel.');
sc=cfg.cases(5);sc.name="DC_REFLECTION_BOUNDARY";sc.receiver.initialPositionM=[-3 2.2 1.5];
sc.receiver.initialVelocityMps=[0 1 0];x=ones(2*c.fs,1);
a=btms.renderMovingAudio(x,sc,c);finer=c;finer.updateSec=c.updateSec/2;b=btms.renderMovingAudio(x,sc,finer);
keep=a.timeSec>.8&a.timeSec<1.2;
add(sc.name,'reflection boundary update refinement',norm(a.signals.finalPa(keep)-b.signals.finalPa(keep))/norm(b.signals.finalPa(keep)),0,cfg.convergenceTolerance,'relative','Constant 1 Pa input, 10 vs 5 ms.');
add(sc.name,'reflection boundary summed-field sample jump',max(abs(diff(a.signals.finalPa(keep)))),0,1e-3,'Pa','Not a listening certification.');
    function add(cas,name,value,expected,tol,unit,detail)
        checks=[checks;researchtest.check(cas,name,value,expected,tol,unit,detail)];
    end
end
