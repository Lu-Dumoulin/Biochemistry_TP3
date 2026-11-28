# Ground truth (the user's hand traces) and comparison with an automatic tracing.
include(joinpath(ENV["REPO"], "src", "MTLab.jl")); include(joinpath(ENV["REPO"], "src", "Movies.jl"))
using .MTLab, .Movies, Statistics
const D = joinpath(ENV["REPO"], "data")
corners_of(rows, a, b) = [(parse(Int, r[3]), parse(Int, r[4])) for r in rows if r[1] == a && r[2] == b]
readcsv(f) = [String.(split(l, ",")) for l in readlines(f) if !isempty(strip(l)) && !startswith(l, "#") && tryparse(Float64, split(l, ",")[min(2, end)]) !== nothing]
"Each ground-truth kymograph: (; name, img, truth corners, seed, px_per_um, px_per_min, reference corners)."
function ground_truth()
    traces = read_table(joinpath(D, "movies", "traces.csv")); seeds = read_table(joinpath(D, "movies", "seeds.csv"))
    seed_of(a, b, default) = (v = [parse(Int, r[3]) for r in seeds if r[1] == a && r[2] == b]; isempty(v) ? default : v[end])
    out = []
    kd = joinpath(D, "kymographs_movies")
    ref = Dict{String,Vector{Tuple{Int,Int}}}()
    for r in readcsv(joinpath(kd, "reference_traces.csv")); push!(get!(ref, r[1], Tuple{Int,Int}[]), (parse(Int, r[2]), parse(Int, r[3]))); end
    for k in read_table(joinpath(kd, "kymographs.csv"))
        c = corners_of(traces, "ready", k[1]); length(c) >= 2 || continue
        img = Float64.(reinterpret(UInt8, read_png_gray(joinpath(kd, k[1]))))
        push!(out, (; name="movie:" * k[1], img, truth=c, seed=seed_of("ready", k[1], parse(Int, k[11])),
                    px_per_um=1 / 0.11, px_per_min=60 / parse(Float64, k[9]), ref=get(ref, k[1], Tuple{Int,Int}[])))
    end
    pd = joinpath(D, "kymographs_paper")
    cal = Dict(r[1] => r for r in readcsv(joinpath(pd, "calibration.csv")))
    pref = Dict{String,Vector{Tuple{Int,Int}}}()
    for r in readcsv(joinpath(pd, "reference_traces.csv")); push!(get!(pref, r[1], Tuple{Int,Int}[]), (parse(Int, r[2]), parse(Int, r[3]))); end
    for n in sort([k for k in keys(cal) if startswith(k, "kymograph_")])
        c = corners_of(traces, "paper", n); length(c) >= 2 || continue
        img = Float64.(reinterpret(UInt8, read_png_gray(joinpath(pd, n * ".png"))))
        push!(out, (; name="paper:" * n, img, truth=c, seed=seed_of("paper", n, minimum(last, pref[n])),
                    px_per_um=parse(Float64, cal[n][3]) / 2, px_per_min=parse(Float64, cal[n][4]) / 2, ref=pref[n]))
    end
    out
end
"8-bit grayscale PNG reader for the files written by png_bytes (stored, uncompressed deflate) or by other tools (via zlib-free path not supported)."
function read_png_gray(path)
    # use PNGFiles if available in the environment that runs this
    img = Main.PNGFiles.load(path)
    return [round(UInt8, 255 * Float64(Main.ColorTypes.gray(Main.ColorTypes.Gray(p)))) for p in img]
end
"Edge position (column) on every row from corners, by linear interpolation; NaN outside."
function edge(corners, nrows)
    e = fill(NaN, nrows); length(corners) < 2 && return e
    for k in 1:length(corners) - 1
        (r1, c1), (r2, c2) = corners[k], corners[k + 1]
        for r in max(r1, 1):min(r2, nrows); e[r] = r2 == r1 ? c2 : c1 + (c2 - c1) * (r - r1) / (r2 - r1); end
    end
    e
end
events(t) = (cat=count(r -> r.end_event == "catastrophe", t.rows), res=count(r -> r.end_event == "rescue", t.rows),
             seed=count(r -> r.end_event == "seed_restart", t.rows))
"Compare an automatic tracing with the truth: edge error (µm, median over rows) and event counts."
function compare(g, auto)
    seg(c) = kymograph_segments(c; px_per_um=g.px_per_um, px_per_min=g.px_per_min, seed_col=g.seed)
    et, ea = edge(g.truth, size(g.img, 1)), edge(auto, size(g.img, 1))
    ok = .!isnan.(et) .& .!isnan.(ea)
    err = any(ok) ? median(abs.(et[ok] .- ea[ok])) / g.px_per_um : NaN
    (; err, truth=events(seg(g.truth)), auto=length(auto) >= 2 ? events(seg(auto)) : (cat=0, res=0, seed=0))
end
function report(gt, autos; label="")
    errs = Float64[]; tot = Dict(k => [0, 0, 0] for k in (:cat, :res, :seed))   # truth, auto, |diff|
    for (g, a) in zip(gt, autos)
        c = compare(g, a); push!(errs, c.err)
        for k in (:cat, :res, :seed)
            tot[k][1] += c.truth[k]; tot[k][2] += c.auto[k]; tot[k][3] += abs(c.truth[k] - c.auto[k])
        end
    end
    println(rpad(label, 24), " edge error median ", round(median(filter(!isnan, errs)); digits=2), " µm (90 %: ",
            round(quantile(filter(!isnan, errs), 0.9); digits=2), ")  | catastrophes ", tot[:cat][1], " vs ", tot[:cat][2],
            " (|Δ| ", tot[:cat][3], ")  rescues ", tot[:res][1], " vs ", tot[:res][2], " (|Δ| ", tot[:res][3],
            ")  back to seed ", tot[:seed][1], " vs ", tot[:seed][2], " (|Δ| ", tot[:seed][3], ")")
end
