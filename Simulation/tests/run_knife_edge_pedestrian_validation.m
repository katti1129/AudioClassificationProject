function report = run_knife_edge_pedestrian_validation()
%RUN_KNIFE_EDGE_PEDESTRIAN_VALIDATION BTMS-style audits of the existing engine.
% Input: none; settings in knife_edge_pedestrian_config.m.
% Output REPORT contains checks and a unique output directory with WAV/CSV/MAT/PNG.
% Full real WAV, 10/5/2.5 ms geometry updates, 1% relative L2 tolerance.
% Windows centered on the same coarse-grid shadow events use |t-te|<0.05 s.
% Unlike BTMS, all three runs use the full source and full observation interval.
% This function does not modify the +acoustics production model or thresholds.
root=fileparts(fileparts(mfilename('fullpath')));addpath(root,fileparts(mfilename('fullpath')));
config=knife_edge_pedestrian_config();
stamp=char(datetime('now','Format','yyyyMMdd_HHmmss_SSS'));
out=fullfile(config.output.rootDir,['KE_PED_' stamp]);
assert(~isfolder(out),'validation:OutputExists','Refusing to overwrite existing experiment.');
mkdir(out);config.output.rootDir=out;
save(fullfile(out,'settings.mat'),'config');
inventory=codeInventory(root);writetable(inventory,fullfile(out,'code_inventory_before.csv'));
checks=analyticControls(config);diagnostics=table();wavChecks=table();manifest=table();
steps=[.01 .005 .0025];labels=["STEP_10MS","STEP_5MS","STEP_2P5MS"];
runs=cell(3,1);boundaryTimes=[];convergence=table();components=table();boundary=table();
opts=research_validation_config();
for j=1:3
    c=config;c.simulation.id="KE_S060_R1p4_"+labels(j);
    c.simulation.geometryTimeStepSec=steps(j);
    fprintf('Starting %s: one box, Source 60 km/h, Receiver 1.4 m/s\n',labels(j));
    timer=tic;r=acoustics.runSimulation(c);elapsed=toc(timer);runs{j}=r;
    fprintf('Completed %s in %.2f seconds\n',labels(j),elapsed);
    [oldChecks,detail]=measure_signal_and_path_quality(r,opts,labels(j));
    diagnostics=[diagnostics;oldChecks]; %#ok<AGROW>
    writetable(detail.events,fullfile(r.output.directory,'gate_events.csv'));
    writetable(table(r.obstruction.timeSec,r.obstruction.blocked, ...
        'VariableNames',{'TimeSec','DirectBlocked'}),fullfile(r.output.directory,'visibility.csv'));
    d=r.diffraction;
    writetable(table(d.analysisTimeSec,d.active,d.pathKey,d.pathLengthM,d.emissionTimeSec,d.residualSec, ...
        'VariableNames',{'TimeSec','Active','PathKey','PathLengthM','EmissionTimeSec','ResidualSec'}), ...
        fullfile(r.output.directory,'diffraction_paths.csv'));
    add(labels(j),'one obstacle',numel(r.obstacles),1,0,'count','Manual deterministic AABB.');
    add(labels(j),'source speed',norm(c.source.initialVelocityMps)*3.6,60,1e-12,'km/h','Constant +y.');
    add(labels(j),'receiver speed',norm(c.receiver.initialVelocityMps),1.4,1e-12,'m/s','Constant +y.');
    add(labels(j),'source not looped',double(r.audio.looped),0,0,'boolean','Full original source followed by zeros.');
    add(labels(j),'direct emission monotonic',double(all(diff(r.paths.direct.emissionTimeSec)>0)),1,0,'boolean','No reversed direct time.');
    add(labels(j),'direct residual',max(abs(r.paths.direct.residualSec)),0,c.solver.timeToleranceSec,'s','Retarded equation residual, not physical model error.');
    add(labels(j),'near field not clamped',double(min(r.paths.direct.distanceM)>c.physics.minimumDistanceM),1,0,'boolean','No point-source coincidence.');
    add(labels(j),'nonzero diffraction',double(norm(r.signals.diffractedPa)>1e-8),1,0,'boolean','Actual existing knife-edge synthesis is exercised.');
    add(labels(j),'tail duration sufficient',double(c.simulation.durationSec>=r.audio.inputDurationSec+detail.maxDelaySec+.25),1,0,'boolean','Full WAV plus largest observed active path delay and 0.25 s guard.');
    final=r.signals.finalPa;tail=r.timeSec>=r.timeSec(end)-.02;
    add(labels(j),'last 20 ms silent',norm(final(tail))/max(norm(final),eps),0,1e-8,'relative','Does not truncate a retained active response.');
    ids=find(diff(double(r.obstruction.blocked))~=0);
    times=r.obstruction.timeSec(ids); % Same pre-change frame convention as BTMS.
    add(labels(j),'two shadow boundary crossings',numel(times),2,0,'events','Pre-change frame time; not an exact continuous boundary root.');
    add(labels(j),'boundary within active source interval',nnz(times>.05 & times<r.audio.inputDurationSec-.05),2,0,'events','Both 100 ms windows must lie inside the source interval.');
    if j==1,boundaryTimes=times;end
    fields={'direct','reflected','diffracted','final'};
    for k=1:numel(fields)
        field=fields{k};y=r.signals.([field 'Pa']);file=r.output.audioFiles.(field);
        [back,fs]=audioread(file);normReference=norm(y);
        if normReference==0,readback=max(abs(back));else,readback=norm(back*r.output.paPerFullScale-y)/normReference;end
        wavChecks=[wavChecks;researchtest.check(labels(j),field+" WAV readback",readback,0,2e-7,'relative','Fixed 154 dB SPL full scale, no per-file normalization.'); ...
            researchtest.check(labels(j),field+" WAV fs",fs,16000,0,'Hz','Output sample rate.'); ...
            researchtest.check(labels(j),field+" WAV samples",numel(back),round(c.simulation.durationSec*16000),0,'samples','Full observation.'); ...
            researchtest.check(labels(j),field+" WAV clipping",double(max(abs(back))<.99),1,0,'boolean','Headroom retained.')]; %#ok<AGROW>
        manifest=[manifest;table(labels(j),string(field),steps(j),string(file),fs,numel(back),r.output.paPerFullScale, ...
            'VariableNames',{'Case','Component','UpdateSec','File','FsHz','Samples','PaPerFullScale'})]; %#ok<AGROW>
    end
    if j>1
        a=runs{j-1};b=r;pair=labels(j-1)+"_vs_"+labels(j);
        add(pair,'matching time grid',max(abs(a.timeSec-b.timeSec)),0,0,'s','No alignment shift or gain fitting.');
        add(pair,'matching calibrated source',max(abs(a.audio.inputPa-b.audio.inputPa)),0,0,'Pa','Only geometry update interval changes.');
        e=relativeError(a.signals.finalPa,b.signals.finalPa);
        add(pair,'full WAV update convergence',e,0,.01,'relative','BTMS 1% tolerance unchanged; fine run is not ground truth.');
        convergence=[convergence;table(pair,steps(j-1),steps(j),e, ...
            'VariableNames',{'Pair','CoarseUpdateSec','FineUpdateSec','NRMSE'})]; %#ok<AGROW>
        for field={'direct','reflected','diffracted'}
            name=field{1};ya=a.signals.([name 'Pa']);yb=b.signals.([name 'Pa']);
            ec=relativeError(ya,yb);ef=norm(ya-yb)/max(norm(b.signals.finalPa),eps);
            if isnan(ec)
                checks=[checks;researchtest.row(pair,name+" component convergence",'NOT_EVALUATED',NaN,0,.01,'relative','Zero fine component: relative error undefined, not a pass.')]; %#ok<AGROW>
            else
                add(pair,name+" component convergence",ec,0,.01,'relative','Reference is this component itself.');
            end
            components=[components;table(pair,string(name),ec,ef,rms(yb), ...
                'VariableNames',{'Pair','Component','NRMSE','ErrorRelativeToFinal','ReferenceRMSPa'})]; %#ok<AGROW>
        end
        for te=boundaryTimes.'
            win=abs(a.timeSec-te)<.05;
            eb=relativeError(a.signals.finalPa(win),b.signals.finalPa(win));
            add(pair,"boundary convergence at "+te+" s",eb,0,.01,'relative','Same coarse-event-centered 100 ms window for both pairs.');
            boundary=[boundary;table(pair,te,te-.05,te+.05,nnz(win),eb, ...
                'VariableNames',{'Pair','TimeSec','WindowStartSec','WindowEndSec','Samples','NRMSE'})]; %#ok<AGROW>
        end
    end
    writetable(checks,fullfile(out,'checks.csv'));writetable(diagnostics,fullfile(out,'path_diagnostics.csv'));
    writetable(wavChecks,fullfile(out,'wavChecks.csv'));writetable(manifest,fullfile(out,'wavManifest.csv'));
    if ~isempty(convergence),writetable(convergence,fullfile(out,'convergence.csv'));end
    if ~isempty(components),writetable(components,fullfile(out,'componentConvergence.csv'));end
    if ~isempty(boundary),writetable(boundary,fullfile(out,'boundaryEvents.csv'));end
