function result=run_finite_wall_audio_tests(cfg,out,id)
%RUN_FINITE_WALL_AUDIO_TESTS Actual-WAV static scenes and four-edge boundaries.
% Inputs CFG, new OUT directory, run ID. Outputs checks, metadata, manifests,
% baseline waveforms and geometry. Point source; no motion or multiple walls.
% Boundary norms use ||source|| * r_ref / boundary-path length at output fs,
% NOT normalization by potentially near-zero shadow-side output pressure.
assert(cfg.outputFs==16000&&mod(cfg.fs,cfg.outputFs)==0,'btms:audioRates','Expected integer processing/output rate ratio.');
info=audioinfo(cfg.inputFile);
c=default_config(); c.audio.inputFile=cfg.inputFile; c.audio.loopInput=false;
c.audio.processingSampleRateHz=cfg.fs; c.audio.sampleRateHz=cfg.outputFs;
c.audio.referenceSPLdB=cfg.audioReferenceSPLdB; c.audio.referenceDistanceM=cfg.audioReferenceDistanceM;
c.simulation.durationSec=info.Duration;
[source,~,sourceInfo]=acoustics.loadSourceAudio(c);
[raw,rawFs]=audioread(cfg.inputFile); raw=mean(raw,2);
wall=btms.rectangleScreen(cfg.screen); C=wall.centerM; n=wall.normal; u=wall.axisU;
S=C-5*n; target=c.physics.referencePressurePa*10^(cfg.audioReferenceSPLdB/20);
sourceOut=resample(source,cfg.outputFs,cfg.fs);
sourceNorm=norm(sourceOut); scale=c.physics.referencePressurePa*10^(cfg.wavFullScaleSPLdB/20);
checks=table(); wavChecks=table(); cases=table(); boundaryMetrics=table();
numericalDiagnostics=table(); examples=struct([]);
add('input','calibrated waveform RMS',sqrt(mean(source.^2)),target,1e-9,'Pa','Full resampled file, assumed reference SPL.');
add('input','not looped',double(sourceInfo.looped),0,0,'boolean','Entire real WAV used once.');
add('input','source duration',numel(source)/cfg.fs,info.Duration,1/cfg.fs,'s','No truncation to a short excerpt.');
assert(max(abs(sourceOut))/scale<.99,'btms:sourceScale','Fixed source scale exceeded.');
sourceFile=fullfile(out,id+"_source.wav");
audiowrite(sourceFile,sourceOut/scale,cfg.outputFs,'BitsPerSample',32,'Comment',sprintf('PaPerFullScale=%.17g; assumed source calibration',scale));
[read,readFs]=audioread(sourceFile);
add('input','source WAV readback',norm(read*scale-sourceOut)/sourceNorm,0,2e-7,'relative','No peak normalization.');
add('input','source WAV fs',readFs,cfg.outputFs,0,'Hz','Reopened WAV.');
wavManifest=table("SOURCE","input",string(sourceFile),scale,cfg.outputFs,numel(sourceOut),max(abs(sourceOut)), ...
    'VariableNames',{'Case','Component','File','PaPerFullScale','FsHz','Samples','PeakPa'});
