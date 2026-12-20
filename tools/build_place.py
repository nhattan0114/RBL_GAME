"""Dựng Fortress.rbxlx từ default.project.json, không cần cài Rojo.

Chạy: python tools/build_place.py
Chỉ hỗ trợ phần định dạng Rojo mà dự án này dùng: $className, $path, $properties,
thư mục, *.server.lua, *.client.lua, *.lua.
"""
import json
import sys
from pathlib import Path
from xml.sax.saxutils import escape

ROOT = Path(__file__).resolve().parent.parent
OUTPUT = ROOT / "Fortress.rbxlx"

# Kiểu XML của từng thuộc tính được dùng trong default.project.json.
PROPERTY_TYPES = {
    "StreamingEnabled": "bool",
    "GlobalShadows": "bool",
    "ResetOnSpawn": "bool",
    "EnableMouseLockOption": "bool",
    "ClockTime": "float",
    "Brightness": "float",
    "DisplayOrder": "int",
    "Technology": "token",
}
# Thuộc tính kiểu Enum được ghi bằng số trong XML.
ENUM_VALUES = {"Technology": {"ShadowMap": 3, "Future": 4}}


class Writer:
    def __init__(self):
        self.lines = []
        self.count = 0

    def item(self, class_name, name, properties, children):
        self.count += 1
        self.lines.append(f'<Item class="{class_name}" referent="RBX{self.count}"><Properties>')
        self.lines.append(f'<string name="Name">{escape(name)}</string>')
        for key, (kind, value) in properties.items():
            if kind == "source":
                if "]]>" in value:
                    raise ValueError(f"{name}: mã nguồn chứa ]]>")
                self.lines.append(f'<ProtectedString name="Source"><![CDATA[{value}]]></ProtectedString>')
            else:
                text = str(value).lower() if kind == "bool" else escape(str(value))
                self.lines.append(f'<{kind} name="{key}">{text}</{kind}>')
        self.lines.append("</Properties>")
        for child in children:
            child()
        self.lines.append("</Item>")

    def script(self, path, name=None):
        for suffix, class_name in ((".server.lua", "Script"), (".client.lua", "LocalScript"), (".lua", "ModuleScript")):
            if path.name.endswith(suffix):
                source = path.read_text(encoding="utf-8")
                self.item(class_name, name or path.name[: -len(suffix)], {"Source": ("source", source)}, [])
                return
        raise ValueError(f"Không hỗ trợ file {path}")

    def folder_children(self, path):
        result = []
        for entry in sorted(path.iterdir()):
            if entry.is_dir():
                result.append(lambda e=entry: self.item("Folder", e.name, {}, self.folder_children(e)))
            elif entry.suffix == ".lua":
                result.append(lambda e=entry: self.script(e))
        return result

    def node(self, name, node, is_service=False):
        path = ROOT / node["$path"] if "$path" in node else None
        if path and path.is_file():
            self.script(path, name)
            return
        children = self.folder_children(path) if path else []
        service_child = is_service and name == "StarterPlayer"
        for key, value in node.items():
            if not key.startswith("$"):
                children.append(lambda k=key, v=value: self.node(k, v, service_child))
        class_name = node.get("$className") or (name if is_service else "Folder")
        properties = {
            k: (PROPERTY_TYPES[k], ENUM_VALUES.get(k, {}).get(v, v) if isinstance(v, str) else v)
            for k, v in node.get("$properties", {}).items()
        }
        self.item(class_name, name, properties, children)


def main():
    tree = json.loads((ROOT / "default.project.json").read_text(encoding="utf-8"))["tree"]
    writer = Writer()
    for name, node in tree.items():
        if not name.startswith("$"):
            writer.node(name, node, is_service=True)
    body = "\n".join(writer.lines)
    OUTPUT.write_text(f'<roblox version="4">\n{body}\n</roblox>\n', encoding="utf-8", newline="\n")
    print(f"Đã tạo {OUTPUT.name}: {writer.count} instance")


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8")
    main()
