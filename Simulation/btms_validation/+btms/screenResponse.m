function out = screenResponse(wall,sourceM,receiverM,cfg)
%SCREENRESPONSE First-order finite-screen approximation, NOT an exact solution.
% Inputs: wall from rectangleScreen, sourceM/receiverM [m], btms_config cfg.
% Outputs: direct/reflected/diffracted/total IR bins [1/m], complex H [1/m],
% edgeIR [time x 4], edgeH [4 x frequency], and per-edge geometry/arrival data.
% Reuses the validated BTMS edge integral. All four exterior edges contribute;
% direct and specular rays are added ONCE per wall, never once per edge.
% Scope: stationary point source, rigid zero-thickness screen, free space.
% Multiple-edge sequences, corner scattering and impedance are NOT included.
out.ga=btms.screenGeometricalResponse(wall,sourceM,receiverM,cfg);
out.t=out.ga.t;
out.edgeIR=zeros(numel(out.t),4);
out.edgeH=complex(zeros(4,numel(cfg.frequencies)));
out.windowComplete=out.ga.windowComplete;
for j=1:4
    g=btms.screenEdgeGeometry(wall.edges(j),sourceM,receiverM);
    e=btms.edgeResponse(g,cfg);
    out.edgeIR(:,j)=e.h; out.edgeH(j,:)=e.H;
    out.edgeGeometry(j)=g; out.edgeResponses(j)=e;
    out.windowComplete=out.windowComplete && e.lastArrival<=e.retainedUntil;
end
out.direct=out.ga.direct; out.reflected=out.ga.reflected;
out.diffracted=sum(out.edgeIR,2);
out.total=out.direct+out.reflected+out.diffracted;
out.H=out.ga.HDirect+out.ga.HReflected+sum(out.edgeH,1);
out.sourceM=sourceM; out.receiverM=receiverM; out.wall=wall;
out.frequencies=cfg.frequencies(:).';
out.model="GA_plus_four_finite_BTMS_edges_first_order_only";
out.physicallyValidated=false; % Internal checks are not independent ground truth.
end
