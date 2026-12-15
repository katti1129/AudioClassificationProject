function a=renderMovingAudio(sourcePa,scene,cfg)
%RENDERMOVINGAUDIO Delay-aligned time-varying convolution, low-Mach approximation.
% Inputs: calibrated SOURCEPA [Pa], SCENE source/receiver trajectories and wall
% flag, CFG rates [Hz], updateSec [s], rigid screen. Output A pressure signals,
% per-edge signals, retarded-time diagnostics, frame geometry and metadata.
% At node t_j solve tau_j+|R(t_j)-S(tau_j)|/c=t_j and freeze S(tau_j),R(t_j).
% Integrate bins at physical delay o_j+k/fs with o_j=d_j-d_0, then evaluate
% y(t)=sum_j w_j(t) sum_k h_j[k] s(tau(t)+d_j-o_j-k/fs)*r_ref.
% Align BEFORE integration: this avoids moving an already quantized impulse
% between bins as the reference distance changes. At zero speed o_j=0.
% w_j are linear interpolation basis functions (partition of unity), NOT an
% acoustic fade. ALL six signed components share weights, delays and sampling.
% This aligns the propagation delay before interpolating filters, unlike
% crossfading independently delayed finished WAVs. No extra Doppler or 1/r.
% Limitations: source is frozen over the edge response's excess-delay spread;
% no exact moving Green function or moving-monopole amplitude Jacobian.
% Static BTMS theory: Calamia/Svensson 2007 DOI 10.1155/2007/63560.
% The temporal extension here is an engineering approximation, not that paper's proof.
assert(iscolumn(sourcePa)&&all(isfinite(sourcePa)));
assert(cfg.updateSec>0&&cfg.fs>0&&cfg.outputFs>0);
base=default_config(); wall=btms.rectangleScreen(cfg.screen);
n=numel(sourcePa)+ceil(cfg.irDuration*cfg.fs)+round(cfg.audioTailSec*cfg.fs);
t=(0:n-1)'/cfg.fs;
p=acoustics.solveDirectPath(scene.source,scene.receiver,t,cfg.c,base.solver);
assert(all(p.valid),'btms:movingRetarded','Invalid retarded-time solution.');
mach=max([vecnorm(p.sourceVelocityMps,2,2);vecnorm(p.receiverVelocityMps,2,2)])/cfg.c;
assert(mach<=cfg.maxMach,'btms:movingMach','Outside declared low-Mach scope.');
assert(min(p.distanceM)>.5,'btms:movingNearField','Point-source distance must exceed 0.5 m.');
nodes=unique([0:cfg.updateSec:t(end),t(end)]).';
pn=acoustics.solveDirectPath(scene.source,scene.receiver,nodes,cfg.c,base.solver);
z=zeros(n,6); weights=zeros(n,1);
stats=zeros(numel(nodes),8);
for j=1:numel(nodes)
    S=pn.sourcePositionM(j,:); R=pn.receiverPositionM(j,:);
    origin=pn.delaySec(j)-pn.delaySec(1);
    frameCfg=cfg;frameCfg.irTimeOriginSec=origin;
    if scene.wallEnabled
        response=btms.screenResponse(wall,S,R,frameCfg);
        assert(response.windowComplete,'btms:movingIR','Increase irDuration: an edge tail is truncated.');
        h=[response.direct response.reflected response.edgeIR]*cfg.audioReferenceDistanceM;
        wd=response.ga.directWeight; wr=response.ga.reflectionWeight;
        last=max([response.edgeResponses.lastArrival]);
    else
        h=zeros(ceil(cfg.irDuration*cfg.fs)+1,6);
        ix=round((pn.delaySec(j)-origin)*cfg.fs)+1;
        assert(ix<=size(h,1),'btms:movingIR','Increase irDuration.');
        h(ix,1)=cfg.audioReferenceDistanceM/pn.distanceM(j);
        wd=1; wr=0; last=pn.delaySec(j);
    end
    assert(last<=cfg.irDuration,'btms:movingTail','Increase irDuration to contain all physical path delays.');
    left=nodes(max(1,j-1)); right=nodes(min(numel(nodes),j+1));
    ii=find(t>=left & t<=right); tt=t(ii);
    w=ones(size(tt));
    if j>1,lo=tt<=nodes(j);w(lo)=(tt(lo)-left)/(nodes(j)-left);end
    if j<numel(nodes),hi=tt>=nodes(j);w(hi)=(right-tt(hi))/(right-nodes(j));end
    % Evaluate only the local convolution needed by this interpolation basis.
    query=p.emissionTimeSec(ii)+pn.delaySec(j)-origin;
    if isfield(cfg,'trimConvolutionZeros') && cfg.trimConvolutionZeros
        % Exact computational optimization: trim only identically zero taps
        % per component, compensating their index in the query time. No gate,
        % approximation, relative threshold or physical model change.
        v=zeros(numel(ii),6);
        for col=1:6
            occupied=find(h(:,col)~=0);
            if isempty(occupied),continue;end
            hc=h(occupied(1):occupied(end),col);
            qc=query-(occupied(1)-1)/cfg.fs;
            v(:,col)=localConvolution(sourcePa,hc,qc,cfg.fs);
        end
    else
    first=floor(min(query)*cfg.fs)-size(h,1)-2;
    final=ceil(max(query)*cfg.fs)+2;
    indices=(first:final)'; x=zeros(size(indices));
    keep=indices>=0&indices<numel(sourcePa);x(keep)=sourcePa(indices(keep)+1);
    count=numel(x)+size(h,1)-1; nf=2^nextpow2(count);
    local=real(ifft(fft(x,nf).*fft(h,nf),[],1));
    q=query*cfg.fs-first+1;
    v=interp1((1:count)',local(1:count,:),q,'linear',0);
    end
    z(ii,:)=z(ii,:)+w.*v;weights(ii)=weights(ii)+w;
    spread=max(0,last-pn.delaySec(j));
    stats(j,:)=[nodes(j),pn.delaySec(j),wd,wr,spread, ...
        norm(pn.sourceVelocityMps(j,:))*spread, pn.distanceM(j),pn.dopplerFactor(j)];
    if mod(j,100)==0,fprintf('  %s frames %d/%d\n',scene.name,j,numel(nodes));end
end
a.partitionError=max(abs(weights-1));
if cfg.outputFs~=cfg.fs,z=resample(z,cfg.outputFs,cfg.fs);end
a.sampleRateHz=cfg.outputFs;a.timeSec=(0:size(z,1)-1)'/cfg.outputFs;
a.signals.directPa=z(:,1);a.signals.reflectedPa=z(:,2);
a.edgeSignalsPa=z(:,3:6);a.signals.diffractedPa=sum(z(:,3:6),2);
a.gaOnlyPa=sum(z(:,1:2),2);a.signals.finalPa=sum(z,2);
a.frames=array2table(stats,'VariableNames',{'TimeSec','AnchorDelaySec','DirectWeight','ReflectionWeight', ...
    'ExcessDelaySec','FrozenSourceDisplacementM','DistanceM','AnchorDoppler'});
stride=max(1,round(cfg.fs/1000)); kk=1:stride:numel(t);
a.kinematics=table(t(kk),p.emissionTimeSec(kk),p.distanceM(kk),p.dopplerFactor(kk),p.residualSec(kk), ...
    'VariableNames',{'TimeSec','EmissionTimeSec','DistanceM','DopplerFactor','ResidualSec'});
a.maximumRetardedResidualSec=max(abs(p.residualSec));
a.minimumEmissionStepSec=min(diff(p.emissionTimeSec));a.maximumMach=mach;
a.processingFs=cfg.fs;a.config=cfg;a.scene=scene;
a.model="quasi_static_delay_aligned_four_edge_BTMS";
a.physicallyValidated=false;
end

function v=localConvolution(source,h,query,fs)
%LOCALCONVOLUTION Exact local linear FFT convolution at fractional times [s].
% Input calibrated SOURCE, integrated H; output queried pressure contribution.
first=floor(min(query)*fs)-numel(h)-2;last=ceil(max(query)*fs)+2;
indices=(first:last)';x=zeros(size(indices));
valid=indices>=0&indices<numel(source);x(valid)=source(indices(valid)+1);
count=numel(x)+numel(h)-1;nf=2^nextpow2(count);
y=real(ifft(fft(x,nf).*fft(h,nf)));
v=interp1((1:count)',y(1:count),query*fs-first+1,'linear',0);
end
