# anim_to_rbxm.py — convierte RandyDance.anim (keyframes JSON o binario)
# a KeyframeSequence empaquetado en .rbxm (formato XML de Roblox, importable
# en Studio). Uso: python anim_to_rbxm.py RandyDance.anim
#
# .anim de Roblox Studio: JSON con campos
#   name, keyframes: [{ time, pose: { joint: { position: [x,y,z], rotation: [x,y,z] } } }]
# El .rbxm generado es XML: <roblox> <Item>...KeyframeSequence...</Item> </roblox>
# Roblox Studio lo importa como KeyframeSequence -> puedes subirlo a
# create.roblox.com y obtener un AnimationId real (rbxassetid://...).

import json
import sys
import os
import uuid
from datetime import datetime

# Mapa de joints de .anim a nombres de Keyframe del KeyframeSequence.
# Los .anim de Studio exportan poses por nombre de joint R6/R15.
JOINT_MAP_R6 = {
    "HumanoidRootPart": "HumanoidRootPart",
    "Torso": "Torso",
    "Head": "Head",
    "Left Arm": "Left Arm",
    "Right Arm": "Right Arm",
    "Left Leg": "Left Leg",
    "Right Leg": "Right Leg",
}

def parse_anim(path):
    """Acepta .anim JSON de Studio o .anim binario (empieza por <roblox o \x89PNG)."""
    with open(path, "rb") as f:
        raw = f.read()
    # JSON
    try:
        return json.loads(raw.decode("utf-8")), "json"
    except Exception:
        pass
    # XML rbxm ya (KeyframeSequence binario/XML)
    head = raw[:64]
    if b"<roblox" in head or raw[:4] == b"<rob":
        return raw.decode("utf-8", errors="replace"), "xml"
    raise ValueError("No se reconoce el .anim (no es JSON ni XML rbxm)")

def build_keyframe_sequence(anim, name="RandyDance"):
    """Construye XML de KeyframeSequence a partir del dict de .anim."""
    kfs_id = str(uuid.uuid4())
    parts = []
    parts.append(f'<Item class="KeyframeSequence" referent="KFS_{kfs_id}">')
    parts.append(f'  <Properties>')
    parts.append(f'    <string name="Name">{name}</string>')
    parts.append(f'    <int name="Priority">5</int>')
    parts.append(f'    <bool name="Loop">true</bool>')
    parts.append(f'  </Properties>')

    keyframes = anim.get("keyframes", []) if isinstance(anim, dict) else []
    if not keyframes and isinstance(anim, dict) and "Keyframes" in anim:
        keyframes = anim["Keyframes"]

    for i, kf in enumerate(keyframes):
        t = float(kf.get("time", kf.get("Time", 0)))
        pose = kf.get("pose", {})
        kf_id = str(uuid.uuid4())
        parts.append(f'  <Item class="Keyframe" referent="KF_{kf_id}_{i}">')
        parts.append('    <Properties>')
        parts.append(f'      <string name="Name">Keyframe {i}</string>')
        parts.append(f'      <float name="Time">{t}</float>')
        parts.append('    </Properties>')
        # poses por joint
        for joint_name, jdata in pose.items():
            pose_name = JOINT_MAP_R6.get(joint_name)
            if not pose_name:
                continue
            # Pose: position + rotation (euler) -> CFrame
            pos = jdata.get("position", jdata.get("Position", [0, 0, 0]))
            rot = jdata.get("rotation", jdata.get("Rotation", [0, 0, 0]))
            x, y, z = pos[0], pos[1], pos[2]
            rx, ry, rz = rot[0], rot[1], rot[2]
            parts.append(f'    <Item class="Pose" referent="P_{kf_id}_{joint_name}">')
            parts.append('      <Properties>')
            parts.append(f'        <string name="Name">{pose_name}</string>')
            parts.append(f'        <CoordinateFrame name="CFrame">')
            parts.append(f'          <X>{x}</X><Y>{y}</Y><Z>{z}</Z>')
            parts.append(f'          <R00>{rx}</R00><R01>{ry}</R01><R02>{rz}</R02>')
            parts.append(f'          <R10>0</R10><R11>1</R11><R12>0</R12>')
            parts.append(f'          <R20>0</R20><R21>0</R21><R22>1</R22>')
            parts.append(f'        </CoordinateFrame>')
            parts.append('      </Properties>')
            parts.append('    </Item>')
        parts.append('  </Item>')
    parts.append('</Item>')
    return "".join(parts)

def wrap_rbxm(inner_xml):
    return (
        '<roblox xmlns:xmime="http://www.w3.org/2005/05/xmlmime" '
        'xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" '
        'xsi:noNamespaceSchemaLocation="http://www.roblox.com/roblox.xsd" '
        'version="4">\n' + inner_xml + '\n</roblox>\n'
    )

def main():
    if len(sys.argv) < 2:
        print("uso: python anim_to_rbxm.py RandyDance.anim [salida.rbxm]")
        sys.exit(1)
    src = sys.argv[1]
    dst = sys.argv[2] if len(sys.argv) > 2 else os.path.splitext(src)[0] + ".rbxm"
    anim, kind = parse_anim(src)
    if kind == "xml":
        # ya es rbxm: solo copiar con extensión correcta
        with open(dst, "w", encoding="utf-8") as f:
            f.write(anim)
        print(f"[OK] {dst} (ya era rbxm, copiado)")
        return
    name = os.path.splitext(os.path.basename(src))[0]
    inner = build_keyframe_sequence(anim, name)
    xml = wrap_rbxm(inner)
    with open(dst, "w", encoding="utf-8") as f:
        f.write(xml)
    print(f"[OK] {dst} ({len(xml)} bytes, {len(anim.get('keyframes', []))} keyframes)")

if __name__ == "__main__":
    main()
