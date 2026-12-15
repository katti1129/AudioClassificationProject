function cfg=moving_wall_60kmh_config()
%MOVING_WALL_60KMH_CONFIG Speed-only variant of the three published WAV cases.
% Output CFG: stationary wall, original positions [m], velocities [m/s].
cfg=moving_wall_audio_config();
cfg.cases=cfg.cases([2 3 4]);
speed=60/3.6;
for j=1:numel(cfg.cases)
    cfg.cases(j).name=cfg.cases(j).name+"_V060";
    for who=["source" "receiver"]
        v=cfg.cases(j).(who).initialVelocityMps;
        if norm(v)>0,cfg.cases(j).(who).initialVelocityMps=speed*v/norm(v);end
    end
end
cfg.irDuration=1.2; % s: retain long late paths after ~150 m of motion.
cfg.trimConvolutionZeros=true; % Exact zero-tap optimization for long IR windows.
cfg.updateSec=.01; % Same numerical criterion as the previous 10 vs 5 ms test.
% Keep maxMach=.05: 16.6667/343=.04859, no guard is relaxed.
end
