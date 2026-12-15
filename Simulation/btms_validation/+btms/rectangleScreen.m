function wall = rectangleScreen(spec)
%RECTANGLESCREEN Construct a zero-thickness, two-sided rigid rectangular wall.
% Input spec: centerM [1x3 m], orthonormal axisU/axisV [unit vectors],
% widthM/heightM [m]. Output wall: vertices [m], four oriented edges, normal.
% No ground/contact, absorption, transmission, thickness, or interior diagonal.
validateattributes(spec.centerM,{'numeric'},{'real','finite','size',[1 3]});
validateattributes(spec.axisU,{'numeric'},{'real','finite','size',[1 3]});
validateattributes(spec.axisV,{'numeric'},{'real','finite','size',[1 3]});
validateattributes(spec.widthM,{'numeric'},{'real','finite','positive','scalar'});
validateattributes(spec.heightM,{'numeric'},{'real','finite','positive','scalar'});
u=spec.axisU; v=spec.axisV;
assert(abs(norm(u)-1)<1e-12 && abs(norm(v)-1)<1e-12 && abs(dot(u,v))<1e-12, ...
    'btms:screenAxes','Screen axes must be orthonormal.');
wall=spec; wall.normal=cross(u,v);
uv=[-1 -1;1 -1;1 1;-1 1].*[spec.widthM spec.heightM]/2;
wall.verticesM=spec.centerM+uv(:,1)*u+uv(:,2)*v;
wall.model="zero_thickness_rigid_rectangle_no_ground";
names=["bottom" "right" "top" "left"];
for j=1:4
    a=wall.verticesM(j,:); b=wall.verticesM(mod(j,4)+1,:);
    tangent=(b-a)/norm(b-a);
    edge.id=j; edge.name=names(j); edge.startM=a; edge.endM=b;
    edge.lengthM=norm(b-a); edge.tangent=tangent;
    edge.inward=cross(wall.normal,tangent); edge.normal=wall.normal;
    wall.edges(j)=edge;
end
end
