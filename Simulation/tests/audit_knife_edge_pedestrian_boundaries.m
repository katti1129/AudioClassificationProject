function extra = audit_knife_edge_pedestrian_boundaries(out)
%AUDIT_KNIFE_EDGE_PEDESTRIAN_BOUNDARIES Diagnose saved pressure components.
% Input OUT: completed run_knife_edge_pedestrian_validation output directory.
% Output EXTRA: local component metrics and finite-face reflection checks.
% Reads existing MATs without rerendering, aligning, normalizing or overwriting audio.
% A shadow-centered window may also contain a reflection transition: retain both.
labels=["STEP_10MS","STEP_5MS","STEP_2P5MS"];runs=cell(3,1);
for j=1:3
    id="KE_S060_R1p4_"+labels(j);
    loaded=load(fullfile(out,id,id+"_physical_results.mat"),'results');runs{j}=loaded.results;
end
events=readtable(fullfile(out,'boundaryEvents.csv'),'TextType','string');
gates=readtable(fullfile(runs{1}.output.directory,'gate_events.csv'),'TextType','string');
reflection=gates(gates.Kind=="reflection",:);
local=table();checks=table();reflectionConv=table();
for j=1:2
    a=runs{j};b=runs{j+1};pair=labels(j)+"_vs_"+labels(j+1);
    centers=events.TimeSec(events.Pair==pair);
    for te=centers.'
        win=abs(a.timeSec-te)<.05;
        nReflection=nnz(abs(reflection.TimeSec-te)<.05);
        for field={'direct','reflected','diffracted','final'}
            name=field{1};ya=a.signals.([name 'Pa']);yb=b.signals.([name 'Pa']);
            den=norm(yb(win));err=norm(ya(win)-yb(win));
            if den==0,ec=NaN;else,ec=err/den;end
            ef=err/max(norm(b.signals.finalPa(win)),eps);
            local=[local;table(pair,te,string(name),ec,ef,rms(yb(win)),nReflection, ...
                'VariableNames',{'Pair','TimeSec','Component','NRMSE','ErrorRelativeToFinal','ReferenceRMSPa','ReflectionTransitionsInWindow'})]; %#ok<AGROW>
        end
    end
    for k=1:height(reflection)
        te=reflection.TimeSec(k);win=abs(a.timeSec-te)<.05;
        e=norm(a.signals.finalPa(win)-b.signals.finalPa(win))/max(norm(b.signals.finalPa(win)),eps);
        checks=[checks;researchtest.check(pair,"reflection boundary "+reflection.Path(k)+" at "+te+" s",e,0,.01,'relative', ...
            'Full final waveform; coarse output gate timestamp +/-50 ms, may overlap a shadow event. Not a purely reflected-field error.')]; %#ok<AGROW>
        reflectionConv=[reflectionConv;table(pair,reflection.Path(k),te,e, ...
            'VariableNames',{'Pair','Path','TimeSec','NRMSE'})]; %#ok<AGROW>
    end
end
if isempty(reflection)
    checks=researchtest.row('REFLECTION','boundary coverage','NOT_EVALUATED',NaN,NaN,NaN,'','No coarse reflection transitions.');
else
    writetable(reflectionConv,fullfile(out,'reflectionBoundaryConvergence.csv'));
end
writetable(local,fullfile(out,'boundaryComponents.csv'));
writetable(checks,fullfile(out,'reflectionBoundaryChecks.csv'));
extra=struct('components',local,'checks',checks,'reflectionConvergence',reflectionConv);
save(fullfile(out,'boundarySupplement.mat'),'extra');
disp(reflectionConv);
end
