function [a,manifest,checks]=saveStaticAudioCase(a,response,cfg,root,id)
%SAVESTATICAUDIOCASE Reuse physical WAV exporter; add four signed edge signals.
% Inputs A rendered pressure, RESPONSE geometry/IR, CFG, ROOT folder, case ID.
% Outputs A with paths, MANIFEST table and readback CHECKS. No peak normalization.
c=default_config(); c.output.rootDir=root; c.output.overwrite=false;
c.output.fullScaleSPLdB=cfg.wavFullScaleSPLdB; c.output.wavClippingPolicy="error";
c.output.writeMat=false; c.output.writeComponentWav=true;
a.simulationId=string(id); a=acoustics.writeOutputs(a,c);
scale=a.output.paPerFullScale;
extras=["edge_bottom" "edge_right" "edge_top" "edge_left" "ga_only"];
extraSignals=[a.edgeSignalsPa a.gaOnlyPa];
for j=1:numel(extras)
    digital=extraSignals(:,j)/scale;
    assert(all(isfinite(digital))&&max(abs(digital))<c.output.clippingHeadroom, ...
        'btms:audioScale','An edge or GA signal exceeds the fixed WAV headroom.');
    file=fullfile(a.output.audioDirectory,string(id)+"_"+extras(j)+".wav");
    audiowrite(file,digital,cfg.outputFs,'BitsPerSample',32,'Comment',sprintf('PaPerFullScale=%.17g; stationary first-order BTMS',scale));
    a.output.audioFiles.(extras(j))=file;
end
names=["direct" "reflected" "diffracted" "final" extras];
signals=[a.signals.directPa a.signals.reflectedPa a.signals.diffractedPa a.signals.finalPa extraSignals];
manifest=table(); checks=table();
for j=1:numel(names)
    file=a.output.audioFiles.(names(j)); [read,fs]=audioread(file);
    e=max(abs(read*scale-signals(:,j)))/max(1,max(abs(signals(:,j))));
    checks=[checks;researchtest.check(id,names(j)+" WAV pressure",e,0,2e-7,'relative','32-bit readback at one shared physical scale.'); ...
        researchtest.check(id,names(j)+" WAV length",numel(read),size(signals,1),0,'samples','Full convolution plus tail.'); ...
        researchtest.check(id,names(j)+" WAV sample rate",fs,cfg.outputFs,0,'Hz','Output rate preserved.'); ...
        researchtest.check(id,names(j)+" WAV no clipping",double(max(abs(read))<c.output.clippingHeadroom),1,0,'boolean','Not a subjective audibility test.')]; %#ok<AGROW>
    manifest=[manifest;table(string(id),names(j),string(file),scale,fs,numel(read),max(abs(signals(:,j))), ...
        'VariableNames',{'Case','Component','File','PaPerFullScale','FsHz','Samples','PeakPa'})]; %#ok<AGROW>
end
a.response=response;
% writeOutputs uses a production-shaped configuration only for export.
% Replace that template in the stored case with the ACTUAL stationary model.
a.config=cfg; a.config.sourceM=response.sourceM; a.config.receiverM=response.receiverM;
a.config.wallEnabled=~startsWith(response.model,"free_field");
a.btmsConfig=a.config;
save(a.output.matFile,'a','-v7.3');
end
