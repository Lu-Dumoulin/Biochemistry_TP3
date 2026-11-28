"""Small helpers to edit Pluto notebook files in place."""
import re, uuid
def load(p): return open(p).read()
def save(p, s): open(p, "w").write(s)
def add_after(s, anchor, code, hidden=True):
    """insert a new cell after the cell containing `anchor`, in the file body and in the cell order"""
    body, order = s.split("# ╔═╡ Cell order:")
    i = body.index(anchor); h = body.rindex("# ╔═╡ ", 0, i)
    cid = body[h + 6:body.index("\n", h)]
    nid = str(uuid.uuid4()); nxt = body.find("# ╔═╡ ", i)
    if nxt < 0: nxt = len(body)
    body = body[:nxt] + f"# ╔═╡ {nid}\n{code}\n\n" + body[nxt:]
    for mark in ("# ╟─", "# ╠═"):
        if f"{mark}{cid}\n" in order:
            order = order.replace(f"{mark}{cid}\n", f"{mark}{cid}\n# {'╟─' if hidden else '╠═'}{nid}\n"); break
    else: raise AssertionError("cell order")
    return body + "# ╔═╡ Cell order:" + order
def rep(s, a, b, n=1):
    assert s.count(a) == n, (s.count(a), a[:80]); return s.replace(a, b)

def insert_before(s, anchor, code, hidden=True):
    """insert a new cell just before (in display order) the cell containing `anchor`"""
    body, order = s.split("# ╔═╡ Cell order:")
    i = body.index(anchor); h = body.rindex("# ╔═╡ ", 0, i)
    cid = body[h + 6:body.index("\n", h)]
    nid = str(uuid.uuid4())
    body = body[:h] + f"# ╔═╡ {nid}\n{code}\n\n" + body[h:]
    for mark in ("# ╟─", "# ╠═"):
        if f"{mark}{cid}\n" in order:
            order = order.replace(f"{mark}{cid}\n", f"# {'╟─' if hidden else '╠═'}{nid}\n{mark}{cid}\n"); break
    else: raise AssertionError("cell order")
    return body + "# ╔═╡ Cell order:" + order

def ask(title, items, note="answer in your notes"):
    """an 'Ask yourself' box: questions, each with a guiding question"""
    lines = [f'md"""\n!!! info "{title}"\n    *({note})*\n']
    for q, h in items:
        lines.append(f"    * **{q}**\n        * *{h}*")
    return "\n".join(lines) + '\n"""'
