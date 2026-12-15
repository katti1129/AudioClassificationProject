function out = screenGeometricalResponse(wall,sourceM,receiverM,cfg)
%SCREENGEOMETRICALRESPONSE One direct ray and one finite-screen reflection.
% Inputs wall: rectangleScreen output; sourceM/receiverM [m]; cfg as btms_config.
% Output IR bins / complex transfers [1/m], paths [m], boundary weights.
% Reflection uses an image source and an actual rectangle-membership test.
% Single-edge boundaries use 1/2 ray weight. Exact corner intersections are
% rejected, not assigned an unverified universal 1/4 weight.
validateattributes(sourceM,{'numeric'},{'real','finite','size',[1 3]});
validateattributes(receiverM,{'numeric'},{'real','finite','size',[1 3]});
ds=dot(sourceM-wall.centerM,wall.normal);
dr=dot(receiverM-wall.centerM,wall.normal);
scale=max([1 wall.widthM wall.heightM norm(sourceM-wall.centerM) norm(receiverM-wall.centerM)]);
tol=16*eps(scale); % Machine-roundoff classification only, not a fade width.
assert(abs(ds)>tol && abs(dr)>tol,'btms:screenCoplanar', ...
    'Source/receiver on the screen plane are outside this validation stage.');
out.directLengthM=norm(receiverM-sourceM);
assert(out.directLengthM>tol,'btms:screenCoincident','Source and receiver must differ.');
out.directWeight=1; out.reflectionWeight=0;
out.intersectionM=nan(1,3); out.reflectionPointM=nan(1,3);
out.reflectionLengthM=NaN; out.directBoundary=false; out.reflectionBoundary=false;
out.directMarginsM=nan(1,2); out.reflectionMarginsM=nan(1,2);
if sign(ds)~=sign(dr)
    out.intersectionM=sourceM+(ds/(ds-dr))*(receiverM-sourceM);
    [fraction,boundary,margins]=membership(out.intersectionM,wall,tol);
    out.directWeight=1-fraction; out.directBoundary=boundary;
    out.directMarginsM=margins;
else
    imageSource=sourceM-2*ds*wall.normal;
    out.reflectionPointM=imageSource+(ds/(ds+dr))*(receiverM-imageSource);
    [fraction,boundary,margins]=membership(out.reflectionPointM,wall,tol);
    out.reflectionWeight=fraction; out.reflectionBoundary=boundary;
    out.reflectionMarginsM=margins;
    out.reflectionLengthM=norm(receiverM-imageSource);
end
origin=0;
if isfield(cfg,'irTimeOriginSec'),origin=cfg.irTimeOriginSec;end
validateattributes(origin,{'numeric'},{'real','finite','scalar'});
out.t=origin+(0:ceil(cfg.irDuration*cfg.fs)).'/cfg.fs;
out.direct=zeros(size(out.t)); out.reflected=out.direct;
out.HDirect=complex(zeros(1,numel(cfg.frequencies))); out.HReflected=out.HDirect;
out.windowComplete=true;
[out.direct,out.HDirect,retained]=ray(out.directLengthM,out.directWeight,out.t,cfg);
out.windowComplete=out.windowComplete && retained;
if out.reflectionWeight>0
    [out.reflected,out.HReflected,retained]=ray(out.reflectionLengthM,out.reflectionWeight,out.t,cfg);
    out.windowComplete=out.windowComplete && retained;
end
end

function [fraction,boundary,margins]=membership(point,wall,tol)
%MEMBERSHIP Rectangle interior fraction: 0 outside, 1 inside, 1/2 on one edge.
q=point-wall.centerM;
margins=[wall.widthM/2-abs(dot(q,wall.axisU)),wall.heightM/2-abs(dot(q,wall.axisV))];
boundary=false;
if any(margins < -tol)
    fraction=0;
elseif all(abs(margins)<=tol)
    error('btms:screenCorner','Exact corner intersection requires a separate corner-limit model.');
elseif any(abs(margins)<=tol)
    fraction=0.5; boundary=true;
else
    fraction=1;
end
end

function [h,H,retained]=ray(lengthM,weight,t,cfg)
%RAY Area-sampled impulse and exact-delay complex transfer, both [1/m].
h=zeros(size(t)); H=complex(zeros(1,numel(cfg.frequencies))); retained=true;
if weight==0, return; end
ix=round((lengthM/cfg.c-t(1))*cfg.fs)+1;
if ix<1 || ix>numel(t), retained=false; return; end
h(ix)=weight/lengthM;
H=(weight/lengthM)*exp(-2i*pi*cfg.frequencies(:).'*lengthM/cfg.c);
end
