function saveRealAudioFigures(r,out)
%SAVEREALAUDIOFIGURES Save pressure waveforms, spectra and measured errors.
% Inputs R real-audio test result and OUT folder. Output three PNG files.
f=figure('Visible','off','Position',[50 50 1200 850]);
cleanup=onCleanup(@()close(f));
tiledlayout(4,1);
nexttile; plot(r.timeSec,r.inputPa); ylabel('Input [Pa]'); title('Full real siren: assumed 136 dB SPL at 1 m; no looping'); grid on;
for distance=r.options.distancesM
    a=r.cases(find([r.cases.distanceM]==distance & [r.cases.factor]==2,1));
    nexttile; plot(r.timeSec,a.referencePa,'k',r.timeSec,a.finalPa,'r');
    ylabel(sprintf('%g m [Pa]',distance)); grid on;
end
xlabel('Reception time [s]'); legend('Bandlimited reference','Production OS2');
exportgraphics(f,fullfile(out,'waveforms.png'),'Resolution',160); clear cleanup;
f=figure('Visible','off','Position',[50 50 1200 850]); cleanup=onCleanup(@()close(f));
tiledlayout(2,1);
a=r.cases(find([r.cases.distanceM]==10 & [r.cases.factor]==2,1));
signals={r.inputPa,a.finalPa}; labels={'Input at reference distance','10 m stationary receiver (production OS2)'};
for j=1:2
    nexttile;
    [s,freq,time]=spectrogram(signals{j},hann(512),448,1024,r.options.fs);
    imagesc(time,freq/1000,20*log10(max(abs(s),1e-10))); axis xy; ylim([0 8]);
    clim([-50 90]); colorbar; ylabel('Frequency [kHz]'); title([labels{j} ' | same STFT-magnitude scale']);
end
xlabel('Time [s]'); exportgraphics(f,fullfile(out,'spectrograms.png'),'Resolution',160); clear cleanup;
f=figure('Visible','off','Position',[50 50 1200 650]); cleanup=onCleanup(@()close(f));
tiledlayout(1,2);
for panel=1:2
    nexttile; hold on;
    for factor=r.options.oversampleFactors
        tab=r.metrics(r.metrics.OversampleFactor==factor,:);
        if panel==1, y=100*tab.RelativeWaveformError; else, y=tab.GainErrorDb; end
        plot(tab.DistanceM,y,'-o','DisplayName',sprintf('Internal %g kHz',factor*r.options.fs/1000));
    end
    if panel==1
        yline(100*r.options.relativeWaveformTolerance,'k--','1% threshold','HandleVisibility','off'); ylabel('Waveform RMS error [%]');
    else
        yline(r.options.levelToleranceDb,'k--','HandleVisibility','off');
        yline(-r.options.levelToleranceDb,'k--','HandleVisibility','off'); ylabel('Distance gain error [dB]');
    end
    xlabel('Distance [m]'); grid on; legend('Location','best');
end
sgtitle('Full real WAV against ideal static free-field delay and 1/r gain');
exportgraphics(f,fullfile(out,'error_metrics.png'),'Resolution',160);
end