end
checks=[checks;researchtest.row('SCOPE','independent physical reference','NOT_EVALUATED',NaN,NaN,NaN,'','Convergence is not a comparison to measured data or an independent wave solution.'); ...
    researchtest.row('SCOPE','listening quality','NOT_EVALUATED',NaN,NaN,NaN,'','No subjective certification.'); ...
    researchtest.row('SCOPE','equal-geometry BTMS comparison','NOT_EVALUATED',NaN,NaN,NaN,'','Knife-edge AABB has 1 m thickness and excludes bottom bypass; BTMS wall is thin with four free edges.')];
conditions=table("S060_R1p4_ONE_BOX",60,1.4,config.source.initialPositionM,config.receiver.initialPositionM, ...
    1,4,3,48000,16000,runs{1}.audio.inputDurationSec,config.simulation.durationSec, ...
    'VariableNames',{'Case','SourceSpeedKmh','ReceiverSpeedMps','SourcePositionM','ReceiverPositionM', ...
    'BoxThicknessXM','BoxSpanYM','BoxHeightZM','InternalFsHz','OutputFsHz','InputDurationSec','OutputDurationSec'});
writetable(conditions,fullfile(out,'conditions.csv'));
fprintf('Running existing analytic regression suite\n');
try
    legacy=run_validation_tests();writetable(legacy,fullfile(out,'legacy_unit.csv'));
    add('REGRESSION','existing unit failures',nnz(~legacy.Passed),0,0,'tests','Existing suite, unchanged.');
