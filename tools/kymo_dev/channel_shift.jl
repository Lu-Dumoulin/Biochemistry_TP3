# Is channel 2 shifted relative to channel 1? For each seed-based kymograph, where growth really starts in
# channel 1 (low quantile of the tip position) minus where the seed end was placed (column 21), against the
# direction of the microtubule: a shift d between channels gives offset ≈ dot(d, u) + constant.
using PNGFiles, ColorTypes, Statistics, LinearAlgebra
d = ARGS[1]
for f in sort(filter(x -> startswith(x, "kymographs_") && endswith(x, ".csv"), readdir(d)))
    rows = [split(l, ",") for l in readlines(joinpath(d, f))[2:end]]
    X = Float64[]; Y = Float64[]
    for r in rows
        k = Float64.(Gray.(PNGFiles.load(joinpath(d, r[1]))))
        bg, fg = quantile(vec(k), 0.3), quantile(vec(k), 0.95); thr = (bg + fg) / 2
        tips = Float64[]
        for t in axes(k, 1)
            row = [mean(k[max(1, t - 1):min(end, t + 1), c]) > thr for c in axes(k, 2)]
            # rightmost column of the bright run that contains or follows column 21 - 15
            c = findlast(row[1:min(end, 120)]); c === nothing || push!(tips, c)
        end
        length(tips) < 20 && continue
        start = quantile(tips, 0.05)                        # the shortest the microtubule gets
        r1, c1, r2, c2 = parse.(Float64, r[5:8]); u = [r2 - r1, c2 - c1]; u ./= norm(u)
        push!(X, u[1]); push!(Y, start - 21)
        append!(Y, Float64[]); push!(X, u[2]); 
    end
    U = reshape(X, 2, :)'; n = size(U, 1)
    A = hcat(U, ones(n)); coef = A \ Y[1:n]
    println(f, ": $(n) kymographs; growth start − seed end = $(round(coef[1]; digits=1))·u_row + $(round(coef[2]; digits=1))·u_col + $(round(coef[3]; digits=1)) px; median offset $(round(median(Y[1:n]); digits=1)) px")
    println("   offsets for microtubules growing right (u_col > 0.7): ", round.(Int, [Y[i] for i in 1:n if U[i, 2] > 0.7]))
    println("   offsets for microtubules growing left  (u_col < -0.7): ", round.(Int, [Y[i] for i in 1:n if U[i, 2] < -0.7]))
end
