using PNGFiles, ColorTypes, FixedPointNumbers
include(joinpath(@__DIR__, "eval_lib.jl")); include(joinpath(@__DIR__, "sawtooth.jl"))
function draw!(rgb, corners, col)
    H, W = size(rgb)
    for k in 1:length(corners) - 1
        (r1, x1), (r2, x2) = corners[k], corners[k + 1]; n = max(1, abs(r2 - r1), abs(x2 - x1))
        for s in 0:n
            r = clamp(round(Int, r1 + (r2 - r1) * s / n), 1, H); x = clamp(round(Int, x1 + (x2 - x1) * s / n), 1, W)
            rgb[r, x] = col
        end
    end
end
gt = ground_truth(); out = ARGS[1]; mkpath(out); foreach(f -> rm(joinpath(out, f)), readdir(out))
kw = eval(Meta.parse(get(ENV, "KW", "(;)")))
for g in gt[parse.(Int, split(ENV["IDX"], ","))]
    seed = startswith(g.name, "movie") ? 31 : minimum(last, g.ref)
    a = trace_sawtooth(g.img, seed; px_per_um=g.px_per_um, px_per_min=g.px_per_min, kw...)
    rgb = RGB{N0f8}.(Gray.(g.img ./ 255))
    draw!(rgb, g.truth, RGB{N0f8}(0.1, 0.9, 0.2)); draw!(rgb, a, RGB{N0f8}(1, 0.2, 0.1))
    for r in 1:size(rgb, 1); rgb[r, clamp(seed, 1, end)] = RGB{N0f8}(0.3, 0.6, 1); end
    PNGFiles.save(joinpath(out, replace(g.name, ":" => "_")), repeat(rgb, inner=(2, 2)))
end
