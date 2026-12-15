function cfg = finite_wall_config()
%FINITE_WALL_CONFIG Stationary, zero-thickness rigid rectangular screen.
% Output cfg: SI units; no ground, transmission, absorption or motion.
cfg=btms_config();
cfg.screen.centerM=[0 0 1.5];
cfg.screen.axisU=[0 1 0];
cfg.screen.axisV=[0 0 1];
cfg.screen.widthM=4;
cfg.screen.heightM=3;
cfg.sourceM=[-5 0 1.5];
cfg.receiverM=[5 0.8 1.8];
cfg.wallBoundaryOffsetsM=[1e-2 1e-3 1e-4 1e-5 1e-6];
cfg.wallQuadratureTolerance=1e-5; % Normalized to inverse source-receiver distance.
cfg.outputDir=fullfile(fileparts(mfilename('fullpath')),'output');
end
