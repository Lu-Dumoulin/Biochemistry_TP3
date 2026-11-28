include(joinpath(ENV["REPO"], "src", "Movies.jl")); using .Movies
raw = ARGS[1]; d = joinpath(ENV["REPO"], "data", "kymographs_movies"); E = 40
files = Dict("movie A" => "6uMTub_100mMKCl_0-5ulSEEDS - Position 0", "movie B" => "1ulSEEDS - Position 0", "movie C" => "1ulSEEDS - Position 1")
rawfile(m) = joinpath(raw, only(f for f in readdir(raw) if occursin(files[m], f)))
rows = read_table(joinpath(d, "kymographs.csv")); out = Vector{Any}(undef, length(rows)); added = Int[]
for m in ("movie A", "movie B", "movie C")
    mv = read_movie(rawfile(m)); H, W = size(mv.data)[1:2]
    for (k, r) in enumerate(rows)
        r[2] == m || continue
        r1, c1, r2, c2 = parse.(Float64, r[4:7]); L = hypot(r2 - r1, c2 - c1); ur, uc = (r2 - r1) / L, (c2 - c1) / L
        room = minimum((ur > 0 ? (H - r2) / ur : ur < 0 ? (1 - r2) / ur : Inf, uc > 0 ? (W - c2) / uc : uc < 0 ? (1 - c2) / uc : Inf))
        b = floor(Int, clamp(room, 0, E)); push!(added, b)
        line = (r1, c1, r2 + b * ur, c2 + b * uc)            # the start is unchanged: columns keep their meaning
        write(joinpath(d, r[1]), png_bytes(gray8(kymograph(mv, 1, line); lo=0.02, hi=0.995)))
        out[k] = [r[1:3]; string.(round.(Int, line)); r[8:end]]
    end
    mv = nothing; GC.gc()
end
write_table(joinpath(d, "kymographs.csv"), "file,movie,line,row1,col1,row2,col2,um_per_px,s_per_frame,condition,seed_col", out)
println("pixels added at the tip end: min ", minimum(added), ", max ", maximum(added))
