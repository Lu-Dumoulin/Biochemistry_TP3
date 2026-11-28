include(joinpath(ENV["REPO"], "src", "Movies.jl")); using .Movies, Statistics
raw = ARGS[1]; D = joinpath(ENV["REPO"], "data")
names = Dict("movie A" => "0-5ulSEEDS - Position 0", "movie B" => "1ulSEEDS - Position 0", "movie C" => "1ulSEEDS - Position 1")
kym = read_table(joinpath(D, "kymographs_movies", "kymographs.csv"))
user = Dict(r[2] => parse(Int, r[3]) for r in read_table(joinpath(D, "movies", "seeds.csv")) if r[1] == "ready")
"profile of image `img` along the line, 3 px wide, one value per pixel of length"
function profile(img, line, n)
    r1, c1, r2, c2 = Float64.(line); L = hypot(r2 - r1, c2 - c1); ur, uc = (r2 - r1) / L, (c2 - c1) / L
    [mean(Movies.bilinear(img, r1 + (s - 1) * ur - o * uc, c1 + (s - 1) * uc + o * ur) for o in -1:1) for s in 1:n]
end
"end of the seed bar: last column (going right) of the first bright run starting in the left part"
function seed_end(p)
    bg, top = quantile(p, 0.3), maximum(p[1:min(end, 80)]); thr = bg + 0.5 * (top - bg)
    i = findfirst(>(thr), p[1:min(end, 80)]); i === nothing && return nothing
    j = i; while j < length(p) && p[j + 1] > thr; j += 1; end
    j
end
for (mname, pat) in sort(collect(names))
    m = read_movie(joinpath(raw, only(x for x in readdir(raw) if occursin(pat, x))))
    c2 = mean_projection(m, 2)
    pts = [(Tuple(parse.(Float64, k[4:7])), user[k[1]]) for k in kym if k[2] == mname && haskey(user, k[1]) && user[k[1]] > 3]
    best = (Inf, 0, 0, 0)
    for dy in -20:20, dx in -50:50
        errs = Float64[]
        for (line, s) in pts
            r1, c1, r2, c2_ = line
            e = seed_end(profile(c2, (r1 - dy, c1 - dx, r2 - dy, c2_ - dx), 120))
            push!(errs, e === nothing ? 30.0 : min(abs(e - s), 30.0))
        end
        med = median(errs); med < best[1] && (best = (med, dy, dx, length(errs)))
    end
    # error with no shift
    e0 = median([(e = seed_end(profile(c2, l, 120)); e === nothing ? 30.0 : min(abs(e - s), 30.0)) for (l, s) in pts])
    println("$mname: $(best[4]) user seeds; best shift (row, col) = ($(best[2]), $(best[3])) px → median error $(best[1]) px (no shift: $(e0) px)")
    m = nothing; GC.gc()
end
