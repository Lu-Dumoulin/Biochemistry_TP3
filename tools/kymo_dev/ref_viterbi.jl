using PNGFiles, ColorTypes, FixedPointNumbers, Statistics
box(g) = [mean(g[max(1, i - 1):min(end, i + 1), max(1, j - 1):min(end, j + 1)]) for i in axes(g, 1), j in axes(g, 2)]
"""
Tip column in every row (0 = no microtubule), as the best path through the edge strength
(bright on the left, dark on the right): growth moves right by at most 3 px per row, a
shrinkage jumps left, and a row may have no microtubule.
"""
function tip_path(g; empty_score=0.3, w=3, seed=11)
    sm = box(g)
    bg = quantile(vec(sm), 0.2); fg = quantile(vec(sm), 0.9)
    n = clamp.((sm .- bg) ./ (fg - bg), 0, 1.5)
    T, W = size(n)
    cols = (w + 1):(W - w)
    # edge (bright left, dark right), and a microtubule filling the space from the seed to the tip
    fill_(t, c) = c <= seed + 2 ? mean(n[t, max(1, c-w):c]) : mean(n[t, seed:c])
    S = [mean(n[t, c-w:c]) - mean(n[t, c+1:c+w]) + 0.3 * (mean(n[t, c-w:c]) - 0.5) + 0.5 * (fill_(t, c) - 0.35) for t in 1:T, c in cols]
    nc = length(cols)
    # state 1 = empty, state k+1 = column cols[k]
    score = fill(-Inf, nc + 1); back = zeros(Int, T, nc + 1)
    score[1] = empty_score; score[2:end] .= S[1, :]
    for t in 2:T
        new = fill(-Inf, nc + 1)
        # to empty: from empty, or from any tip (complete shrinkage)
        best, arg = score[1], 1
        for k in 1:nc
            v = score[k+1] - 0.3
            v > best && ((best, arg) = (v, k + 1))
        end
        new[1] = best + empty_score; back[t, 1] = arg
        # running maximum over tips to the right (shrinkage: any jump left, small cost)
        rmax = fill(-Inf, nc + 2); rarg = zeros(Int, nc + 2)
        for k in nc:-1:1
            v = score[k+1]
            if v > rmax[k+1]; rmax[k] = v; rarg[k] = k; else; rmax[k] = rmax[k+1]; rarg[k] = rarg[k+1]; end
        end
        for k in 1:nc
            b, a = -Inf, 0
            for d in 0:3                        # growth or pause: from k-d
                j = k - d; j >= 1 || continue
                v = score[j+1] - (d >= 3 ? 0.2 : 0.0)
                v > b && ((b, a) = (v, j + 1))
            end
            if k + 1 <= nc && rmax[k+1] - 0.25 > b  # shrinkage: from any tip further right
                b, a = rmax[k+1] - 0.25, rarg[k+1] + 1
            end
            v = score[1] - 0.4                  # regrowth from nothing
            v > b && ((b, a) = (v, 1))
            new[k+1] = b + S[t, k]; back[t, k+1] = a
        end
        score = new
    end
    path = zeros(Int, T); s = argmax(score)
    for t in T:-1:1
        path[t] = s == 1 ? 0 : cols[s-1]
        s = back[t, s]
    end
    path
end
function overlay(g, path, out)
    rgb = RGB{N0f8}.(Gray.(g))
    for t in axes(g, 1)
        path[t] > 0 && (rgb[t, path[t]] = RGB{N0f8}(1, 0.2, 0.1))
        path[t] == 0 && (rgb[t, 1:3] .= RGB{N0f8}(0.2, 0.8, 1))
    end
    PNGFiles.save(out, repeat(rgb, inner=(2, 2)))
end
if abspath(PROGRAM_FILE) == @__FILE__
    d, o = ARGS[1], ARGS[2]
    for f in ARGS[3:end]
        g = Float64.(Gray.(PNGFiles.load(joinpath(d, f))))
        p = tip_path(g); overlay(g, p, joinpath(o, f))
        println(f, " empty rows ", count(==(0), p))
    end
end