catch ex
    checks=[checks;researchtest.row('REGRESSION','existing unit suite','FAIL',NaN,NaN,NaN,'',getReport(ex,'extended','hyperlinks','off'))];
end
inventoryAfter=codeInventory(root);writetable(inventoryAfter,fullfile(out,'code_inventory_after.csv'));
add('INTEGRITY','production and input hashes unchanged',double(isequal(inventory,inventoryAfter)),1,0,'boolean','Read-only code/input audit.');
figures=save_knife_edge_pedestrian_figures(runs,out,boundaryTimes);
for f=figures.',imread(f);end
add('EXPORT','PNG readback',numel(figures),3,0,'files','Geometry/waveforms, spectrograms, boundary comparison.');
writetable(checks,fullfile(out,'checks.csv'));
report=struct('outputDir',out,'checks',checks,'diagnostics',diagnostics,'wavChecks',wavChecks, ...
    'convergence',convergence,'components',components,'boundaryEvents',boundary,'manifest',manifest,'figures',figures,'config',config);
save(fullfile(out,'report.mat'),'report');
for name={'checks','path_diagnostics','wavChecks','wavManifest','conditions','convergence','componentConvergence','boundaryEvents'}
    t=readtable(fullfile(out,[name{1} '.csv']));assert(height(t)>0,'validation:EmptyExport','Empty export.');
