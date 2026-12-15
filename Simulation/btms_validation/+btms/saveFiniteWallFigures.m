function saveFiniteWallFigures(result,outDir)
%SAVEFINITEWALLFIGURES Export geometry, boundary tests and signed components.
% Inputs result: run_finite_wall_tests output; outDir: existing directory.
% Outputs four PNGs. Static scientific plots, not a moving-source animation.
w=result.wall; cfg=result.config; colors=lines(4);
f=figure('Visible','off','Color','w','Position',[100 100 1150 700]);
clean=onCleanup(@()close(f)); ax=axes(f); hold(ax,'on');
patch(ax,'Vertices',w.verticesM,'Faces',[1 2 3 4],'FaceColor',[.7 .75 .8], ...
    'FaceAlpha',0.25,'EdgeColor','none','DisplayName','Rigid screen (no ground)');
for j=1:4
    e=w.edges(j); q=[e.startM;e.endM];
    plot3(ax,q(:,1),q(:,2),q(:,3),'LineWidth',3,'Color',colors(j,:),'DisplayName',char(e.name));
end
a=result.example; S=a.sourceM; R=a.receiverM;
plot3(ax,S(1),S(2),S(3),'ro','MarkerFaceColor','r','MarkerSize',8,'DisplayName','Source');
plot3(ax,R(1),R(2),R(3),'bo','MarkerFaceColor','b','MarkerSize',8,'DisplayName','Receiver');
q=[S;R]; plot3(ax,q(:,1),q(:,2),q(:,3),'k--','DisplayName','LOS (blocked)');
for j=1:4
    g=a.edgeGeometry(j); e=w.edges(j);
    zA=(g.receiver(1)*g.source(3)+g.source(1)*g.receiver(3))/(g.source(1)+g.receiver(1));
    p=e.startM+min(max(zA,0),e.lengthM)*e.tangent;
    q=[S;p;R];
    plot3(ax,q(:,1),q(:,2),q(:,3),':','Color',colors(j,:),'LineWidth',1.2,'HandleVisibility','off');
    plot3(ax,p(1),p(2),p(3),'s','Color',colors(j,:),'HandleVisibility','off');
end
axis(ax,'equal'); grid(ax,'on'); view(ax,35,22);
xlabel(ax,'x [m]'); ylabel(ax,'y [m]'); zlabel(ax,'z [m]');
title(ax,{'Zero-thickness finite screen: four edge contributions', ...
    'Dotted paths show onset paths; BTMS integrates along each entire edge'});
legend(ax,'Location','eastoutside');
exportgraphics(f,fullfile(outDir,'geometry.png'),'Resolution',150); clear clean

f=figure('Visible','off','Color','w','Position',[100 100 1400 780]);
clean=onCleanup(@()close(f)); layout=tiledlayout(f,2,4,'TileSpacing','compact');
metrics=result.boundaryMetrics;
for row=1:2
    kinds=["shadow" "reflection"];
    for j=1:4
        ax=nexttile(layout); label=kinds(row)+"_"+w.edges(j).name;
        t=metrics(metrics.Case==label,:); t=sortrows(t,'IntersectionOffset_m');
        loglog(ax,t.IntersectionOffset_m,t.TotalJump_normalized,'ko-','LineWidth',1.2); hold(ax,'on');
        loglog(ax,t.IntersectionOffset_m,t.GAOnlyJump_normalized,'r--');
        yline(ax,1e-3,':','Test tolerance');
        xlabel(ax,'Intersection offset [m]'); ylabel(ax,'Complex jump / (1/Lboundary)');
        title(ax,strrep(label,'_',' ')); grid(ax,'on');
        if row==1 && j==1, legend(ax,'Total','GA only','Location','best'); end
    end
end
title(layout,'Both sides of each boundary: first-order finite-screen approximation');
exportgraphics(f,fullfile(outDir,'boundary_continuity.png'),'Resolution',150); clear clean

f=figure('Visible','off','Color','w','Position',[100 100 1150 720]);
clean=onCleanup(@()close(f)); layout=tiledlayout(f,2,1);
ax=nexttile(layout); hold(ax,'on');
for j=1:4
    plot(ax,cfg.frequencies,real(a.edgeH(j,:)),'o-','Color',colors(j,:),'DisplayName',char(w.edges(j).name));
end
plot(ax,cfg.frequencies,real(sum(a.edgeH,1)),'k*-','LineWidth',1.5,'DisplayName','Signed sum');
xlabel(ax,'Frequency [Hz]'); ylabel(ax,'Real H [1/m]'); grid(ax,'on'); legend(ax,'Location','best');
title(ax,'Real component: edge contributions are NOT magnitude-only gains');
ax=nexttile(layout); hold(ax,'on');
for j=1:4
    plot(ax,cfg.frequencies,imag(a.edgeH(j,:)),'o-','Color',colors(j,:),'DisplayName',char(w.edges(j).name));
end
plot(ax,cfg.frequencies,imag(sum(a.edgeH,1)),'k*-','LineWidth',1.5,'DisplayName','Signed sum');
xlabel(ax,'Frequency [Hz]'); ylabel(ax,'Imaginary H [1/m]'); grid(ax,'on'); legend(ax,'Location','best');
title(ax,'Imaginary component (points are the tested frequencies, not a dense spectrum)');
exportgraphics(f,fullfile(outDir,'edge_responses.png'),'Resolution',150); clear clean

f=figure('Visible','off','Color','w','Position',[100 100 1150 800]);
clean=onCleanup(@()close(f)); layout=tiledlayout(f,3,1);
ax=nexttile(layout); hold(ax,'on');
for j=1:4
    plot(ax,a.t*1000,a.edgeIR(:,j),'Color',colors(j,:),'DisplayName',char(w.edges(j).name));
end
grid(ax,'on'); xlabel(ax,'Time [ms]'); ylabel(ax,'IR bin [1/m]'); legend(ax,'Location','best');
title(ax,'Four signed edge impulse responses');
examples={result.shadowExample,result.reflectionExample}; titles=["Receiver behind screen" "Source and receiver on same side"];
for j=1:2
    b=examples{j}; ax=nexttile(layout);
    plot(ax,b.t*1000,[b.direct b.reflected b.diffracted b.total]);
    xlabel(ax,'Time [ms]'); ylabel(ax,'IR bin [1/m]'); grid(ax,'on');
    legend(ax,'Direct','Reflected','Diffracted','Total','Location','best'); title(ax,titles(j));
end
exportgraphics(f,fullfile(outDir,'impulse_components.png'),'Resolution',150); clear clean
end
