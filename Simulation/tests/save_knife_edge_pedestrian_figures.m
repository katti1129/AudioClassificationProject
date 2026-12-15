function files = save_knife_edge_pedestrian_figures(runs,out,boundaryTimes)
%SAVE_KNIFE_EDGE_PEDESTRIAN_FIGURES Plot existing results without resynthesis.
% Inputs: RUNS {10ms,5ms,2.5ms} results, OUT directory, event times [s].
% Output FILES: three PNG paths; positions [m], time [s], pressure [Pa].
files=strings(3,1);a=runs{1};b=runs{2};r=runs{3};t=r.timeSec;
f=figure('Visible','off','Position',[100 100 1400 900]);guard=onCleanup(@() close(f));
tiledlayout(2,2,'TileSpacing','compact');
nexttile;hold on;ob=r.obstacles(1);mn=ob.minCornerM;mx=ob.maxCornerM;
patch([mn(1) mx(1) mx(1) mn(1)],[mn(2) mn(2) mx(2) mx(2)],[.8 .8 .8],'DisplayName','1 x 4 x 3 m box');
keep=t<=.8;
plot(r.trajectories.source.positionM(keep,1),r.trajectories.source.positionM(keep,2),'b','LineWidth',1.5,'DisplayName','Source 60 km/h');
plot(r.trajectories.receiver.positionM(keep,1),r.trajectories.receiver.positionM(keep,2),'r','LineWidth',1.5,'DisplayName','Receiver 1.4 m/s');
scatter([-5 5],[-3.5 -2.5],45,'k','filled','DisplayName','Initial positions');
axis equal;grid on;xlabel('x [m]');ylabel('y [m]');title('Top view, first 0.8 s; z=1.5 m');legend('Location','best');
nexttile;plot(t,r.audio.inputPa,'Color',[.4 .4 .4]);grid on;xlabel('Reception time [s]');ylabel('Input pressure [Pa @ 1 m]');title('Full calibrated source, then zero padding');
nexttile;plot(t,r.signals.directPa,t,r.signals.reflectedPa,t,r.signals.diffractedPa,t,r.signals.finalPa);grid on;xlabel('Reception time [s]');ylabel('Pressure [Pa]');legend('Direct','Reflected','Diffracted','Final');title('2.5 ms geometry update; no normalization');
nexttile;yyaxis left;plot(t,r.paths.direct.distanceM);ylabel('Direct distance [m]');yyaxis right;plot(t,r.paths.direct.dopplerFactor);ylabel('Direct Doppler factor');xlabel('Reception time [s]');grid on;title('Direct path only');
files(1)=fullfile(out,'geometry_waveforms.png');exportgraphics(f,files(1),'Resolution',150);clear guard
f=figure('Visible','off','Position',[100 100 1300 800]);guard=onCleanup(@() close(f));
tiledlayout(2,1,'TileSpacing','compact');
for j=1:2
    if j==1,y=r.audio.inputPa;name='Calibrated input';else,y=r.signals.finalPa;name='Receiver final, 2.5 ms updates';end
    [s,frequency,time]=spectrogram(y,hann(512,'periodic'),448,1024,r.sampleRateHz);
    nexttile;imagesc(time,frequency,20*log10(max(abs(s),1e-10)));axis xy;ylim([0 4000]);clim([-20 100]);colorbar;
    xlabel('Time [s]');ylabel('Frequency [Hz]');title([name ' - uncalibrated STFT magnitude, not SPL']);
end
files(2)=fullfile(out,'spectrograms.png');exportgraphics(f,files(2),'Resolution',150);clear guard
f=figure('Visible','off','Position',[100 100 1400 850]);guard=onCleanup(@() close(f));
count=max(1,numel(boundaryTimes));tiledlayout(count,2,'TileSpacing','compact');
for j=1:numel(boundaryTimes)
    te=boundaryTimes(j);win=abs(t-te)<.05;
    nexttile;plot(t(win),a.signals.finalPa(win),t(win),b.signals.finalPa(win),t(win),r.signals.finalPa(win));grid on;xline(te,'k--');
    xlabel('Reception time [s]');ylabel('Final pressure [Pa]');title(sprintf('Shadow event near %.3f s',te));legend('10 ms','5 ms','2.5 ms');
    nexttile;plot(t(win),a.signals.finalPa(win)-b.signals.finalPa(win),t(win),b.signals.finalPa(win)-r.signals.finalPa(win));grid on;xline(te,'k--');
    xlabel('Reception time [s]');ylabel('Difference [Pa]');title('Unaligned differences on the same output time grid');legend('10 ms - 5 ms','5 ms - 2.5 ms');
end
files(3)=fullfile(out,'boundary_convergence.png');exportgraphics(f,files(3),'Resolution',150);clear guard
end