end
loaded=load(fullfile(out,'report.mat'),'report');assert(strcmp(loaded.report.outputDir,out));
writeRunReport(report);
audit_knife_edge_pedestrian_boundaries(out);
disp(convergence);disp(boundary);fprintf('OUTPUT_DIR=%s\n',out);
fprintf('MAIN: %d PASS, %d FAIL, %d NOT_EVALUATED\n',nnz(checks.Status=="PASS"),nnz(checks.Status=="FAIL"),nnz(checks.Status=="NOT_EVALUATED"));
    function add(cas,name,value,expected,tolerance,unit,detail)
        checks=[checks;researchtest.check(cas,name,value,expected,tolerance,unit,detail)];
    end
end

function e=relativeError(coarse,fine)
%RELATIVEERROR Relative L2 error, unitless; zero reference is undefined.
den=norm(fine);if den==0,e=NaN;else,e=norm(coarse-fine)/den;end
end

function checks=analyticControls(c)
%ANALYTICCONTROLS Independent collinear formula; 400 Hz, 2 s, SI units.
fs=48000;t=(0:2*fs-1)'/fs;x=sin(2*pi*400*t);checks=table();
vs=[60/3.6 0 60/3.6 -60/3.6];vr=[0 -1.4 1.4 1.4];
for k=1:4
    s=c.source;r=c.receiver;s.initialPositionM=[-50 0 1.5];r.initialPositionM=[50 0 1.5];
    s.initialVelocityMps=[vs(k) 0 0];r.initialVelocityMps=[vr(k) 0 0];
    p=acoustics.solveDirectPath(s,r,t,c.physics.soundSpeedMps,c.solver);
    tau=((c.physics.soundSpeedMps-vr(k))*t-100)/(c.physics.soundSpeedMps-vs(k));
    y=acoustics.synthesizeDirect(x,t,p,1,c.physics.minimumDistanceM,true(size(t)));
    keep=t>.6&t<1.7;expected=sin(2*pi*400*tau)./p.distanceM;
    phase=unwrap(angle(hilbert(y)));fit=polyfit(t(keep),phase(keep),1);
    theory=400*(c.physics.soundSpeedMps-vr(k))/(c.physics.soundSpeedMps-vs(k));
    label="FREE_FIELD_"+k;
    checks=[checks;researchtest.check(label,'analytic emission time',max(abs(p.emissionTimeSec-tau)),0,2e-10,'s','Independent collinear constant-velocity expression.'); ...
        researchtest.check(label,'400 Hz waveform',norm(y(keep)-expected(keep))/norm(expected(keep)),0,.04,'relative','Same 4% control tolerance as BTMS, not the 1% geometry-convergence criterion.'); ...
        researchtest.check(label,'Doppler frequency',fit(1)/(2*pi),theory,.2,'Hz','Free-field control, not proof of the diffracted field.')]; %#ok<AGROW>
end
end

