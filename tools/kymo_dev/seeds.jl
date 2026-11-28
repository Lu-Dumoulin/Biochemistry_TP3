include(joinpath(ENV["REPO"], "src", "Movies.jl")); using .Movies, Statistics, LinearAlgebra
raw = ARGS[1]; D = joinpath(ENV["REPO"], "data")
names = Dict("movie A" => "0-5ulSEEDS - Position 0", "movie B" => "1ulSEEDS - Position 0", "movie C" => "1ulSEEDS - Position 1")
kym = read_table(joinpath(D, "kymographs_movies", "kymographs.csv"))
user = Dict(r[2] => parse(Int, r[3]) for r in read_table(joinpath(D, "movies", "seeds.csv")) if r[1] == "ready")
"Seeds: bright bars of the channel-2 image, as segments (r1, c1, r2, c2)."
seed_bars(c2) = detect_lines(c2; level=0.35, min_area=20, min_length=8, extend=0)
"""
For a kymograph line (start = seed side), the seed bar lying on it: nearly parallel (< 12°), within 4 px of the
line axis, and ending near the start of the microtubule. Returns the position of the seed's far end along the
line (px from the line start; may be negative), or nothing.
"""
function seed_on_line(bars, line; max_angle=12, max_off=4.0)
    r1, c1, r2, c2 = Float64.(line); L = hypot(r2 - r1, c2 - c1); u = [(r2 - r1) / L, (c2 - c1) / L]; nrm = [-u[2], u[1]]
    best = nothing
    for b in bars
        p, q = [b[1], b[2]], [b[3], b[4]]; v = normalize(q - p)
        acosd(clamp(abs(dot(v, u)), 0, 1)) > max_angle && continue
        offs = (dot(p - [r1, c1], nrm), dot(q - [r1, c1], nrm))
        maximum(abs.(offs)) > max_off && continue
        along = sort([dot(p - [r1, c1], u), dot(q - [r1, c1], u)])   # seed spans along[1]..along[2]
        # the microtubule grows from the seed's far end; keep the seed whose far end is the closest to where the
        # line's microtubule starts (it must not start beyond the middle of the line)
        along[1] > L / 2 && continue
        cand = (score=abs(along[2] - 25), far=along[2], near=along[1])
        (best === nothing || cand.score < best.score) && (best = cand)
    end
    best
end
res = []
for (mname, pat) in sort(collect(names))
    m = read_movie(joinpath(raw, only(x for x in readdir(raw) if occursin(pat, x))))
    imaged = [t for t in 1:m.frames if mean(view(m.data, :, :, 2, t)) > 0]
    c2 = Float32.(dropdims(mean(Float32.(m.data[:, :, 2, imaged]); dims=3); dims=3))
    bars = seed_bars(c2)
    println(mname, ": ", length(bars), " seed bars")
    for k in kym
        k[2] == mname || continue
        s = seed_on_line(bars, parse.(Float64, k[4:7]))
        col = s === nothing ? nothing : round(Int, s.far) + 1      # column in the kymograph (1 = line start)
        push!(res, (k[1], col, get(user, k[1], nothing), s))
    end
    m = nothing; GC.gc()
end
let ok = 0, n = 0
for (f, c, u, s) in res
    tag = u === nothing ? "" : c === nothing ? "  (no seed found)" : u <= 3 ? (c <= 3 ? "  ✓ (seed outside)" : "  ✗ user: outside") : abs(c - u) <= 6 ? "  ✓" : "  ✗"
    if u !== nothing; n += 1; occursin("✓", tag) && (ok += 1); end
    println(rpad(f, 26), " channel 2: ", c === nothing ? "-" : c, "   user: ", u === nothing ? "-" : u, tag)
end
println("agreement: $ok of $n")
end
