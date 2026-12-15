function saveMovingAudioFigures(a,out)
%SAVEMOVINGAUDIOFIGURES Save geometry, signal components, spectrogram and timing.
% Input A moving result [Pa,m,s], OUT root. Output PNG files (no signal edits).
folder=fullfile(out,'figures');if ~isfolder(folder),mkdir(folder);end
cfg=a.config;w=btms.rectangleScreen(cfg.screen);t=a.timeSec;
s=acoustics.computeTrajectory(a.scene.source,t);r=acoustics.computeTrajectory(a.scene.receiver,t);
f=figure('Visible','off','Position',[100 100 1200 900]);clean=onCleanup(@()close(f));
tiledlayout(3,2);
nexttile;patch('Vertices',w.verticesM,'Faces',1:4,'FaceColor',[.6 .6 .6],'FaceAlpha',.4);hold on;
plot3(s.positionM(:,1),s.positionM(:,2),s.positionM(:,3),'r');plot3(r.positionM(:,1),r.positionM(:,2),r.positionM(:,3),'b');
plot3(s.positionM(1,1),s.positionM(1,2),s.positionM(1,3),'ro','HandleVisibility','off');
plot3(r.positionM(1,1),r.positionM(1,2),r.positionM(1,3),'bo','HandleVisibility','off');
axis equal;grid on;view(35,30);xlabel('x [m]');ylabel('y [m]');zlabel('z [m]');title(a.scene.name,'Interpreter','none');legend('wall','source','receiver');
nexttile;plot(t,[a.signals.directPa a.signals.reflectedPa a.signals.diffractedPa a.signals.finalPa]);xlabel('Time [s]');ylabel('Pressure [Pa]');legend('direct','reflection','diffraction','total');
nexttile;spectrogram(a.signals.finalPa,512,448,1024,cfg.outputFs,'yaxis');title('Final spectrogram');
nexttile;plot(a.kinematics.TimeSec,a.kinematics.DopplerFactor);xlabel('Time [s]');ylabel('Direct-anchor Doppler ratio');grid on;
span=max(.003,max(abs(a.kinematics.DopplerFactor-1))*1.2);ylim([1-span 1+span]);
nexttile;plot(a.frames.TimeSec,[a.frames.DirectWeight a.frames.ReflectionWeight]);xlabel('Frame time [s]');ylabel('Static ray visibility');legend('direct','reflection');
nexttile;plot(a.frames.TimeSec,a.frames.FrozenSourceDisplacementM*1000);xlabel('Frame time [s]');ylabel('Source displacement over excess delay [mm]');grid on;
exportgraphics(f,fullfile(folder,a.scene.name+'.png'),'Resolution',140);
end
