function saveAudioStageFigures(r,out)
%SAVEAUDIOSTAGEFIGURES Save diagnostic plots, no production/audio changes.
% Input result R and output directory OUT; writes four scientific PNGs.
f=figure('Visible','off','Position',[50 50 1300 800]); cl=onCleanup(@()close(f));
tiledlayout(1,3); variants=unique(r.ablation.Variant,'stable');
for factor=r.options.oversampleFactors
    nexttile; hold on;
    for v=variants'
        tab=r.ablation(r.ablation.Factor==factor&r.ablation.Variant==v,:);
        plot(tab.DistanceM,100*tab.RelativeError,'-o','DisplayName',strrep(v,'_',' '));
    end
    yline(1,'k--','HandleVisibility','off'); grid on;
    title(sprintf('Internal %g kHz',factor*r.options.fs/1000));
    xlabel('Distance [m]'); ylabel('Waveform error [%]');
end
legend('Location','southoutside'); sgtitle('One-stage replacements: not additive error contributions');
exportgraphics(f,fullfile(out,'ablation.png'),'Resolution',150); clear cl;
f=figure('Visible','off','Position',[50 50 1300 800]); cl=onCleanup(@()close(f));
tiledlayout(1,3);
for factor=r.options.oversampleFactors
    nexttile; hold on;
    for d=r.options.distancesM
        a=r.bands(r.bands.Factor==factor&r.bands.DistanceM==d&r.bands.Stage=="production",:);
        plot((a.LowHz+a.HighHz)/2000,100*a.FractionOfErrorEnergy,'-o','DisplayName',sprintf('%g m',d));
    end
    title(sprintf('Internal %g kHz',factor*r.options.fs/1000)); xlabel('Band center [kHz]');
    ylabel('Share of total error energy [%]'); grid on; legend('Location','best');
end
sgtitle('Which frequency bands contain the production error?');
exportgraphics(f,fullfile(out,'band_errors.png'),'Resolution',150); clear cl;
f=figure('Visible','off','Position',[50 50 1300 800]); cl=onCleanup(@()close(f));
tiledlayout(2,3);
for panel=1:2
    for factor=r.options.oversampleFactors
        nexttile; hold on;
        for a=r.options.fractionalDelays
            tab=r.tones(r.tones.Factor==factor&r.tones.FractionalSamples==a,:);
            if panel==1, y=tab.GainDb; else, y=tab.PhaseErrorDeg; end
            plot(tab.ToneHz/1000,y,'-o','DisplayName',sprintf('fraction %.2f',a));
        end
        grid on; title(sprintf('Internal %g kHz',factor*r.options.fs/1000)); xlabel('Frequency [kHz]');
        if panel==1,ylabel('Gain error [dB]');else,ylabel('Phase error [deg]');end
    end
end
legend('Location','southoutside'); sgtitle('Linear interpolation only: measured tones and integer-delay controls');
exportgraphics(f,fullfile(out,'tone_response.png'),'Resolution',150); clear cl;
f=figure('Visible','off','Position',[50 50 1300 650]); cl=onCleanup(@()close(f));
tiledlayout(1,2);
for panel=1:2
    nexttile; hold on;
    for stage=["input_resample_fixed_gain" "calibration_scalar_only" "roundtrip_fixed_gain" "roundtrip_production_gain"]
        a=r.stages(r.stages.Stage==stage,:);
        if panel==1,y=100*a.RelativeError;else,y=100*a.GainRemovedError;end
        plot(a.Factor*r.options.fs/1000,y,'-o','DisplayName',strrep(stage,'_',' '));
    end
    grid on; xlabel('Internal rate [kHz]');
    if panel==1,ylabel('Total waveform error [%]');else,ylabel('Gain-removed shape error [%]');end
end
legend('Location','southoutside'); sgtitle('Input conversion versus scalar calibration');
exportgraphics(f,fullfile(out,'stage_errors.png'),'Resolution',150);
end
