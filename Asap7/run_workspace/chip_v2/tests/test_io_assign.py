"""Plan 2026-12-18 part2, Task 1: io_assign.csv dung quy tac spec §2/§3."""
from collections import Counter


def test_unique_positions_insts_and_contiguous_order(g, rows):
    assert len({(r["side"], r["order"]) for r in rows}) == len(rows)
    assert len({r["inst"] for r in rows}) == len(rows)
    for s, rs in g.by_side(rows).items():
        assert [r["order"] for r in rs] == list(range(len(rs))), s


def test_pad_counts(g, rows):
    c = Counter(r["pad_type"] for r in rows)
    assert c == {"IO_IN": 7, "IO_OUT": 3, "IO_BIDIR": 36,
                 "IO_VDDIO": 6, "IO_VDD": 4, "IO_VSS": 10}
    assert len(rows) == 66
    sides = g.by_side(rows)
    assert {s: len(rs) for s, rs in sides.items()} == {"S": 17, "E": 16, "N": 17, "W": 16}
    for s, rs in sides.items():
        assert sum(r["pad_type"] == "IO_VDD" for r in rs) == 1, s


def test_every_non_sdram_bit_exactly_once_with_right_direction(g, rows, ports):
    dirs = dict(g.expand(ports))
    used = [r[c] for r in rows for c in ("y", "a", "oe") if r[c]]
    assert len(used) == len(set(used))
    assert set(used) == {b for b in dirs if not g.is_sdram(b)}
    assert not any(g.is_sdram(b) for b in used)
    for r in rows:
        if r["y"]:
            assert dirs[r["y"]] == "input"
        for c in ("a", "oe"):
            if r[c]:
                assert dirs[r[c]] == "output"
        if r["pad_type"] == "IO_BIDIR":
            names = [g._bit_index(r[c]) for c in ("y", "a", "oe")]
            assert len({i for _, i in names}) == 1
            assert [n for n, _ in names] in (["pad_in", "pad_out", "pad_oe"],
                                             ["flash_io_i", "flash_io_o", "flash_io_oe"])


def test_each_vdd_and_vddio_paired_with_adjacent_vss(g, rows):
    for s, rs in g.by_side(rows).items():
        supplies = [i for i, r in enumerate(rs) if r["pad_type"] in ("IO_VDD", "IO_VDDIO")]
        vss = {i for i, r in enumerate(rs) if r["pad_type"] == "IO_VSS"}
        # ghep doi tham lam theo thu tu: moi supply lay VSS ke ben chua dung
        used = set()
        for i in supplies:
            cand = [j for j in (i - 1, i + 1) if j in vss and j not in used]
            assert cand, f"canh {s}: {rs[i]['inst']} khong co IO_VSS ke ben"
            used.add(cand[0])
        assert used == vss, f"canh {s}: IO_VSS thua"


def test_longest_signal_run_around_ring_at_most_8(g, rows):
    sides = g.by_side(rows)
    # vong nguoc chieu kim dong ho: S tay->dong, E nam->bac, N dong->tay, W bac->nam
    ring = sides["S"] + sides["E"] + sides["N"][::-1] + sides["W"][::-1]
    sig = [r["pad_type"] in g.SIGNAL_TYPES for r in ring]
    start = sig.index(False)
    run = best = 0
    for k in range(len(ring)):
        if sig[(start + k) % len(ring)]:
            run += 1
            best = max(best, run)
        else:
            run = 0
    assert best <= 8
