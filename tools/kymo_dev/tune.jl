using PNGFiles, ColorTypes
include(joinpath(@__DIR__, "eval_lib.jl")); include(joinpath(@__DIR__, "sawtooth.jl"))
gt = ground_truth()
mv = [g for g in gt if startswith(g.name, "movie")]
train = mv[1:2:end]; test = mv[2:2:end]
"total |event count difference| + 10 × median edge error (µm)"
function score(set, kw)
    d = 0; errs = Float64[]
    for g in set
        a = trace_sawtooth(g.img, 31; px_per_um=g.px_per_um, px_per_min=g.px_per_min, kw...)
        c = compare(g, a); push!(errs, c.err)
        d += sum(abs(c.truth[k] - c.auto[k]) for k in (:cat, :res, :seed))
    end
    d + 10 * median(filter(!isnan, errs))
end
results = []
for theta in (0.1, 0.2, 0.3), pcat in (2.0, 5.0), pres in (3.0, 8.0), w in (2, 4)
    kw = (; theta, pcat, pres, pgrow=pcat, w)
    sc = score(train, kw); push!(results, (sc, kw)); println(round(sc; digits=1), "  ", kw); flush(stdout)
end
best = argmin(first, results)
println("BEST on train: ", best)
report(test, [g.ref for g in test]; label="test, current")
report(test, [trace_sawtooth(g.img, 31; px_per_um=g.px_per_um, px_per_min=g.px_per_min, best[2]...) for g in test]; label="test, sawtooth best")
