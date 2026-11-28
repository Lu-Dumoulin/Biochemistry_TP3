include(joinpath(@__DIR__, "ref_viterbi.jl"))
medfilt(v, w) = [median(v[max(1, i - w):min(end, i + w)]) for i in eachindex(v)]
"""
Corners from the tip path: shrinkages are runs of fast decrease (≥ 2 px per row) losing at
least `h` px; the catastrophe is their first row, their end the lowest row. Rows at the seed
(length ≤ 1.5 px) give an arrival and a departure corner.
"""
function corners_from(p, seed; h=9, fast=2, atseed_px=8)
    T = length(p)
    L0 = [x == 0 ? 0.0 : max(x - seed, 0.0) for x in p]
    L = medfilt(L0, 1)
    # shrinkage runs
    events = Tuple{Int,Int}[]; t = 1
    while t < T
        if L[t+1] - L[t] <= -fast || (t + 2 <= T && L[t+2] - L[t] <= -2fast)
            a = t; b = t + 1
            while b < T && (L[b+1] - L[b] <= -1 || (b + 2 <= T && L[b+2] - L[b] <= -fast)); b += 1; end
            # extend the catastrophe back to the last row near the top, the end to the lowest row
            b = a - 1 + argmin(L[a:min(T, b + 2)])
            if L[a] - L[b] >= h
                # sharpen on the raw path: last row still near the top, first row at the bottom
                top, bot = L[a], L[b]
                a2 = a; while a2 + 1 < b && L0[a2+1] >= top - 2; a2 += 1; end
                b2 = a2 + 1; while b2 < b && L0[b2] > bot + 2; b2 += 1; end
                push!(events, (a2, b2))
            end
            t = b + 1
        else
            t += 1
        end
    end
    pts = Tuple{Int,Float64}[(1, L[1])]
    atseed(x) = x <= atseed_px               # within 0.9 µm of the seed: no microtubule
    function rest!(from, to)              # from a row at the seed, wait until growth starts
        c = from; while c < to && atseed(L[c+1]); c += 1; end
        c > from && push!(pts, (c, 0.0))
    end
    atseed(L[1]) && rest!(1, T)
    for (a, b) in events
        a > pts[end][1] && push!(pts, (a, L[a]))
        push!(pts, (b, atseed(L[b]) ? 0.0 : L[b]))
        atseed(L[b]) && rest!(b, T)
    end
    pts[end][1] < T && push!(pts, (T, atseed(L[T]) && atseed(pts[end][2]) ? 0.0 : L[T]))
    v = [(r, seed + round(Int, x)) for (r, x) in pts]
    # a slow decline is tracking drift or fading, not a shrinkage. Right after a drop, the
    # microtubule was already down: the drop goes straight to the lower level. After growth,
    # it is a pause, then a quick drop.
    slow(a, b) = a[2] - b[2] > 3 && b[1] - a[1] > 5 && (a[2] - b[2]) / (b[1] - a[1]) < 1.4
    drop(a, b) = a[2] - b[2] > 3 && !slow(a, b)
    out = [v[1]]
    for k in 2:length(v)
        if slow(out[end], v[k])
            if length(out) >= 2 && drop(out[end-1], out[end])
                out[end] = (out[end][1], v[k][2])
            else
                push!(out, (v[k][1] - 1, out[end][2]))
            end
        end
        push!(out, v[k])
    end
    # a drop that ends on a long plateau without regrowth went back to the seed (a faint stripe
    # held the tip): a rescued microtubule grows again
    for k in 2:length(out) - 1
        (ra, xa), (rb, xb), (rc, xc) = out[k-1], out[k], out[k+1]
        if xa - xb > 3 && abs(xc - xb) <= 3 && rc - rb >= 10 && xb > seed
            nxt = k + 2 <= length(out) ? out[k+2][2] - xc : 0
            if nxt <= 3                              # no growth afterwards either
                out[k] = (rb, seed); out[k+1] = (rc, seed)
            end
        end
    end
    out
end
function draw(g, seed, v, out)
    rgb = RGB{N0f8}.(Gray.(g)); H, W = size(g)
    for t in 1:H; rgb[t, seed] = RGB{N0f8}(0.2, 0.7, 1); end
    for k in 1:length(v) - 1
        (r1, x1), (r2, x2) = v[k], v[k+1]; n = max(1, abs(r2 - r1), abs(x2 - x1))
        for s in 0:n
            r = round(Int, r1 + (r2 - r1) * s / n); x = clamp(round(Int, x1 + (x2 - x1) * s / n), 1, W)
            rgb[r, x] = RGB{N0f8}(1, 0.25, 0.1)
        end
    end
    for (r, x) in v, dr in -1:1, dx in -1:1
        checkbounds(Bool, rgb, r + dr, x + dx) && (rgb[r+dr, x+dx] = RGB{N0f8}(0.1, 1, 0.3))
    end
    PNGFiles.save(out, repeat(rgb, inner=(2, 2)))
end
if abspath(PROGRAM_FILE) == @__FILE__
    d, o = ARGS[1], ARGS[2]; seed = 11
    files = length(ARGS) > 2 ? ARGS[3:end] : sort(filter(f -> occursin("_line", f), readdir(d)))
    open(joinpath(o, "reference_auto.csv"), "w") do io
        println(io, "file,row,col")
        for f in files
            g = Float64.(Gray.(PNGFiles.load(joinpath(d, f))))
            v = corners_from(tip_path(g), seed); draw(g, seed, v, joinpath(o, f))
            for (r, c) in v; println(io, f, ",", r, ",", c); end
        end
    end
end
