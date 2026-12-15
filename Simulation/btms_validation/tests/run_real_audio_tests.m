function result = run_real_audio_tests(o,out,id)
%RUN_REAL_AUDIO_TESTS Real-WAV preprocessing and static point-source tests.
% Inputs O options, OUT new output folder, ID experiment ID.
% Output checks, pressure signals [Pa], metrics, input audit and WAV manifest.
% Free field: p_r(t)=(r_ref/r)*p_ref(t-r/c). Reference uses zero-padded
% Fourier fractional delay, independent of production linear interpolation.
% Numerical tolerances are engineering acceptance criteria, not physical laws.
[raw,fs]=audioread(o.inputFile); meta=audioinfo(o.inputFile);
assert(fs==o.fs,'btms:inputRate','This real-WAV baseline expects native 16 kHz.');
mono=mean(raw,2); n=numel(mono); duration=n/fs;
c=default_config(); c.audio.inputFile=o.inputFile;
c.audio.sampleRateHz=o.fs; c.audio.loopInput=false;
c.audio.referenceSPLdB=o.referenceSPLdB;
c.output.fullScaleSPLdB=o.fullScaleSPLdB;
c.output.wavClippingPolicy="error"; c.output.overwrite=false;
c.output.rootDir=out; c.output.writeFigures=false;
c.output.writeExcel=false; c.output.writeMat=false;
c.obstacle.enabled=false; c.reflection.enabled=false; c.diffraction.enabled=false;
c.source.initialPositionM=[0 0 1.5];
c.source.initialVelocityMps=[0 0 0]; c.source.accelerationMps2=[0 0 0];
c.receiver.initialVelocityMps=[0 0 0]; c.receiver.accelerationMps2=[0 0 0];
c.simulation.durationSec=duration+ceil((max(o.distancesM)/c.physics.soundSpeedMps+o.tailSec)*fs)/fs;
nt=round(c.simulation.durationSec*fs); t=(0:nt-1)'/fs;
target=c.physics.referencePressurePa*10^(o.referenceSPLdB/20);
x=mono/sqrt(mean(mono.^2))*target; padded=[x;zeros(nt-n,1)];
checks=researchtest.check('input','finite samples',double(all(isfinite(raw),'all')),1,0,'boolean','Actual input samples inspected.');
checks=[checks;researchtest.check('input','native sample rate',fs,o.fs,0,'Hz','No native-rate resampling needed.')];
checks=[checks;researchtest.check('input','full sample count',n,meta.TotalSamples,0,'samples','Entire file; no trim or repeat.')];
checks=[checks;researchtest.check('input','mono channels',size(raw,2),1,0,'channels','Actual file is mono; stereo cancellation not tested.')];
clipCount=nnz(abs(raw)>=1-2^(-(meta.BitsPerSample-1)));
status="PASS"; if clipCount>0, status="WARN"; end
checks=[checks;researchtest.row('input','digital full-scale samples',status,clipCount,0,0,'samples','Does not rule out historical clipping/reverberation in the recording.')];
checks=[checks;researchtest.row('input','recording provenance and acoustic contamination','NOT_EVALUATED',NaN,NaN,NaN,'','No clean-source reference or recording calibration is available; no listening-based quality claim.')];
scale=c.physics.referencePressurePa*10^(o.fullScaleSPLdB/20);
sourceFile=fullfile(out,id+"_input_calibrated.wav");
assert(max(abs(x))/scale<c.output.clippingHeadroom,'btms:sourceClip','Fixed input WAV scale exceeded.');
audiowrite(sourceFile,x/scale,fs,'BitsPerSample',32,'Comment',sprintf('PaPerFullScale=%.17g; assumed reference SPL=%.17g dB',scale,o.referenceSPLdB));
[z,zfs]=audioread(sourceFile);
checks=[checks;researchtest.check('input','WAV pressure readback',max(abs(z*scale-x))/max(abs(x)),0,o.wavRelativeTolerance,'relative','Same fixed pressure scale as every receiver file.')];
checks=[checks;researchtest.check('input','WAV sample rate',zfs,fs,0,'Hz','Reopened calibrated source.')];
manifest=table(string(id),"input",string(sourceFile),scale,fs,n,'VariableNames',{'SimulationID','Component','File','PaPerFullScale','SampleRateHz','Samples'});
metrics=table(); cases=struct([]);
for factor=o.oversampleFactors
    cfg=c; cfg.audio.internalOversampleFactor=factor;
    cfg.audio.processingSampleRateHz=fs*factor;
    [loaded,~,info]=acoustics.loadSourceAudio(cfg);
    group="INPUT_OS"+factor;
    checks=[checks;researchtest.check(group,'calibrated RMS',info.referenceRMSPressurePa,target,1e-10,'Pa','136 dB at 1 m is an assumption, not measured source level.')]; %#ok<AGROW>
    checks=[checks;researchtest.check(group,'no looping',double(info.looped),0,0,'boolean','Full recording followed by zeros only.')]; %#ok<AGROW>
    checks=[checks;researchtest.check(group,'loaded length',numel(loaded),nt*factor,0,'samples','Includes observation tail.')]; %#ok<AGROW>
    back=loaded;
    if factor>1, back=resample(loaded,1,factor); end
    checks=[checks;researchtest.check(group,'input resampling roundtrip NRMSE',norm(back-padded)/norm(padded),0,o.roundtripRelativeTolerance,'relative','Checks amplitude and waveform, including file endpoints.')]; %#ok<AGROW>
    for distance=o.distancesM
        name="FREE_R"+distance+"m_OS"+factor;
        fprintf('  %s\n',name);
        cfg.simulation.id=id+"_"+name;
        cfg.receiver.initialPositionM=[distance 0 1.5];
        r=acoustics.runSimulation(cfg);
        y=r.signals.finalPa; gain=cfg.audio.referenceDistanceM/distance;
        delay=distance/cfg.physics.soundSpeedMps;
        ref=fourierDelay(x,delay*fs,nt,2)*gain;
        refFine=fourierDelay(x,delay*fs,nt,4)*gain;
        convergence=norm(ref-refFine)/norm(refFine);
        err=norm(y-refFine)/norm(refFine);
        level=20*log10(norm(y)/(norm(x)*gain));
        [cc,lags]=xcorr(y,padded); [~,pk]=max(abs(cc)); observedDelay=lags(pk)/fs;
        drift=windowLagDrift(padded,y,round(delay*fs),n,fs);
        checks=[checks;researchtest.check(name,'reference padding convergence',convergence,0,o.referenceConvergenceTolerance,'relative','2x versus 4x zero-padded Fourier reference; no periodic source wrap.')]; %#ok<AGROW>
        checks=[checks;researchtest.check(name,'distance solver',max(abs(r.paths.direct.distanceM-distance)),0,1e-10,'m','Static geometry analytical distance.')]; %#ok<AGROW>
        checks=[checks;researchtest.check(name,'delay solver',max(abs(r.paths.direct.delaySec-delay)),0,1e-10,'s','Analytical r/c, all observation times.')]; %#ok<AGROW>
        checks=[checks;researchtest.check(name,'WAV waveform NRMSE',err,0,o.relativeWaveformTolerance,'relative','Independent bandlimited delayed source; tolerance 1% fixed before execution.')]; %#ok<AGROW>
        checks=[checks;researchtest.check(name,'absolute distance gain error',level,0,o.levelToleranceDb,'dB','Full-signal energy norm vs r_ref/r, including arrival tail.')]; %#ok<AGROW>
        checks=[checks;researchtest.check(name,'measured waveform delay',observedDelay,delay,1/fs,'s','Cross-correlation of actual rendered waveform, not solver metadata.')]; %#ok<AGROW>
        checks=[checks;researchtest.check(name,'early late lag drift',drift,0,1,'samples','No measurable accumulated time stretching; two independent 1 s waveform windows.')]; %#ok<AGROW>
        checks=[checks;researchtest.check(name,'solver Doppler factor',max(abs(r.paths.direct.dopplerFactor-1)),0,1e-12,'ratio','Static diagnostic; waveform lag drift checked separately.')]; %#ok<AGROW>
        checks=[checks;researchtest.check(name,'unwanted reflection',max(abs(r.signals.reflectedPa)),0,0,'Pa','Reflection disabled; full pipeline must return zero.')]; %#ok<AGROW>
        checks=[checks;researchtest.check(name,'unwanted diffraction',max(abs(r.signals.diffractedPa)),0,0,'Pa','No obstacle and diffraction disabled; no BTMS claim.')]; %#ok<AGROW>
        checks=[checks;researchtest.check(name,'component sum',max(abs(y-r.signals.directPa-r.signals.reflectedPa-r.signals.diffractedPa)),0,1e-10,'Pa','Components counted exactly once.')]; %#ok<AGROW>
        checks=[checks;researchtest.check(name,'finite output',double(all(isfinite(y))),1,0,'boolean','No NaN or Inf.')]; %#ok<AGROW>
        checks=[checks;researchtest.check(name,'retained tail residual',norm(y(end-round(.04*fs):end))/norm(y),0,1e-8,'relative','Last 40 ms after all arrivals and finite resampling filter support.')]; %#ok<AGROW>
        checks=[checks;researchtest.check(name,'shared fixed WAV scale',r.output.paPerFullScale,scale,0,'Pa/FS','No per-case or per-component normalization.')]; %#ok<AGROW>
        fields=["direct" "reflected" "diffracted" "final"];
        for component=fields
            file=r.output.audioFiles.(component);
            [digital,fread]=audioread(file); original=r.signals.(component+"Pa");
            checks=[checks;researchtest.check(name,component+" WAV readback",max(abs(digital*scale-original))/max(1,max(abs(original))),0,o.wavRelativeTolerance,'relative','32-bit WAV readback preserves pressure with stored scale.')]; %#ok<AGROW>
            checks=[checks;researchtest.check(name,component+" WAV length",size(digital,1),nt,0,'samples','Full source plus propagation and filter tail.')]; %#ok<AGROW>
            checks=[checks;researchtest.check(name,component+" WAV fs",fread,fs,0,'Hz','Output 16 kHz.')]; %#ok<AGROW>
            checks=[checks;researchtest.check(name,component+" no clipping",double(max(abs(digital))<c.output.clippingHeadroom),1,0,'boolean','Fixed scale; digital peak below configured headroom.')]; %#ok<AGROW>
            manifest=[manifest;table(string(cfg.simulation.id),component,string(file),scale,fs,nt,'VariableNames',manifest.Properties.VariableNames)]; %#ok<AGROW>
        end
        metrics=[metrics;table(name,distance,factor,fs*factor,delay,observedDelay,err,level,drift, ...
            'VariableNames',{'Case','DistanceM','OversampleFactor','ProcessingFs','ExpectedDelaySec','MeasuredDelaySec','RelativeWaveformError','GainErrorDb','LagDriftSamples'})]; %#ok<AGROW>
        one=struct('name',name,'distanceM',distance,'factor',factor,'finalPa',y,'referencePa',refFine,'config',r.config);
        cases=[cases;one]; %#ok<AGROW>
    end
