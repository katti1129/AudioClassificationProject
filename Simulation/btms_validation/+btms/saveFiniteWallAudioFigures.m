function saveFiniteWallAudioFigures(r,out)
%SAVEFINITEWALLAUDIOFIGURES Static geometry, components, spectra and limits.
% Inputs result R and output directory OUT. Outputs five PNG files.
w=r.wall; colors=lines(4);
f=figure('Visible','off','Position',[50 50 1400 950]);cl=onCleanup(@()close(f));tiledlayout(2,3);
for j=1:numel(r.examples)
    nexttile;hold on;a=r.examples(j);g=a.response;S=g.sourceM;R=g.receiverM;
    if j>1
        patch('Vertices',w.verticesM,'Faces',[1 2 3 4],'FaceColor',[.7 .75 .8],'FaceAlpha',.25);
        for edge=1:4
            e=w.edges(edge);q=[e.startM;e.endM];plot3(q(:,1),q(:,2),q(:,3),'Color',colors(edge,:),'LineWidth',2);
            loc=g.edgeGeometry(edge);z=(loc.receiver(1)*loc.source(3)+loc.source(1)*loc.receiver(3))/(loc.source(1)+loc.receiver(1));
            p=e.startM+min(max(z,0),e.lengthM)*e.tangent;q=[S;p;R];
            plot3(q(:,1),q(:,2),q(:,3),':','Color',colors(edge,:));
            plot3(p(1),p(2),p(3),'s','Color',colors(edge,:));
        end
    end
    q=[S;R];plot3(q(:,1),q(:,2),q(:,3),'k--');
    if g.ga.reflectionWeight>0,q=[S;g.ga.reflectionPointM;R];plot3(q(:,1),q(:,2),q(:,3),'m-','LineWidth',2);end
    plot3(S(1),S(2),S(3),'ro','MarkerFaceColor','r');text(S(1),S(2),S(3),' S');
    plot3(R(1),R(2),R(3),'bo','MarkerFaceColor','b');text(R(1),R(2),R(3),' R');
    title(strrep(a.name,'_',' '));xlabel('x [m]');ylabel('y [m]');zlabel('z [m]');grid on;axis equal;view(35,25);
end
sgtitle({'Static point source and isolated rigid screen (no ground)', 'Dotted paths: earliest edge arrivals, not single-point diffraction; magenta: specular reflection'});
exportgraphics(f,fullfile(out,'geometry.png'),'Resolution',140);clear cl;
f=figure('Visible','off','Position',[50 50 1400 1200]);cl=onCleanup(@()close(f));tiledlayout(7,1,'TileSpacing','compact');
nexttile;plot((0:numel(r.sourcePaOutput)-1)/r.config.outputFs,r.sourcePaOutput);ylabel('Source [Pa]');grid on;
for j=1:numel(r.examples)
    nexttile;a=r.examples(j).audio;
    plot(a.timeSec,[a.signals.directPa a.signals.reflectedPa a.signals.diffractedPa a.signals.finalPa]);
    ylabel('Pa');title(strrep(r.examples(j).name,'_',' '));grid on;
end
xlabel('Reception time [s]');legend('direct','reflected','diffracted','final','Location','eastoutside');
sgtitle('Actual siren through existing integrated BTMS IRs; common physical pressure units');
exportgraphics(f,fullfile(out,'waveforms.png'),'Resolution',140);clear cl;
f=figure('Visible','off','Position',[50 50 1400 1000]);cl=onCleanup(@()close(f));tiledlayout(2,2);
signals={r.sourcePaOutput,r.examples(2).audio.signals.finalPa,r.examples(4).audio.signals.finalPa,r.examples(5).audio.signals.finalPa};
labels=["INPUT" "SHADOW CENTER" "LOS CLEAR" "REFLECTION INSIDE"];
for j=1:4
    nexttile;[s,fr,t]=spectrogram(signals{j},hann(512),448,1024,r.config.outputFs);
    imagesc(t,fr/1000,20*log10(max(abs(s),1e-10)));axis xy;ylim([0 8]);clim([-50 90]);colorbar;
    xlabel('Time [s]');ylabel('Frequency [kHz]');title(labels(j));
end
sgtitle('Common STFT-magnitude dB scale (not calibrated spectral SPL); all positions stationary');
exportgraphics(f,fullfile(out,'spectrograms.png'),'Resolution',140);clear cl;
f=figure('Visible','off','Position',[50 50 1500 800]);cl=onCleanup(@()close(f));tiledlayout(2,4);
for kind=["shadow" "reflection"]
    for edge=1:4
        nexttile;tab=r.boundaryMetrics(r.boundaryMetrics.BoundaryKind==kind&r.boundaryMetrics.EdgeID==edge,:);
        loglog(tab.IntersectionOffsetM,tab.TotalWaveformJump,'-o',tab.IntersectionOffsetM,tab.GAOnlyWaveformJump,'--s');hold on;
        yline(r.config.audioBoundaryTolerance,'k:');grid on;
        xlabel('Intersection offset [m]');ylabel('Normalized waveform jump');title(kind+" "+w.edges(edge).name);
    end
end
legend('GA + BTMS','GA only','Tolerance','Location','southoutside');
sgtitle('Opposite stationary positions approaching each boundary; NOT moving audio');
exportgraphics(f,fullfile(out,'boundary_continuity.png'),'Resolution',140);clear cl;
f=figure('Visible','off','Position',[50 50 1400 850]);cl=onCleanup(@()close(f));tiledlayout(2,2);
for j=[2 3 5 6]
    nexttile;a=r.examples(j).audio;plot(a.timeSec,a.edgeSignalsPa);
    xlabel('Time [s]');ylabel('Signed pressure [Pa]');title(strrep(r.examples(j).name,'_',' '));grid on;
end
legend('bottom','right','top','left','Location','eastoutside');
sgtitle('Four separately rendered finite-edge signals: no edge-wise normalization');
exportgraphics(f,fullfile(out,'edge_waveforms.png'),'Resolution',140);
end
