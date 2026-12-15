function cfg=finite_wall_audio_config()
%FINITE_WALL_AUDIO_CONFIG Real-WAV stationary first-order BTMS validation.
% Output CFG: geometry [m], sound speed [m/s], sample rates [Hz], time [s].
cfg=finite_wall_config();
root=fileparts(mfilename('fullpath'));
cfg.inputFile=fullfile(fileparts(root),'data','input','ambulance.wav');
cfg.outputFs=16000; % Existing BTMS integrated IR bins remain at 48 kHz.
cfg.frequencies=[125 500 1000 2000 4000 6000 7800];
cfg.audioReferenceSPLdB=136; % Assumed, not measured, RMS level at 1 m.
cfg.audioReferenceDistanceM=1;
cfg.wavFullScaleSPLdB=154; % Fixed across source, all cases and components.
cfg.audioTailSec=.05; % Extra zeros beyond FULL linear convolution support.
cfg.audioBoundaryOffsetsM=[1e-3 1e-4 1e-5 1e-6];
cfg.audioBoundaryTolerance=1e-3; % Relative to source norm / boundary path length.
cfg.audioBoundaryMeanTolerance=1e-4;
cfg.audioQuadratureTolerance=1e-4;
cfg.runExistingRegressions=true;
end
