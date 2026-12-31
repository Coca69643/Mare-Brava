"""Gera os corpos do jogo (mãos, afogado, sineiro, faroleiro) a partir do corpo base
do MakeHuman, cujos arquivos de malha, esqueleto e pesos são CC0.

Uso: python3 -I game/tools/gen_bodies.py <pasta src/mpfb/data do repositório mpfb2>
"""
import gzip, heapq, json, os, struct, sys
import numpy as np

SRC = sys.argv[1]
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "body")
rng = np.random.default_rng(7)

# ---------- leitura ----------
def load_base():
    verts, uvs, groups, group = [], [], {}, ""
    for line in open(os.path.join(SRC, "3dobjs", "base.obj")):
        p = line.split()
        if not p:
            continue
        if p[0] == "v":
            verts.append([float(x) for x in p[1:4]])
        elif p[0] == "vt":
            uvs.append([float(p[1]), 1.0 - float(p[2])])
        elif p[0] == "g":
            group = p[1]
        elif p[0] == "f":
            c = [x.split("/") for x in p[1:]]
            groups.setdefault(group, []).append(([int(x[0]) - 1 for x in c], [int(x[1]) - 1 for x in c]))
    return np.array(verts), np.array(uvs), groups

def apply_target(v, name):
    with gzip.open(os.path.join(SRC, "targets", "macrodetails", name + ".target.gz"), "rt") as f:
        for line in f:
            p = line.split()
            if len(p) == 4 and not p[0].startswith("#"):
                v[int(p[0])] += [float(p[1]), float(p[2]), float(p[3])]

BASE_V, BASE_UV, GROUPS = load_base()
RIG = json.load(open(os.path.join(SRC, "rigs", "standard", "rig.game_engine.json")))
WEIGHTS = json.load(open(os.path.join(SRC, "rigs", "standard", "weights.game_engine.json")))["weights"]

# ossos em ordem (pai antes do filho)
BONES = []
def _add(n):
    if n and n not in BONES:
        _add(RIG[n].get("parent") or "")
        BONES.append(n)
for n in RIG:
    _add(n)
PARENT = [BONES.index(RIG[n]["parent"]) if RIG[n].get("parent") else -1 for n in BONES]
BI = {n: i for i, n in enumerate(BONES)}

class Body:
    def __init__(self, targets):
        v = BASE_V.copy()
        for t in targets:
            apply_target(v, t)
        joint = {}
        for g, faces in GROUPS.items():
            if g.startswith("joint-"):
                ids = sorted({i for f, _ in faces for i in f})
                joint[g] = v[ids].mean(0)
        ground = joint["joint-ground"][1]
        v[:, 1] -= ground
        v *= 0.1
        for k in joint:
            joint[k] = (joint[k] - [0, ground, 0]) * 0.1
        self.head = np.array([joint[RIG[n]["head"]["cube_name"]] for n in BONES])
        self.tail = np.array([joint.get(RIG[n]["tail"].get("cube_name"), joint[RIG[n]["head"]["cube_name"]]) for n in BONES])
        self.joint = joint
        # pesos: até 4 por vértice
        acc = [[] for _ in range(len(v))]
        for name, lst in WEIGHTS.items():
            for i, w in lst:
                acc[i].append((w, BI[name]))
        self.J = np.zeros((len(v), 4), int)
        self.W = np.zeros((len(v), 4))
        for i, a in enumerate(acc):
            a.sort(reverse=True)
            for k, (w, b) in enumerate(a[:4]):
                self.J[i, k], self.W[i, k] = b, w
            s = self.W[i].sum()
            if s > 0:
                self.W[i] /= s
            else:
                self.W[i, 0] = 1.0
        self.V = v
        # triângulos do corpo (com uv por canto)
        tris, tuv = [], []
        for f, t in GROUPS["body"]:
            for k in range(1, len(f) - 1):
                tris.append([f[0], f[k], f[k + 1]])
                tuv.append([t[0], t[k], t[k + 1]])
        self.F = np.array(tris)
        self.FUV = np.array(tuv)

    def dom(self):
        return self.J[np.arange(len(self.J)), self.W.argmax(1)]

