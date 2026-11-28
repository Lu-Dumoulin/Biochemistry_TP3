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

"Seed end on a line from channel 2: try lines shifted sideways by -3..3 px, keep the one where the seed bar is brightest."
function seed_from_c2(c2, line; n=120, side=-3:3)
    r1, c1, r2, c2_ = line; L = hypot(r2 - r1, c2_ - c1); ur, uc = (r2 - r1) / L, (c2_ - c1) / L
    best = (-Inf, nothing)
    for o in side
        l = (r1 - o * uc, c1 + o * ur, r2 - o * uc, c2_ + o * ur)
        p = profile(c2, l, n); e = seed_end(p)
        e === nothing && continue
        contrast = maximum(p[1:min(end, 80)]) - quantile(p, 0.3)
        contrast > best[1] && (best = (contrast, e))
    end
    best[2]
end

using PNGFiles, ColorTypes, FixedPointNumbers
want = split(ENV["WANT"], ","); out = ARGS[2]; mkpath(out)
for (mname, pat) in sort(collect(names))
    sel = [k for k in kym if k[2] == mname && any(w -> occursin(w, k[1]), want)]
    isempty(sel) && continue
    m = read_movie(joinpath(raw, only(x for x in readdir(raw) if occursin(pat, x))))
    imaged = [t for t in 1:m.frames if mean(view(m.data, :, :, 2, t)) > 0]
    c2 = Float32.(dropdims(mean(Float32.(m.data[:, :, 2, imaged]); dims=3); dims=3)); c1 = max_projection(m, 1)
    n(x) = (y = x .- Movies.box_mean(x, 25); clamp.((y .- quantile(vec(y), 0.05)) ./ (quantile(vec(y), 0.995) - quantile(vec(y), 0.05)), 0, 1))
    a, b = n(c1), n(c2); H, W = size(a)
    for k in sel
        r1, c1_, r2, c2_ = parse.(Float64, k[4:7])
        rm, cm = round(Int, (r1 + r2) / 2), round(Int, (c1_ + c2_) / 2); h = 90
        rr = clamp(rm - h, 1, H):clamp(rm + h, 1, H); cc = clamp(cm - h, 1, W):clamp(cm + h, 1, W)
        img = [RGB{N0f8}(b[i, j], a[i, j], b[i, j]) for i in rr, j in cc]
        L = hypot(r2 - r1, c2_ - c1_)
        for s in 0:0.5:L
            i = round(Int, r1 + (r2 - r1) * s / L) - first(rr) + 1; j = round(Int, c1_ + (c2_ - c1_) * s / L) - first(cc) + 1
            checkbounds(Bool, img, i, j) && (img[i, j] = RGB{N0f8}(1, 1, 1))
        end
        PNGFiles.save(joinpath(out, k[1]), repeat(img, inner=(3, 3)))
    end
    m = nothing; GC.gc()
end