function inventory=codeInventory(root)
%CODEINVENTORY SHA-256 of existing production code and input WAV; read only.
files=dir(fullfile(root,'+acoustics','*.m'));
names=string(fullfile({files.folder},{files.name})).';
names=[names;string(fullfile(root,'default_config.m'));string(fullfile(root,'data','input','ambulance.wav'))];
hashes=strings(numel(names),1);
for k=1:numel(names)
    fid=fopen(names(k),'rb');assert(fid>=0);guard=onCleanup(@() fclose(fid));
    bytes=fread(fid,Inf,'*uint8');clear guard
    md=java.security.MessageDigest.getInstance('SHA-256');md.update(typecast(bytes,'int8'));
    hashes(k)=string(lower(reshape(dec2hex(typecast(md.digest(),'uint8'),2).',1,[])));
end
inventory=table(names,hashes,'VariableNames',{'File','SHA256'});
end

function writeRunReport(r)
%WRITERUNREPORT Persist a factual run summary; counts refer to separate CSVs.
fid=fopen(fullfile(r.outputDir,'RUN_REPORT.md'),'w','n','UTF-8');assert(fid>=0);guard=onCleanup(@() fclose(fid));
fprintf(fid,'# Knife-edge ambulance / pedestrian validation\n\n');
fprintf(fid,'Source 60 km/h, Receiver 1.4 m/s, both +y. One 1 x 4 x 3 m AABB. No ground reflection.\n\n');
fprintf(fid,'Full ambulance.wav, no looping. Internal 48 kHz, output 16 kHz. Fixed common WAV scale 154 dB SPL.\n');
fprintf(fid,'Source 136 dB SPL @ 1 m is an assumed calibration, not a measurement.\n\n');
fprintf(fid,'Main checks: %d PASS, %d FAIL, %d NOT_EVALUATED.\n',nnz(r.checks.Status=="PASS"),nnz(r.checks.Status=="FAIL"),nnz(r.checks.Status=="NOT_EVALUATED"));
fprintf(fid,'WAV checks: %d PASS, %d FAIL. Path diagnostics: %d PASS, %d WARN, %d FAIL, %d NOT_EVALUATED.\n\n', ...
    nnz(r.wavChecks.Status=="PASS"),nnz(r.wavChecks.Status=="FAIL"),nnz(r.diagnostics.Status=="PASS"),nnz(r.diagnostics.Status=="WARN"),nnz(r.diagnostics.Status=="FAIL"),nnz(r.diagnostics.Status=="NOT_EVALUATED"));
fprintf(fid,'| Comparison | Full final NRMSE [%%] |\n|---|---:|\n');
for j=1:height(r.convergence),fprintf(fid,'| %s | %.6f |\n',r.convergence.Pair(j),100*r.convergence.NRMSE(j));end
fprintf(fid,'\n| Comparison | Event [s] | Local NRMSE [%%] |\n|---|---:|---:|\n');
for j=1:height(r.boundaryEvents),fprintf(fid,'| %s | %.5f | %.6f |\n',r.boundaryEvents.Pair(j),r.boundaryEvents.TimeSec(j),100*r.boundaryEvents.NRMSE(j));end
fprintf(fid,'\nAll waveform convergence checks use 1%% tolerance. The same +/-50 ms windows are used for both comparisons.\n');
fprintf(fid,'Events use the coarse pre-change geometry-frame timestamp, not an exact boundary root.\n');
fprintf(fid,'All three runs use the full source. No phase alignment, fitted gain, or per-file normalization.\n\n');
fprintf(fid,'## Final WAVs\n\n');
rows=r.manifest(r.manifest.Component=="final",:);
for j=1:height(rows),fprintf(fid,'- %s: `%s`\n',rows.Case(j),rows.File(j));end
fprintf(fid,'\n## Limits\n\nThis is an update-convergence audit of the existing knife-edge approximation, not independent physical validation or listening certification.\n');
fprintf(fid,'A zero reflected component has undefined relative error and is not counted as a convergence pass.\n');
fprintf(fid,'The obstacle differs from the zero-thickness four-free-edge BTMS screen. The AABB model excludes bottom bypass even with ground reflection disabled.\n');
fprintf(fid,'No production physics was modified to make tests pass. FAIL and WARN records are retained.\n');
end
