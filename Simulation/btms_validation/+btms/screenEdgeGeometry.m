function g = screenEdgeGeometry(edge,sourceM,receiverM)
%SCREENEDGEGEOMETRY Convert world points to a finite half-plane edge frame.
% Inputs edge from rectangleScreen, sourceM/receiverM [1x3 m]. Output g is
% compatible with existing edgeResponse: [radius m,azimuth rad,axial z m].
% Basis (inward,normal,tangent) is right-handed. The material ray is theta=0
% or 2*pi, so exterior alpha=2*pi; the finite physical segment is [0,length].
g.alpha=2*pi;
g.source=toCylindrical(sourceM,edge);
g.receiver=toCylindrical(receiverM,edge);
g.edgeLimits=[0 edge.lengthM];
end

function p = toCylindrical(pointM,edge)
%TOCYLINDRICAL World point [m] -> edge radius [m], angle [rad], axial z [m].
q=pointM-edge.startM;
x=dot(q,edge.inward); y=dot(q,edge.normal);
p=[hypot(x,y),mod(atan2(y,x),2*pi),dot(q,edge.tangent)];
end
