function [a,manifest,checks]=saveMovingAudioCase(a,cfg,out)
%SAVEMOVINGAUDIOCASE Save moving Pa signals at a common fixed 32-bit WAV scale.
% Inputs A renderer output, CFG, OUT directory. Outputs metadata and readback
% checks; each case stores 4 standard WAVs, four edges, GA-only, MAT and CSV.
scene=a.scene;c=default_config();c.output.rootDir=fullfile(out,'cases');
c.output.fullScaleSPLdB=cfg.wavFullScaleSPLdB;c.output.wavClippingPolicy="error";
c.output.writeMat=false;c.output.overwrite=false;c.output.writeComponentWav=true;
a.simulationId=scene.name;a=acoustics.writeOutputs(a,c);a.config=cfg;
scale=a.output.paPerFullScale;
extra=["edge_bottom" "edge_right" "edge_top" "edge_left" "ga_only"];
signals=[a.signals.directPa a.signals.reflectedPa a.signals.diffractedPa a.signals.finalPa a.edgeSignalsPa a.gaOnlyPa];
names=["direct" "reflected" "diffracted" "final" extra];manifest=table();checks=table();
for j=1:numel(names)
    file=fullfile(a.output.audioDirectory,scene.name+"_"+names(j)+".wav");
    digital=signals(:,j)/scale;assert(all(isfinite(digital))&&max(abs(digital))<.99);
    if j>4,audiowrite(file,digital,cfg.outputFs,'BitsPerSample',32, ...
        'Comment',sprintf('PaPerFullScale=%.17g; approximate moving BTMS',scale));end
    [back,fs]=audioread(file);
    checks=[checks;researchtest.check(scene.name,names(j)+" pressure readback", ...
        max(abs(back*scale-signals(:,j)))/max(1,max(abs(signals(:,j)))),0,2e-7,'relative','Shared scale, no individual normalization.'); ...
        researchtest.check(scene.name,names(j)+" sample count",numel(back),size(signals,1),0,'samples','Reopened WAV.'); ...
        researchtest.check(scene.name,names(j)+" rate",fs,cfg.outputFs,0,'Hz','Reopened WAV.'); ...
        researchtest.check(scene.name,names(j)+" unclipped",double(max(abs(back))<.99),1,0,'boolean','Not a listening test.')]; %#ok<AGROW>
    manifest=[manifest;table(scene.name,names(j),string(file),scale,fs,numel(back), ...
        'VariableNames',{'Case','Component','File','PaPerFullScale','FsHz','Samples'})]; %#ok<AGROW>
    a.output.audioFiles.(names(j))=file;
end
writetable(a.frames,fullfile(a.output.directory,'frames.csv'));
writetable(a.kinematics,fullfile(a.output.directory,'kinematics.csv'));
save(a.output.matFile,'a','-v7.3');
end