end
checks=[checks;researchtest.row('scope','finite wall real-WAV diffraction and boundary tests','NOT_EVALUATED',NaN,NaN,NaN,'','Next stage C/D/E; no wall is used in this baseline.')];
checks=[checks;researchtest.row('scope','moving BTMS, physical reference, production clicks','NOT_EVALUATED',NaN,NaN,NaN,'','Static free-field PASS cannot certify moving-path or finite-wall validity, nor resolve SEED2 clicks.')];
result.options=o; result.checks=checks; result.metrics=metrics;
result.cases=cases; result.timeSec=t; result.inputPa=padded;
result.rawMono=mono; result.wavManifest=manifest;
result.inputMetadata=struct('InputFile',string(o.inputFile),'SampleRateHz',fs,'Channels',size(raw,2), ...
    'Samples',n,'DurationSec',duration,'BitsPerSample',meta.BitsPerSample, ...
    'PeakDigital',max(abs(raw),[],'all'),'RMSDigital',sqrt(mean(mono.^2)), ...
    'FullScaleSamples',clipCount,'FirstDigital',mono(1),'LastDigital',mono(end), ...
    'AssumedReferenceSPLdB',o.referenceSPLdB,'ReferenceDistanceM',c.audio.referenceDistanceM, ...
    'PaPerFullScale',scale,'OutputDurationSec',nt/fs,'LoopEnabled',false);
end

function y = fourierDelay(x,delaySamples,nout,padding)
%FOURIERDELAY Bandlimited reference [Pa], zero padding limits periodic images.
% Input x [Pa], fractional delay [samples], output count and padding factor.
% Output y [Pa]; Nyquist bin uses the real-valued symmetric convention.
nfft=2^nextpow2(padding*(numel(x)+nout+ceil(delaySamples)));
k=[(0:nfft/2) (-nfft/2+1:-1)]';
h=exp(-2i*pi*k*delaySamples/nfft); h(nfft/2+1)=cos(pi*delaySamples);
z=real(ifft(fft(x,nfft).*h)); y=z(1:nout);
end

function drift = windowLagDrift(x,y,integerDelay,n,fs)
%WINDOWLAGDRIFT Difference [samples] of early/late waveform correlation lags.
% Inputs pressure signals, rounded delay [samples], native count, rate [Hz].
starts=[round(.5*fs)+1,n-round(1.5*fs)]; lag=zeros(1,2);
for j=1:2
    ix=starts(j)+(0:fs-1);
    [v,l]=xcorr(y(ix+integerDelay),x(ix),10); [~,k]=max(abs(v)); lag(j)=l(k);
end
drift=lag(2)-lag(1);
end
