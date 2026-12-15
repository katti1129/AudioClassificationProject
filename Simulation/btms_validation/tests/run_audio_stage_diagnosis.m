function result = run_audio_stage_diagnosis(o,out,id)
%RUN_AUDIO_STAGE_DIAGNOSIS Stage and one-factor replacement experiments.
% Inputs options O, new output folder OUT, ID. Output tables and signals.
% Pressure [Pa], distances [m], delays [s], frequency [Hz]. All comparisons
% use the full real recording, no loops/fades/individual peak normalization.
% Fourier references represent ideal bandlimited operations on a zero-extended
% sampled signal, not experimental ground truth. Padding convergence is tested.
% References with sharp spectral cutoffs have long noncausal tails; endpoint
% regions are explicitly reported rather than mistaken for propagation errors.
[raw,fs]=audioread(o.inputFile); x=mean(raw,2); n=numel(x);
assert(fs==o.fs && n>3*fs,'diagnosis:input','Requires native 16 kHz WAV longer than 3 s.');
c=default_config(); target=c.physics.referencePressurePa*10^(o.referenceSPLdB/20);
k0=target/sqrt(mean(x.^2)); source=x*k0;
nt=n+ceil((max(o.distancesM)/c.physics.soundSpeedMps+o.tailSec)*fs);
native=fit(source,nt); checks=table(); stages=table(); bands=table(); regions=table();
calibration=table(); ablation=table(); examples=struct([]);
c.audio.inputFile=o.inputFile; c.audio.sampleRateHz=fs;
c.audio.referenceSPLdB=o.referenceSPLdB; c.audio.loopInput=false;
c.simulation.durationSec=nt/fs;
c.source.initialPositionM=[0 0 1.5]; c.source.initialVelocityMps=[0 0 0]; c.source.accelerationMps2=[0 0 0];
c.receiver.initialVelocityMps=[0 0 0]; c.receiver.accelerationMps2=[0 0 0];
c.obstacle.enabled=false; c.reflection.enabled=false; c.diffraction.enabled=false;
c.output.rootDir=fullfile(out,'pipeline_replay'); c.output.overwrite=false;
c.output.writeMat=false; c.output.writeExcel=false; c.output.writeFigures=false;
c.output.writeComponentWav=false;
for factor=o.oversampleFactors
    fprintf('Internal rate: %g Hz\n',fs*factor);
    cfg=c; cfg.audio.processingSampleRateHz=fs*factor;
    cfg.audio.internalOversampleFactor=factor;
    [loaded,tHigh,info]=acoustics.loadSourceAudio(cfg);
    if factor==1, up=x; else, up=resample(x,factor,1); end
    kp=target/sqrt(mean(up.^2)); fixed=fit(up*k0,nt*factor);
    expectedLoaded=fit(up*kp,nt*factor);
    label="OS"+factor;
    checks=[checks;researchtest.check(label,'loader reconstruction',norm(loaded-expectedLoaded)/norm(loaded),0,1e-12,'relative','Existing RMS calibration, resampling and zero padding exactly reproduced.')]; %#ok<AGROW>
    if factor==1
        checks=[checks;researchtest.check(label,'RMS-only scalar mapping',norm(loaded-native)/norm(native),0,1e-12,'relative','No resampling or propagation.')]; %#ok<AGROW>
    end
    gainDb=20*log10(kp/k0);
    calibration=[calibration;table(factor,fs*factor,sqrt(mean(x.^2)),sqrt(mean(up.^2)),k0,kp,gainDb, ...
        'VariableNames',{'Factor','InternalFsHz','NativeRMS','ResampledRMS','FixedPaPerDigital','ProductionPaPerDigital','CalibrationGainChangeDb'})]; %#ok<AGROW>
    % Independent input interpolation: Fourier zero-padding (interpft), not FIR resample.
    upRef=fftUp(source,factor,nt*factor,o.referencePadding);
    upRefCheck=fftUp(source,factor,nt*factor,o.referencePaddingCheck);
    checks=[checks;researchtest.check(label,'input reference convergence',rel(upRef,upRefCheck),0,o.stageReferenceTolerance,'relative','Fourier interpolation, padding 4 vs 8.')]; %#ok<AGROW>
    add(label,'input_resample_fixed_gain',factor,NaN,fixed,upRefCheck,fs*factor,0,n*factor);
    add(label,'calibration_scalar_only',factor,NaN,loaded,fixed,fs*factor,0,n*factor);
    roundFixed=downDefault(fixed,factor,nt);
    roundProduction=downDefault(loaded,factor,nt);
    add(label,'roundtrip_fixed_gain',factor,NaN,roundFixed,native,fs,0,n);
    add(label,'roundtrip_production_gain',factor,NaN,roundProduction,native,fs,0,n);
    for distance=o.distancesM
        label="R"+distance+"m_OS"+factor; fprintf('  %s\n',label);
        cfg.receiver.initialPositionM=[distance 0 1.5];
        cfg.simulation.id=id+"_"+label;
        delay=distance/c.physics.soundSpeedMps; gain=c.audio.referenceDistanceM/distance;
        path=acoustics.solveDirectPath(cfg.source,cfg.receiver,tHigh,c.physics.soundSpeedMps,cfg.solver);
        direct=acoustics.synthesizeDirect(loaded,tHigh,path,c.audio.referenceDistanceM,c.physics.minimumDistanceM,true(size(tHigh)));
        baseline=downDefault(direct,factor,nt);
        full=acoustics.runSimulation(cfg);
        checks=[checks;researchtest.check(label,'fresh full-pipeline reproduction',rel(baseline,full.signals.finalPa),0,1e-12,'relative','Independent stage orchestration equals unchanged runSimulation output.')]; %#ok<AGROW>
        ref=fftDelay(source,delay*fs,nt,o.referencePadding)*gain;
        refCheck=fftDelay(source,delay*fs,nt,o.referencePaddingCheck)*gain;
        checks=[checks;researchtest.check(label,'native delay reference convergence',rel(ref,refCheck),0,o.stageReferenceTolerance,'relative','Padding 4 vs 8, same bandlimited convention.')]; %#ok<AGROW>
        delayedRef=fftDelay(loaded,delay*fs*factor,nt*factor,o.referencePadding)*gain;
        delayedRefCheck=fftDelay(loaded,delay*fs*factor,nt*factor,o.referencePaddingCheck)*gain;
        checks=[checks;researchtest.check(label,'high-rate delay reference convergence',rel(delayedRef,delayedRefCheck),0,o.stageReferenceTolerance,'relative','Same loaded signal for linear and Fourier delay.')]; %#ok<AGROW>
        outputRef=fftDown(direct,factor,nt,o.referencePadding);
        outputRefCheck=fftDown(direct,factor,nt,o.referencePaddingCheck);
        checks=[checks;researchtest.check(label,'output reference convergence',rel(outputRef,outputRefCheck),0,o.stageReferenceTolerance,'relative','Ideal lowpass then decimation, padding 4 vs 8.')]; %#ok<AGROW>
        add(label,'delay_interpolation_only',factor,distance,direct,delayedRefCheck,fs*factor,delay,n*factor);
        add(label,'output_resample_only',factor,distance,baseline,outputRefCheck,fs,delay,n);
        % Only one production operation is replaced at a time. In input-only
        % replacement the production gain kp is held fixed, not recalculated.
        inputOnly=acoustics.synthesizeDirect(upRefCheck*(kp/k0),tHigh,path, ...
            c.audio.referenceDistanceM,c.physics.minimumDistanceM,true(size(tHigh)));
        fixedOnly=acoustics.synthesizeDirect(fixed,tHigh,path,c.audio.referenceDistanceM, ...
            c.physics.minimumDistanceM,true(size(tHigh)));
        variants=[baseline,downDefault(inputOnly,factor,nt),downDefault(fixedOnly,factor,nt), ...
            downDefault(delayedRefCheck,factor,nt),outputRefCheck];
        variantNames=["production" "replace_input_only" "fix_calibration_only" "replace_delay_only" "replace_output_only"];
        % Joint diagnostic reference chain: independent idealized input/delay/output.
        allHigh=fftDelay(upRefCheck,delay*fs*factor,nt*factor,o.referencePaddingCheck)*gain;
        variants(:,end+1)=fftDown(allHigh,factor,nt,o.referencePaddingCheck);
        variantNames(end+1)="replace_all";
        baseError=rel(baseline,refCheck);
        for j=1:numel(variantNames)
            add(label,variantNames(j),factor,distance,variants(:,j),refCheck,fs,delay,n);
            e=rel(variants(:,j),refCheck);
            ablation=[ablation;table(label,factor,distance,variantNames(j),e,100*(baseError-e), ...
                'VariableNames',{'Case','Factor','DistanceM','Variant','RelativeError','ReductionPercentagePoints'})]; %#ok<AGROW>
        end
        checks=[checks;researchtest.check(label,'production waveform acceptance',baseError,0,o.relativeWaveformTolerance,'relative','Previous 1% engineering criterion unchanged; failure is not an audible-click diagnosis.')]; %#ok<AGROW>
        % Integer-delay control uses unchanged synthesis; floating-time arithmetic
        % is allowed a tiny roundoff residual, without changing physical code.
        integer=round(delay*fs*factor); p=path;
        p.emissionTimeSec=tHigh-integer/(fs*factor);
        shifted=acoustics.synthesizeDirect(loaded,tHigh,p,c.audio.referenceDistanceM,c.physics.minimumDistanceM,true(size(tHigh)));
        exact=[zeros(integer,1);loaded(1:end-integer)]*gain;
        checks=[checks;researchtest.check(label,'integer-delay waveform',rel(shifted,exact),0,1e-9,'relative','Same distance gain; artificial integer timing control, not a new physical geometry.')]; %#ok<AGROW>
        examples=[examples;struct('name',label,'factor',factor,'distanceM',distance, ...
            'timeSec',(0:nt-1)'/fs,'signals',variants,'referencePa',refCheck,'variantNames',variantNames)]; %#ok<AGROW>
        writetable(stages,fullfile(out,'progress_stages.csv'),'Encoding','UTF-8');
    end
end
[tones,toneChecks]=toneControl(o,c); checks=[checks;toneChecks];
checks=[checks;researchtest.row('scope','audibility, moving paths and BTMS','NOT_EVALUATED',NaN,NaN,NaN,'','Static digital-processing diagnosis only; no clipping/click causation or physical-validation claim.')];
result=struct('options',o,'checks',checks,'stages',stages,'bands',bands,'regions',regions, ...
    'calibration',calibration,'tones',tones,'ablation',ablation,'examples',examples, ...
    'inputFile',string(o.inputFile),'inputSamples',n,'inputFs',fs,'sourcePa',source,'config',c);
% Hash current input and relevant implementation to identify the exact experiment.
files=[string(o.inputFile);string(fullfile(fileparts(fileparts(mfilename('fullpath'))),'real_audio_config.m')); ...
    string(which('acoustics.loadSourceAudio'));string(which('acoustics.synthesizeDirect')); ...
    string(which('acoustics.runSimulation'));string(mfilename('fullpath')+".m")];
inventory=table();
for j=1:numel(files)
    fid=fopen(files(j),'rb'); assert(fid>=0); closer=onCleanup(@()fclose(fid));
    bytes=fread(fid,Inf,'*uint8'); clear closer;
    md=java.security.MessageDigest.getInstance('SHA-256'); md.update(bytes);
    sha=lower(reshape(dec2hex(typecast(md.digest(),'uint8'),2).',1,[]));
    inventory=[inventory;table(files(j),string(sha),'VariableNames',{'File','SHA256'})]; %#ok<AGROW>
end
result.inventory=inventory; writetable(inventory,fullfile(out,'code_inventory.csv'),'Encoding','UTF-8');

    function add(caseName,stage,factor,distance,y,reference,rate,onset,activeCount)
        %ADD Append full, band and endpoint diagnostics for a paired signal.
        [s,b,g]=metrics(caseName,stage,factor,distance,y,reference,rate,onset,activeCount,o);
        stages=[stages;s]; bands=[bands;b]; regions=[regions;g];
    end
end

function y=fit(x,n)
%FIT Zero-pad or trim to N samples; input/output pressure or digital samples.
y=zeros(n,1); k=min(n,numel(x)); y(1:k)=x(1:k);
end

function e=rel(y,r)
%REL Relative L2 waveform error, dimensionless; reference must be nonzero.
e=norm(y-r)/max(norm(r),realmin);
end

function y=downDefault(x,factor,n)
%DOWNDEFAULT Reproduce production FIR rate conversion and target-length fit.
if factor==1, y=fit(x,n); else, y=fit(resample(x,1,factor),n); end
end

function y=fftUp(x,factor,n,padding)
%FFTUP Independent ideal bandlimited interpolation by DFT zero-padding.
% Input/output [Pa]; factor integer. interpft splits the real Nyquist bin.
if factor==1, y=fit(x,n); return; end
nfft=2^nextpow2(padding*max(numel(x),ceil(n/factor)));
z=interpft(fit(x,nfft),nfft*factor); y=real(z(1:n));
end

function y=fftDelay(x,d,n,padding)
%FFTDELAY Independent fractional delay D samples, zero-extended input [Pa].
% Symmetric real Nyquist convention; periodic images checked by padding sweep.
nfft=2^nextpow2(padding*(max(numel(x),n)+ceil(abs(d))+1));
k=[0:nfft/2 -nfft/2+1:-1]'; h=exp(-2i*pi*k*d/nfft);
h(nfft/2+1)=cos(pi*d);
z=real(ifft(fft(x,nfft).*h)); y=z(1:n);
end

function y=fftDown(x,factor,n,padding)
%FFTDOWN Ideal brick-wall lowpass then decimation, separate from FIR resample.
% Input/output [Pa]. Half weight at target Nyquist; filter is noncausal.
if factor==1, y=fit(x,n); return; end
nfft=factor*2^nextpow2(padding*max(ceil(numel(x)/factor),n));
k=[0:nfft/2 -nfft/2+1:-1]'; cutoff=nfft/(2*factor);
h=double(abs(k)<cutoff)+.5*double(abs(k)==cutoff);
z=real(ifft(fft(x,nfft).*h)); y=z(1:factor:factor*n);
end

function [s,b,g]=metrics(label,stage,factor,distance,y,r,fs,onset,activeCount,o)
%METRICS Full-signal/FFT-band/time-region errors; never normalize saved audio.
% Fitted gain alpha maps reference to y; shape error removes only this scalar.
e=y-r; den=sum(r.^2); alpha=(r'*y)/den;
gain=20*log10(norm(y)/norm(r)); shape=norm(y-alpha*r)/norm(r);
s=table(string(label),string(stage),factor,distance,fs,rel(y,r),gain,alpha,shape, ...
    sqrt(mean(e.^2)),'VariableNames',{'Case','Stage','Factor','DistanceM','FsHz','RelativeError','GainErrorDb','FittedGain','GainRemovedError','ErrorRMSPa'});
N=numel(y); E=abs(fft(e)).^2; R=abs(fft(r)).^2;
freq=(0:N-1)'*fs/N; freq=min(freq,fs-freq);
edges=o.bandEdgesHz;
if fs/2>edges(end), edges(end+1)=fs/2; end
b=table();
for k=1:numel(edges)-1
    mask=freq>=edges(k)&freq<edges(k+1);
    if k==numel(edges)-1, mask=freq>=edges(k)&freq<=edges(k+1); end
    er=sum(E(mask)); rr=sum(R(mask)); fraction=rr/sum(R);
    relative=NaN; if fraction>=1e-8, relative=sqrt(er/rr); end
    share=0; if sum(E)>0, share=er/sum(E); end
    b=[b;table(string(label),string(stage),factor,distance,edges(k),edges(k+1), ...
        fraction,relative,sqrt(er/sum(R)),share,sqrt(er)/N, ...
        'VariableNames',{'Case','Stage','Factor','DistanceM','LowHz','HighHz','ReferenceEnergyFraction','BandRelativeError','ErrorRelativeToFullReference','FractionOfErrorEnergy','BandErrorRMSPa'})]; %#ok<AGROW>
end
t=(0:N-1)'/fs; finish=onset+activeCount/fs; w=o.edgeRegionSec;
masks={t<onset-w,abs(t-onset)<=w,t>onset+w&t<finish-w,abs(t-finish)<=w,t>finish+w};
names=["before" "start_50ms" "interior" "end_50ms" "after"];
g=table();
for k=1:numel(masks)
    mask=masks{k}; rr=sum(r(mask).^2); er=sum(e(mask).^2);
    relative=NaN; if rr/den>=1e-8,relative=sqrt(er/rr);end
    g=[g;table(string(label),string(stage),factor,distance,names(k),nnz(mask),relative, ...
        sqrt(er/den),er/max(sum(e.^2),realmin), ...
        'VariableNames',{'Case','Stage','Factor','DistanceM','Region','Samples','RegionRelativeError','ErrorRelativeToFullReference','FractionOfErrorEnergy'})]; %#ok<AGROW>
end
end

function [rows,checks]=toneControl(o,c)
%TONECONTROL Test actual linear interpolation vs exact delayed sinusoid.
% Outputs tone table and analytic-response checks. No resampling/calibration.
% For d=k+a, H=e^(-i*w*k)*[(1-a)+a*e^(-i*w)], relative to e^(-i*w*d).
rows=table(); checks=table();
for factor=o.oversampleFactors
    fs=o.fs*factor; t=(0:2*fs-1)'/fs;
    integer=round(.02*fs);
    for a=o.fractionalDelays
        d=integer+a; p=struct('emissionTimeSec',t-d/fs,'distanceM',ones(size(t)),'valid',true(size(t)));
        keep=t>.25&t<1.75;
        for f=o.toneFrequenciesHz
            x=sin(2*pi*f*t);
            y=acoustics.synthesizeDirect(x,t,p,1,c.physics.minimumDistanceM,true(size(t)));
            theta=2*pi*f*(t(keep)-d/fs); A=[sin(theta) cos(theta)];
            coef=A\y(keep); measured=coef(1)+1i*coef(2);
            expected=exp(2i*pi*f*a/fs)*((1-a)+a*exp(-2i*pi*f/fs));
            rows=[rows;table(factor,fs,f,a,20*log10(abs(measured)),angle(measured)*180/pi, ...
                20*log10(abs(expected)),angle(expected)*180/pi,abs(measured-expected), ...
                'VariableNames',{'Factor','FsHz','ToneHz','FractionalSamples','GainDb','PhaseErrorDeg','AnalyticalGainDb','AnalyticalPhaseDeg','ComplexDifference'})]; %#ok<AGROW>
        end
    end
    subset=rows(rows.Factor==factor,:);
    checks=[checks;researchtest.check("tones_OS"+factor,'linear-interpolator transfer',max(subset.ComplexDifference),0,1e-8,'relative','Measured amplitude and phase equal analytical interpolation response, including integer-delay control.')]; %#ok<AGROW>
end
end
