include(joinpath(ENV["REPO"], "src", "Movies.jl")); include(joinpath(ENV["REPO"], "src", "Widgets.jl"))
using .Movies, .Widgets, Statistics
raw, out = ARGS[1], ARGS[2]; mkpath(out)
short = Dict("0-5ulSEEDS - Position 0" => "A_05ul_pos0", "1ulSEEDS - Position 0" => "B_1ul_pos0", "1ulSEEDS - Position 1" => "C_1ul_pos1")
# closest approach between two segments, by sampling one of them every pixel
function seg_dist(l, m)
    pts(l) = (n = max(2, round(Int, hypot(l[3] - l[1], l[4] - l[2]))); [(l[1] + (l[3] - l[1]) * t, l[2] + (l[4] - l[2]) * t) for t in range(0, 1; length=n)])
    function d(p, m)
        ay, ax, by, bx = Float64.(m); vy, vx = by - ay, bx - ax
        t = clamp(((p[1] - ay) * vy + (p[2] - ax) * vx) / (vy^2 + vx^2), 0, 1)
        hypot(p[1] - ay - t * vy, p[2] - ax - t * vx)
    end
    min(minimum(d(p, m) for p in pts(l)), minimum(d(p, l) for p in pts(m)))
end
rows = String[]
for f in sort(readdir(raw)); endswith(f, ".tif") || continue
    name = only(v for (k, v) in short if occursin(k, f))
    m = read_movie(joinpath(raw, f)); mp = max_projection(m, 1); mn = mean_projection(m, 1)
    lines = [orient_line(l, mn) for l in detect_lines(mp)]
    keep = [all(j == i || seg_dist(lines[i], lines[j]) >= 6 for j in eachindex(lines)) for i in eachindex(lines)]
    good = lines[keep]
    println("$name: $(length(lines)) lines detected, $(length(good)) isolated")
    dir = mkpath(joinpath(out, name))
    for (i, l) in enumerate(good)
        k = kymograph(m, 1, l)
        file = "$(name)_line$(lpad(i, 3, '0')).png"
        write(joinpath(dir, file), png_bytes(gray8(k; lo=0.02, hi=0.995)))
        push!(rows, join((file, name, l..., m.um_per_px, m.s_per_frame, size(k, 2), size(k, 1)), ","))
    end
    corners = reduce(vcat, [[(l[1], l[2]), (l[3], l[4])] for l in good])
    html = repr(MIME("text/html"), KymoTracer(png_bytes(gray8(mp .- Movies.box_mean(mp, 25))); scale=1.0, corners, pairs=true))
    write(joinpath(out, "$(name)_overview.html"), "<html><body style='margin:0;background:#fff'>" * replace(html, "currentScript" => "document.currentScript") * "</body></html>")
    m = nothing; GC.gc()
end
open(joinpath(out, "kymographs.csv"), "w") do io
    println(io, "file,movie,row1,col1,row2,col2,um_per_px,s_per_frame,width_px,frames")
    foreach(r -> println(io, r), rows)
end
