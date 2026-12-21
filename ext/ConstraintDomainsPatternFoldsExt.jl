module ConstraintDomainsPatternFoldsExt

import ConstraintDomains: domain
import PatternFolds: IntervalsFold, unfold

"""Materialize a folded pattern as ordinary intervals without changing the caller's cursor."""
domain(fold::IntervalsFold) = domain(unfold(deepcopy(fold)))

function domain(fold::IntervalsFold{BigFloat})
    bits = max(
        precision(BigFloat),
        precision(first(fold.pattern)),
        precision(last(fold.pattern)),
        precision(fold.gap),
    )
    return setprecision(BigFloat, bits) do
        domain(unfold(deepcopy(fold)))
    end
end

end
