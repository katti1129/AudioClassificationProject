function config = knife_edge_pedestrian_config()
%KNIFE_EDGE_PEDESTRIAN_CONFIG One box, ambulance and pedestrian benchmark.
% Output CONFIG reuses default_config; positions [m], velocity [m/s], time [s].
% Same initial trajectories as BTMS BOTH_SHADOW, but Receiver is 1.4 m/s.
% AABB thickness is 1 m, not BTMS's zero-thickness free-bottom screen.
root=fileparts(fileparts(mfilename('fullpath')));
addpath(root);
config=default_config();
info=audioinfo(config.audio.inputFile);
config.simulation.durationSec=info.Duration+1.2+.05;
config.simulation.geometryTimeStepSec=.01;
config.audio.sampleRateHz=16000;
config.audio.internalOversampleFactor=3; % 48 kHz, matching BTMS audio rate.
config.audio.loopInput=false;
config.source.initialPositionM=[-5 -3.5 1.5];
config.source.initialVelocityMps=[0 60/3.6 0];
config.source.accelerationMps2=[0 0 0];
config.receiver.initialPositionM=[5 -2.5 1.5];
config.receiver.initialVelocityMps=[0 1.4 0];
config.receiver.accelerationMps2=[0 0 0];
box=researchtest.box(1,[0 0],1,4,3); % x thickness, y span, z height [m].
box.pressureReflectionCoefficient=1;
config.obstacle.enabled=true;
config.obstacle.count=1;
config.obstacle.seed=1; % Recorded; placement is manual, so no RNG is used.
config.obstacle.manualObstacles=box;
config.reflection.enabled=true;
config.reflection.planes=struct([]); % No ground reflection, as in BTMS tests.
config.reflection.obstacleFacesEnabled=true;
config.diffraction.enabled=true;
config.output.rootDir=fullfile(root,'data','output','knife_edge_pedestrian');
config.output.writeMat=true;
config.output.writeComponentWav=true;
config.output.writeExcel=false;
config.output.writeFigures=false; % Dedicated comparison figures instead.
config.output.overwrite=false;
config.output.wavClippingPolicy="error";
config.metadata.notes="Single 1x4x3 m AABB; Source 60 km/h, Receiver 1.4 m/s in +y; geometry convergence only, not measured accuracy";
end
