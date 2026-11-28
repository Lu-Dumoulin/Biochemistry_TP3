# Kymographs that start at the seeds: seeds from channel 2, microtubules from channel 1.
# Usage: REPO=... julia --project=<env with PNGFiles> seed_kymos.jl <raw movie folder> <output folder> [movie letters]
include(joinpath(ENV["REPO"], "src", "Movies.jl")); using .Movies, Statistics, LinearAlgebra

const MOVIES = Dict("A" => "0-5ulSEEDS - Position 0", "B" => "1ulSEEDS - Position 0", "C" => "1ulSEEDS - Position 1")
const BEFORE = 20          # px of seed shown before the seed end (the seed end is column BEFORE + 1)
const AFTER = 60           # px of image beyond the furthest tip

"Mean of the frames where channel 2 was imaged (one frame in 20)."
function seed_image(m)
    imaged = [t for t in 1:m.frames if mean(view(m.data, :, :, 2, t)) > 0]
    Float32.(dropdims(mean(Float32.(m.data[:, :, 2, imaged]); dims=3); dims=3))
end

segment(l) = ([Float64(l[1]), Float64(l[2])], [Float64(l[3]), Float64(l[4])])
angle(u, v) = acosd(clamp(abs(dot(u, v)), 0, 1))
"distance from point p to the infinite line through a with direction u"
offaxis(p, a, u) = abs(dot(p - a, [-u[2], u[1]]))

"""
For each end of each seed, the microtubule that grows beyond it (if any), found in the channel-1
projection `g` (background-flattened): along directions within ±`spread`° of the seed axis, the bright run
that starts at the seed end; the direction with the longest run wins. A microtubule must be at least
`min_len` px long. Returns named tuples with the seed end `s`, the growth direction `u`, the furthest tip.
"""
function seed_ends(seeds, g; thr, c2=nothing, spread=15, min_len=12, max_len=400, gap=5)
    H, W = size(g); out = []
    for (j, sd) in enumerate(seeds)
        p, q = segment(sd); norm(q - p) < 3 && continue
        v = (q - p) / norm(q - p)
        for (e, dir) in ((q, v), (p, -v))
            best = (0, dir)
            for th in -spread:1.5:spread
                u = [cosd(th) -sind(th); sind(th) cosd(th)] * dir
                n = 0; miss = 0; last = 0
                for t in 1:max_len
                    x = e + t * u
                    (2 <= x[1] <= H - 1 && 2 <= x[2] <= W - 1) || break
                    val = mean(Movies.bilinear(g, x[1] + o * u[2], x[2] - o * u[1]) for o in -1:1)
                    if val > thr
                        last = t; miss = 0
                    else
                        miss += 1; miss > gap && break
                    end
                end
                last > best[1] && (best = (last, u))
            end
            best[1] >= min_len || continue
            u = best[2]; tip = e + best[1] * u
            # the seed end, measured along this axis in channel 2: where the seed signal falls to half
            # its height, going from the seed's middle toward the microtubule
            if c2 !== nothing
                mid = (p + q) / 2
                prof = [mean(Movies.bilinear(c2, (mid + t * u)[1] + o * u[2], (mid + t * u)[2] - o * u[1]) for o in -1:1)
                        for t in 0:0.5:(dot(tip - mid, u)) if 2 <= (mid + t * u)[1] <= H - 1 && 2 <= (mid + t * u)[2] <= W - 1]
                if length(prof) > 10
                    top = maximum(prof[1:min(end, 20)]); bg = quantile(prof, 0.2)
                    k = findfirst(i -> prof[i] < bg + 0.5 * (top - bg), argmax(prof[1:min(end, 20)]):length(prof))
                    k === nothing || (e = mid + (argmax(prof[1:min(end, 20)]) + k - 2) * 0.5 * u)
                end
            end
            dot(tip - e, u) >= min_len && push!(out, (; seed=j, s=e, u, tip, len=dot(tip - e, u)))
        end
    end
    out
