function result = run_finite_wall_tests(cfg)
%RUN_FINITE_WALL_TESTS Verify the four-edge first-order screen implementation.
% Input cfg: finite_wall_config. Output result: checks, signed complex scans,
% per-edge diagnostics, examples and settings. No independent physical truth
% or moving-source validity is inferred from internal consistency PASS rows.
checks=table(); scan=table(); boundaryMetrics=table(); edgeDiagnostics=table();
wall=btms.rectangleScreen(cfg.screen); S=cfg.sourceM; R=cfg.receiverM;
base=btms.screenResponse(wall,S,R,cfg); scale=norm(R-S);
add('geometry','Four exterior edges',numel(wall.edges),4,0,'count','No internal triangulation edge is added.');
for j=1:4
    e=wall.edges(j); B=[e.inward;e.normal;e.tangent];
    add('geometry','Orthonormal edge frame '+string(j),norm(B*B.'-eye(3),'fro'),0,1e-12,'dimensionless','Proper edge-aligned local coordinates.');
    add('geometry','Right handed edge frame '+string(j),det(B),1,1e-12,'dimensionless','Prevents edge-sign reversal.');
    ref=btms.referenceFiniteEdgeTransfer(base.edgeGeometry(j),cfg);
    err=max(abs(base.edgeH(j,:)-ref))*scale;
    add('reference','Direct z-integral edge '+string(j),err,0,1e-8,'relative to 1/R','Separate quadrature variable; same analytical theory, not experimental ground truth.');
    er=base.edgeResponses(j);
    pre=er.t+0.5/cfg.fs<er.onset; post=er.t-0.5/cfg.fs>er.lastArrival;
    add('causality','Before onset edge '+string(j),max(abs(er.h(pre))),0,1e-13,'1/m','No contribution in bins entirely before minimum path delay.');
    add('causality','After endpoint support edge '+string(j),max(abs(er.h(post))),0,1e-13,'1/m','No contribution in bins beyond all finite-edge paths.');
    add('numerics','Inverse-tanh clamps edge '+string(j),er.roundoffClamps,0,0,'count','No clipping of inverse-transform domain in baseline.');
    for k=1:numel(cfg.frequencies)
        z=base.edgeH(j,k);
        edgeDiagnostics=[edgeDiagnostics; table(j,e.name,cfg.frequencies(k),er.onset,er.lastArrival, ...
            real(z),imag(z),abs(z),angle(z), ...
            'VariableNames',{'EdgeID','EdgeName','Frequency_Hz','Onset_s','LastArrival_s', ...
            'Real_per_m','Imag_per_m','Magnitude_per_m','Phase_rad'})]; %#ok<AGROW>
    end
end
add('window','Entire baseline response retained',double(base.windowComplete),1,0,'boolean','Finite edge support and all nonzero rays fit the IR window.');
add('assembly','Separate IR components sum',max(abs(base.total-base.direct-base.reflected-sum(base.edgeIR,2))),0,1e-13,'1/m','Direct and reflected rays appear only once.');
add('assembly','Separate complex components sum',max(abs(base.H-base.ga.HDirect-base.ga.HReflected-sum(base.edgeH,1))),0,1e-13,'1/m','Signed coherent sum, not sum of magnitudes.');
% Verify direct/finite-reflection visibility independently of diffraction.
C=wall.centerM; n=wall.normal; u=wall.axisU; v=wall.axisV;
source=C-5*n;
back=btms.screenResponse(wall,source,C+5*n,cfg);
front=btms.screenResponse(wall,source,C-3*n+0.5*u,cfg);
outside=btms.screenGeometricalResponse(wall,source,C+5*n+3*wall.widthM*u,cfg);
outsideReflection=btms.screenGeometricalResponse(wall,source,C-3*n+3*wall.widthM*u,cfg);
add('visibility','LOS through rectangle is blocked',back.ga.directWeight,0,0,'weight','Plane intersection lies inside all four boundaries.');
add('visibility','No cross-screen specular reflection',back.ga.reflectionWeight,0,0,'weight','Opposite sides cannot share a specular reflection on this opaque screen.');
add('visibility','LOS outside rectangle is clear',outside.directWeight,1,0,'weight','An intersection with the infinite plane alone does not block the ray.');
add('visibility','Same-side direct ray retained',front.ga.directWeight,1,0,'weight','Source and receiver lie on the same side.');
add('visibility','Specular point inside rectangle',front.ga.reflectionWeight,1,0,'weight','Single physical reflecting face, not four reflected copies.');
add('visibility','Specular point outside rectangle',outsideReflection.reflectionWeight,0,0,'weight','Finite surface footprint respected.');
add('normalization','Free-space direct amplitude',sum(outside.direct),1/outside.directLengthM,1e-13,'1/m','No source normalization or duplicated distance attenuation.');
add('normalization','Rigid reflected amplitude',sum(front.reflected),1/front.ga.reflectionLengthM,1e-13,'1/m','Reflection coefficient +1.');
add('symmetry','Centered top/bottom edge response',max(abs(back.edgeH(1,:)-back.edgeH(3,:)))*10,0,1e-10,'relative to 1/R','Symmetry of both geometry and phase.');
add('symmetry','Centered left/right edge response',max(abs(back.edgeH(2,:)-back.edgeH(4,:)))*10,0,1e-10,'relative to 1/R','All exterior edges are retained, including the free bottom edge.');
mirrored=btms.screenResponse(wall,source,C+5*n-0.8*u+0.3*v,cfg);
original=btms.screenResponse(wall,source,C+5*n+0.8*u+0.3*v,cfg);
add('symmetry','Receiver mirrored horizontally',max(abs(mirrored.H-original.H))*10,0,1e-10,'relative to 1/R','Entire field is mirror symmetric.');
for side=[-1 1]
    rr=C+side*3*n+0.6*u+0.2*v;
    a=btms.screenResponse(wall,source,rr,cfg); b=btms.screenResponse(wall,rr,source,cfg);
    add('reciprocity','Exchange source/receiver side '+string(side),max(abs(a.H-b.H))*norm(rr-source),0,1e-10,'relative to 1/R','Reciprocal medium, direct/reflection and all edges.');
end
oppositeFace=btms.screenResponse(wall,C+5*n,C+3*n+0.5*u,cfg);
add('symmetry','Both faces of screen',max(abs(front.H-oppositeFace.H))*norm(front.receiverM-front.sourceM),0,1e-10,'relative to 1/R','Two-sided rigid screen, without duplicated reflections.');
theta=0.37; Q=[cos(theta) -sin(theta) 0;sin(theta) cos(theta) 0;0 0 1]; shift=[1.2 -0.7 2.1];
rot=cfg.screen; rot.centerM=rot.centerM*Q.'+shift;
rot.axisU=rot.axisU*Q.'; rot.axisV=rot.axisV*Q.';
rotated=btms.screenResponse(btms.rectangleScreen(rot),S*Q.'+shift,R*Q.'+shift,cfg);
add('coordinates','Rigid world rotation and translation',max(abs(base.H-rotated.H))*scale,0,1e-9,'relative to 1/R','Only relative geometry may change the sound field.');
% Two-sided boundary limits for all FOUR edges, shadow and reflection zones.
for j=1:4
    edge=wall.edges(j); midpoint=(edge.startM+edge.endM)/2;
    for kind=["shadow" "reflection"]
        if kind=="shadow", normalDistance=5; else, normalDistance=-3; end
        factor=(5+abs(normalDistance))/5;
        boundaryReceiver=C+normalDistance*n+factor*(midpoint-C);
        center=btms.screenResponse(wall,source,boundaryReceiver,cfg);
        rayLength=norm(source-midpoint)+norm(boundaryReceiver-midpoint);
        label=kind+"_"+edge.name;
        jumps=zeros(size(cfg.wallBoundaryOffsetsM));
        for aidx=1:numel(cfg.wallBoundaryOffsetsM)
            offset=cfg.wallBoundaryOffsetsM(aidx);
            plus=btms.screenResponse(wall,source,boundaryReceiver+factor*offset*edge.inward,cfg);
            minus=btms.screenResponse(wall,source,boundaryReceiver-factor*offset*edge.inward,cfg);
            jumps(aidx)=max(abs(plus.H-minus.H))*rayLength;
            gaJump=max(abs(plus.ga.HDirect+plus.ga.HReflected-minus.ga.HDirect-minus.ga.HReflected))*rayLength;
            boundaryMetrics=[boundaryMetrics; table(label,offset,jumps(aidx),gaJump, ...
                'VariableNames',{'Case','IntersectionOffset_m','TotalJump_normalized','GAOnlyJump_normalized'})]; %#ok<AGROW>
            for k=1:numel(cfg.frequencies)
                scan=[scan; scanRow(label,j,-offset,cfg.frequencies(k),minus,k); ...
                    scanRow(label,j,offset,cfg.frequencies(k),plus,k)]; %#ok<AGROW>
            end
        end
        for k=1:numel(cfg.frequencies)
            scan=[scan; scanRow(label,j,0,cfg.frequencies(k),center,k)]; %#ok<AGROW>
        end
        add(label,'Total complex boundary jump',jumps(end),0,1e-3,'relative to 1/Lboundary','Opposite sides at final configured offset; max over all frequencies.');
        add(label,'Exact boundary vs two-sided mean',max(abs(center.H-(plus.H+minus.H)/2))*rayLength,0,1e-4,'relative to 1/Lboundary','Half-ray convention at one edge, not a smooth crossfade.');
        add(label,'Boundary limit convergence',double(jumps(end)<0.02*jumps(1)),1,0,'boolean','Approaching the same geometric boundary from both sides.');
        add(label,'GA-only negative control',gaJump,1,1e-3,'relative to 1/Lboundary','The omitted diffraction case must retain the jump.');
        add(label,'Signed IR-bin continuity',norm(plus.total-minus.total,1)*rayLength,0,1e-3,'relative to 1/Lboundary','Checks time-bin area, not merely transfer magnitude.');
        if kind=="shadow", weight=center.ga.directWeight; else, weight=center.ga.reflectionWeight; end
        add(label,'Boundary ray weight',weight,0.5,0,'weight','One boundary edge, away from corners.');
    end
end
% Convergence close to a boundary, including finite-edge endpoint effects.
cc=cfg; cc.quadratureOrder=2*cfg.quadratureOrder;
fine=btms.screenResponse(wall,S,R,cc);
add('quadrature','Baseline vs doubled order',max(abs(base.H-fine.H))*scale,0,cfg.wallQuadratureTolerance,'relative to 1/R','Entire four-edge response.');
for offset=[1e-3 1e-5 1e-6]
    edge=wall.edges(2); P=(edge.startM+edge.endM)/2+offset*edge.inward;
    rr=C+5*n+2*(P-C);
    a=btms.screenResponse(wall,source,rr,cfg); b=btms.screenResponse(wall,source,rr,cc);
    add('quadrature','Near boundary offset '+string(offset),max(abs(a.H-b.H))*norm(rr-source),0,cfg.wallQuadratureTolerance,'relative to 1/R','Configured order vs doubled order; tolerance fixed before execution.');
end
% Large-screen limit in the RETAINED TIME WINDOW, with one nearby edge.
large=cfg.screen; large.widthM=200; large.heightM=200;
large.centerM=C+(wall.widthM/2-large.widthM/2)*u;
largeWall=btms.rectangleScreen(large);
largeResponse=btms.screenResponse(largeWall,S,R,cfg);
infiniteGeometry=largeResponse.edgeGeometry(2); infiniteGeometry.edgeLimits=[-Inf Inf];
halfplane=btms.totalResponse(infiniteGeometry,cfg);
add('limit','Single nearby edge limit in retained window',max(abs(largeResponse.H-halfplane.H))*scale,0,1e-8,'relative to 1/R','Other edges are causally outside the window; NOT an infinite-time frequency limit.');
% Guards: do not hide singular/corner cases with empirical weights.
cornerReceiver=C+5*n+2*(wall.verticesM(3,:)-C);
add('guard','Exact corner explicitly unsupported',double(rejects(@()btms.screenResponse(wall,source,cornerReceiver,cfg),'btms:screenCorner')),1,0,'boolean','No unverified quarter-ray rule.');
add('guard','Coplanar source explicitly unsupported',double(rejects(@()btms.screenResponse(wall,C+10*u,R,cfg),'btms:screenCoplanar')),1,0,'boolean','Grazing/coplanar singular configurations need a dedicated limit.');
bad=cfg.screen; bad.axisV=bad.axisU;
add('guard','Invalid screen axes rejected',double(rejects(@()btms.rectangleScreen(bad),'btms:screenAxes')),1,0,'boolean','Nonorthogonal basis must not silently alter geometry.');
% Corner approaches are stored as diagnostic samples, without a PASS claim.
cornerScan=table();
for d=[0.2 0.1 0.02 0.005]
    for side=[-1 1]
        P=wall.verticesM(3,:)+side*d*(u+v);
        rr=C+5*n+2*(P-C); a=btms.screenResponse(wall,source,rr,cfg);
        for k=1:numel(cfg.frequencies)
            cornerScan=[cornerScan; table(side*d,cfg.frequencies(k),real(a.H(k)),imag(a.H(k)), ...
                'VariableNames',{'CornerOffset_m','Frequency_Hz','TotalReal_per_m','TotalImag_per_m'})]; %#ok<AGROW>
        end
    end
end
checks=[checks; researchtest.row('scope','Four-edge model is first order only','INFO',1,NaN,NaN,'order','No multiple-edge sequences or separate corner-scattering solution.'); ...
    researchtest.row('scope','Independent finite-screen BEM/FEM or measured reference','NOT_EVALUATED',NaN,NaN,NaN,'','Direct-z quadrature verifies implementation of the same model, not its physical completeness.'); ...
    researchtest.row('scope','Exact corners and physical near-corner accuracy','NOT_EVALUATED',NaN,NaN,NaN,'','Approach samples saved; exact corner calls rejected.'); ...
    researchtest.row('scope','Ground, thickness, impedance and multiple obstacles','NOT_EVALUATED',NaN,NaN,NaN,'','Four free edges of a zero-thickness isolated rigid screen only.'); ...
    researchtest.row('scope','Moving sources, actual WAV and production artifacts','NOT_EVALUATED',NaN,NaN,NaN,'','No dataset regeneration and no production synthesizer changes.')];
result.checks=checks; result.boundaryScan=scan; result.boundaryMetrics=boundaryMetrics;
result.edgeDiagnostics=edgeDiagnostics; result.cornerScan=cornerScan;
result.example=base; result.shadowExample=back; result.reflectionExample=front;
result.config=cfg; result.wall=wall;
    function add(caseName,name,value,expected,tolerance,unit,detail)
        checks=[checks; researchtest.check(caseName,name,value,expected,tolerance,unit,detail)];
    end
end

function tf=rejects(action,identifier)
%REJECTS True only for the explicitly expected exception identifier.
tf=false;
try
    action();
catch err
    tf=strcmp(err.identifier,identifier);
end
end

function t=scanRow(label,edge,offset,f,response,k)
%SCANROW Signed component transfers, geometry and GA weights for one sample.
d=response.ga.HDirect(k); r=response.ga.HReflected(k); e=sum(response.edgeH(:,k)); h=response.H(k);
t=table(string(label),edge,offset,f,response.receiverM(1),response.receiverM(2),response.receiverM(3), ...
    response.ga.directWeight,response.ga.reflectionWeight,real(d),imag(d),real(r),imag(r),real(e),imag(e),real(h),imag(h), ...
    'VariableNames',{'Case','BoundaryEdgeID','IntersectionOffset_m','Frequency_Hz','ReceiverX_m','ReceiverY_m','ReceiverZ_m', ...
    'DirectWeight','ReflectionWeight','DirectReal_per_m','DirectImag_per_m','ReflectedReal_per_m','ReflectedImag_per_m', ...
    'DiffractedReal_per_m','DiffractedImag_per_m','TotalReal_per_m','TotalImag_per_m'});
end