def normals(V, F):
    n = np.zeros_like(V)
    fn = np.cross(V[F[:, 1]] - V[F[:, 0]], V[F[:, 2]] - V[F[:, 0]])
    for k in range(3):
        np.add.at(n, F[:, k], fn)
    l = np.linalg.norm(n, axis=1, keepdims=True)
    return n / np.maximum(l, 1e-12)

# ---------- redução de polígonos (colapso de aresta por erro quadrático) ----------
def decimate(V, F, FUV, target_verts, importance):
    F = F.copy()
    FUV = FUV.copy()
    alive = np.ones(len(F), bool)
    Q = np.zeros((len(V), 4, 4))
    vf = [set() for _ in range(len(V))]
    for fi, f in enumerate(F):
        a, b, c = V[f]
        n = np.cross(b - a, c - a)
        area = np.linalg.norm(n)
        if area > 1e-12:
            n /= area
            p = np.append(n, -n.dot(a))
            K = np.outer(p, p) * area
            for i in f:
                Q[i] += K
        for i in f:
            vf[i].add(fi)
    used = [i for i in range(len(V)) if vf[i]]
    count = len(used)
    ver = np.zeros(len(V), int)

    def neighbours(u):
        s = set()
        for fi in vf[u]:
            s.update(F[fi])
        s.discard(u)
        return s

    def cost(u, v):
        p = np.append(V[v], 1.0)
        return float(p @ (Q[u] + Q[v]) @ p) * importance[u] + 1e-9 * np.linalg.norm(V[u] - V[v]) * importance[u]

    heap = []
    def push(u):
        for v in neighbours(u):
            heapq.heappush(heap, (cost(u, v), int(u), int(v), ver[u], ver[v]))
    for u in used:
        push(u)
    while count > target_verts and heap:
        _, u, v, a, b = heapq.heappop(heap)
        if ver[u] != a or ver[v] != b or not vf[u] or not vf[v]:
            continue
        shared = vf[u] & vf[v]
        if len(shared) != 2 or len(neighbours(u) & neighbours(v)) > 2:
            continue
        # recusa se algum triângulo virar do avesso
        ok = True
        for fi in vf[u] - shared:
            tri = [v if i == u else i for i in F[fi]]
            p0, p1, p2 = V[F[fi]]
            q0, q1, q2 = V[tri]
            n0 = np.cross(p1 - p0, p2 - p0)
            n1 = np.cross(q1 - q0, q2 - q0)
            if n0.dot(n1) <= 0.2 * np.linalg.norm(n0) * np.linalg.norm(n1):
                ok = False
                break
        if not ok:
            continue
        # uv do canto de v num dos triângulos removidos
        uv_v = None
        for fi in shared:
            uv_v = FUV[fi][list(F[fi]).index(v)]
        for fi in shared:
            alive[fi] = False
            for i in F[fi]:
                vf[i].discard(fi)
        for fi in list(vf[u]):
            k = list(F[fi]).index(u)
            F[fi][k] = v
            FUV[fi][k] = uv_v
            vf[v].add(fi)
        vf[u].clear()
        Q[v] += Q[u]
        ver[u] += 1
        ver[v] += 1
        count -= 1
        push(v)
        for w in neighbours(v):
            ver[w] += 1
            push(w)
    return F[alive], FUV[alive]

# ---------- montagem de peças ----------
class Mesh:
    """superfícies por material: posições, normais, uv, cor, ossos e pesos."""
    def __init__(self):
        self.s = {}

    def add(self, mat, P, N, UV, C, J, W, F):
        s = self.s.setdefault(mat, dict(P=[], N=[], UV=[], C=[], J=[], W=[], F=[], n=0))
        for k, a in zip(("P", "N", "UV", "C", "J", "W"), (P, N, UV, C, J, W)):
            s[k].append(np.asarray(a))
        s["F"].append(np.asarray(F) + s["n"])
        s["n"] += len(P)