end

"line from BEFORE px inside the seed to AFTER px beyond the tip, clipped to the image"
function kymo_line(p, H, W)
    a = p.s - BEFORE * p.u
    L = dot(p.tip - p.s, p.u) + AFTER
    b = p.s + L * p.u
    room(x, y, dx, dy) = minimum((dx > 0 ? (H - x) / dx : dx < 0 ? (1 - x) / dx : Inf, dy > 0 ? (W - y) / dy : dy < 0 ? (1 - y) / dy : Inf))
    L = min(L, room(p.s[1], p.s[2], p.u[1], p.u[2]))
    (a[1], a[2], p.s[1] + L * p.u[1], p.s[2] + L * p.u[2])
end
inside(l, H, W) = all(1 <= x <= H for x in (l[1], l[3])) && all(1 <= y <= W for y in (l[2], l[4]))

function main(raw, out, letters)
    mkpath(out)
    for k in letters
        m = read_movie(joinpath(raw, only(x for x in readdir(raw) if occursin(MOVIES[k], x))))
        H, W = size(m.data)[1:2]
        c1 = max_projection(m, 1); c2 = seed_image(m)
        seeds = detect_lines(c2; level=0.35, min_area=15, min_length=4, extend=0)
        g = c1 .- Movies.box_mean(c1, 25); thr = quantile(vec(g), 0.5) + 0.4 * (quantile(vec(g), 0.999) - quantile(vec(g), 0.5))
        pairs = seed_ends(seeds, g; thr, c2)
        println("movie $k: $(length(seeds)) seeds, $(length(pairs)) seed ends with a microtubule")
        rows = String[]
        for (n, p) in enumerate(pairs)
            l = kymo_line(p, H, W)
            inside(l, H, W) || continue
            kym = kymograph(m, 1, l)
            f = "$(k)_seed$(lpad(p.seed, 3, '0'))_$(n).png"
            write(joinpath(out, f), png_bytes(gray8(kym; lo=0.02, hi=0.995)))
            push!(rows, join((f, "movie $k", p.seed, n, round.(Int, l)..., round(m.um_per_px; digits=4), round(m.s_per_frame; digits=3), BEFORE + 1), ","))
        end
        open(joinpath(out, "kymographs_$k.csv"), "w") do io
            println(io, "file,movie,seed,end,row1,col1,row2,col2,um_per_px,s_per_frame,seed_col"); foreach(r -> println(io, r), rows)
        end
        # control image: microtubules (green), seeds (magenta), kymograph lines (white)
        flat(x) = (y = x .- Movies.box_mean(x, 25); clamp.((y .- quantile(vec(y), 0.05)) ./ (quantile(vec(y), 0.995) - quantile(vec(y), 0.05)), 0, 1))
        g, s2 = flat(c1), flat(c2)
        img = [(s2[i, j], g[i, j], s2[i, j]) for i in 1:H, j in 1:W]
        for p in pairs
            l = kymo_line(p, H, W); Lk = hypot(l[3] - l[1], l[4] - l[2])
            for t in 0:0.5:Lk
                i = round(Int, l[1] + (l[3] - l[1]) * t / Lk); j = round(Int, l[2] + (l[4] - l[2]) * t / Lk)
                (1 <= i <= H && 1 <= j <= W) && (img[i, j] = t < BEFORE ? (0.2, 0.6, 1.0) : (1.0, 1.0, 1.0))
            end
        end
        open(joinpath(out, "control_$k.ppm"), "w") do io
            print(io, "P6\n$W $H\n255\n"); for i in 1:H, j in 1:W; write(io, UInt8.(round.(Int, 255 .* img[i, j]))...); end
        end
        m = nothing; GC.gc()
    end
end
main(ARGS[1], ARGS[2], length(ARGS) > 2 ? split(ARGS[3], ",") : ["A", "B", "C"])
