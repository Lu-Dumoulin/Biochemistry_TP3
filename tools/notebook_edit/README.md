# Editing Pluto notebook files from scripts

`nbedit.py` (Python 3, standard library): helpers used in 2026 to edit `.pluto.jl` files without
breaking Pluto's cell markers — `rep` (exact replacement, checks the count), `add_after` /
`insert_before` (new cell, also inserted in the `# ╔═╡ Cell order:` block), `ask` (an "Ask yourself"
box). Close the notebook in Pluto before running them, then run the tests.
