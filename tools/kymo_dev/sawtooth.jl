# Sawtooth tracing of a kymograph: best path of a tip that grows at a constant speed, shrinks fast,
# can be rescued, can wait at the seed, with a penalty for each change of state.
using Statistics

"Remove static vertical stripes (column baseline) and bleaching (slow change of the bright level)."
function normalize_kymo(img, seed)
    k = Float64.(img)
    base = [quantile(view(k, :, c), 0.1) for c in axes(k, 2)]
    k = k .- base'
    R, C = size(k)
    right = max(seed + 1, 1):C
    fg = [quantile(view(k, t, right), 0.95) for t in 1:R]
    fgs = [maximum(fg[max(1, t - 15):min(R, t + 15)]) for t in 1:R]     # bright level, robust to empty rows
    fgs = max.(fgs, quantile(fgs, 0.5) * 0.5)
    noise = std(k[k .< quantile(vec(k), 0.5)])
    return clamp.(k ./ max.(fgs, 3noise), -0.5, 1.5)
end

"""
    trace_sawtooth(img, seed; px_per_um, px_per_min, kwargs...) -> corners [(row, col), ...]

`seed` is the column where the seed ends. Growth speeds between `vg` (µm/min), shrinkage speeds
between `vs`; penalties `pcat`, `pres`, `pgrow` for a catastrophe, a rescue, a regrowth from
the seed; `w` the half-width of the edge detector; `wfill` the weight of "bright between seed
and tip".
"""
function trace_sawtooth(img, seed; px_per_um, px_per_min, vg=(0.3, 3.0), vs=(5.0, 80.0), ng=14, ns=6,
                        pcat=3.0, pres=4.0, pgrow=2.0, w=3, wfill=0.0, step=0.5, theta=0.15)
    n = normalize_kymo(img, seed)
    R, C = size(n)
    xs = collect(seed:step:C)                         # tip positions (columns)
    X = length(xs)
    px_row(v) = v * px_per_um / px_per_min           # µm/min -> px per row
    gs = exp.(range(log(px_row(vg[1])), log(px_row(vg[2])); length=ng))
    ss = exp.(range(log(px_row(vs[1])), log(px_row(vs[2])); length=ns))
    # data cost: tip at x on row t
    pre = cumsum(hcat(zeros(R), n); dims=2)          # pre[t, c+1] = sum n[t, 1:c]
    rmean(t, a, b) = (a = clamp(a, 1, C); b = clamp(b, 1, C); b < a ? 0.0 : (pre[t, b + 1] - pre[t, a]) / (b - a + 1))
    cost = zeros(R, X)
    for t in 1:R, (i, x) in enumerate(xs)
        c = round(Int, x)
        edge = rmean(t, c - w + 1, c) - rmean(t, c + 1, c + w)
        inside = c > seed + 1 ? rmean(t, seed + 1, c) - 0.5 : 0.0
        cost[t, i] = -(edge + wfill * inside)
    end
    acost = fill(-theta, R)                           # no microtubule: no edge stronger than theta
    xi(x) = clamp(round(Int, (x - seed) / step) + 1, 1, X)
    INF = Inf
    G = fill(INF, X, ng); S = fill(INF, X, ns); A = acost[1]
    for i in 1:X, s in 1:ng; G[i, s] = cost[1, i]; end
    # back pointers: (kind, i, s) of the previous state; kind 1 = G, 2 = S, 3 = A
    bG = zeros(Int32, R, X, ng, 3); bS = zeros(Int32, R, X, ns, 3); bA = zeros(Int32, R, 3)
    for t in 2:R
        G2 = fill(INF, X, ng); S2 = fill(INF, X, ns); A2 = INF
        # growing: keep speed
        for s in 1:ng, i in 1:X
            G[i, s] == INF && continue
            j = xi(xs[i] + gs[s]); v = G[i, s]
            v < G2[j, s] && (G2[j, s] = v; bG[t, j, s, :] .= (1, i, s))
        end
        # catastrophe: growing -> shrinking
        for s in 1:ng, i in 1:X
            G[i, s] == INF && continue
            for q in 1:ns
                x2 = xs[i] - ss[q]
                if x2 <= seed
                    v = G[i, s] + pcat; v < A2 && (A2 = v; bA[t, :] .= (1, i, s))
                else
                    j = xi(x2); v = G[i, s] + pcat
                    v < S2[j, q] && (S2[j, q] = v; bS[t, j, q, :] .= (1, i, s))
                end
            end
        end
        # shrinking: keep speed, reach the seed, or rescue
        for q in 1:ns, i in 1:X
            S[i, q] == INF && continue
            x2 = xs[i] - ss[q]
            if x2 <= seed
                v = S[i, q]; v < A2 && (A2 = v; bA[t, :] .= (2, i, q))
            else
                j = xi(x2); v = S[i, q]; v < S2[j, q] && (S2[j, q] = v; bS[t, j, q, :] .= (2, i, q))
            end
            for s in 1:ng
                j = xi(xs[i] + gs[s]); v = S[i, q] + pres
                v < G2[j, s] && (G2[j, s] = v; bG[t, j, s, :] .= (2, i, q))
            end
        end
        # at the seed: wait, or grow again
        if A < INF
            A + 0 < A2 && (A2 = A; bA[t, :] .= (3, 0, 0))
            for s in 1:ng
                j = xi(seed + gs[s]); v = A + pgrow
                v < G2[j, s] && (G2[j, s] = v; bG[t, j, s, :] .= (3, 0, 0))
            end
        end
        for s in 1:ng, i in 1:X; G2[i, s] += cost[t, i]; end
        for q in 1:ns, i in 1:X; S2[i, q] += cost[t, i]; end
        A2 += acost[t]
        G, S, A = G2, S2, A2
    end
    # backtrack
    best = (A, 3, 0, 0)
    for s in 1:ng, i in 1:X; G[i, s] < best[1] && (best = (G[i, s], 1, i, s)); end
    for q in 1:ns, i in 1:X; S[i, q] < best[1] && (best = (S[i, q], 2, i, q)); end
    kind, i, s = best[2], best[3], best[4]
    path = Vector{Tuple{Int,Float64}}(undef, R)          # (kind, tip)
    for t in R:-1:1
        path[t] = (kind, kind == 3 ? Float64(seed) : xs[i])
        t == 1 && break
        p = kind == 1 ? bG[t, i, s, :] : kind == 2 ? bS[t, i, s, :] : bA[t, :]
        kind, i, s = p[1], p[2], p[3]
    end
    # corners: first row, every change of state, last row
    corners = [(1, round(Int, path[1][2]))]
    for t in 2:R
        if path[t][1] != path[t - 1][1]
            # the corner is the last row of the previous state
            (t - 1, round(Int, path[t - 1][2])) != corners[end] && push!(corners, (t - 1, round(Int, path[t - 1][2])))
        end
    end
    push!(corners, (R, round(Int, path[R][2])))
    return unique(corners)
end
