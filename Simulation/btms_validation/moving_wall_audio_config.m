function cfg=moving_wall_audio_config()
%MOVING_WALL_AUDIO_CONFIG Low-Mach, single-wall moving BTMS experiment.
% Output CFG: positions [m], velocity [m/s], acceleration [m/s^2], time [s].
% This is an explicitly approximate delay-aligned, frozen-geometry model.
cfg=finite_wall_audio_config();
cfg.frequencies=1000; % One transfer diagnostic; broadband audio uses all IR bins.
cfg.updateSec=.01;
cfg.maxMach=.05; % Scope guard, NOT an error guarantee or fitted coefficient.
cfg.runExistingRegressions=true;
cfg.convergenceTolerance=.01; % Engineering NRMSE target, not physical truth.
cfg.testDurationSec=2;
cfg.cases=struct('name',{},'source',{},'receiver',{},'wallEnabled',{});
add('SOURCE_APPROACH',[-8 6 1.5],[.5 0 0],[0 0 0],[5 6 1.5],[0 0 0],[0 0 0]);
add('SOURCE_SHADOW',[-5 -6 1.5],[0 1.4 0],[0 0 0],[5 0 1.5],[0 0 0],[0 0 0]);
add('RECEIVER_SHADOW',[-5 0 1.5],[0 0 0],[0 0 0],[5 -6 1.5],[0 1.4 0],[0 0 0]);
add('BOTH_SHADOW',[-5 -3.5 1.5],[0 .9 0],[0 0 0],[5 -2.5 1.5],[0 .5 0],[0 0 0]);
add('RECEIVER_REFLECTION',[-5 0 1.5],[0 0 0],[0 0 0],[-3 -5 1.5],[0 1.1 0],[0 0 0]);
add('BOTH_ACCELERATING',[-5 -3.5 1.5],[0 .5 0],[0 .06 0],[5 -2.5 1.5],[0 .5 0],[0 0 0]);
    function add(name,s,vs,as,r,vr,ar)
        e=struct('initialPositionM',s,'initialVelocityMps',vs,'accelerationMps2',as);
        f=struct('initialPositionM',r,'initialVelocityMps',vr,'accelerationMps2',ar);
        cfg.cases(end+1)=struct('name',string(name),'source',e,'receiver',f,'wallEnabled',true);
    end
end
