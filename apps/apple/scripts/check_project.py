"""Validate Xcode references/configuration without Xcode; this is not a Swift build."""
import json
import plistlib
import re
import struct
import xml.etree.ElementTree as ET
from pathlib import Path


class OpenStepParser:
    def __init__(self, source):
        pattern = r'\s+|//[^\n]*|/\*.*?\*/|"(?:\\.|[^"\\])*"|[{}()=;,]|[^\s{}()=;,"]+'
        self.tokens = []
        position = 0
        regex = re.compile(pattern, re.S)
        while position < len(source):
            match = regex.match(source, position)
            if not match:
                raise ValueError(f"Unrecognized project syntax at {position}")
            token = match.group()
            position = match.end()
            if token.isspace() or token.startswith(("//", "/*")):
                continue
            self.tokens.append(token)
        self.index = 0

    def take(self, expected=None):
        if self.index >= len(self.tokens):
            raise ValueError("Unexpected end of project file")
        token = self.tokens[self.index]
        self.index += 1
        if expected is not None and token != expected:
            raise ValueError(f"Expected {expected}, got {token}")
        return token

    def value(self):
        token = self.take()
        if token == "{":
            result = {}
            while self.tokens[self.index] != "}":
                key = self.take()
                key = json.loads(key) if key.startswith('"') else key
                if key in result:
                    raise ValueError(f"Duplicate project key: {key}")
                self.take("=")
                result[key] = self.value()
                self.take(";")
            self.take("}")
            return result
        if token == "(":
            result = []
            while self.tokens[self.index] != ")":
                result.append(self.value())
                if self.tokens[self.index] != ")":
                    self.take(",")
            self.take(")")
            return result
        return json.loads(token) if token.startswith('"') else token


def check():
    root = Path(__file__).resolve().parents[1]
    parser = OpenStepParser((root / "EchoTodo.xcodeproj/project.pbxproj").read_text(encoding="utf-8"))
    project = parser.value()
    assert parser.index == len(parser.tokens), "Trailing project tokens"
    objects = project["objects"]

    def references(value):
        if isinstance(value, dict):
            for item in value.values():
                references(item)
        elif isinstance(value, list):
            for item in value:
                references(item)
        elif re.fullmatch(r"[A-F0-9]{24}", value):
            assert value in objects, f"Missing object reference: {value}"

    references(project)
    app_project = objects[project["rootObject"]]
    paths = {}

    def visit(object_id, base):
        item = objects[object_id]
        path = base / item.get("path", "")
        if item["isa"] == "PBXGroup":
            for child in item["children"]:
                visit(child, path)
        elif item["isa"] == "PBXFileReference" and item["sourceTree"] == "<group>":
            assert path.exists(), f"Missing source/resource: {path}"
            paths[object_id] = path.resolve()

    visit(app_project["mainGroup"], root)
    target = objects[app_project["targets"][0]]
    sources = []
    for phase_id in target["buildPhases"]:
        phase = objects[phase_id]
        if phase["isa"] == "PBXSourcesBuildPhase":
            sources.extend(paths[objects[item]["fileRef"]] for item in phase["files"])
    expected = set((root / "EchoTodo").glob("*.swift")) | set((root / "Sources/EchoTodoCore").glob("*.swift"))
    assert len(sources) == len(set(sources)), "Source compiled twice"
    assert set(sources) == {path.resolve() for path in expected}, "App sources do not match target membership"
    for config_id in objects[app_project["buildConfigurationList"]]["buildConfigurations"]:
        proj_settings = objects[config_id]["buildSettings"]
        assert str(proj_settings.get("IPHONEOS_DEPLOYMENT_TARGET")) == "17.0"
        assert str(proj_settings.get("MACOSX_DEPLOYMENT_TARGET")) == "14.0"
        assert proj_settings.get("SDKROOT") == "auto"
    for config_id in objects[target["buildConfigurationList"]]["buildConfigurations"]:
        settings = objects[config_id]["buildSettings"]
        assert (root / settings["INFOPLIST_FILE"]).is_file()
        assert settings["TARGETED_DEVICE_FAMILY"] == "1"
        platforms = set(settings["SUPPORTED_PLATFORMS"].split())
        assert {"iphoneos", "iphonesimulator", "macosx"} <= platforms, f"Missing platforms: {platforms}"
    info = plistlib.loads((root / "EchoTodo/Info.plist").read_bytes())
    assert info["UIApplicationSceneManifest"]["UIApplicationSupportsMultipleScenes"] is False
    scheme = ET.parse(root / "EchoTodo.xcodeproj/xcshareddata/xcschemes/EchoTodo.xcscheme")
    for reference in scheme.findall(".//BuildableReference"):
        assert objects[reference.attrib["BlueprintIdentifier"]]["isa"] == "PBXNativeTarget"
    variants = {"Coast.imageset": set(), "PaperLetter.imageset": set()}
    mac_icon_slots = set()
    for catalog in (root / "EchoTodo/Assets.xcassets").rglob("Contents.json"):
        for image in json.loads(catalog.read_text(encoding="utf-8")).get("images", []):
            filename = image.get("filename")
            if filename:
                image_path = catalog.parent / filename
                assert image_path.is_file(), f"Missing image: {image_path}"
                asset = catalog.parent.name
                if asset in variants:
                    appearances = image.get("appearances", [])
                    variants[asset].add(tuple((a["appearance"], a["value"]) for a in appearances))
                if asset == "PaperLetter.imageset":
                    letter = ET.parse(image_path).getroot()
                    assert letter.get("viewBox") == "0 0 196 108", f"Unexpected letter dimensions: {filename}"
                    continue
                data = image_path.read_bytes()
                assert data[:8] == b"\x89PNG\r\n\x1a\n"
                width, height, bits, color = struct.unpack(">IIBB", data[16:26])
                if catalog.parent.suffix == ".appiconset":
                    if image.get("idiom") == "mac":
                        base_px = int(image["size"].split("x")[0])
                        scale = int(image["scale"].rstrip("x"))
                        expected_px = base_px * scale
                        assert (width, height, bits, color) == (expected_px, expected_px, 8, 2), (
                            f"Mac app icon {filename} must be opaque {expected_px}px RGB, got {(width, height, bits, color)}"
                        )
                        mac_icon_slots.add((image["size"], image["scale"]))
                    else:
                        assert (width, height, bits, color) == (1024, 1024, 8, 2), "App icon must be opaque 1024px RGB"
                elif asset == "Coast.imageset":
                    assert (width, height) == (1600, 420), f"Unexpected coast dimensions: {filename}"
    expected_mac_slots = {(f"{s}x{s}", sc) for s in (16, 32, 128, 256, 512) for sc in ("1x", "2x")}
    assert mac_icon_slots == expected_mac_slots, f"Incomplete macOS icon slots: {mac_icon_slots}"
    for asset, appearances in variants.items():
        assert appearances == {(), (("luminosity", "dark"),)}, f"Missing default or dark artwork: {asset}"
    print(f"PASS: parsed project, {len(objects)} object references, {len(sources)} source files, scheme, Info.plist, app icon, coast and letter artwork")
    print("Swift compilation, XCTest and simulator behavior remain unverified here.")


if __name__ == "__main__":
    check()