def shell(mesh, mat, body, F, FUV, pick, offset, color, N, extra=None, shade=None, keep=None):
    """copia os triângulos escolhidos, empurrados para fora, como uma peça de roupa."""
    sel = [fi for fi, f in enumerate(F) if pick(f) and (keep is None or keep(fi))]
    if not sel:
        return
    ids = sorted({i for fi in sel for i in F[fi]})
    remap = {i: k for k, i in enumerate(ids)}
    ids = np.array(ids)
    off = np.full(len(ids), offset) if np.isscalar(offset) else offset(ids)
    P = body.V[ids] + N[ids] * off[:, None]
    if extra is not None:
        P = P + extra(ids)
    uv = np.zeros((len(ids), 2))
    for fi in sel:
        for i, t in zip(F[fi], FUV[fi]):
            uv[remap[i]] = BASE_UV[t]
    col = np.tile(np.array(color, float), (len(ids), 1))
    if shade is not None:
        col *= shade[ids][:, None]
    mesh.add(mat, P, N[ids], uv * 6.0 if mat != "skin" else uv, col, body.J[ids], body.W[ids],
             [[remap[i] for i in F[fi]] for fi in sel])

def cavity(V, F, N):
    """escurece vincos (olhos, boca, entre os dedos) e clareia saliências."""
    s = np.zeros_like(V)
    c = np.zeros(len(V))
    for a, b in ((0, 1), (1, 2), (2, 0)):
        np.add.at(s, F[:, a], V[F[:, b]])
        np.add.at(c, F[:, a], 1)
        np.add.at(s, F[:, b], V[F[:, a]])
        np.add.at(c, F[:, b], 1)
    d = s / np.maximum(c, 1)[:, None] - V
    k = (d * N).sum(1)
    return np.clip(1.0 - k * 90.0, 0.55, 1.12)

def solid(mesh, mat, pos, faces, color, bone, uvk=1.0):
    """peça rígida presa a um osso (chapéu, sino, craca, olho)."""
    P = np.asarray(pos, float)
    F = np.asarray(faces)
    N = normals(P, F)
    J = np.zeros((len(P), 4), int)
    J[:, 0] = BI[bone]
    W = np.zeros((len(P), 4))
    W[:, 0] = 1
    mesh.add(mat, P, N, P[:, [0, 1]] * uvk, np.tile(color, (len(P), 1)), J, W, F)

def lathe(profile, seg, center, squash=(1, 1, 1), wobble=0.0, closed_top=True):
    """sólido de revolução em volta de Y: profile = [(raio, altura), ...] de baixo para cima."""
    P, F = [], []
    for j, (r, y) in enumerate(profile):
        for i in range(seg):
            a = 2 * np.pi * i / seg
            k = 1 + wobble * np.sin(a * 3 + j * 2.1)
            P.append([center[0] + np.sin(a) * r * k * squash[0], center[1] + y * squash[1], center[2] + np.cos(a) * r * k * squash[2]])
    for j in range(len(profile) - 1):
        for i in range(seg):
            a, b = j * seg + i, j * seg + (i + 1) % seg
            c, d = a + seg, b + seg
            F += [[a, b, d], [a, d, c]]
    return P, F

def ball(center, r, seg=8, rows=5, squash=(1, 1, 1)):
    prof = [(np.sin(np.pi * j / rows) * r + 1e-4, -np.cos(np.pi * j / rows) * r) for j in range(rows + 1)]
    return lathe(prof, seg, center, squash)

