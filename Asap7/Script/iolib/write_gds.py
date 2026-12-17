"""Mo hinh -> GDS.  Instance tro toi cell khong co trong `models` duoc chep
nguyen tu GDS std cell cua PDK (khi Innovus streamOut -merge, ban trung ten
bi bo qua - IMPOGDS-4004 - nen chip van dung ban goc)."""
import klayout.db as db

from .layers import DBU_UM, LAYERS


def write_gds(path, top, models, std_gds_path):
    ly = db.Layout()
    ly.dbu = DBU_UM
    std = None
    if std_gds_path is not None:
        std = db.Layout()
        std.read(str(std_gds_path))
    made = {}

    def make(name):
        if name in made:
            return made[name]
        if name in models:
            m = models[name]
            cell = ly.create_cell(name)
            made[name] = cell
            for b in m.boxes:
                li = ly.layer(*LAYERS[b.layer])
                cell.shapes(li).insert(db.Box(b.x0, b.y0, b.x1, b.y1))
            for t in m.labels:
                li = ly.layer(*LAYERS[t.layer])
                cell.shapes(li).insert(db.Text(t.text, db.Trans(t.x, t.y)))
            for i in m.insts:
                child = make(i.cell)
                cell.insert(db.CellInstArray(child.cell_index(),
                                             db.Trans(i.x, i.y)))
            return cell
        if std is None or std.cell(name) is None:
            raise KeyError(f"cell {name} khong co trong models va GDS std cell")
        cell = ly.create_cell(name)
        cell.copy_tree(std.cell(name))
        made[name] = cell
        return cell

    make(top)
    ly.write(str(path))
