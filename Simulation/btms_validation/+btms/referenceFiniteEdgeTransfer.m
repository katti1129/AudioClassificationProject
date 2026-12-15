function H = referenceFiniteEdgeTransfer(g,cfg)
%REFERENCEFINITEEDGETRANSFER Independent direct-z quadrature for a finite edge.
% Input g: edge cylindrical geometry; cfg frequencies [Hz], c [m/s].
% Output H complex transfer [1/m], integrated over the ENTIRE finite edge.
% Same first-order BTMS formula, independent integration variable. This is
% an implementation cross-check, not a BEM/FEM/measurement reference.
% Do not use on/very near angular singularities; no u/v transform is reused.
btms.validate(g,cfg);
assert(all(isfinite(g.edgeLimits)),'btms:finiteReference','Finite edge required.');
s=g.source; r=g.receiver; nu=pi/g.alpha;
a=nu*[pi+s(2)+r(2),pi+s(2)-r(2),pi-s(2)+r(2),pi-s(2)-r(2)];
wrapped=mod(a+pi,2*pi)-pi;
assert(all(abs(wrapped)>1e-3),'btms:referenceBoundary','Use reference away from boundaries.');
H=complex(zeros(1,numel(cfg.frequencies)));
for k=1:numel(cfg.frequencies)
    H(k)=integral(@(z)integrand(z,cfg.frequencies(k)),g.edgeLimits(1),g.edgeLimits(2), ...
        'AbsTol',1e-12,'RelTol',1e-10);
end
    function value=integrand(z,f)
        % Signed line density [1/m^2] with propagation phase; z and lengths m.
        m=hypot(s(1),z-s(3)); l=hypot(r(1),z-r(3));
        eta=acosh(max(1,(m.*l+(z-s(3)).*(z-r(3)))/(s(1)*r(1))));
        beta=zeros(size(z));
        for term=1:4
            beta=beta+sin(a(term))./(2*sinh(nu*eta/2).^2+2*sin(a(term)/2)^2);
        end
        value=(-nu/(4*pi))*beta./(m.*l).*exp(-2i*pi*f*(m+l)/cfg.c);
    end
end