names=["FREE_FIELD" "SHADOW_CENTER" "SHADOW_OFFSET" "LOS_CLEAR" "REFLECTION_INSIDE" "REFLECTION_OUTSIDE"];
receivers=[C+5*n;C+5*n;cfg.receiverM;C+5*n+6*u;C-3*n+.5*u;C-3*n+6*u];
expectedD=[1 0 0 1 1 1]; expectedR=[0 0 0 0 1 0];
for j=1:numel(names)
    label=names(j); R=receivers(j,:); fprintf('Scene: %s\n',label);
    if j==1,response=freeResponse(S,R,cfg);else,response=btms.screenResponse(wall,S,R,cfg);end
    a=btms.renderStaticAudio(source,response,cfg);
    add(label,'direct visibility',response.ga.directWeight,expectedD(j),0,'weight','Independent scene expectation.');
    add(label,'reflection visibility',response.ga.reflectionWeight,expectedR(j),0,'weight','Finite rectangle reflection point.');
    add(label,'full IR support',double(response.windowComplete),1,0,'boolean','No truncated edge response.');
    add(label,'FFT convolution assembly',a.internalSumRelativeError,0,1e-12,'relative','Convolution of summed IR vs sum of six convolutions.');
    add(label,'output component assembly',norm(a.signals.finalPa-a.signals.directPa-a.signals.reflectedPa-sum(a.edgeSignalsPa,2))/max(norm(a.signals.finalPa),realmin),0,1e-12,'relative','Signed coherent sum at output fs.');
    add(label,'finite pressure',double(all(isfinite(a.signals.finalPa))),1,0,'boolean','No NaN/Inf.');
    add(label,'end tail',norm(a.signals.finalPa(end-round(.02*cfg.outputFs):end))/max(norm(a.signals.finalPa),realmin),0,1e-10,'relative','Last 20 ms after full convolution and extra filter margin.');
    if expectedD(j)==0,add(label,'blocked direct is zero',max(abs(a.signals.directPa)),0,0,'Pa','No direct leakage through opaque rectangle.');end
    if expectedR(j)==0,add(label,'absent reflection is zero',max(abs(a.signals.reflectedPa)),0,0,'Pa','No invalid specular ray.');end
    if j==1
        add(label,'no obstacle diffraction',max(abs(a.signals.diffractedPa)),0,0,'Pa','Free-field negative control.');
        add(label,'single 1/r factor',sum(response.direct),1/norm(R-S),1e-13,'1/m','No extra distance attenuation in renderer.');
        [~,k]=max(response.direct);
        add(label,'IR delay quantization',(k-1)/cfg.fs,norm(R-S)/cfg.c,.5/cfg.fs,'s','Nearest-bin GA delay, same as existing static BTMS discretization.');
    else
        add(label,'four edge waveforms',size(a.edgeSignalsPa,2),4,0,'edges','All four signed contributions retained.');
        add(label,'nonzero diffracted signal',double(norm(a.signals.diffractedPa)>1e-8),1,0,'boolean','Actual real-WAV excitation through BTMS response.');
        Hbins=exp(-2i*pi*cfg.frequencies(:)*response.t.')*response.total;
        for f=1:numel(cfg.frequencies)
            numericalDiagnostics=[numericalDiagnostics;table(label,"IR_bins_vs_continuous_delay_H",cfg.frequencies(f), ...
                abs(Hbins(f)-response.H(f))*norm(R-S), ...
                'VariableNames',{'Case','Diagnostic','FrequencyHz','NormalizedDifference'})]; %#ok<AGROW>
        end
    end
    [a,m,w]=btms.saveStaticAudioCase(a,response,cfg,fullfile(out,'cases'),label);
    wavManifest=[wavManifest;m]; wavChecks=[wavChecks;w]; %#ok<AGROW>
    record(label,response,a);
    examples=[examples;struct('name',label,'response',response,'audio',a)]; %#ok<AGROW>
    if j==2
        add(label,'left right WAV symmetry',norm(a.edgeSignalsPa(:,2)-a.edgeSignalsPa(:,4))/sourceNorm,0,1e-10,'relative to source','Centered geometry.');
        add(label,'top bottom WAV symmetry',norm(a.edgeSignalsPa(:,1)-a.edgeSignalsPa(:,3))/sourceNorm,0,1e-10,'relative to source','Free bottom edge; no ground.');
    end
    if ismember(j,[2 5])
        fine=cfg;fine.quadratureOrder=2*cfg.quadratureOrder;
        q=btms.renderStaticAudio(source,btms.screenResponse(wall,S,R,fine),fine);
        add(label,'doubled quadrature waveform',norm(q.signals.finalPa-a.signals.finalPa)/(sourceNorm*cfg.audioReferenceDistanceM/norm(R-S)),0,cfg.audioQuadratureTolerance,'relative to free-field','64 vs 128 nodes, identical bins and source.');
        % Independent direct conv on a real-WAV excerpt, including all six IRs.
        excerpt=source(1:min(2048,numel(source))); small=btms.renderStaticAudio(excerpt,response,cfg);
        h=[response.direct response.reflected response.edgeIR]*cfg.audioReferenceDistanceM;
        reference=zeros(numel(excerpt)+size(h,1)-1,6);
        for col=1:6,reference(:,col)=conv(excerpt,h(:,col));end
        reference=[reference;zeros(round(cfg.audioTailSec*cfg.fs),6)]; %#ok<AGROW> Small excerpt-only control.
        reference=resample(reference,cfg.outputFs,cfg.fs);
        actual=[small.signals.directPa small.signals.reflectedPa small.edgeSignalsPa];
        add(label,'FFT vs direct linear convolution',norm(actual-reference,'fro')/max(norm(reference,'fro'),realmin),0,1e-11,'relative','Real source excerpt, six components, all convolution samples retained.');
        doubled=btms.renderStaticAudio(2*excerpt,response,cfg);
        add(label,'pressure linearity',norm(doubled.signals.finalPa-2*small.signals.finalPa)/max(norm(small.signals.finalPa),realmin),0,1e-12,'relative','No nonlinear normalization or clipping in renderer.');
        quiet=btms.renderStaticAudio(zeros(size(excerpt)),response,cfg);
        add(label,'silence renderer',norm(quiet.signals.finalPa),0,0,'Pa','Zero excitation; loader silent-file policy is separate.');
    end
end
% All four edges, shadow and specular boundaries. Independent stationary
% responses; never concatenate neighboring snapshots into a moving sound.
for edgeID=1:4
    edge=wall.edges(edgeID); mid=(edge.startM+edge.endM)/2;
    for kind=["shadow" "reflection"]
        if kind=="shadow",normalDistance=5;else,normalDistance=-3;end
        factor=(5+abs(normalDistance))/5;
        R0=C+normalDistance*n+factor*(mid-C);
        label=upper(kind+"_"+edge.name);
        fprintf('Boundary: %s\n',label);
        centerResponse=btms.screenResponse(wall,S,R0,cfg);
        center=btms.renderStaticAudio(source,centerResponse,cfg);
        boundaryLength=norm(S-mid)+norm(R0-mid);
        denominator=sourceNorm*cfg.audioReferenceDistanceM/boundaryLength;
        jumps=zeros(size(cfg.audioBoundaryOffsetsM));
        for ix=1:numel(cfg.audioBoundaryOffsetsM)
            offset=cfg.audioBoundaryOffsetsM(ix);
            plusResponse=btms.screenResponse(wall,S,R0+factor*offset*edge.inward,cfg);
            minusResponse=btms.screenResponse(wall,S,R0-factor*offset*edge.inward,cfg);
            plus=btms.renderStaticAudio(source,plusResponse,cfg);
            minus=btms.renderStaticAudio(source,minusResponse,cfg);
            jumps(ix)=norm(plus.signals.finalPa-minus.signals.finalPa)/denominator;
            gaJump=norm(plus.gaOnlyPa-minus.gaOnlyPa)/denominator;
            meanError=norm(center.signals.finalPa-(plus.signals.finalPa+minus.signals.finalPa)/2)/denominator;
            irJump=norm(plusResponse.total-minusResponse.total,1)*boundaryLength;
            boundaryMetrics=[boundaryMetrics;table(label,edgeID,kind,offset,jumps(ix),gaJump,meanError,irJump, ...
                plusResponse.ga.directWeight,minusResponse.ga.directWeight,plusResponse.ga.reflectionWeight,minusResponse.ga.reflectionWeight, ...
                'VariableNames',{'Case','EdgeID','BoundaryKind','IntersectionOffsetM','TotalWaveformJump','GAOnlyWaveformJump','CenterMeanError','IR_L1_Jump','PlusDirectWeight','MinusDirectWeight','PlusReflectionWeight','MinusReflectionWeight'})]; %#ok<AGROW>
        end
        add(label,'boundary total waveform jump',jumps(end),0,cfg.audioBoundaryTolerance,'relative to boundary ray','Full real WAV at +/-1e-6 m intersection offsets.');
        add(label,'boundary center versus two-sided mean',meanError,0,cfg.audioBoundaryMeanTolerance,'relative to boundary ray','Half-ray convention, no empirical fade.');
        add(label,'boundary convergence',double(jumps(end)<.02*jumps(1)),1,0,'boolean','Final difference less than 2% of difference at largest offset.');
        add(label,'GA-only discontinuity detected',double(gaJump>.5),1,0,'boolean','Negative control must expose omitted diffraction compensation.');
        add(label,'boundary integrated IR continuity',irJump,0,1e-3,'relative to boundary ray','Checks all IR bins, not only source-weighted spectrum.');
        if kind=="shadow",weight=centerResponse.ga.directWeight;else,weight=centerResponse.ga.reflectionWeight;end
        add(label,'center half ray',weight,.5,0,'weight','Single-edge boundary, not a corner.');
        for side=["MINUS" "CENTER" "PLUS"]
            if side=="MINUS",a=minus;r=minusResponse;elseif side=="PLUS",a=plus;r=plusResponse;else,a=center;r=centerResponse;end
            caseName=label+"_"+side;
            [a,m,w]=btms.saveStaticAudioCase(a,r,cfg,fullfile(out,'cases'),caseName);
            wavManifest=[wavManifest;m];wavChecks=[wavChecks;w]; %#ok<AGROW>
            record(caseName,r,a);
        end
        writetable(boundaryMetrics,fullfile(out,'boundary_progress.csv'),'Encoding','UTF-8');
    end
end
checks=[checks;researchtest.row('scope','Binned IR sampling and resampling accuracy','INFO',NaN,NaN,NaN,'','Exact-delay H versus binned-IR H saved as diagnostics; numerical precision work is deferred, not claimed solved.'); ...
    researchtest.row('scope','Moving BTMS and multi-obstacle production integration','NOT_EVALUATED',NaN,NaN,NaN,'','Static positions only; existing dataset generator remains knife-edge.'); ...
    researchtest.row('scope','Independent finite-wall physical reference and corners','NOT_EVALUATED',NaN,NaN,NaN,'','First-order approximation, not full-wave truth; exact corner/coplanar positions remain unsupported.'); ...
    researchtest.row('scope','Subjective quality and original SEED2 clicks','NOT_EVALUATED',NaN,NaN,NaN,'','Saved audio is available for listening; no automatic claim that prior audible problems are fixed.')];
result=struct('config',cfg,'wall',wall,'sourceInfo',sourceInfo,'sourcePaOutput',sourceOut,'originalMono',raw, ...
    'originalFs',rawFs,'checks',checks,'wavChecks',wavChecks,'cases',cases,'boundaryMetrics',boundaryMetrics, ...
    'wavManifest',wavManifest,'numericalDiagnostics',numericalDiagnostics,'examples',examples);
    function add(caseName,name,value,expected,tolerance,unit,detail)
        checks=[checks;researchtest.check(caseName,name,value,expected,tolerance,unit,detail)];
    end
    function record(label,r,a)
        rmsValues=sqrt(mean([a.signals.directPa a.signals.reflectedPa a.signals.diffractedPa a.signals.finalPa].^2,1));
        cases=[cases;table(string(label),r.sourceM(1),r.sourceM(2),r.sourceM(3),r.receiverM(1),r.receiverM(2),r.receiverM(3), ...
            r.ga.directWeight,r.ga.reflectionWeight,r.ga.directLengthM,r.ga.reflectionLengthM,rmsValues(1),rmsValues(2),rmsValues(3),rmsValues(4), ...
            a.output.paPerFullScale,string(a.output.matFile), ...
            'VariableNames',{'Case','SourceX','SourceY','SourceZ','ReceiverX','ReceiverY','ReceiverZ','DirectWeight','ReflectionWeight','DirectLengthM','ReflectionLengthM','DirectRMSPa','ReflectedRMSPa','DiffractedRMSPa','FinalRMSPa','PaPerFullScale','MatFile'})];
    end
end

function r=freeResponse(S,R,cfg)
%FREERESPONSE Analytical static control only, same integrated-bin convention.
% Inputs coordinates [m], cfg. Output direct delta/R [1/m], zero other IRs.
L=norm(R-S); r.t=(0:ceil(cfg.irDuration*cfg.fs))'/cfg.fs;
r.direct=zeros(size(r.t)); k=round(L/cfg.c*cfg.fs)+1;
assert(k<=numel(r.t));r.direct(k)=1/L;
r.reflected=zeros(size(r.t));r.edgeIR=zeros(numel(r.t),4);
r.diffracted=zeros(size(r.t));r.total=r.direct;r.windowComplete=true;
r.sourceM=S;r.receiverM=R;r.model="free_field_binned_delta_control";
r.ga=struct('directWeight',1,'reflectionWeight',0,'directLengthM',L,'reflectionLengthM',NaN,'reflectionPointM',[NaN NaN NaN]);
end
