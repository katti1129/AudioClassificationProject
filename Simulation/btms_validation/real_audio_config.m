function o = real_audio_config()
%REAL_AUDIO_CONFIG Settings for real-WAV input and stationary free-field tests.
% Output O: paths, distances [m], rates [Hz], and predeclared tolerances.
% No finite-wall or moving-BTMS validation is claimed by this first stage.
root=fileparts(mfilename('fullpath'));
o.inputFile=fullfile(fileparts(root),'data','input','ambulance.wav');
o.outputDir=fullfile(root,'output');
o.fs=16000;
o.distancesM=[5 10 20];
o.oversampleFactors=[1 2 3]; % 2: production default; 3: existing BTMS IR rate.
o.tailSec=0.1; % In addition to maximum r/c; retain all arrivals/filter tails.
o.levelToleranceDb=0.1;
o.relativeWaveformTolerance=0.01; % 1% RMS error against bandlimited delay.
o.referenceConvergenceTolerance=1e-5;
o.roundtripRelativeTolerance=0.005; % Input up/downsampling only, 0.5%.
o.wavRelativeTolerance=2e-7; % IEEE single WAV roundoff, relative to peak.
o.referenceSPLdB=136; % Inherited production assumption, NOT measured SPL.
o.fullScaleSPLdB=154; % One fixed Pa/full-scale for ALL files and cases.
end