# ---------- exportação GLB ----------
def write_glb(path, mesh, skeleton=None):
    blob = bytearray()
    views, accs = [], []

    def acc(arr, comp, kind, target=None, minmax=False, normalized=False):
        nonlocal blob
        data = arr.tobytes()
        while len(blob) % 4:
            blob += b"\0"
        v = dict(buffer=0, byteOffset=len(blob), byteLength=len(data))
        if target:
            v["target"] = target
        views.append(v)
        blob += data
        a = dict(bufferView=len(views) - 1, componentType=comp, count=len(arr), type=kind)
        if minmax:
            a["min"] = arr.min(0).tolist()
            a["max"] = arr.max(0).tolist()
        if normalized:
            a["normalized"] = True
        accs.append(a)
        return len(accs) - 1

    prims, mats = [], []
    for name, s in mesh.s.items():
        P = np.concatenate(s["P"]).astype("<f4")
        attrs = dict(
            POSITION=acc(P, 5126, "VEC3", 34962, True),
            NORMAL=acc(np.concatenate(s["N"]).astype("<f4"), 5126, "VEC3", 34962),
            TEXCOORD_0=acc(np.concatenate(s["UV"]).astype("<f4"), 5126, "VEC2", 34962),
            COLOR_0=acc(np.clip(np.concatenate(s["C"]), 0, 1).astype("<f4"), 5126, "VEC3", 34962),
        )
        if skeleton is not None:
            attrs["JOINTS_0"] = acc(np.concatenate(s["J"]).astype("u1"), 5121, "VEC4", 34962)
            attrs["WEIGHTS_0"] = acc(np.concatenate(s["W"]).astype("<f4"), 5126, "VEC4", 34962)
        idx = np.concatenate(s["F"]).astype("<u4").reshape(-1)
        mats.append(dict(name=name, pbrMetallicRoughness=dict(metallicFactor=0.0, roughnessFactor=0.8), doubleSided=name in ("shirt", "coat", "weed")))
        prims.append(dict(attributes=attrs, indices=acc(idx, 5125, "SCALAR", 34963), material=len(mats) - 1))

    nodes = [dict(name="Corpo", mesh=0)]
    gltf = dict(asset=dict(version="2.0"), meshes=[dict(primitives=prims)], materials=mats)
    roots = [0]
    if skeleton is not None:
        head = skeleton
        first = len(nodes)
        ibm = []
        for i, n in enumerate(BONES):
            p = PARENT[i]
            t = head[i] - (head[p] if p >= 0 else 0)
            nodes.append(dict(name=n, translation=[float(x) for x in t]))
            m = np.eye(4)
            m[:3, 3] = -head[i]
            ibm.append(m.T.reshape(-1))
        for i, p in enumerate(PARENT):
            if p >= 0:
                nodes[first + p].setdefault("children", []).append(first + i)
            else:
                roots.append(first + i)
        gltf["skins"] = [dict(joints=list(range(first, first + len(BONES))), inverseBindMatrices=acc(np.array(ibm, "<f4"), 5126, "MAT4"))]
        nodes[0]["skin"] = 0
    gltf.update(nodes=nodes, scenes=[dict(nodes=roots)], scene=0, accessors=accs, bufferViews=views, buffers=[dict(byteLength=len(blob))])
    js = json.dumps(gltf, separators=(",", ":")).encode()
    js += b" " * (-len(js) % 4)
    blob += b"\0" * (-len(blob) % 4)
    with open(path, "wb") as f:
        f.write(struct.pack("<III", 0x46546C67, 2, 12 + 8 + len(js) + 8 + len(blob)))
        f.write(struct.pack("<II", len(js), 0x4E4F534A) + js)
        f.write(struct.pack("<II", len(blob), 0x004E4942) + bytes(blob))
    tris = sum(len(np.concatenate(s["F"])) for s in mesh.s.values())
    print(os.path.basename(path), tris, "triângulos,", os.path.getsize(path) // 1024, "KB")

# ---------- personagens ----------
def names(body, prefixes):
    d = body.dom()
    ok = np.array([BONES[b].startswith(prefixes) for b in d])
    return ok

def lod_body(body, target, head_keep=3.0):
    imp = np.ones(len(body.V))
    d = body.dom()
    for i, b in enumerate(d):
        n = BONES[b]
        if n == "head":
            imp[i] = head_keep
        elif n.startswith(("hand", "thumb", "index", "middle", "ring", "pinky")):
            imp[i] = 1.6
    return decimate(body.V, body.F, body.FUV, target, imp)

def humanoid(kind):
    old = kind == "faroleiro"
    body = Body(["caucasian-male-old", "universal-male-old-averagemuscle-averageweight"] if old
                else ["caucasian-male-young", "universal-male-young-maxmuscle-averageweight"])
    F, FUV = lod_body(body, 3200)
    N = normals(body.V, F)
    V = body.V
    cav = cavity(V, F, N)
    d = body.dom()
    bn = np.array([BONES[i] for i in d])
    m = Mesh()
    head_i = BI["head"]
    hy = body.head[head_i]
    noise = rng.random(len(V))
    blot = 0.5 + 0.5 * np.sin(V[:, 0] * 37 + V[:, 1] * 11) * np.sin(V[:, 1] * 29 + V[:, 2] * 31)

    skin = {"afogado": [0.46, 0.56, 0.50], "sineiro": [0.50, 0.52, 0.56], "faroleiro": [0.50, 0.45, 0.42]}[kind]
    tone = cav * (0.82 + 0.28 * blot) * (0.95 + 0.1 * noise)
    all_ids = set(range(len(F)))
    shell(m, "skin", body, F, FUV, lambda f: True, 0.0, skin, N, shade=tone)

    def only(prefix, ymax=None, ymin=None):
        def pick(f):
            for i in f:
                if not bn[i].startswith(prefix):
                    return False
                if ymax is not None and V[i, 1] > ymax:
                    return False
                if ymin is not None and V[i, 1] < ymin:
                    return False
            return True
        return pick

    knee = body.head[BI["calf_l"]][1]
    waist = body.head[BI["spine_01"]][1]
    dirt = 0.75 + 0.35 * blot
    # calças
    shell(m, "pants", body, F, FUV, only(("pelvis", "thigh", "calf", "spine_01")), 0.012, [0.16, 0.17, 0.19], N, shade=dirt)
    # botas de borracha
    shell(m, "boots", body, F, FUV, only(("foot", "ball", "calf"), ymax=knee * 0.62), 0.022, [0.09, 0.085, 0.08], N)

    if kind == "faroleiro":
        coat = [0.42, 0.33, 0.09]     # capa de oleado amarelo encardido
        shell(m, "coat", body, F, FUV, only(("pelvis", "spine", "clavicle", "upperarm", "lowerarm", "neck")), 0.034, coat, N, shade=dirt * np.clip(cav, 0.8, 1.05))
        skirt(m, "coat", body, coat, waist, knee * 0.85, 0.17, 0.30)
        beard(m, body, F, FUV, N, bn)
        # chapéu de temporal
        top = V[bn == "head"][:, 1].max()
        c = [hy[0], top - 0.055, hy[2] + 0.012]
        P, Fc = lathe([(0.175, -0.035), (0.11, 0.005), (0.106, 0.045), (0.085, 0.085), (0.004, 0.10)], 16, c, (1, 1, 1.12))
        solid(m, "coat", P, Fc, [0.30, 0.23, 0.06], "head")
    else:
        torn = lambda fi: (np.sin(V[F[fi]].mean(0) @ np.array([43.0, 31.0, 17.0])) + np.sin(V[F[fi]].mean(0) @ np.array([19.0, 53.0, 29.0]))) > -1.05
        col = [0.33, 0.35, 0.33] if kind == "afogado" else [0.24, 0.12, 0.10]
        shell(m, "shirt", body, F, FUV, only(("spine", "clavicle", "upperarm", "pelvis")), 0.015, col, N, shade=dirt, keep=torn)
        barnacles(m, body, N, bn, 34 if kind == "afogado" else 22)
        weed(m, body, N, bn, 14)
    if kind == "sineiro":
        bell(m, body, N)
    eyes(m, body, [0.95, 0.9, 0.55] if kind == "faroleiro" else [0.55, 0.95, 0.85])
    write_glb(os.path.join(OUT, kind + ".glb"), m, body.head)

def skirt(m, mat, body, col, ytop, ybot, r0, r1):
    seg, rows = 20, 4
    P, C, J, W, F = [], [], [], [], []
    pc = body.head[BI["pelvis"]]
    for j in range(rows + 1):
        t = j / rows
        y = ytop + (ybot - ytop) * t
        for i in range(seg + 1):
            a = 0.22 + (2 * np.pi - 0.44) * i / seg     # aberta na frente
            r = r0 + (r1 - r0) * t * (1 + 0.08 * np.sin(a * 7))
            P.append([pc[0] + np.sin(a) * r * 1.1, y, pc[2] + 0.01 + np.cos(a) * r * 0.85])
            C.append(np.array(col) * (1.0 - 0.3 * t * (0.6 + 0.4 * np.sin(a * 11))))
            leg = BI["thigh_l"] if np.sin(a) > 0 else BI["thigh_r"]
            w = t * min(1.0, abs(np.sin(a)) * 1.6) * 0.8
            J.append([BI["pelvis"], leg, 0, 0])
            W.append([1 - w, w, 0, 0])
    for j in range(rows):
        for i in range(seg):
            a = j * (seg + 1) + i
            b, c, d = a + 1, a + seg + 1, a + seg + 2
            F += [[a, c, d], [a, d, b]]
    P = np.array(P)
    m.add(mat, P, normals(P, np.array(F)), P[:, [0, 1]] * 3, np.array(C), J, W, F)

def beard(m, body, F, FUV, N, bn):
    V = body.V
    nose = V[bn == "head"]
    front = nose[:, 2].max()
    tip_y = nose[nose[:, 2].argmax(), 1]
    region = (bn == "head") | (bn == "neck_01")
    face = region & (V[:, 1] < tip_y - 0.02) & (V[:, 2] > front - 0.085) & (V[:, 1] > tip_y - 0.13)
    def extra(ids):
        r = rng.random(len(ids))
        e = np.zeros((len(ids), 3))
        e[:, 1] = -0.02 - 0.10 * r * np.clip((tip_y - V[ids, 1]) / 0.07, 0, 1)
        return e
    shell(m, "hair", body, F, FUV, lambda f: all(face[i] for i in f), 0.02, [0.62, 0.62, 0.58], N, extra=extra,
          shade=0.7 + 0.45 * rng.random(len(V)))

def barnacles(m, body, N, bn, count):
    ids = np.where(np.isin(bn, ["head", "spine_03", "spine_02", "upperarm_l", "clavicle_l", "lowerarm_l"]))[0]
    ids = [i for i in ids if np.linalg.norm(N[i]) > 0.5 and not (bn[i] == "head" and N[i, 2] > 0.3 and body.V[i, 0] < 0.02)]
    for i in rng.choice(ids, count, replace=False):
        r = 0.009 + 0.018 * rng.random() ** 2
        c = body.V[i] + N[i] * r * 0.5
        n = N[i]
        x = np.cross(n, [0, 1, 0.01])
        x /= np.linalg.norm(x)
        z = np.cross(x, n)
        P, F = lathe([(r, -r * 0.6), (r * 0.75, r * 0.3), (r * 0.35, r * 0.65), (r * 0.12, r * 0.3)], 7, [0, 0, 0])
        P = np.array(P) @ np.array([x, n, z]) + c
        solid(m, "barnacle", P, F, [0.62, 0.60, 0.50], BONES[body.J[i, body.W[i].argmax()]])

def weed(m, body, N, bn, count):
    ids = np.where(np.isin(bn, ["head", "clavicle_l", "clavicle_r", "upperarm_r", "pelvis", "spine_03"]))[0]
    ids = [i for i in ids if np.linalg.norm(N[i]) > 0.5 and not (bn[i] == "head" and (N[i, 2] > 0.1 or N[i, 1] < 0.2))]
    for i in rng.choice(ids, count, replace=False):
        bone = BONES[body.J[i, body.W[i].argmax()]]
        p = body.V[i] + N[i] * 0.01
        side = np.cross(N[i], [0, 1, 0.01])
        side /= np.linalg.norm(side)
        length = 0.12 + 0.3 * rng.random()
        P, F = [], []
        for k in range(5):
            t = k / 4
            q = p + N[i] * (0.05 * np.sin(t * 2.6)) + np.array([0, -length * t, 0]) + side * 0.02 * np.sin(t * 7 + i)
            w = 0.014 * (1 - t * 0.8)
            P += [q - side * w, q + side * w]
        for k in range(4):
            a = k * 2
            F += [[a, a + 1, a + 3], [a, a + 3, a + 2]]
        solid(m, "weed", P, F, [0.07, 0.17, 0.08], bone)

def bell(m, body, N):
    s3 = body.head[BI["spine_03"]]
    back = s3[2] - 0.24
    c = [s3[0], s3[1] - 0.12, back]
    prof = [(0.24, -0.02), (0.235, 0.015), (0.19, 0.06), (0.16, 0.16), (0.14, 0.27), (0.10, 0.34), (0.02, 0.37)]
    P, F = lathe(prof, 18, c)
    solid(m, "brass", P, F, [0.55, 0.42, 0.16], "spine_03", 4.0)
    P, F = lathe([(0.22, 0.0), (0.02, 0.05)], 18, c)
    solid(m, "boots", P, F, [0.03, 0.03, 0.03], "spine_03")
    for y, r in ((0.39, 0.05),):
        P, F = ball([c[0], c[1] + y, c[2]], r, 10, 5, (1.6, 1, 1))
        solid(m, "iron", P, F, [0.25, 0.2, 0.17], "spine_03")
    for sx in (-0.11, 0.11):      # correias de corda por cima dos ombros
        a = np.array([c[0] + sx * 0.6, c[1] + 0.33, c[2] + 0.06])
        b = np.array([c[0] + sx * 1.35, s3[1] + 0.17, s3[2] + 0.02])
        e = np.array([c[0] + sx * 1.1, s3[1] - 0.05, s3[2] + 0.17])
        for p0, p1 in ((a, b), (b, e)):
            d = p1 - p0
            x = np.cross(d, [0, 1, 0.3]); x /= np.linalg.norm(x); x *= 0.016
            z = np.cross(d, x); z /= np.linalg.norm(z); z *= 0.016
            P = [p0 + x, p0 + z, p0 - x, p0 - z, p1 + x, p1 + z, p1 - x, p1 - z]
            F = []
            for k in range(4):
                i, j = k, (k + 1) % 4
                F += [[i, j, j + 4], [i, j + 4, i + 4]]
            solid(m, "rope", P, F, [0.45, 0.34, 0.2], "spine_03", 8.0)

def eyes(m, body, col):
    for s in ("l", "r"):
        p = body.joint["joint-%s-eye" % s]
        P, F = ball(p + np.array([0, 0, 0.002]), 0.0125, 8, 5)
        solid(m, "eye", P, F, col, "head")

# ---------- mãos em 1ª pessoa ----------
def rot(axis, deg):
    a = np.asarray(axis, float)
    a = a / np.linalg.norm(a)
    t = np.radians(deg)
    K = np.array([[0, -a[2], a[1]], [a[2], 0, -a[0]], [-a[1], a[0], 0]])
    return np.eye(3) + np.sin(t) * K + (1 - np.cos(t)) * K @ K

def pose(body, rots):
    R = [np.eye(3)] * len(BONES)
    T = [np.zeros(3)] * len(BONES)
    for i, n in enumerate(BONES):
        p = PARENT[i]
        Rp = R[p] if p >= 0 else np.eye(3)
        Tp = T[p] if p >= 0 else np.zeros(3)
        r = rots.get(n, np.eye(3))
        h = body.head[i]
        # gira em torno da cabeça do osso, já levada pela pose do pai
        nh = Rp @ h + Tp
        R[i] = r @ Rp
        T[i] = nh - R[i] @ h
    V = np.zeros_like(body.V)
    for k in range(4):
        M = np.array(R)[body.J[:, k]]
        t = np.array(T)[body.J[:, k]]
        V += body.W[:, k:k + 1] * (np.einsum("nij,nj->ni", M, body.V) + t)
    return V, R, T

def hand(side):
    body = Body(["caucasian-male-young", "universal-male-young-maxmuscle-averageweight"])
    h = lambda n: body.head[BI[n + "_" + side]]
    F_dir = h("middle_01") - h("hand"); F_dir /= np.linalg.norm(F_dir)
    L = h("index_01") - h("pinky_01"); L /= np.linalg.norm(L)     # do mindinho ao indicador
    N = np.cross(F_dir, L); N /= np.linalg.norm(N)
    if N.dot(h("thumb_02") - h("hand")) < 0:
        N = -N                                                     # lado da palma
    curl = np.cross(F_dir, N)
    rots = {}
    for f, angles in (("index", (48, 72, 48)), ("middle", (58, 78, 50)), ("ring", (62, 80, 50)), ("pinky", (66, 80, 52))):
        for k, a in enumerate(angles):
            rots["%s_0%d_%s" % (f, k + 1, side)] = rot(curl, a)
    # polegar: fecha por cima do cabo, indo para o lado dos outros dedos
    t0 = h("thumb_02") - h("thumb_01"); t0 /= np.linalg.norm(t0)
    want = F_dir * 0.35 + N * 0.75 - L * 0.55
    ax = np.cross(t0, want)
    for k, a in enumerate((34, 26, 30)):
        rots["thumb_0%d_%s" % (k + 1, side)] = rot(ax, a)
    V, R, T = pose(body, rots)
    posed = lambda n: R[BI[n + "_" + side]] @ body.head[BI[n + "_" + side]] + T[BI[n + "_" + side]]
    d = body.dom()
    keep = np.array([BONES[b].endswith("_" + side) and BONES[b].split("_")[0] in ("hand", "lowerarm", "thumb", "index", "middle", "ring", "pinky") for b in d])
    bn = np.array([BONES[b] for b in d])
    # o centro do cabo fica no meio do arco dos dedos
    tip = posed("middle_03") + R[BI["middle_03_" + side]] @ (body.tail[BI["middle_03_" + side]] - body.head[BI["middle_03_" + side]])
    center = (posed("middle_01") + posed("middle_02") + posed("middle_03") + tip) / 4
    center = center + L * (((h("index_01") + h("pinky_01")) / 2 - h("middle_01")) @ L)
    Y = L
    arm = h("lowerarm") - h("hand")
    Z = arm - Y * arm.dot(Y); Z /= np.linalg.norm(Z)
    X = np.cross(Y, Z)
    M = np.array([X, Y, Z])
    P = (V - center) @ M.T
    sel = [fi for fi, f in enumerate(body.F) if all(keep[i] for i in f)]
    F = body.F[sel]
    FUV = body.FUV[sel]

    class Posed:
        pass
    pb = Posed()
    pb.V, pb.J, pb.W = P, body.J, body.W
    Nn = normals(P, F)
    cav = cavity(P, F, Nn)
    noise = rng.random(len(P))
    skin = np.array([0.66, 0.46, 0.36])
    shade = cav * (0.94 + 0.12 * noise)
    wrist = (posed("hand") - center) @ M.T
    elbow = (posed("lowerarm") - center) @ M.T
    along = (P - wrist) @ (elbow - wrist) / np.sum((elbow - wrist) ** 2)
    m = Mesh()
    # dedos mais avermelhados nas pontas
    tint = np.ones((len(P), 3))
    tips = np.array([("_03_" in n) for n in bn])
    tint[tips] = [1.05, 0.9, 0.88]
    ids = sorted({i for f in F for i in f})
    remap = {i: k for k, i in enumerate(ids)}
    ids_a = np.array(ids)
    uv = np.zeros((len(ids), 2))
    for f, t in zip(F, FUV):
        for i, u in zip(f, t):
            uv[remap[i]] = BASE_UV[u]
    m.add("skin", P[ids_a], Nn[ids_a], uv * 4, skin * shade[ids_a, None] * tint[ids_a], body.J[ids_a], body.W[ids_a], [[remap[i] for i in f] for f in F])
    # luva sem dedos: palma e primeira falange
    glove = np.array([bn[i].startswith("hand") or "_01_" in bn[i] for i in range(len(P))]) | ((along > -0.1) & (along < 0.12))
    shell(m, "glove", pb, F, FUV, lambda f: all(glove[i] for i in f), 0.0025, [0.23, 0.15, 0.09], Nn, shade=cav * (0.85 + 0.3 * noise))
    # manga grossa do casaco, com punho dobrado
    sleeve = along > 0.14
    def bulk(ids):
        t = along[ids]
        return 0.012 + 0.016 * np.clip((t - 0.14) / 0.8, 0, 1) + 0.008 * ((t > 0.14) & (t < 0.3)) + 0.004 * np.sin(t * 40)
    shell(m, "sleeve", pb, F, FUV, lambda f: all(sleeve[i] for i in f), bulk, [0.36, 0.27, 0.17], Nn, shade=0.85 + 0.3 * noise)
    write_glb(os.path.join(OUT, "mao_%s.glb" % side), m)

os.makedirs(OUT, exist_ok=True)
hand("r")
hand("l")
humanoid("afogado")
humanoid("sineiro")
humanoid("faroleiro")
