function a=renderStaticAudio(sourcePa,response,cfg)
%RENDERSTATICAUDIO Convolve a calibrated point-source WAV with six static IRs.
% Inputs sourcePa [Pa at reference distance], response from screenResponse
% (integrated IR bins [1/m]), cfg with fs/outputFs [Hz], reference distance [m].
% Output A: direct/reflected/diffracted/final, four edges and GA-only [Pa].
% IR bins already contain delays and geometric spreading. Multiply by the
% reference distance ONCE, never divide by fs, never apply another 1/r or delay.
% Full zero-padded linear FFT convolution; no circular wrap or frame crossfade.
assert(response.windowComplete,'btms:audioIRTruncated','IR window must retain all finite paths.');
assert(response.t(1)==0,'btms:staticOrigin','Static convolution requires a zero-origin IR.');
assert(iscolumn(sourcePa)&&all(isfinite(sourcePa)),'btms:audioInput','Finite column source required.');
h=[response.direct response.reflected response.edgeIR]*cfg.audioReferenceDistanceM;
count=numel(sourcePa)+size(h,1)-1;
nfft=2^nextpow2(count);
z=real(ifft(fft(sourcePa,nfft).*fft(h,nfft),[],1));
z=z(1:count,:);
combined=real(ifft(fft(sourcePa,nfft).*fft(sum(h,2),nfft)));
a.internalSumRelativeError=norm(sum(z,2)-combined(1:count))/max(norm(combined(1:count)),realmin);
% Preserve the entire convolution and filter-decay margin. Polyphase resample
% is the existing approach; its finite-band numerical differences are deferred.
z=[z;zeros(round(cfg.audioTailSec*cfg.fs),6)];
if cfg.outputFs~=cfg.fs
    [p,q]=rat(cfg.outputFs/cfg.fs,1e-12); z=resample(z,p,q);
end
a.sampleRateHz=cfg.outputFs; a.timeSec=(0:size(z,1)-1)'/cfg.outputFs;
a.signals.directPa=z(:,1); a.signals.reflectedPa=z(:,2);
a.edgeSignalsPa=z(:,3:6);
a.signals.diffractedPa=sum(a.edgeSignalsPa,2);
a.gaOnlyPa=a.signals.directPa+a.signals.reflectedPa;
a.signals.finalPa=a.gaOnlyPa+a.signals.diffractedPa;
a.fullConvolutionSamples=count;
a.processingFs=cfg.fs; a.referenceDistanceM=cfg.audioReferenceDistanceM;
a.model=response.model;
end
